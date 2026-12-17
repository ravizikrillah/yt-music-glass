import Foundation

/// Manages the isolated Apple Silicon Studio AI Karaoke runtime (`yt-dlp` + `mlx-audio-separator`),
/// on-demand 1-click installation inside Application Support, per-track vocal/instrumental separation
/// using Fast (`UVR_MDXNET_3_9662.onnx`, ~20s / 415 MB GPU) or Ultra (`UVR_MDXNET_Main.onnx`) full-bandwidth
/// fp32 models on Metal GPU, native Swift RMS loudness mastering, `afconvert` 256kbps AAC stem encoding,
/// and a 1 GB Auto-LRU stem cache.
final class KaraokeStudioService {
    /// Default Fast Studio full-vocal MDX-Net model (Vocals SDR 9.7, Instrumental SDR 15.0, ~20s/song, 415 MB peak GPU).
    /// Because `primary_stem == Vocals`, `Instrumental = mix - vocals` preserves 100% full 0–22 kHz high frequencies!
    static let defaultModelFilename = KaraokeQualityProfile.fast.modelFilename

    /// Adaptive Eco GPU profile so 8 GB / 16 GB Apple Silicon Macs stay 60fps responsive while keeping speed high.
    /// Measured on Apple M2 8 GB: seg64 cuts peak MLX GPU to ~415 MB (Fast) / ~790 MB (Ultra) with 15ms GPU yield per chunk.
    static func ecoProfile(physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory) -> (segmentSize: Int, cacheLimitMB: Int, yieldSec: Double) {
        if physicalMemoryBytes <= 18_000_000_000 {
            return (segmentSize: 64, cacheLimitMB: 64, yieldSec: 0.015)
        }
        return (segmentSize: 128, cacheLimitMB: 128, yieldSec: 0.010)
    }

    private static let pacedMlxRunnerScript = """
    import os, sys, time, wave
    try:
        os.nice(15)
    except Exception:
        pass
    import mlx.core as mx
    from mlx_audio_separator.core import Separator

    model_name, wav_path, models_dir, out_dir = sys.argv[1:5]
    seg_size = int(sys.argv[5])
    cache_limit_mb = int(sys.argv[6])
    yield_sec = float(sys.argv[7])

    total_frames = 0
    try:
        with wave.open(wav_path, "rb") as wf:
            total_frames = wf.getnframes()
    except Exception:
        total_frames = max(0, os.path.getsize(wav_path) // 4)

    mx.set_cache_limit(cache_limit_mb * 1024 * 1024)
    sep = Separator(
        model_file_dir=models_dir,
        output_dir=out_dir,
        output_format="WAV",
        normalization_threshold=1.0,
        performance_params={"precision": "fp32", "cache_clear_policy": "aggressive"},
        mdx_params={
            "hop_length": 1024,
            "segment_size": seg_size,
            "overlap": 0.25,
            "batch_size": 1,
            "enable_denoise": False,
        },
    )
    sep.load_model(model_name)

    inst = getattr(sep, "model_instance", None)
    if inst is not None and hasattr(inst, "_run_model_batch"):
        chunk_size = getattr(inst, "chunk_size", 1024 * (seg_size - 1))
        overlap = getattr(inst, "overlap", 0.25)
        step = max(1, int((1.0 - overlap) * chunk_size))
        est_total = max(1, (total_frames + chunk_size) // step)
        done = [0]
        last_pct = [-1]
        orig_run = inst._run_model_batch
        def paced_run(*args, **kwargs):
            out = orig_run(*args, **kwargs)
            done[0] += 1
            pct = min(99, max(1, int((done[0] * 100) / est_total)))
            if pct != last_pct[0]:
                last_pct[0] = pct
                print(f"YTMG_PROGRESS:{pct}", flush=True)
            mx.clear_cache()
            if yield_sec > 0:
                time.sleep(yield_sec)
            return out
        inst._run_model_batch = paced_run

    sep.separate(wav_path, custom_output_names={"Vocals": "vocals", "Instrumental": "instrumental"})
    print("YTMG_PROGRESS:100", flush=True)
    mx.clear_cache()
    """

    let runtimeDir: URL
    let venvDir: URL
    let modelsDir: URL
    let stemsDir: URL
    private let dspTempDir: URL
    private let indexURL: URL
    private let maxCacheBytes: Int64

    private let lock = NSLock()
    private var cacheIndex: KaraokeStemCacheIndex
    private var activeProcess: Process?
    private var activePrewarmProcess: Process?

    init(
        baseSupportDir: URL = AppIdentity.appSupportDirectory(),
        maxCacheBytes: Int64 = KaraokeStemCacheIndex.defaultMaxBytes
    ) {
        self.runtimeDir = baseSupportDir.appendingPathComponent("karaoke-runtime", isDirectory: true)
        self.venvDir = runtimeDir.appendingPathComponent("venv", isDirectory: true)
        self.modelsDir = runtimeDir.appendingPathComponent("models", isDirectory: true)
        self.stemsDir = baseSupportDir.appendingPathComponent("KaraokeStems", isDirectory: true)
        self.dspTempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ytmg_karaoke_dsp_active", isDirectory: true)
        self.indexURL = stemsDir.appendingPathComponent("index.json")
        self.maxCacheBytes = maxCacheBytes

        try? FileManager.default.createDirectory(at: stemsDir, withIntermediateDirectories: true)
        self.cacheIndex = Self.loadIndex(from: indexURL, stemsDir: stemsDir)
    }

    var ytDlpPath: String {
        venvDir.appendingPathComponent("bin/yt-dlp").path
    }

    var separatorPath: String {
        venvDir.appendingPathComponent("bin/mlx-audio-separator").path
    }

    var venvPythonPath: String {
        venvDir.appendingPathComponent("bin/python").path
    }

    func isRuntimeInstalled() -> Bool {
        let fm = FileManager.default
        return fm.isExecutableFile(atPath: ytDlpPath) && fm.isExecutableFile(atPath: separatorPath)
    }

    /// Resolves yt-dlp from the isolated runtime first, falling back to Homebrew/system yt-dlp for pure Non-AI DSP mode.
    func resolvedYtDlpPath() -> String? {
        if FileManager.default.isExecutableFile(atPath: ytDlpPath) {
            return ytDlpPath
        }
        return findExecutable(named: "yt-dlp")
    }

    func canRunNonAIDsp() -> Bool {
        resolvedYtDlpPath() != nil
    }

    func cacheStats() -> (count: Int, totalBytes: Int64) {
        lock.lock()
        defer { lock.unlock() }
        return (cacheIndex.count, cacheIndex.totalBytes)
    }

    func hasCachedStems(for videoId: String, qualityProfile: KaraokeQualityProfile? = nil) -> Bool {
        cachedStemURLs(for: videoId, qualityProfile: qualityProfile, touchAccessTime: false) != nil
    }

    func cachedStemURLs(
        for videoId: String,
        qualityProfile: KaraokeQualityProfile? = nil,
        touchAccessTime: Bool = true
    ) -> (instrumental: URL, vocals: URL)? {
        let safeId = Self.sanitizeVideoId(videoId)
        guard !safeId.isEmpty else { return nil }

        lock.lock()
        defer { lock.unlock() }

        guard var entry = cacheIndex.items[safeId] else { return nil }
        let trackDir = stemsDir.appendingPathComponent(safeId, isDirectory: true)
        let instURL = trackDir.appendingPathComponent(entry.instrumentalFilename)
        let vocURL = trackDir.appendingPathComponent(entry.vocalsFilename)

        let filesPresent = FileManager.default.fileExists(atPath: instURL.path)
            && FileManager.default.fileExists(atPath: vocURL.path)
        let tagValid = KaraokeQualityProfile.validCacheTags.contains(entry.modelName)
        guard filesPresent, tagValid else {
            cacheIndex.items.removeValue(forKey: safeId)
            try? FileManager.default.removeItem(at: trackDir)
            saveIndexLocked()
            return nil
        }

        // If user explicitly requests Ultra quality and only Fast is cached, allow re-separation to Ultra;
        // conversely, if Ultra is already cached, Fast mode reuses it at 0ms!
        if let desired = qualityProfile, desired == .ultra, entry.modelName != KaraokeQualityProfile.ultra.cacheTag {
            return nil
        }

        if touchAccessTime {
            entry.lastAccessedAt = Date()
            cacheIndex.items[safeId] = entry
            saveIndexLocked()
        }
        return (instURL, vocURL)
    }

    func clearStemCache() {
        lock.lock()
        defer { lock.unlock() }
        let fm = FileManager.default
        if let contents = try? fm.contentsOfDirectory(at: stemsDir, includingPropertiesForKeys: nil) {
            for item in contents {
                try? fm.removeItem(at: item)
            }
        }
        cacheIndex = KaraokeStemCacheIndex()
        saveIndexLocked()
    }

    func uninstallRuntime() {
        cancelActiveProcess()
        cancelActivePrewarmProcess()
        try? FileManager.default.removeItem(at: runtimeDir)
    }

    func cancelActiveProcess() {
        lock.lock()
        let proc = activeProcess
        activeProcess = nil
        lock.unlock()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    func cancelActivePrewarmProcess() {
        lock.lock()
        let proc = activePrewarmProcess
        activePrewarmProcess = nil
        lock.unlock()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    // MARK: - 1-Click Isolated Runtime Installer

    func installRuntime(onProgress: @escaping @Sendable (String) -> Void) async throws {
        try await Task.detached(priority: .userInitiated) { [self] in
            let fm = FileManager.default
            try fm.createDirectory(at: runtimeDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: modelsDir, withIntermediateDirectories: true)

            onProgress("Locating uv package manager…")
            let uvPath = try ensureUvExecutable(onProgress: onProgress)

            onProgress("Creating isolated Python 3.12 runtime…")
            try runCommand(
                executable: uvPath,
                arguments: ["venv", "--python", "3.12", "--clear", venvDir.path]
            )

            onProgress("Installing Apple Silicon MLX & yt-dlp…")
            try runCommand(
                executable: uvPath,
                arguments: [
                    "pip", "install",
                    "--python", venvPythonPath,
                    "yt-dlp", "mlx-audio-separator", "onnx",
                ]
            )

            onProgress("Downloading Fast Studio MDX-Net model (29 MB)…")
            try runCommand(
                executable: separatorPath,
                arguments: [
                    "--download_model_only",
                    "-m", Self.defaultModelFilename,
                    "--model_file_dir", modelsDir.path,
                ]
            )

            guard isRuntimeInstalled() else {
                throw Self.makeError("Studio AI tools did not appear after installation.")
            }
            onProgress("Studio AI Engine ready")
        }.value
    }

    func cleanupTempDspFiles() {
        try? FileManager.default.removeItem(at: dspTempDir)
    }

    // MARK: - Two-Stage Hybrid Pipeline:
    // Stage A (~2s): Download audio + afconvert WAV + Native Swift 3-Band Mid-Side DSP + Loudness Match -> AVAudioEngine
    // Stage B (~20s Fast / ~50s Ultra): Eco-Paced Apple Silicon MLX -> Loudness Master -> AAC 256kbps -> 1 GB LRU cache

    func prepareStems(
        videoId: String,
        title: String,
        artist: String,
        runStudioAI: Bool = true,
        qualityProfile: KaraokeQualityProfile = .fast,
        onStage: @escaping @Sendable (String) -> Void,
        onProgressPercent: (@Sendable (Int) -> Void)? = nil,
        onInstantDspReady: (@Sendable (URL, URL) -> Void)? = nil
    ) async throws -> (instrumental: URL, vocals: URL)? {
        let safeId = Self.sanitizeVideoId(videoId)
        guard !safeId.isEmpty else {
            throw Self.makeError("This track does not have a valid YouTube video ID.")
        }

        if runStudioAI, let cached = cachedStemURLs(for: safeId, qualityProfile: qualityProfile, touchAccessTime: true) {
            return cached
        }

        guard let activeYtDlp = resolvedYtDlpPath() else {
            throw Self.makeError("Audio helper not installed yet (install Karaoke Engine in Settings ⌘,).")
        }
        if runStudioAI && !isRuntimeInstalled() {
            throw Self.makeError("Studio AI Engine is not installed yet (install in Settings ⌘,).")
        }

        return try await Task.detached(priority: .utility) { [self] in
            let fm = FileManager.default
            let tmpDir = fm.temporaryDirectory.appendingPathComponent(
                "ytmg_karaoke_\(safeId)_\(UUID().uuidString.prefix(8))",
                isDirectory: true
            )
            let outDir = tmpDir.appendingPathComponent("out", isDirectory: true)
            try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
            defer {
                try? fm.removeItem(at: tmpDir)
            }

            try Task.checkCancellation()

            // Remove any stale `.safetensors` files that trigger mlx-audio-separator 0.1.20 MDX conv shape bug
            if let modelFiles = try? fm.contentsOfDirectory(at: modelsDir, includingPropertiesForKeys: nil) {
                for f in modelFiles where f.pathExtension.lowercased() == "safetensors" {
                    try? fm.removeItem(at: f)
                }
            }

            // 1. Download best M4A audio stream via yt-dlp (~1 second)
            onStage("Fetching audio stream…")
            let outputTemplate = tmpDir.appendingPathComponent("source.%(ext)s").path
            try runCommand(
                executable: activeYtDlp,
                arguments: [
                    "--no-playlist",
                    "--no-warnings",
                    "-f", "bestaudio[ext=m4a]/bestaudio",
                    "-o", outputTemplate,
                    "https://www.youtube.com/watch?v=\(safeId)",
                ],
                lowPriority: true
            )

            try Task.checkCancellation()

            guard let downloadedFile = try fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: nil)
                .first(where: { $0.lastPathComponent.hasPrefix("source.") && !$0.pathExtension.isEmpty })
            else {
                throw Self.makeError("Could not locate downloaded audio stream.")
            }

            // 2. Decode to 44.1kHz stereo PCM16 WAV (native macOS afconvert first, ffmpeg fallback for WebM/Opus)
            onStage("Running Spectral DSP (Non-AI)…")
            let wavURL = tmpDir.appendingPathComponent("input_44k.wav")
            let ext = downloadedFile.pathExtension.lowercased()
            if ["m4a", "mp4", "aac", "mp3", "wav", "aiff", "caf", "flac"].contains(ext) {
                try runCommand(
                    executable: "/usr/bin/afconvert",
                    arguments: ["-f", "WAVE", "-d", "LEI16@44100", "-c", "2", downloadedFile.path, wavURL.path],
                    lowPriority: true
                )
            } else if let ffmpegPath = findExecutable(named: "ffmpeg") {
                try runCommand(
                    executable: ffmpegPath,
                    arguments: ["-y", "-i", downloadedFile.path, "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le", wavURL.path],
                    lowPriority: true
                )
            } else {
                try fm.copyItem(at: downloadedFile, to: wavURL)
            }

            try Task.checkCancellation()

            // 2b. Fast Native Swift 3-Band Mid-Side DSP (~150ms) -> hand off IMMEDIATELY to AVAudioEngine!
            if let onInstantDspReady {
                let dspRunDir = dspTempDir.appendingPathComponent("\(safeId)_\(UUID().uuidString.prefix(6))", isDirectory: true)
                try fm.createDirectory(at: dspRunDir, withIntermediateDirectories: true)
                let dspInst = dspRunDir.appendingPathComponent("dsp_instrumental.wav")
                let dspVoc = dspRunDir.appendingPathComponent("dsp_vocals.wav")
                try KaraokeDspProcessor.splitStereoMidSide(
                    inputWavURL: wavURL,
                    instrumentalOutURL: dspInst,
                    vocalsOutURL: dspVoc
                )
                try Task.checkCancellation()
                onInstantDspReady(dspInst, dspVoc)
            }

            guard runStudioAI else {
                return nil
            }

            try Task.checkCancellation()

            // 3. Separate Vocals & Instrumental on Apple Silicon Metal GPU (Eco-Paced MLX with live % progress)
            onStage("Pro DSP active · Upgrading to \(qualityProfile.title)…")
            try fm.createDirectory(at: modelsDir, withIntermediateDirectories: true)
            let eco = Self.ecoProfile()
            try runCommand(
                executable: venvPythonPath,
                arguments: [
                    "-c", Self.pacedMlxRunnerScript,
                    qualityProfile.modelFilename,
                    wavURL.path,
                    modelsDir.path,
                    outDir.path,
                    String(eco.segmentSize),
                    String(eco.cacheLimitMB),
                    String(format: "%.3f", eco.yieldSec),
                ],
                lowPriority: true,
                onOutputLine: { line in
                    if line.hasPrefix("YTMG_PROGRESS:"),
                       let pct = Int(line.dropFirst("YTMG_PROGRESS:".count).trimmingCharacters(in: .whitespacesAndNewlines))
                    {
                        onProgressPercent?(pct)
                    }
                }
            )

            try Task.checkCancellation()

            let instWav = outDir.appendingPathComponent("instrumental.wav")
            let vocWav = outDir.appendingPathComponent("vocals.wav")
            guard fm.fileExists(atPath: instWav.path), fm.fileExists(atPath: vocWav.path) else {
                throw Self.makeError("MLX separator finished without producing instrumental/vocals stems.")
            }

            // 3b. Match instrumental active loudness to original YouTube track + soft-knee peak limit
            onStage("Mastering Studio AI loudness…")
            try KaraokeDspProcessor.matchLoudnessAndMaster(
                referenceWavURL: wavURL,
                instrumentalWavURL: instWav,
                vocalsWavURL: vocWav
            )

            try Task.checkCancellation()

            // 4. Encode both stems to compact 256kbps max-quality AAC (.m4a, ~12 MB total per song) via Apple native afconvert
            onStage("Encoding Studio AI stems…")
            let trackCacheDir = stemsDir.appendingPathComponent(safeId, isDirectory: true)
            try fm.createDirectory(at: trackCacheDir, withIntermediateDirectories: true)

            let finalInst = trackCacheDir.appendingPathComponent("instrumental.m4a")
            let finalVoc = trackCacheDir.appendingPathComponent("vocals.m4a")
            try? fm.removeItem(at: finalInst)
            try? fm.removeItem(at: finalVoc)

            try runCommand(
                executable: "/usr/bin/afconvert",
                arguments: ["-f", "m4af", "-d", "aac", "-q", "127", "-b", "256000", instWav.path, finalInst.path],
                lowPriority: true
            )
            try runCommand(
                executable: "/usr/bin/afconvert",
                arguments: ["-f", "m4af", "-d", "aac", "-q", "127", "-b", "256000", vocWav.path, finalVoc.path],
                lowPriority: true
            )

            let instSize = (try? fm.attributesOfItem(atPath: finalInst.path)[.size] as? NSNumber)?.int64Value ?? 0
            let vocSize = (try? fm.attributesOfItem(atPath: finalVoc.path)[.size] as? NSNumber)?.int64Value ?? 0
            let now = Date()

            let asset = KaraokeStemAsset(
                videoId: safeId,
                title: title,
                artist: artist,
                instrumentalFilename: "instrumental.m4a",
                vocalsFilename: "vocals.m4a",
                sizeBytes: instSize + vocSize,
                createdAt: now,
                lastAccessedAt: now,
                modelName: qualityProfile.cacheTag
            )
            recordAndPruneCache(asset: asset, protectedVideoId: safeId)
            return (finalInst, finalVoc)
        }.value
    }

    /// Quietly pre-processes the Up Next queue song in the background (skipping Pro DSP)
    /// with extra-gentle GPU pacing so the currently playing Karaoke track stays 100% stutter-free.
    func prewarmStems(
        videoId: String,
        title: String,
        artist: String,
        activePlayingVideoId: String?,
        qualityProfile: KaraokeQualityProfile = .fast,
        onProgressPercent: (@Sendable (Int) -> Void)? = nil
    ) async throws {
        let safeId = Self.sanitizeVideoId(videoId)
        guard !safeId.isEmpty else { return }

        if cachedStemURLs(for: safeId, qualityProfile: qualityProfile, touchAccessTime: false) != nil {
            onProgressPercent?(100)
            return
        }

        guard let activeYtDlp = resolvedYtDlpPath(), isRuntimeInstalled() else { return }

        try await Task.detached(priority: .background) { [self] in
            let fm = FileManager.default
            let tmpDir = fm.temporaryDirectory.appendingPathComponent(
                "ytmg_karaoke_prewarm_\(safeId)_\(UUID().uuidString.prefix(8))",
                isDirectory: true
            )
            let outDir = tmpDir.appendingPathComponent("out", isDirectory: true)
            try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
            defer {
                try? fm.removeItem(at: tmpDir)
            }

            try Task.checkCancellation()

            // Remove any stale `.safetensors` files that trigger mlx-audio-separator 0.1.20 MDX conv shape bug
            if let modelFiles = try? fm.contentsOfDirectory(at: modelsDir, includingPropertiesForKeys: nil) {
                for f in modelFiles where f.pathExtension.lowercased() == "safetensors" {
                    try? fm.removeItem(at: f)
                }
            }

            let outputTemplate = tmpDir.appendingPathComponent("source.%(ext)s").path
            try runCommand(
                executable: activeYtDlp,
                arguments: [
                    "--no-playlist",
                    "--no-warnings",
                    "-f", "bestaudio[ext=m4a]/bestaudio",
                    "-o", outputTemplate,
                    "https://www.youtube.com/watch?v=\(safeId)",
                ],
                lowPriority: true,
                isPrewarm: true
            )

            try Task.checkCancellation()

            guard let downloadedFile = try fm.contentsOfDirectory(at: tmpDir, includingPropertiesForKeys: nil)
                .first(where: { $0.lastPathComponent.hasPrefix("source.") && !$0.pathExtension.isEmpty })
            else {
                throw Self.makeError("Could not locate prewarm audio stream.")
            }

            let wavURL = tmpDir.appendingPathComponent("input_44k.wav")
            let ext = downloadedFile.pathExtension.lowercased()
            if ["m4a", "mp4", "aac", "mp3", "wav", "aiff", "caf", "flac"].contains(ext) {
                try runCommand(
                    executable: "/usr/bin/afconvert",
                    arguments: ["-f", "WAVE", "-d", "LEI16@44100", "-c", "2", downloadedFile.path, wavURL.path],
                    lowPriority: true,
                    isPrewarm: true
                )
            } else if let ffmpegPath = findExecutable(named: "ffmpeg") {
                try runCommand(
                    executable: ffmpegPath,
                    arguments: ["-y", "-i", downloadedFile.path, "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le", wavURL.path],
                    lowPriority: true,
                    isPrewarm: true
                )
            } else {
                try fm.copyItem(at: downloadedFile, to: wavURL)
            }

            try Task.checkCancellation()

            // Extra-gentle Eco GPU pacing for background Up Next prewarm
            try fm.createDirectory(at: modelsDir, withIntermediateDirectories: true)
            let eco = Self.ecoProfile()
            let gentleYield = max(0.025, eco.yieldSec * 1.6)
            try runCommand(
                executable: venvPythonPath,
                arguments: [
                    "-c", Self.pacedMlxRunnerScript,
                    qualityProfile.modelFilename,
                    wavURL.path,
                    modelsDir.path,
                    outDir.path,
                    String(eco.segmentSize),
                    String(eco.cacheLimitMB),
                    String(format: "%.3f", gentleYield),
                ],
                lowPriority: true,
                isPrewarm: true,
                onOutputLine: { line in
                    if line.hasPrefix("YTMG_PROGRESS:"),
                       let pct = Int(line.dropFirst("YTMG_PROGRESS:".count).trimmingCharacters(in: .whitespacesAndNewlines))
                    {
                        onProgressPercent?(pct)
                    }
                }
            )

            try Task.checkCancellation()

            let instWav = outDir.appendingPathComponent("instrumental.wav")
            let vocWav = outDir.appendingPathComponent("vocals.wav")
            guard fm.fileExists(atPath: instWav.path), fm.fileExists(atPath: vocWav.path) else {
                throw Self.makeError("MLX prewarm finished without stems.")
            }

            try KaraokeDspProcessor.matchLoudnessAndMaster(
                referenceWavURL: wavURL,
                instrumentalWavURL: instWav,
                vocalsWavURL: vocWav
            )

            try Task.checkCancellation()

            let trackCacheDir = stemsDir.appendingPathComponent(safeId, isDirectory: true)
            try fm.createDirectory(at: trackCacheDir, withIntermediateDirectories: true)
            let finalInst = trackCacheDir.appendingPathComponent("instrumental.m4a")
            let finalVoc = trackCacheDir.appendingPathComponent("vocals.m4a")
            try? fm.removeItem(at: finalInst)
            try? fm.removeItem(at: finalVoc)

            try runCommand(
                executable: "/usr/bin/afconvert",
                arguments: ["-f", "m4af", "-d", "aac", "-q", "127", "-b", "256000", instWav.path, finalInst.path],
                lowPriority: true,
                isPrewarm: true
            )
            try runCommand(
                executable: "/usr/bin/afconvert",
                arguments: ["-f", "m4af", "-d", "aac", "-q", "127", "-b", "256000", vocWav.path, finalVoc.path],
                lowPriority: true,
                isPrewarm: true
            )

            let instSize = (try? fm.attributesOfItem(atPath: finalInst.path)[.size] as? NSNumber)?.int64Value ?? 0
            let vocSize = (try? fm.attributesOfItem(atPath: finalVoc.path)[.size] as? NSNumber)?.int64Value ?? 0
            let now = Date()

            let asset = KaraokeStemAsset(
                videoId: safeId,
                title: title,
                artist: artist,
                instrumentalFilename: "instrumental.m4a",
                vocalsFilename: "vocals.m4a",
                sizeBytes: instSize + vocSize,
                createdAt: now,
                lastAccessedAt: now,
                modelName: qualityProfile.cacheTag
            )
            // Keep active playing song protected from LRU eviction while caching Up Next
            recordAndPruneCache(asset: asset, protectedVideoId: activePlayingVideoId ?? safeId)
        }.value
    }

    // MARK: - Cache Persistence & LRU Pruning

    private func recordAndPruneCache(asset: KaraokeStemAsset, protectedVideoId: String) {
        lock.lock()
        defer { lock.unlock() }

        cacheIndex.items[asset.videoId] = asset
        let (kept, evicted) = KaraokeStemCacheIndex.pruneLRU(
            entries: Array(cacheIndex.items.values),
            maxBytes: maxCacheBytes,
            protectedVideoId: protectedVideoId
        )

        var nextMap: [String: KaraokeStemAsset] = [:]
        for item in kept {
            nextMap[item.videoId] = item
        }
        cacheIndex.items = nextMap

        let fm = FileManager.default
        for item in evicted {
            let dir = stemsDir.appendingPathComponent(item.videoId, isDirectory: true)
            try? fm.removeItem(at: dir)
        }
        saveIndexLocked()
    }

    private func saveIndexLocked() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(cacheIndex) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    private static func loadIndex(from url: URL, stemsDir: URL) -> KaraokeStemCacheIndex {
        guard let data = try? Data(contentsOf: url) else {
            return KaraokeStemCacheIndex()
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard var decoded = try? dec.decode(KaraokeStemCacheIndex.self, from: data) else {
            return KaraokeStemCacheIndex()
        }
        let fm = FileManager.default
        var prunedStale = false
        decoded.items = decoded.items.filter { key, item in
            let dir = stemsDir.appendingPathComponent(key, isDirectory: true)
            let valid = KaraokeQualityProfile.validCacheTags.contains(item.modelName)
                && fm.fileExists(atPath: dir.appendingPathComponent(item.instrumentalFilename).path)
                && fm.fileExists(atPath: dir.appendingPathComponent(item.vocalsFilename).path)
            if !valid {
                try? fm.removeItem(at: dir)
                prunedStale = true
            }
            return valid
        }
        if prunedStale {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            if let updated = try? enc.encode(decoded) {
                try? updated.write(to: url, options: .atomic)
            }
        }
        return decoded
    }

    // MARK: - Subprocess & Tool Discovery Helpers

    static func sanitizeVideoId(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count >= 6, cleaned.count <= 32,
              cleaned.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else { return "" }
        return cleaned
    }

    private func findExecutable(named name: String) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let candidates = [
            runtimeDir.appendingPathComponent("bin/\(name)").path,
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "\(home)/.local/bin/\(name)",
            "\(home)/.cargo/bin/\(name)",
            "/usr/bin/\(name)",
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    private func ensureUvExecutable(onProgress: @escaping @Sendable (String) -> Void) throws -> String {
        if let existing = findExecutable(named: "uv") {
            return existing
        }
        onProgress("Downloading standalone uv installer…")
        let localBin = runtimeDir.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: localBin, withIntermediateDirectories: true)
        try runCommand(
            executable: "/bin/sh",
            arguments: ["-c", "curl -LsSf https://astral.sh/uv/install.sh | sh"],
            extraEnv: [
                "UV_INSTALL_DIR": localBin.path,
                "UV_NO_MODIFY_PATH": "1",
            ]
        )
        let installed = localBin.appendingPathComponent("uv").path
        guard FileManager.default.isExecutableFile(atPath: installed) else {
            throw Self.makeError("Could not install uv. Try `brew install uv` in Terminal and retry.")
        }
        return installed
    }

    @discardableResult
    private func runCommand(
        executable: String,
        arguments: [String],
        extraEnv: [String: String] = [:],
        lowPriority: Bool = false,
        isPrewarm: Bool = false,
        onOutputLine: (@Sendable (String) -> Void)? = nil
    ) throws -> String {
        let proc = Process()
        if lowPriority {
            proc.qualityOfService = .utility
            // Run non-Python helpers under nice -n 15 so Apple Silicon schedules them onto Efficiency Cores
            if executable != venvPythonPath && FileManager.default.isExecutableFile(atPath: "/usr/bin/nice") {
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/nice")
                proc.arguments = ["-n", "15", executable] + arguments
            } else {
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = arguments
            }
        } else {
            proc.executableURL = URL(fileURLWithPath: executable)
            proc.arguments = arguments
        }

        var env = ProcessInfo.processInfo.environment
        let basePath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let augmented = "\(venvDir.appendingPathComponent("bin").path):\(runtimeDir.appendingPathComponent("bin").path):/opt/homebrew/bin:/usr/local/bin:\(basePath)"
        env["PATH"] = augmented
        env["PYTHONUNBUFFERED"] = "1"
        for (k, v) in extraEnv { env[k] = v }
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        // Drain stdout/stderr concurrently so verbose progress bars never fill the 64KB OS pipe buffer
        let dataLock = NSLock()
        var outData = Data()
        var errData = Data()
        var lineBuffer = ""
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            var completedLines: [String] = []
            dataLock.lock()
            outData.append(chunk)
            if onOutputLine != nil, let text = String(data: chunk, encoding: .utf8) {
                lineBuffer.append(text)
                while let nl = lineBuffer.firstIndex(of: "\n") {
                    let line = String(lineBuffer[..<nl])
                    lineBuffer.removeSubrange(...nl)
                    completedLines.append(line)
                }
            }
            dataLock.unlock()
            if let onOutputLine {
                for line in completedLines {
                    onOutputLine(line)
                }
            }
        }
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            dataLock.lock()
            errData.append(chunk)
            dataLock.unlock()
        }

        lock.lock()
        if isPrewarm {
            activePrewarmProcess = proc
        } else {
            activeProcess = proc
        }
        lock.unlock()

        defer {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            lock.lock()
            if isPrewarm {
                if activePrewarmProcess === proc {
                    activePrewarmProcess = nil
                }
            } else {
                if activeProcess === proc {
                    activeProcess = nil
                }
            }
            lock.unlock()
        }

        try proc.run()
        proc.waitUntilExit()

        let tailOut = outPipe.fileHandleForReading.readDataToEndOfFile()
        let tailErr = errPipe.fileHandleForReading.readDataToEndOfFile()
        dataLock.lock()
        outData.append(tailOut)
        errData.append(tailErr)
        let finalOut = outData
        let finalErr = errData
        dataLock.unlock()

        if Task.isCancelled {
            throw CancellationError()
        }

        if proc.terminationStatus != 0 {
            let errText = String(data: finalErr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let outText = String(data: finalOut, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let tail = (errText.isEmpty ? outText : errText)
                .split(separator: "\n")
                .suffix(3)
                .joined(separator: " ")
            throw Self.makeError(tail.isEmpty ? "Process \(URL(fileURLWithPath: executable).lastPathComponent) exited with code \(proc.terminationStatus)." : tail)
        }

        return String(data: finalOut, encoding: .utf8) ?? ""
    }

    private static func makeError(_ message: String) -> NSError {
        NSError(domain: "KaraokeStudioService", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
