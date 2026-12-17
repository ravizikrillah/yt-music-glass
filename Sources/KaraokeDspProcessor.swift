import Accelerate
import AVFoundation
import Foundation

/// Ultra-fast pure-Swift Non-AI Vocal Remover & Studio Loudness Mastering Engine powered by Apple Accelerate (vDSP).
///
/// Architecture (inspired by Audacity `vocalrediso.ny`, `JSVocalRedIso`, and percussive-aware spectral masking):
/// 1. 2048-point STFT (75% overlap, exact COLA sqrt-Hann analysis/synthesis windows) running on Apple Silicon SIMD.
/// 2. Per-bin Spectral Center-Coherence (`centerRatio * panBalance`) isolating dead-center lead vocals (160 Hz – 7.5 kHz)
///    while leaving hard-panned & stereo instruments 100% intact in their true stereo field (no mono/hollow L-R collapse!).
/// 3. Broadband percussive flux guard protecting centered snare/drum transients, plus frequency/temporal mask smoothing
///    to prevent watery/bubbly artifacts.
/// 4. Exact complementary reconstruction (`inst + voc == original`) so 0%–100% Vocal Fader blends cleanly.
/// 5. Active-RMS loudness matching with a C1-continuous soft-knee tanh peak limiter so Karaoke ON/OFF volume stays matched.
enum KaraokeDspProcessor {
    /// C1-continuous transparent soft-knee peak limiter.
    /// Linear (1:1 transparent) below `kneeStart`; smoothly compresses peaks toward `ceiling` via tanh.
    @inline(__always)
    static func softLimit(_ x: Float, kneeStart: Float = 0.80, ceiling: Float = 0.965) -> Float {
        let ax = abs(x)
        guard ax > kneeStart else { return x }
        let headroom = max(0.01, ceiling - kneeStart)
        let shaped = kneeStart + headroom * tanhf((ax - kneeStart) / headroom)
        return x >= 0 ? shaped : -shaped
    }

    /// High-quality Non-AI STFT Spectral Center-Coherence vocal separator (~0.3–0.6s for a 4-minute song on Apple Silicon).
    static func splitStereoMidSide(
        inputWavURL: URL,
        instrumentalOutURL: URL,
        vocalsOutURL: URL
    ) throws {
        // 1. Read entire stereo PCM file into Float32 left/right arrays (~20 MB for a 4-minute track)
        let (leftIn, rightIn, sampleRate) = try readStereoPCM(url: inputWavURL)
        let totalSamples = leftIn.count
        guard totalSamples > 0, sampleRate > 0 else {
            throw NSError(domain: "KaraokeDspProcessor", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Input audio must be non-empty stereo PCM for spectral vocal removal.",
            ])
        }

        // 2. STFT setup: N = 2048, hop = 512 (75% overlap), periodic sqrt-Hann analysis & synthesis window
        let fftSize = 2048
        let log2n = vDSP_Length(11)
        let halfN = fftSize / 2
        let hop = fftSize / 4

        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            throw NSError(domain: "KaraokeDspProcessor", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Failed to create Apple Accelerate vDSP FFT setup.",
            ])
        }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        var window = [Float](repeating: 0, count: fftSize)
        for i in 0..<fftSize {
            let hann = 0.5 * (1.0 - cos(2.0 * Double.pi * Double(i) / Double(fftSize)))
            window[i] = Float(sqrt(max(0.0, hann)))
        }

        // Precompute smooth vocal frequency band envelope
        var bandWeight = [Float](repeating: 0, count: halfN)
        let binHz = sampleRate / Double(fftSize)
        for k in 1..<halfN {
            let f = Double(k) * binHz
            if f < 140.0 {
                bandWeight[k] = 0.0
            } else if f < 220.0 {
                let t = (f - 140.0) / 80.0
                bandWeight[k] = Float(0.5 - 0.5 * cos(Double.pi * t))
            } else if f <= 5600.0 {
                bandWeight[k] = 1.0
            } else if f <= 9200.0 {
                let t = (f - 5600.0) / 3600.0
                let fade = 0.5 + 0.5 * cos(Double.pi * t)
                bandWeight[k] = Float(0.35 + 0.65 * fade)
            } else {
                bandWeight[k] = 0.35
            }
        }

        let fluxBinStart = max(1, Int((250.0 / binHz).rounded()))
        let fluxBinEnd = min(halfN - 1, Int((6500.0 / binHz).rounded()))
        let fluxBinCount = max(1, fluxBinEnd - fluxBinStart + 1)

        // Pad symmetrically by fftSize on each side so edges reconstruct with exact COLA
        let pad = fftSize
        let paddedLen = totalSamples + pad * 2
        var padL = [Float](repeating: 0, count: paddedLen)
        var padR = [Float](repeating: 0, count: paddedLen)
        padL.replaceSubrange(pad..<(pad + totalSamples), with: leftIn)
        padR.replaceSubrange(pad..<(pad + totalSamples), with: rightIn)

        var outInstL = [Float](repeating: 0, count: paddedLen)
        var outInstR = [Float](repeating: 0, count: paddedLen)
        var outVocL = [Float](repeating: 0, count: paddedLen)
        var outVocR = [Float](repeating: 0, count: paddedLen)

        // Reusable working buffers (zero heap allocations inside the hot STFT loop!)
        var frameL = [Float](repeating: 0, count: fftSize)
        var frameR = [Float](repeating: 0, count: fftSize)
        var realL = [Float](repeating: 0, count: halfN)
        var imagL = [Float](repeating: 0, count: halfN)
        var realR = [Float](repeating: 0, count: halfN)
        var imagR = [Float](repeating: 0, count: halfN)

        var instRealL = [Float](repeating: 0, count: halfN)
        var instImagL = [Float](repeating: 0, count: halfN)
        var instRealR = [Float](repeating: 0, count: halfN)
        var instImagR = [Float](repeating: 0, count: halfN)
        var vocReal = [Float](repeating: 0, count: halfN)
        var vocImag = [Float](repeating: 0, count: halfN)

        var rawMask = [Float](repeating: 0, count: halfN)
        var freqSmoothMask = [Float](repeating: 0, count: halfN)
        var smoothMask = [Float](repeating: 0, count: halfN)
        var prevMidPow = [Float](repeating: 0, count: halfN)

        var timeOutL = [Float](repeating: 0, count: fftSize)
        var timeOutR = [Float](repeating: 0, count: fftSize)
        var timeOutVoc = [Float](repeating: 0, count: fftSize)

        // Exact COLA normalization:
        // vDSP_fft_zrip forward+inverse scales by 2 * fftSize; 75% overlap sqrt-Hann squared sums to 2.0.
        let olaScale: Float = 1.0 / Float(4 * fftSize)

        var transientHold: Float = 0.0
        var offset = 0
        while offset + fftSize <= paddedLen {
            // Apply analysis window
            padL.withUnsafeBufferPointer { src in
                vDSP_vmul(src.baseAddress! + offset, 1, window, 1, &frameL, 1, vDSP_Length(fftSize))
            }
            padR.withUnsafeBufferPointer { src in
                vDSP_vmul(src.baseAddress! + offset, 1, window, 1, &frameR, 1, vDSP_Length(fftSize))
            }

            // Pack real -> split complex and run forward FFT on L & R
            realL.withUnsafeMutableBufferPointer { rBuf in
                imagL.withUnsafeMutableBufferPointer { iBuf in
                    var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                    frameL.withUnsafeBytes { raw in
                        let cPtr = raw.bindMemory(to: DSPComplex.self).baseAddress!
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                    vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                }
            }
            realR.withUnsafeMutableBufferPointer { rBuf in
                imagR.withUnsafeMutableBufferPointer { iBuf in
                    var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                    frameR.withUnsafeBytes { raw in
                        let cPtr = raw.bindMemory(to: DSPComplex.self).baseAddress!
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                    vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                }
            }

            // Broadband percussive transient detector (protects centered snare/clap attacks)
            var fluxHits = 0
            for k in fluxBinStart...fluxBinEnd {
                let mr = 0.5 * (realL[k] + realR[k])
                let mi = 0.5 * (imagL[k] + imagR[k])
                let mPow = mr * mr + mi * mi
                if mPow > 1e-6 && mPow > prevMidPow[k] * 5.0 {
                    fluxHits += 1
                }
                prevMidPow[k] = prevMidPow[k] * 0.65 + mPow * 0.35
            }
            let fluxRatio = Float(fluxHits) / Float(fluxBinCount)
            if fluxRatio > 0.42 {
                transientHold = 1.0
            } else {
                transientHold *= 0.45
            }
            let percussiveScale: Float = 1.0 - (0.45 * transientHold)

            // Compute Spectral Center-Coherence vocal mask per bin (DC & Nyquist stay 100% instrumental)
            rawMask[0] = 0.0
            for k in 1..<halfN {
                let bw = bandWeight[k]
                if bw <= 0.0001 {
                    rawMask[k] = 0.0
                    continue
                }
                let lr = realL[k]
                let li = imagL[k]
                let rr = realR[k]
                let ri = imagR[k]

                let mr = 0.5 * (lr + rr)
                let mi = 0.5 * (li + ri)
                let sr = 0.5 * (lr - rr)
                let si = 0.5 * (li - ri)

                let midPow = mr * mr + mi * mi
                let sidePow = sr * sr + si * si
                let lPow = lr * lr + li * li
                let rPow = rr * rr + ri * ri

                // centerRatio == 1.0 when L and R are in-phase & equal; 0.5 for hard-panned; 0.0 for out-of-phase
                let centerRatio = midPow / (midPow + sidePow + 1e-12)
                // panBalance == 1.0 when |L| == |R|; 0.0 when hard-panned left or right (preserves hard-panned instruments!)
                let panBalance = (2.0 * sqrtf(lPow * rPow)) / (lPow + rPow + 1e-12)
                let centerness = centerRatio * panBalance

                if centerness <= 0.56 {
                    rawMask[k] = 0.0
                } else {
                    let normC = min(1.0, (centerness - 0.56) / 0.34)
                    // Smooth Wiener-like knee reaching 0.992 for pure dead-center vocals
                    let shaped = powf(normC, 1.30) * 0.992
                    rawMask[k] = shaped * bw * percussiveScale
                }
            }

            // 3-tap frequency smoothing + temporal EMA smoothing to eliminate bubbly/musical noise
            freqSmoothMask[0] = 0.0
            for k in 1..<(halfN - 1) {
                freqSmoothMask[k] = 0.18 * rawMask[k - 1] + 0.64 * rawMask[k] + 0.18 * rawMask[k + 1]
            }
            freqSmoothMask[halfN - 1] = rawMask[halfN - 1]

            // DC & Nyquist untouched in instrumental
            instRealL[0] = realL[0]
            instImagL[0] = imagL[0]
            instRealR[0] = realR[0]
            instImagR[0] = imagR[0]
            vocReal[0] = 0.0
            vocImag[0] = 0.0

            for k in 1..<halfN {
                let target = freqSmoothMask[k]
                // Fast attack on strong center vocals, gentle release to avoid artifacts
                let alpha: Float = target > smoothMask[k] ? 0.82 : 0.58
                let m = smoothMask[k] + alpha * (target - smoothMask[k])
                smoothMask[k] = m

                let lr = realL[k]
                let li = imagL[k]
                let rr = realR[k]
                let ri = imagR[k]

                let mr = 0.5 * (lr + rr)
                let mi = 0.5 * (li + ri)

                let vr = mr * m
                let vi = mi * m

                // Exact complementary stereo reconstruction: inst + voc == original
                instRealL[k] = lr - vr
                instImagL[k] = li - vi
                instRealR[k] = rr - vr
                instImagR[k] = ri - vi
                vocReal[k] = vr
                vocImag[k] = vi
            }

            // Inverse FFT for Instrumental L, Instrumental R, and Vocals (mono center)
            inverseRealFFT(setup: fftSetup, log2n: log2n, halfN: halfN, real: &instRealL, imag: &instImagL, output: &timeOutL)
            inverseRealFFT(setup: fftSetup, log2n: log2n, halfN: halfN, real: &instRealR, imag: &instImagR, output: &timeOutR)
            inverseRealFFT(setup: fftSetup, log2n: log2n, halfN: halfN, real: &vocReal, imag: &vocImag, output: &timeOutVoc)

            // Synthesis window + exact COLA overlap-add
            for i in 0..<fftSize {
                let w = window[i] * olaScale
                let idx = offset + i
                outInstL[idx] += timeOutL[i] * w
                outInstR[idx] += timeOutR[i] * w
                let v = timeOutVoc[i] * w
                outVocL[idx] += v
                outVocR[idx] += v
            }

            offset += hop
        }

        // Trim padding & write stereo PCM16 WAV outputs
        try writeStereoPCM(
            url: instrumentalOutURL,
            left: Array(outInstL[pad..<(pad + totalSamples)]),
            right: Array(outInstR[pad..<(pad + totalSamples)]),
            sampleRate: sampleRate,
            kneeStart: 0.84
        )
        try writeStereoPCM(
            url: vocalsOutURL,
            left: Array(outVocL[pad..<(pad + totalSamples)]),
            right: Array(outVocR[pad..<(pad + totalSamples)]),
            sampleRate: sampleRate,
            kneeStart: 0.86
        )

        // Match instrumental active loudness to the original YouTube track so Karaoke ON/OFF volume feels seamless
        try matchLoudnessAndMaster(
            referenceWavURL: inputWavURL,
            instrumentalWavURL: instrumentalOutURL,
            vocalsWavURL: vocalsOutURL
        )
    }

    private static func inverseRealFFT(
        setup: FFTSetup,
        log2n: vDSP_Length,
        halfN: Int,
        real: inout [Float],
        imag: inout [Float],
        output: inout [Float]
    ) {
        real.withUnsafeMutableBufferPointer { rBuf in
            imag.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_INVERSE))
                output.withUnsafeMutableBytes { raw in
                    let cPtr = raw.bindMemory(to: DSPComplex.self).baseAddress!
                    vDSP_ztoc(&split, 1, cPtr, 2, vDSP_Length(halfN))
                }
            }
        }
    }

    private static func readStereoPCM(url: URL) throws -> (left: [Float], right: [Float], sampleRate: Double) {
        let inFile = try AVAudioFile(forReading: url)
        let format = inFile.processingFormat
        let sr = format.sampleRate
        let channels = Int(format.channelCount)
        guard channels >= 2, sr > 0, inFile.length > 0 else {
            throw NSError(domain: "KaraokeDspProcessor", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Input audio must be non-empty stereo PCM for spectral vocal removal.",
            ])
        }

        let total = Int(inFile.length)
        var left = [Float]()
        var right = [Float]()
        left.reserveCapacity(total)
        right.reserveCapacity(total)

        let chunkSize: AVAudioFrameCount = 32_768
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkSize) else {
            throw NSError(domain: "KaraokeDspProcessor", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Unable to allocate PCM read buffer.",
            ])
        }

        while inFile.framePosition < inFile.length {
            try inFile.read(into: buf, frameCount: chunkSize)
            let count = Int(buf.frameLength)
            if count == 0 { break }
            guard let chData = buf.floatChannelData else { break }
            left.append(contentsOf: UnsafeBufferPointer(start: chData[0], count: count))
            right.append(contentsOf: UnsafeBufferPointer(start: chData[1], count: count))
        }
        return (left, right, sr)
    }

    private static func writeStereoPCM(
        url: URL,
        left: [Float],
        right: [Float],
        sampleRate: Double,
        kneeStart: Float
    ) throws {
        let writeSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        try? FileManager.default.removeItem(at: url)
        let outFile = try AVAudioFile(forWriting: url, settings: writeSettings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = outFile.processingFormat
        let chunkSize = 32_768
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(chunkSize)) else {
            throw NSError(domain: "KaraokeDspProcessor", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Unable to allocate PCM write buffer.",
            ])
        }

        let total = min(left.count, right.count)
        var pos = 0
        while pos < total {
            let n = min(chunkSize, total - pos)
            buf.frameLength = AVAudioFrameCount(n)
            guard let chData = buf.floatChannelData else { break }
            let dstL = chData[0]
            let dstR = chData[1]
            for i in 0..<n {
                dstL[i] = softLimit(left[pos + i], kneeStart: kneeStart, ceiling: 0.965)
                dstR[i] = softLimit(right[pos + i], kneeStart: kneeStart, ceiling: 0.965)
            }
            try outFile.write(from: buf)
            pos += n
        }
    }

    /// Measures gated active RMS (ignoring silence blocks < -45 dBFS) for perceptual loudness matching.
    static func measureActiveRMS(url: URL) throws -> Double {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let channels = Int(format.channelCount)
        guard channels >= 1, file.length > 0 else { return 0 }

        let sr = max(8000.0, format.sampleRate)
        let blockFrames = max(256, Int((sr * 0.05).rounded())) // 50ms analysis window
        let chunkSize: AVAudioFrameCount = 32_768
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkSize) else { return 0 }

        let silenceThresholdSq = 0.0056 * 0.0056 // ~ -45 dBFS
        var activeEnergySum = 0.0
        var activeSampleCount = 0
        var totalEnergySum = 0.0
        var totalSampleCount = 0

        var blockEnergy = 0.0
        var blockSamples = 0

        while file.framePosition < file.length {
            try file.read(into: buf, frameCount: chunkSize)
            let count = Int(buf.frameLength)
            if count == 0 { break }
            guard let chData = buf.floatChannelData else { break }

            for i in 0..<count {
                var sSq = 0.0
                for c in 0..<channels {
                    let s = Double(chData[c][i])
                    sSq += s * s
                }
                let frameMeanSq = sSq / Double(channels)
                totalEnergySum += frameMeanSq
                totalSampleCount += 1

                blockEnergy += frameMeanSq
                blockSamples += 1
                if blockSamples >= blockFrames {
                    let blockMeanSq = blockEnergy / Double(blockSamples)
                    if blockMeanSq >= silenceThresholdSq {
                        activeEnergySum += blockEnergy
                        activeSampleCount += blockSamples
                    }
                    blockEnergy = 0
                    blockSamples = 0
                }
            }
        }

        if blockSamples > 0 {
            let blockMeanSq = blockEnergy / Double(blockSamples)
            if blockMeanSq >= silenceThresholdSq {
                activeEnergySum += blockEnergy
                activeSampleCount += blockSamples
            }
        }

        if activeSampleCount > 0 {
            return sqrt(activeEnergySum / Double(activeSampleCount))
        }
        guard totalSampleCount > 0 else { return 0 }
        return sqrt(totalEnergySum / Double(totalSampleCount))
    }

    /// Matches `instrumentalWavURL` active loudness to `referenceWavURL` (-0.5 dB target)
    /// using a transparent soft-knee peak limiter, eliminating the sudden volume drop when
    /// toggling Karaoke Mode ON vs OFF.
    @discardableResult
    static func matchLoudnessAndMaster(
        referenceWavURL: URL,
        instrumentalWavURL: URL,
        vocalsWavURL: URL? = nil
    ) throws -> Double {
        let refRMS = try measureActiveRMS(url: referenceWavURL)
        let instRMS = try measureActiveRMS(url: instrumentalWavURL)

        guard refRMS > 1e-4, instRMS > 1e-4 else { return 1.0 }

        // Target -0.5 dB (0.944x) of the original track's active RMS so instrumental feels full & matched
        // Cap makeup gain at +6.2 dB (2.04x) so quiet/sparse tracks don't amplify background floor
        let targetRMS = refRMS * 0.944
        let rawGain = targetRMS / instRMS
        let makeupGain = min(2.04, max(1.0, rawGain))

        if makeupGain > 1.02 {
            try applyGainAndSoftLimitInPlace(
                wavURL: instrumentalWavURL,
                gain: Float(makeupGain),
                kneeStart: 0.78,
                ceiling: 0.965
            )
        }

        if let vocalsWavURL {
            // Keep vocals clean & peak-safe without excessive boosting
            try applyGainAndSoftLimitInPlace(
                wavURL: vocalsWavURL,
                gain: 1.0,
                kneeStart: 0.85,
                ceiling: 0.965
            )
        }

        return makeupGain
    }

    private static func applyGainAndSoftLimitInPlace(
        wavURL: URL,
        gain: Float,
        kneeStart: Float,
        ceiling: Float
    ) throws {
        let tmpOut = wavURL.deletingPathExtension().appendingPathExtension("master.wav")
        try? FileManager.default.removeItem(at: tmpOut)

        do {
            let inFile = try AVAudioFile(forReading: wavURL)
            let format = inFile.processingFormat
            let channels = Int(format.channelCount)
            guard channels >= 1, inFile.length > 0 else { return }

            let writeSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: channels,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
            let outFile = try AVAudioFile(forWriting: tmpOut, settings: writeSettings, commonFormat: .pcmFormatFloat32, interleaved: false)

            let chunkSize: AVAudioFrameCount = 32_768
            guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkSize) else { return }

            while inFile.framePosition < inFile.length {
                try inFile.read(into: buf, frameCount: chunkSize)
                let count = Int(buf.frameLength)
                if count == 0 { break }
                guard let chData = buf.floatChannelData else { break }

                for c in 0..<channels {
                    let ptr = chData[c]
                    for i in 0..<count {
                        ptr[i] = softLimit(ptr[i] * gain, kneeStart: kneeStart, ceiling: ceiling)
                    }
                }
                try outFile.write(from: buf)
            }
        }

        let fm = FileManager.default
        if fm.fileExists(atPath: tmpOut.path) {
            try? fm.removeItem(at: wavURL)
            try fm.moveItem(at: tmpOut, to: wavURL)
        }
    }
}
