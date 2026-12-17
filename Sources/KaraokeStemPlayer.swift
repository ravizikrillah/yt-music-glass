import AVFoundation
import Foundation

/// Native Apple Silicon dual-stem AVAudioEngine player for Pro DSP & Studio AI Minus-One playback.
/// Plays instrumental + vocals stems sample-locked via a shared hostTime anchor, with:
/// - Bit-perfect transparent bypass on AVAudioUnitTimePitch whenever pitch == 0 && rate == 1.0
/// - Accurate hardware-clock drift tracking (`playerTime.sampleRate`, fixing 44.1kHz vs 48kHz drift stutters)
/// - Automatic AAC priming delay compensation (~48ms)
/// - Continuous Vocal Volume (0%–100%) with headroom protection and ±6 semitone Key/Pitch Shift
/// - Click-free fade-in ramps and AirPods/DAC audio route change recovery.
@MainActor
final class KaraokeStemPlayer {
    private let engine = AVAudioEngine()
    private let instrumentalNode = AVAudioPlayerNode()
    private let vocalsNode = AVAudioPlayerNode()
    private let instrumentalMixer = AVAudioMixerNode()
    private let vocalsMixer = AVAudioMixerNode()
    private let stemMixBus = AVAudioMixerNode()
    private let timePitch = AVAudioUnitTimePitch()

    private var instrumentalFile: AVAudioFile?
    private var vocalsFile: AVAudioFile?
    private var primingOffsetSec: Double = 0
    private(set) var loadedVideoId: String?
    private(set) var isActive: Bool = false

    private var isEngineConfigured = false
    private var isCurrentlyPlaying = false
    private var scheduledLogicalStartTimeSec: Double = 0
    private var lastResyncDate: Date = .distantPast
    private var fadeTask: Task<Void, Never>?

    private var masterVolume: Float = 1.0
    private var isUserMuted: Bool = false
    private var vocalLevel: Float = 0.0
    private var pitchSemitones: Int = 0
    private var playbackRate: Float = 1.0
    private var configChangeObserver: NSObjectProtocol?

    init() {
        configChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleAudioRouteChange()
            }
        }
    }

    deinit {
        if let obs = configChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        fadeTask?.cancel()
        engine.stop()
    }

    private func configureGraphIfNeeded(format: AVAudioFormat) {
        if isEngineConfigured {
            engine.stop()
            engine.reset()
        } else {
            engine.attach(instrumentalNode)
            engine.attach(vocalsNode)
            engine.attach(instrumentalMixer)
            engine.attach(vocalsMixer)
            engine.attach(stemMixBus)
            engine.attach(timePitch)
            isEngineConfigured = true
        }

        engine.connect(instrumentalNode, to: instrumentalMixer, format: format)
        engine.connect(vocalsNode, to: vocalsMixer, format: format)
        engine.connect(instrumentalMixer, to: stemMixBus, format: format)
        engine.connect(vocalsMixer, to: stemMixBus, format: format)
        engine.connect(stemMixBus, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)

        applyStemMixGains()
        timePitch.pitch = KaraokeMath.semitonesToCents(pitchSemitones)
        timePitch.rate = max(0.5, min(2.0, playbackRate))
        updateTimePitchBypass()
        stemMixBus.outputVolume = 0.0
    }

    private func updateTimePitchBypass() {
        // Bypass phase-vocoder completely when pitch == 0 and rate == 1.0x for bit-perfect Hi-Fi transparency
        let shouldBypass = (pitchSemitones == 0 && abs(playbackRate - 1.0) < 0.01)
        timePitch.bypass = shouldBypass
    }

    private func applyStemMixGains() {
        // At 0% vocal (Pure Instrumental), instrumental plays at full 1.0 unity gain (loudness-matched to YTM).
        // As vocal guide is blended up toward 100%, gently duck instrumental up to -1.7 dB to prevent bus clipping.
        let v = max(0.0, min(1.0, vocalLevel))
        instrumentalMixer.outputVolume = 1.0 - (0.18 * v)
        vocalsMixer.outputVolume = v * 0.90
    }

    func loadAndStart(
        videoId: String,
        instrumentalURL: URL,
        vocalsURL: URL,
        atTime webTime: Double,
        paused: Bool,
        playbackRate: Double,
        vocalLevel: Double,
        pitchSemitones: Int,
        volume: Double,
        muted: Bool,
        crossfadeIn: Bool = true
    ) throws {
        stop(resetLoaded: false)

        let instFile = try AVAudioFile(forReading: instrumentalURL)
        let vocFile = try AVAudioFile(forReading: vocalsURL)

        self.instrumentalFile = instFile
        self.vocalsFile = vocFile
        // Apple CoreAudio AAC encoder prepends ~2112 priming samples (~47.9ms @ 44.1kHz)
        self.primingOffsetSec = (instrumentalURL.pathExtension.lowercased() == "m4a") ? 0.048 : 0.0
        self.loadedVideoId = videoId
        self.vocalLevel = Float(KaraokeMath.clampVocalLevel(vocalLevel))
        self.pitchSemitones = KaraokeMath.clampSemitones(pitchSemitones)
        self.playbackRate = Float(max(0.5, min(2.0, playbackRate)))
        self.masterVolume = Float(max(0.0, min(1.0, volume)))
        self.isUserMuted = muted

        configureGraphIfNeeded(format: instFile.processingFormat)
        try engine.start()

        self.isActive = true
        scheduleAndSync(at: webTime, playImmediately: !paused)

        let targetVol = effectiveMasterGain
        if crossfadeIn && !paused && targetVol > 0.001 {
            rampMasterVolume(from: 0.0, to: targetVol, durationSec: 0.22)
        } else {
            stemMixBus.outputVolume = targetVol
        }
    }

    func stop(resetLoaded: Bool = true) {
        fadeTask?.cancel()
        fadeTask = nil
        instrumentalNode.stop()
        vocalsNode.stop()
        if engine.isRunning {
            engine.pause()
        }
        isCurrentlyPlaying = false
        isActive = false
        if resetLoaded {
            loadedVideoId = nil
            instrumentalFile = nil
            vocalsFile = nil
            primingOffsetSec = 0
        }
    }

    func setVocalLevel(_ level: Double) {
        vocalLevel = Float(KaraokeMath.clampVocalLevel(level))
        applyStemMixGains()
    }

    func setPitchSemitones(_ semitones: Int) {
        pitchSemitones = KaraokeMath.clampSemitones(semitones)
        timePitch.pitch = KaraokeMath.semitonesToCents(pitchSemitones)
        updateTimePitchBypass()
    }

    func setMasterVolume(_ volume: Double, muted: Bool) {
        masterVolume = Float(max(0.0, min(1.0, volume)))
        isUserMuted = muted
        if fadeTask == nil {
            stemMixBus.outputVolume = effectiveMasterGain
        }
    }

    /// Synchronize native dual-stem playback to YouTube Music's `<video>` clock, play/pause, and rate.
    /// Set `forceSeek = true` on explicit user seeks (lyric clicks / scrubber drags) for instant response.
    func syncToWebClock(time webTime: Double, paused: Bool, rate: Double, forceSeek: Bool = false) {
        guard isActive, instrumentalFile != nil, vocalsFile != nil else { return }

        let clampedRate = Float(max(0.5, min(2.0, rate)))
        if abs(clampedRate - playbackRate) > 0.01 {
            playbackRate = clampedRate
            timePitch.rate = clampedRate
            updateTimePitchBypass()
        }

        if paused {
            if isCurrentlyPlaying {
                instrumentalNode.pause()
                vocalsNode.pause()
                isCurrentlyPlaying = false
                scheduledLogicalStartTimeSec = max(0, webTime)
            }
            return
        }

        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                return
            }
        }

        if !isCurrentlyPlaying {
            scheduleAndSync(at: webTime, playImmediately: true)
            let targetVol = effectiveMasterGain
            if targetVol > 0.001 {
                rampMasterVolume(from: 0.0, to: targetVol, durationSec: 0.045)
            } else {
                stemMixBus.outputVolume = 0.0
            }
            return
        }

        if forceSeek {
            scheduleAndSync(at: webTime, playImmediately: true)
            let targetVol = effectiveMasterGain
            if targetVol > 0.001 {
                rampMasterVolume(from: 0.0, to: targetVol, durationSec: 0.04)
            }
            return
        }

        // Check drift between native stem clock and YTM video clock.
        // Because both share the Mac's audio clock, normal playback won't drift;
        // only re-sync on genuine seeks or network stalls (> 0.50s) with cooldown to guarantee 0 stutter.
        if let currentNative = currentPlaybackTimeSec() {
            let drift = abs(currentNative - webTime)
            let now = Date()
            if drift > 0.50 && now.timeIntervalSince(lastResyncDate) > 1.5 {
                lastResyncDate = now
                scheduleAndSync(at: webTime, playImmediately: true)
                let targetVol = effectiveMasterGain
                if targetVol > 0.001 {
                    rampMasterVolume(from: 0.0, to: targetVol, durationSec: 0.045)
                }
            }
        }
    }

    private var effectiveMasterGain: Float {
        isUserMuted ? 0.0 : masterVolume
    }

    private func currentPlaybackTimeSec() -> Double? {
        guard isCurrentlyPlaying,
              let file = instrumentalFile,
              let nodeTime = instrumentalNode.lastRenderTime,
              let playerTime = instrumentalNode.playerTime(forNodeTime: nodeTime),
              playerTime.isSampleTimeValid
        else { return nil }
        // CRITICAL: playerTime.sampleTime runs at playerTime.sampleRate (often 48kHz hardware rate),
        // NOT necessarily file.processingFormat.sampleRate (44.1kHz).
        let sampleRate = playerTime.sampleRate > 0 ? playerTime.sampleRate : file.processingFormat.sampleRate
        guard sampleRate > 0 else { return nil }
        let elapsed = Double(playerTime.sampleTime) / sampleRate
        guard elapsed >= -0.05 else { return nil }
        return scheduledLogicalStartTimeSec + max(0.0, elapsed)
    }

    private func scheduleAndSync(at targetSec: Double, playImmediately: Bool) {
        guard let instFile = instrumentalFile, let vocFile = vocalsFile else { return }

        instrumentalNode.stop()
        vocalsNode.stop()

        let sampleRate = instFile.processingFormat.sampleRate
        guard sampleRate > 0 else { return }

        let totalFrames = min(instFile.length, vocFile.length)
        guard totalFrames > 0 else { return }

        let logicalSec = max(0.0, targetSec)
        let fileSec = max(0.0, logicalSec + primingOffsetSec)
        let startFrame = min(totalFrames - 1, AVAudioFramePosition((fileSec * sampleRate).rounded()))
        let remainingFrames = AVAudioFrameCount(max(1, totalFrames - startFrame))

        scheduledLogicalStartTimeSec = max(0.0, (Double(startFrame) / sampleRate) - primingOffsetSec)
        lastResyncDate = Date()

        instrumentalNode.scheduleSegment(
            instFile,
            startingFrame: startFrame,
            frameCount: remainingFrames,
            at: nil,
            completionHandler: nil
        )
        vocalsNode.scheduleSegment(
            vocFile,
            startingFrame: startFrame,
            frameCount: remainingFrames,
            at: nil,
            completionHandler: nil
        )

        if playImmediately {
            // Sample-lock both player nodes to the exact same future mach hostTime (~18ms ahead)
            let leadNanos: UInt64 = 18_000_000
            var timebase = mach_timebase_info_data_t()
            mach_timebase_info(&timebase)
            let denom = max(UInt64(1), UInt64(timebase.numer))
            let leadTicks = (leadNanos * UInt64(timebase.denom)) / denom
            let startTime = AVAudioTime(hostTime: mach_absolute_time() + leadTicks)

            instrumentalNode.play(at: startTime)
            vocalsNode.play(at: startTime)
            isCurrentlyPlaying = true
        } else {
            isCurrentlyPlaying = false
        }
    }

    private func rampMasterVolume(from startVol: Float, to endVol: Float, durationSec: Double) {
        fadeTask?.cancel()
        stemMixBus.outputVolume = startVol
        let steps = max(4, min(16, Int((durationSec / 0.012).rounded())))
        let stepNs = UInt64((durationSec / Double(steps)) * 1_000_000_000)

        fadeTask = Task { [weak self] in
            for i in 1...steps {
                try? await Task.sleep(nanoseconds: stepNs)
                guard !Task.isCancelled, let self else { return }
                let t = Float(i) / Float(steps)
                let target = self.effectiveMasterGain
                self.stemMixBus.outputVolume = startVol + (target - startVol) * t
            }
            if let self {
                self.stemMixBus.outputVolume = self.effectiveMasterGain
                self.fadeTask = nil
            }
        }
    }

    private func handleAudioRouteChange() {
        guard isActive, let instFile = instrumentalFile else { return }
        let resumeTime = currentPlaybackTimeSec() ?? scheduledLogicalStartTimeSec
        let shouldPlay = isCurrentlyPlaying
        configureGraphIfNeeded(format: instFile.processingFormat)
        do {
            try engine.start()
            stemMixBus.outputVolume = effectiveMasterGain
            scheduleAndSync(at: resumeTime, playImmediately: shouldPlay)
        } catch {
            isCurrentlyPlaying = false
        }
    }
}
