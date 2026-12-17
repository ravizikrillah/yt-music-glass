#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCES_DIR="${ROOT_DIR}/Sources"
TMP_BIN="/tmp/yt_music_glass_swift_tests"
TMP_TEST="/tmp/yt_music_glass_swift_tests.swift"

cat > "${TMP_TEST}" <<'SWIFT'
import AVFoundation
import Foundation

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
    if actual != expected {
        fputs("FAIL [\(label)]: expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertTrue(_ cond: Bool, _ label: String) {
    if !cond {
        fputs("FAIL [\(label)]\n", stderr)
        exit(1)
    }
}

@main
enum SwiftCoreTests {
    static func main() {
        // 1. Metadata normalizer (YouTube Music & YouTube label channels)
        let r1 = MetadataNormalizer.extractArtistAndTitle(rawTitle: "NOAH - Separuh Aku (Official Music Video)", rawArtist: "Musica Studios")
        assertEqual(r1.artist, "NOAH", "yt label artist")
        assertEqual(r1.title, "Separuh Aku", "yt label title")

        let r2 = MetadataNormalizer.extractArtistAndTitle(rawTitle: "Bohemian Rhapsody - Queen (Official Video)", rawArtist: "Queen Official")
        assertEqual(r2.artist, "Queen", "reversed title-artist")
        assertEqual(r2.title, "Bohemian Rhapsody", "reversed title")

        let r3 = MetadataNormalizer.extractArtistAndTitle(rawTitle: "Hati-Hati di Jalan (Lirik Lagu)", rawArtist: "Tulus - Topic")
        assertEqual(r3.artist, "Tulus", "topic artist")
        assertEqual(r3.title, "Hati-Hati di Jalan", "lirik lagu cleaned")

        // Collision-resistant track keys
        let k1 = MetadataNormalizer.computeTrackKey(TrackInfo(id: "sameId", title: "Song One", artist: "Artist A", album: nil, duration: 200, artworkUrl: nil))
        let k2 = MetadataNormalizer.computeTrackKey(TrackInfo(id: "sameId", title: "Song Two", artist: "Artist B", album: nil, duration: 210, artworkUrl: nil))
        assertTrue(k1 != k2, "different songs with stale id produce distinct keys")

        // 2. LRC + Enhanced LRC parser
        let lrc = """
        [offset:500]
        [00:05.50] <00:05.50>Hello <00:06.10>karaoke <00:06.90>world
        [00:10.50][00:30.50] Chorus line
        [00:15.50]
        [00:22.50] After bridge
        """
        let parsed = LrcParser.parseLrc(lrc, trackDuration: 120)
        assertEqual(parsed.mode, "synced", "parsed synced mode")
        assertTrue(parsed.hasWordSync, "detected word sync")
        assertEqual(parsed.lines.count, 5, "expanded multi-timestamp lines")
        assertTrue(abs(parsed.lines[0].startTime - 5.0) < 0.01, "offset tag applied")
        assertEqual(parsed.lines[0].words?.count ?? 0, 3, "three timed words")

        // 3. Sync frame + intro dots + word progress + inverse seek math
        let introFrame = SyncCalculator.computeFrame(parsed: parsed, currentTime: 2.0, offsetMs: 0)
        assertTrue(introFrame.instrumentalActive, "intro dots active before 5s")
        assertEqual(introFrame.nextVocalLineIndex, 0, "next vocal is line 0")

        let wordFrame = SyncCalculator.computeFrame(parsed: parsed, currentTime: 6.0, offsetMs: 0)
        assertEqual(wordFrame.activeLineIndex, 0, "active line 0")
        assertEqual(wordFrame.activeWordIndex, 1, "active word 1 (karaoke)")

        let breakFrame = SyncCalculator.computeFrame(parsed: parsed, currentTime: 18.0, offsetMs: 0)
        assertTrue(breakFrame.instrumentalActive, "mid-song break dots active")
        assertEqual(breakFrame.nextVocalLineIndex, 3, "next vocal after bridge")

        let seekTarget = SyncCalculator.computeSeekTarget(lineStartTime: 10.0, offsetMs: 1000, duration: 200)
        assertTrue(abs(seekTarget - 9.0) < 0.01, "inverse offset seek math")

        // 4. Auto-Romanization (Korean Revised Romanization, Japanese Kanji Romaji, Latin skip)
        let ko1 = Romanizer.romanizeLine("But you DM me, \"니가 궁금해서\"") ?? ""
        assertEqual(ko1, "But you DM me, \"niga gunggeumhaeseo\"", "korean mixed line 1")

        let ko2 = Romanizer.romanizeLine("널 부를래, baby") ?? ""
        assertEqual(ko2, "neol bureullae, baby", "korean liquid assimilation")

        let ko3 = Romanizer.romanizeLine("사실은 너도 알잖아, 뜨거운 계절 속에") ?? ""
        assertTrue(ko3.contains("sasireun") && ko3.contains("aljana") && ko3.contains("soge"), "korean liaison & h-silent: \(ko3)")

        let ja1 = Romanizer.romanizeLine("君のことが好きだよ") ?? ""
        assertTrue(ja1.contains("kimi") && ja1.contains("suki"), "japanese kanji romaji: \(ja1)")

        assertEqual(Romanizer.romanizeLine("Like unbothered, don't fade"), nil, "pure latin returns nil")
        assertEqual(Romanizer.romanizeLine("Dan terjadi lagi kisah lama"), nil, "indonesian returns nil")

        // 5. Smart Language Detection & Same-Language Auto-Skip
        let (idLang, _) = TranslationService.detectSongLanguage(lines: [
            "Dan terjadi lagi kisah lama yang terulang kembali",
            "Kau terluka lagi dari cinta rumit yang kau jalani",
            "Aku ingin kau merasa kamu mengerti aku mengerti kamu",
        ])
        assertEqual(idLang, "id", "detect indonesian song")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: idLang, source: .auto, target: .indonesian), false, "skip indo->indo")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: idLang, source: .auto, target: .english), true, "allow indo->en")

        let (enLang, _) = TranslationService.detectSongLanguage(lines: [
            "Tell me that I'm special, tell me I look pretty",
            "Tell me I'm a little angel, sweetheart of your city",
            "Say what I'm dying to hear, cause I'm dying to hear you",
        ])
        assertEqual(enLang, "en", "detect english song")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: enLang, source: .auto, target: .indonesian), true, "allow en->id")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: enLang, source: .auto, target: .english), false, "skip en->en")

        let (koLang, koScript) = TranslationService.detectSongLanguage(lines: [
            "Like unbothered, don't fade, don't fade",
            "But you DM me, \"니가 궁금해서\"",
            "사실은 너도 알잖아, 뜨거운 계절 속에",
        ])
        assertEqual(koLang, "ko", "detect mixed kpop as ko")
        assertEqual(koScript, .korean, "detect mixed kpop script hint")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: koLang, source: .auto, target: .indonesian), true, "allow ko->id")
        assertEqual(TranslationService.shouldTranslateSong(detectedLang: koLang, source: .auto, target: .english), true, "allow ko->en")

        // 6. Offline Karaoke Vault: permanent pinning, clearCache preservation, 3-tier offline matching
        let tempDir = FileManager.default.temporaryDirectory
        let tmpLyricsURL = tempDir.appendingPathComponent("ytmg_test_offline_lyrics_\(UUID().uuidString).json")
        let tmpTransURL = tempDir.appendingPathComponent("ytmg_test_offline_trans_\(UUID().uuidString).json")
        defer {
            try? FileManager.default.removeItem(at: tmpLyricsURL)
            try? FileManager.default.removeItem(at: tmpTransURL)
        }

        let offlineLyrics = LyricsService(storeURL: tmpLyricsURL)
        let downloadedTrack = MetadataNormalizer.normalize(TrackInfo(
            id: "abc123XYZ89",
            title: "The Chase",
            artist: "Hearts2Hearts",
            album: "The Chase",
            duration: 179,
            artworkUrl: nil
        ))
        let sampleCandidate = LrclibCandidate(
            id: 9991,
            trackName: "The Chase",
            artistName: "Hearts2Hearts",
            duration: 179,
            syncedLyrics: "[00:05.00] I love the way you love the chase\n[00:10.00] 온통 수수께끼 난 더 알고 싶어"
        )
        offlineLyrics.pinCandidateForOffline(sampleCandidate, source: .lrclibSynced, for: downloadedTrack)
        assertEqual(offlineLyrics.offlineCount(), 1, "offline vault has 1 pinned track")
        assertTrue(offlineLyrics.hasOfflineLyrics(for: downloadedTrack), "exact offline track hit")

        // Clearing temp cache MUST preserve pinned offline lyrics
        offlineLyrics.clearCache()
        assertEqual(offlineLyrics.offlineCount(), 1, "clearCache preserves offline vault")

        // Tier 2 offline lookup: same videoId even if offline artist metadata differs slightly
        let alteredArtistTrack = MetadataNormalizer.normalize(TrackInfo(
            id: "abc123XYZ89",
            title: "The Chase",
            artist: "Hearts2Hearts • The Chase",
            album: nil,
            duration: 179,
            artworkUrl: nil
        ))
        assertTrue(offlineLyrics.hasOfflineLyrics(for: alteredArtistTrack), "offline videoId match succeeds")

        // Tier 3 offline lookup: empty videoId (YTM offline player fallback) still hits via artist+title slug
        let noIdOfflineTrack = MetadataNormalizer.normalize(TrackInfo(
            id: "",
            title: "The Chase",
            artist: "Hearts2Hearts",
            album: nil,
            duration: 179,
            artworkUrl: nil
        ))
        assertTrue(offlineLyrics.hasOfflineLyrics(for: noIdOfflineTrack), "offline artist+title slug match succeeds without videoId")

        // Reload from disk to verify offline persistence across app restarts
        let reloadedLyrics = LyricsService(storeURL: tmpLyricsURL)
        assertEqual(reloadedLyrics.offlineCount(), 1, "offline vault persists to disk")
        assertTrue(reloadedLyrics.hasOfflineLyrics(for: noIdOfflineTrack), "reloaded offline vault resolves without network")

        // Offline translation pinning + metaKey lookup without videoId
        let offlineTrans = TranslationService(cacheURL: tmpTransURL)
        let metaKey = TranslationService.makeMetaKey(artist: "Hearts2Hearts", title: "The Chase", source: .auto, target: .indonesian)
        offlineTrans.saveOfflineTranslationForTesting(
            trackKey: downloadedTrack.trackKey,
            metaKey: metaKey,
            detectedLang: "ko",
            lines: ["Aku suka caramu menyukai pengejaran", "Ini semua misteri, aku ingin tahu lebih banyak"],
            source: .auto,
            target: .indonesian
        )
        offlineTrans.clearCache() // preserves pinned offline translations
        let reloadedTrans = TranslationService(cacheURL: tmpTransURL)
        let transHit = reloadedTrans.lookupCachedTranslation(
            trackKey: noIdOfflineTrack.trackKey,
            metaKey: metaKey,
            lineCount: 2,
            source: .auto,
            target: .indonesian
        )
        assertTrue(transHit != nil, "offline translation hits via metaKey after restart & clearCache")
        assertEqual(transHit?.record.lines[1], "Ini semua misteri, aku ingin tahu lebih banyak", "offline translation line preserved")

        // 7. SemVer Comparator (GitHub Releases Auto-Updater)
        assertEqual(SemVerComparator.isNewer("v1.0.1", than: "1.0.0"), true, "patch bump is newer")
        assertEqual(SemVerComparator.isNewer("1.2.0", than: "1.1.9"), true, "minor bump is newer")
        assertEqual(SemVerComparator.isNewer("v1.0.10", than: "1.0.2"), true, "double digit patch is newer")
        assertEqual(SemVerComparator.isNewer("v1.0.0", than: "1.0.0"), false, "same version is not newer")
        assertEqual(SemVerComparator.isNewer("0.9.9", than: "1.0.0"), false, "older version is not newer")

        // 8. Legacy Application Support auto-migration (YTMKaraoke -> YTMusicGlass)
        let migBase = tempDir.appendingPathComponent("ytmg_mig_test_\(UUID().uuidString)", isDirectory: true)
        let legacyDir = migBase.appendingPathComponent(AppIdentity.legacyAppSupportFolderName, isDirectory: true)
        try! FileManager.default.createDirectory(at: legacyDir, withIntermediateDirectories: true)
        let legacyFile = legacyDir.appendingPathComponent("lyrics-store.json")
        try! Data("{\"overrides\":{},\"cache\":{}}".utf8).write(to: legacyFile)
        defer {
            try? FileManager.default.removeItem(at: migBase)
        }
        let resolvedDir = AppIdentity.appSupportDirectory(in: migBase)
        assertEqual(resolvedDir.lastPathComponent, AppIdentity.appSupportFolderName, "app support uses YTMusicGlass folder")
        assertTrue(FileManager.default.fileExists(atPath: resolvedDir.appendingPathComponent("lyrics-store.json").path), "legacy lyrics-store.json migrated")
        assertTrue(!FileManager.default.fileExists(atPath: legacyDir.path), "legacy YTMKaraoke folder moved cleanly")

        // 9. Live Tap-to-Sync Engine & Custom Synced LRC Persistence
        assertEqual(TapSyncSession.formatLrcTimestamp(59.999), "[01:00.00]", "centisecond rounding rolls over cleanly")
        assertEqual(TapSyncSession.formatLrcTimestamp(65.432), "[01:05.43]", "standard mm:ss.cc formatting")

        var tapSession = TapSyncSession(trackKey: downloadedTrack.trackKey, plainLines: [
            "First sung line",
            "   ",
            "Second sung line",
            "Third sung line",
        ])
        assertEqual(tapSession.totalCount, 3, "filters blank spacer lines")
        assertEqual(tapSession.tappedCount, 0, "starts with zero taps")

        tapSession.tapNext(at: 12.50)
        tapSession.tapNext(at: 12.40) // earlier/fast tap should clamp monotonically above prev + 0.05
        assertEqual(tapSession.tappedCount, 2, "two lines tapped")
        assertTrue((tapSession.lines[1].timestamp ?? 0) >= 12.549, "monotonic timestamp clamping")

        tapSession.undoLastTap()
        assertEqual(tapSession.currentIndex, 1, "undo rewinds currentIndex")
        assertEqual(tapSession.lines[1].timestamp, nil, "undo clears timestamp")

        tapSession.tapNext(at: 16.25)
        tapSession.tapNext(at: 21.80)
        assertTrue(tapSession.isComplete, "session reaches completion")

        let exportedLrc = tapSession.exportLrc() ?? ""
        let reparsedTap = LrcParser.parseLrc(exportedLrc, trackDuration: 180)
        assertEqual(reparsedTap.mode, "synced", "exported tap-sync parses back as synced LRC")
        assertEqual(reparsedTap.lines.count, 3, "all three lines preserved")
        assertEqual(reparsedTap.lines[1].text, "Second sung line", "second line text matches")

        let tapTrack = MetadataNormalizer.normalize(TrackInfo(
            id: "tapVid999",
            title: "Acoustic Demo",
            artist: "Indie Artist",
            album: nil,
            duration: 180,
            artworkUrl: nil
        ))
        let tmpTapURL = tempDir.appendingPathComponent("ytmg_test_tapsync_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmpTapURL) }
        let tapStore = LyricsService(storeURL: tmpTapURL)
        let savedResolved = tapStore.saveUserSyncedLyrics(
            lrcText: exportedLrc,
            plainLyrics: tapSession.exportPlainText(),
            for: tapTrack
        )
        assertTrue(savedResolved != nil, "saveUserSyncedLyrics succeeds")
        assertEqual(savedResolved?.source, .userSynced, "saved source is userSynced")
        assertEqual(tapStore.offlineCount(), 1, "tap-synced lyrics auto-pinned to offline vault")
        tapStore.clearCache()
        assertEqual(tapStore.offlineCount(), 1, "clearCache preserves user-synced offline vault")

        let reloadedTapStore = LyricsService(storeURL: tmpTapURL)
        let hitRecord = reloadedTapStore.findCachedRecord(for: tapTrack)
        assertEqual(hitRecord?.record.source, .userSynced, "userSynced persists across reload")

        // 10. Auto-Updater destination resolution
        let appsURL = URL(fileURLWithPath: "/Applications/YT Music Glass.app")
        assertEqual(UpdateService.resolveInstallDestinationURL(currentBundleURL: appsURL).path, appsURL.path, "writable /Applications bundle updates in-place")

        let mountedDmgApp = URL(fileURLWithPath: "/Volumes/YT Music Glass/YT Music Glass.app")
        assertEqual(UpdateService.resolveInstallDestinationURL(currentBundleURL: mountedDmgApp).path, "/Applications/YT Music Glass.app", "mounted DMG bundle falls back to /Applications")

        let translocatedApp = URL(fileURLWithPath: "/private/var/folders/xx/AppTranslocation/1234/d/YT Music Glass.app")
        assertEqual(UpdateService.resolveInstallDestinationURL(currentBundleURL: translocatedApp).path, "/Applications/YT Music Glass.app", "AppTranslocation falls back to /Applications")

        let rawBinaryURL = URL(fileURLWithPath: "/tmp/YTMusicGlass")
        assertEqual(UpdateService.resolveInstallDestinationURL(currentBundleURL: rawBinaryURL).path, "/Applications/YT Music Glass.app", "non-.app binary falls back to /Applications")

        // 11. Web Assets loading (ThemeStyles & WebBridgeScript from Resources/Web/)
        assertTrue(ThemeStyles.appleGlassCSS.contains("--ytmg-accent-rgb"), "theme-glass.css loaded")
        assertTrue(ThemeStyles.appleGlassCSS.contains("data-ytmg-theme=\"oled-black\""), "OLED True Black preset CSS loaded")
        assertTrue(ThemeStyles.appleGlassCSS.contains("data-ytmg-zen=\"true\""), "Web Zen Mode CSS loaded")
        assertTrue(ThemeStyles.installerScript.contains("window.__ytmgSetThemePreset"), "theme-installer.js supports presets")
        assertTrue(ThemeStyles.installerScript.contains("window.__ytmgSetZenMode"), "theme-installer.js supports Zen Mode")
        assertTrue(WebBridgeScript.source.contains("emitToNative("), "bridge.js loaded")
        assertTrue(WebBridgeScript.source.contains("window.__ytmgSetStudioStemMute"), "bridge.js includes Studio AI mute handoff")
        assertTrue(!WebBridgeScript.source.contains("createMediaElementSource"), "bridge.js avoids broken WebKit MSE MediaElementSource")
        assertTrue(!WebBridgeScript.source.contains("__TAURI_INTERNALS__"), "bridge.js stripped of Tauri IPC")

        // 12. Visual & Liquid Glass 2.0 (ThemePreset, Multi-Color Palette, Accent Override & Retina 800px URL)
        assertEqual(ThemePreset.allCases.count, 5, "five theme presets available")
        assertEqual(ThemePreset.obsidianGlass.nextPreset(), .oledBlack, "obsidian cycles to oledBlack")
        assertEqual(ThemePreset.original.isGlassStyled, false, "original preset disables glass overrides")
        assertEqual(ThemePreset.liquidAurora.isGlassStyled, true, "liquid aurora enables glass overrides")
        assertEqual(FullScreenStageLayout.allCases.count, 3, "three stage layouts available")
        assertEqual(FluidMeshIntensity.allCases.count, 3, "three mesh intensity levels")

        let basePalette = AlbumPalette.defaultGlass
        assertEqual(basePalette.meshColors.count, 4, "palette contains 4 mesh colors")
        let cyanLocked = basePalette.applyingAccentOverride(.cyan)
        assertEqual(cyanLocked.accentRGBString, "42, 198, 245", "fixed cyan accent overrides UI accent")
        assertEqual(cyanLocked.meshColors, basePalette.meshColors, "fixed accent preserves album mesh swatches")

        let upgradedArt = ArtworkPaletteExtractor.highResArtworkURL(
            from: "https://lh3.googleusercontent.com/abc=w226-h226-l90-rj"
        )
        assertEqual(upgradedArt, "https://lh3.googleusercontent.com/abc=w800-h800-l90-rj", "Google artwork upgraded to 800x800 Retina")

        // 13. Real Karaoke Mode (KaraokeMath, VideoId Sanitization & 1 GB Auto-LRU Stem Cache)
        assertEqual(KaraokeMath.clampVocalLevel(-0.5), 0.0, "vocal level clamps floor to 0")
        assertEqual(KaraokeMath.clampVocalLevel(1.8), 1.0, "vocal level clamps ceiling to 1")
        assertEqual(KaraokeMath.clampSemitones(9), 6, "pitch semitones clamps to +6")
        assertEqual(KaraokeMath.clampSemitones(-11), -6, "pitch semitones clamps to -6")
        assertEqual(KaraokeMath.semitonesToCents(-2), -200.0, "semitones convert cleanly to cents")
        assertEqual(KaraokeMath.formatKeyShift(3), "+3", "positive key shift formats with plus")
        assertEqual(KaraokeMath.formatKeyShift(0), "0", "zero key shift formats as 0")
        assertEqual(KaraokeMath.formatKeyShift(-4), "-4", "negative key shift formats with minus")

        assertEqual(KaraokeStudioService.sanitizeVideoId("dQw4w9WgXcQ"), "dQw4w9WgXcQ", "valid YouTube video ID accepted")
        assertEqual(KaraokeStudioService.sanitizeVideoId("../etc/passwd"), "", "path traversal video ID rejected")
        assertEqual(KaraokeStudioService.sanitizeVideoId("abc"), "", "too-short video ID rejected")

        let nowDate = Date()
        let oldStem = KaraokeStemAsset(
            videoId: "oldTrack001", title: "Old", artist: "A",
            instrumentalFilename: "instrumental.m4a", vocalsFilename: "vocals.m4a",
            sizeBytes: 600_000_000, createdAt: nowDate.addingTimeInterval(-3600),
            lastAccessedAt: nowDate.addingTimeInterval(-3600), modelName: "UVR"
        )
        let midStem = KaraokeStemAsset(
            videoId: "midTrack002", title: "Mid", artist: "B",
            instrumentalFilename: "instrumental.m4a", vocalsFilename: "vocals.m4a",
            sizeBytes: 500_000_000, createdAt: nowDate.addingTimeInterval(-1200),
            lastAccessedAt: nowDate.addingTimeInterval(-1200), modelName: "UVR"
        )
        let activeStem = KaraokeStemAsset(
            videoId: "newTrack003", title: "Active", artist: "C",
            instrumentalFilename: "instrumental.m4a", vocalsFilename: "vocals.m4a",
            sizeBytes: 500_000_000, createdAt: nowDate,
            lastAccessedAt: nowDate, modelName: "UVR"
        )
        let pruned = KaraokeStemCacheIndex.pruneLRU(
            entries: [oldStem, midStem, activeStem],
            maxBytes: 1_073_741_824,
            protectedVideoId: "newTrack003"
        )
        assertEqual(pruned.kept.map { $0.videoId }.sorted(), ["midTrack002", "newTrack003"], "LRU keeps active + most recent stems within 1 GB")
        assertEqual(pruned.evicted.map { $0.videoId }, ["oldTrack001"], "LRU evicts oldest stem exceeding 1 GB cap")
        let eco8 = KaraokeStudioService.ecoProfile(physicalMemoryBytes: 8 * 1024 * 1024 * 1024)
        assertEqual(eco8.segmentSize, 64, "8 GB Apple Silicon uses low-memory seg64 profile (~787 MB peak GPU)")
        assertEqual(eco8.cacheLimitMB, 64, "8 GB Apple Silicon caps MLX cache at 64 MB")
        let eco32 = KaraokeStudioService.ecoProfile(physicalMemoryBytes: 32 * 1024 * 1024 * 1024)
        assertEqual(eco32.segmentSize, 128, "32 GB Apple Silicon uses seg128 profile")
        assertEqual(KaraokeQualityProfile.fast.modelFilename, "UVR_MDXNET_3_9662.onnx", "fast profile uses ~20s / 415 MB UVR_MDXNET_3_9662.onnx")
        assertEqual(KaraokeQualityProfile.ultra.modelFilename, "UVR_MDXNET_Main.onnx", "ultra profile uses UVR_MDXNET_Main.onnx")
        assertEqual(KaraokePlaybackTier.upgradingToStudioAI(stage: "Pro DSP", progress: 42).badgeLabel, "AI 42%", "upgrading badge shows live percentage")

        // 14. Native Swift 3-Band Mid-Side DSP Vocal Cancellation verification
        let dspDir = tempDir.appendingPathComponent("ytmg_dsp_test_\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: dspDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dspDir) }
        let srcWav = dspDir.appendingPathComponent("src.wav")
        let instWav = dspDir.appendingPathComponent("inst.wav")
        let vocWav = dspDir.appendingPathComponent("voc.wav")

        // Synthesize 0.5s stereo signal: pure center-panned 1000Hz "vocal" (L == R)
        let sr = 44100.0
        let nFrames = 22050
        let pcmFormat = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
        do {
            let srcFile = try! AVAudioFile(forWriting: srcWav, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sr,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ], commonFormat: .pcmFormatFloat32, interleaved: false)
            let buf = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(nFrames))!
            buf.frameLength = AVAudioFrameCount(nFrames)
            for i in 0..<nFrames {
                let vocalTone = Float(0.5 * sin(2.0 * Double.pi * 1000.0 * Double(i) / sr))
                buf.floatChannelData![0][i] = vocalTone
                buf.floatChannelData![1][i] = vocalTone
            }
            try! srcFile.write(from: buf)
        }

        try! KaraokeDspProcessor.splitStereoMidSide(inputWavURL: srcWav, instrumentalOutURL: instWav, vocalsOutURL: vocWav)

        let outInst = try! AVAudioFile(forReading: instWav)
        let outVoc = try! AVAudioFile(forReading: vocWav)
        let readInst = AVAudioPCMBuffer(pcmFormat: outInst.processingFormat, frameCapacity: AVAudioFrameCount(outInst.length))!
        let readVoc = AVAudioPCMBuffer(pcmFormat: outVoc.processingFormat, frameCapacity: AVAudioFrameCount(outVoc.length))!
        try! outInst.read(into: readInst)
        try! outVoc.read(into: readVoc)

        var instEnergy = 0.0
        var vocEnergy = 0.0
        for i in 2000..<min(Int(readInst.frameLength), Int(readVoc.frameLength)) {
            let iv = Double(readInst.floatChannelData![0][i])
            let vv = Double(readVoc.floatChannelData![0][i])
            instEnergy += iv * iv
            vocEnergy += vv * vv
        }
        assertTrue(vocEnergy > instEnergy * 50.0, "center-panned 1kHz vocal cleanly canceled from instrumental stem (vocEnergy=\(vocEnergy), instEnergy=\(instEnergy))")

        // 15. Active-RMS Loudness Matching & Soft-Knee Limiter verification
        let refLoudWav = dspDir.appendingPathComponent("ref_loud.wav")
        let quietInstWav = dspDir.appendingPathComponent("quiet_inst.wav")
        do {
            let wavSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sr,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
            let refFile = try! AVAudioFile(forWriting: refLoudWav, settings: wavSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let quietFile = try! AVAudioFile(forWriting: quietInstWav, settings: wavSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let refBuf = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(nFrames))!
            let quietBuf = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(nFrames))!
            refBuf.frameLength = AVAudioFrameCount(nFrames)
            quietBuf.frameLength = AVAudioFrameCount(nFrames)
            for i in 0..<nFrames {
                let s = Float(sin(2.0 * Double.pi * 440.0 * Double(i) / sr))
                // Reference at ~-10 dBFS RMS; quiet instrumental ~6 dB lower with an occasional transient peak
                let refVal = s * 0.45
                let instVal = (i % 4000 == 0) ? 0.85 : (s * 0.22)
                refBuf.floatChannelData![0][i] = refVal
                refBuf.floatChannelData![1][i] = refVal
                quietBuf.floatChannelData![0][i] = instVal
                quietBuf.floatChannelData![1][i] = instVal
            }
            try! refFile.write(from: refBuf)
            try! quietFile.write(from: quietBuf)
        }
        let beforeRMS = try! KaraokeDspProcessor.measureActiveRMS(url: quietInstWav)
        let refRMS = try! KaraokeDspProcessor.measureActiveRMS(url: refLoudWav)
        let appliedGain = try! KaraokeDspProcessor.matchLoudnessAndMaster(referenceWavURL: refLoudWav, instrumentalWavURL: quietInstWav)
        let afterRMS = try! KaraokeDspProcessor.measureActiveRMS(url: quietInstWav)
        assertTrue(appliedGain > 1.7 && appliedGain <= 2.05, "loudness matcher boosts quiet instrumental by ~5-6 dB (gain=\(appliedGain))")
        assertTrue(afterRMS > beforeRMS * 1.6 && abs(afterRMS - refRMS * 0.944) < 0.05, "matched instrumental RMS aligns closely with original track (ref=\(refRMS), after=\(afterRMS))")
        let checkedFile = try! AVAudioFile(forReading: quietInstWav)
        let checkedBuf = AVAudioPCMBuffer(pcmFormat: checkedFile.processingFormat, frameCapacity: AVAudioFrameCount(checkedFile.length))!
        try! checkedFile.read(into: checkedBuf)
        var maxPeak: Float = 0
        for i in 0..<Int(checkedBuf.frameLength) {
            maxPeak = max(maxPeak, abs(checkedBuf.floatChannelData![0][i]))
        }
        assertTrue(maxPeak <= 0.975, "soft-knee limiter keeps transient peaks safely below digital clipping (peak=\(maxPeak))")

        // 16. vDSP STFT Stereo Preservation verification:
        // Hard-panned left guitar (440 Hz, L only) must remain intact on Left without leaking into Right,
        // while dead-center 1000 Hz vocal is cleanly stripped into vocals.wav.
        let stereoMixWav = dspDir.appendingPathComponent("stereo_mix.wav")
        let stereoInstWav = dspDir.appendingPathComponent("stereo_inst.wav")
        let stereoVocWav = dspDir.appendingPathComponent("stereo_voc.wav")
        do {
            let wavSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sr,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
            let mixFile = try! AVAudioFile(forWriting: stereoMixWav, settings: wavSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
            let mixBuf = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(nFrames))!
            mixBuf.frameLength = AVAudioFrameCount(nFrames)
            for i in 0..<nFrames {
                let t = Double(i) / sr
                let guitarLeftOnly = Float(0.45 * sin(2.0 * Double.pi * 440.0 * t))
                let centerVocal = Float(0.35 * sin(2.0 * Double.pi * 1000.0 * t))
                mixBuf.floatChannelData![0][i] = guitarLeftOnly + centerVocal
                mixBuf.floatChannelData![1][i] = centerVocal
            }
            try! mixFile.write(from: mixBuf)
        }
        try! KaraokeDspProcessor.splitStereoMidSide(inputWavURL: stereoMixWav, instrumentalOutURL: stereoInstWav, vocalsOutURL: stereoVocWav)
        let sInstFile = try! AVAudioFile(forReading: stereoInstWav)
        let sInstBuf = AVAudioPCMBuffer(pcmFormat: sInstFile.processingFormat, frameCapacity: AVAudioFrameCount(sInstFile.length))!
        try! sInstFile.read(into: sInstBuf)
        var leftEnergy = 0.0
        var rightEnergy = 0.0
        for i in 4096..<(Int(sInstBuf.frameLength) - 2048) {
            let lv = Double(sInstBuf.floatChannelData![0][i])
            let rv = Double(sInstBuf.floatChannelData![1][i])
            leftEnergy += lv * lv
            rightEnergy += rv * rv
        }
        assertTrue(leftEnergy > rightEnergy * 15.0, "vDSP STFT keeps hard-panned left guitar strictly on Left channel without hollow L-R bleed (L=\(leftEnergy), R=\(rightEnergy))")
        assertEqual(KaraokeEngineMode.allCases.map(\.rawValue), ["nonAI", "studioAI"], "both Non-AI and Studio AI engine modes exposed")
        let nextQ = NextQueueTrack(id: "dQw4w9WgXcQ", title: "  ", artist: "Artist")
        assertEqual(nextQ.displayName, "Next Track", "blank next queue title falls back cleanly")
        assertEqual(KaraokePrewarmState.preparing(videoId: "abc12345678", title: "Next Song", progress: 65).shortLabel, "Up Next: Next Song · 65%", "prewarm state formats progress cleanly")
        assertEqual(KaraokePrewarmState.ready(videoId: "abc12345678", title: "Next Song").shortLabel, "Up Next Ready ✓ · Next Song", "prewarm ready label formats cleanly")

        print("ALL_SWIFT_CORE_TESTS_PASSED")
    }
}
SWIFT

swiftc \
  -parse-as-library \
  -target "arm64-apple-macos14.0" \
  -framework Accelerate \
  -framework AppKit \
  -framework AVFoundation \
  -framework SwiftUI \
  -framework CoreText \
  -framework NaturalLanguage \
  "${SOURCES_DIR}/AppIdentity.swift" \
  "${SOURCES_DIR}/Models.swift" \
  "${SOURCES_DIR}/MetadataNormalizer.swift" \
  "${SOURCES_DIR}/LrcParser.swift" \
  "${SOURCES_DIR}/TapSyncEngine.swift" \
  "${SOURCES_DIR}/LyricsService.swift" \
  "${SOURCES_DIR}/Romanizer.swift" \
  "${SOURCES_DIR}/TranslationService.swift" \
  "${SOURCES_DIR}/WebAssets.swift" \
  "${SOURCES_DIR}/ThemePreset.swift" \
  "${SOURCES_DIR}/ArtworkPalette.swift" \
  "${SOURCES_DIR}/KaraokeModels.swift" \
  "${SOURCES_DIR}/KaraokeDspProcessor.swift" \
  "${SOURCES_DIR}/KaraokeStudioService.swift" \
  "${SOURCES_DIR}/UpdateService.swift" \
  "${TMP_TEST}" \
  -o "${TMP_BIN}"

"${TMP_BIN}"
rm -f "${TMP_BIN}" "${TMP_TEST}"
