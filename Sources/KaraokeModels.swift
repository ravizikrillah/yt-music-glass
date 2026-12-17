import Foundation

enum KaraokeEngineStatus: Equatable {
    case notInstalled
    case installing(stage: String)
    case ready
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    var isInstalling: Bool {
        if case .installing = self { return true }
        return false
    }

    var shortLabel: String {
        switch self {
        case .notInstalled: return "Not Installed"
        case .installing(let stage): return stage
        case .ready: return "Ready (Apple Silicon MLX)"
        case .failed: return "Install Failed"
        }
    }
}

enum KaraokeEngineMode: String, CaseIterable, Codable, Identifiable {
    case nonAI
    case studioAI

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nonAI: return "Non-AI (Spectral DSP)"
        case .studioAI: return "Studio AI (MLX)"
        }
    }

    var shortLabel: String {
        switch self {
        case .nonAI: return "Non-AI"
        case .studioAI: return "Studio AI"
        }
    }

    var subtitle: String {
        switch self {
        case .nonAI: return "Instant ~2s · Zero GPU · Zero lag · vDSP STFT Center-Coherence"
        case .studioAI: return "95–99% clean vocal removal · Apple Silicon MLX + 1 GB cache"
        }
    }
}

enum KaraokeQualityProfile: String, CaseIterable, Codable, Identifiable {
    case fast
    case ultra

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fast: return "Fast Studio"
        case .ultra: return "Ultra Studio"
        }
    }

    var shortLabel: String {
        switch self {
        case .fast: return "Fast (~20s)"
        case .ultra: return "Ultra (~50s)"
        }
    }

    var subtitle: String {
        switch self {
        case .fast: return "~20s/song · 415 MB GPU · Recommended for 8–16 GB Macs"
        case .ultra: return "~50s/song · 790 MB GPU · Max separation for complex mixes"
        }
    }

    var modelFilename: String {
        switch self {
        case .fast: return "UVR_MDXNET_3_9662.onnx"
        case .ultra: return "UVR_MDXNET_Main.onnx"
        }
    }

    var cacheTag: String {
        "\(modelFilename)#fp32-master-v3"
    }

    static var validCacheTags: Set<String> {
        Set(allCases.map(\.cacheTag))
    }
}

enum KaraokePlaybackTier: Equatable {
    case off
    case proDSP
    case upgradingToStudioAI(stage: String, progress: Int? = nil)
    case studioAI
    case studioAIError(String)

    var isStudioAIActive: Bool {
        if case .studioAI = self { return true }
        return false
    }

    var isUpgrading: Bool {
        if case .upgradingToStudioAI = self { return true }
        return false
    }

    var progressPercent: Int? {
        if case .upgradingToStudioAI(_, let pct) = self { return pct }
        return nil
    }

    var badgeLabel: String {
        switch self {
        case .off: return "Off"
        case .proDSP: return "Pro DSP"
        case .upgradingToStudioAI(_, let pct):
            if let pct, pct > 0 { return "AI \(pct)%" }
            return "AI…"
        case .studioAI: return "Studio AI"
        case .studioAIError: return "Pro DSP"
        }
    }

    var statusLine: String {
        switch self {
        case .off: return "Original audio"
        case .proDSP: return "Spectral DSP (Non-AI · vDSP STFT)"
        case .upgradingToStudioAI(let stage, let pct):
            if let pct, pct > 0 { return "\(stage) (\(pct)%)" }
            return stage
        case .studioAI: return "Studio AI Minus-One (Apple Silicon MLX)"
        case .studioAIError(let msg): return "Spectral DSP · \(msg)"
        }
    }
}

struct NextQueueTrack: Equatable {
    let id: String
    let title: String
    let artist: String

    var displayName: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Next Track" : t
    }
}

enum KaraokePrewarmState: Equatable {
    case idle
    case preparing(videoId: String, title: String, progress: Int?)
    case ready(videoId: String, title: String)
    case failed(videoId: String, message: String)

    var isPreparing: Bool {
        if case .preparing = self { return true }
        return false
    }

    var shortLabel: String {
        switch self {
        case .idle:
            return ""
        case .preparing(_, let title, let pct):
            if let pct, pct > 0 {
                return "Up Next: \(title) · \(pct)%"
            }
            return "Pre-processing Up Next: \(title)…"
        case .ready(_, let title):
            return "Up Next Ready ✓ · \(title)"
        case .failed(_, let message):
            return "Up Next skipped · \(message)"
        }
    }
}

struct KaraokeStemAsset: Codable, Equatable, Identifiable {
    var id: String { videoId }
    let videoId: String
    let title: String
    let artist: String
    let instrumentalFilename: String
    let vocalsFilename: String
    let sizeBytes: Int64
    let createdAt: Date
    var lastAccessedAt: Date
    let modelName: String
}

struct KaraokeStemCacheIndex: Codable, Equatable {
    var items: [String: KaraokeStemAsset] = [:]

    /// Auto-LRU cap: 1 GB (~80 tracks at 256kbps AAC ~12 MB/track)
    static let defaultMaxBytes: Int64 = 1_073_741_824

    var totalBytes: Int64 {
        items.values.reduce(0) { $0 + max(0, $1.sizeBytes) }
    }

    var count: Int {
        items.count
    }

    static func pruneLRU(
        entries: [KaraokeStemAsset],
        maxBytes: Int64,
        protectedVideoId: String? = nil
    ) -> (kept: [KaraokeStemAsset], evicted: [KaraokeStemAsset]) {
        guard maxBytes > 0 else { return ([], entries) }
        // Keep most recently accessed first
        let sorted = entries.sorted { $0.lastAccessedAt > $1.lastAccessedAt }
        var kept: [KaraokeStemAsset] = []
        var evicted: [KaraokeStemAsset] = []
        var runningBytes: Int64 = 0

        // Always keep currently playing protected stem first
        for item in sorted where item.videoId == protectedVideoId {
            kept.append(item)
            runningBytes += max(0, item.sizeBytes)
        }

        for item in sorted where item.videoId != protectedVideoId {
            let sz = max(0, item.sizeBytes)
            if runningBytes + sz <= maxBytes {
                kept.append(item)
                runningBytes += sz
            } else {
                evicted.append(item)
            }
        }
        return (kept, evicted)
    }
}

enum KaraokeMath {
    static let minSemitones: Int = -6
    static let maxSemitones: Int = 6

    static func clampVocalLevel(_ value: Double) -> Double {
        guard value.isFinite else { return 0.0 }
        return max(0.0, min(1.0, value))
    }

    static func clampSemitones(_ value: Int) -> Int {
        max(minSemitones, min(maxSemitones, value))
    }

    static func semitonesToCents(_ semitones: Int) -> Float {
        Float(clampSemitones(semitones) * 100)
    }

    static func formatKeyShift(_ semitones: Int) -> String {
        let clamped = clampSemitones(semitones)
        if clamped > 0 { return "+\(clamped)" }
        return "\(clamped)"
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 MB" }
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1024.0 {
            return String(format: "%.2f GB", mb / 1024.0)
        }
        if mb >= 10.0 {
            return String(format: "%.0f MB", mb)
        }
        return String(format: "%.1f MB", mb)
    }
}
