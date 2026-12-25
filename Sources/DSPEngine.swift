import Foundation

// MARK: - Biquad Filter (Direct Form II Transposed, Zero-Allocation)
private struct BiquadFilter {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0
    var a1: Float = 0, a2: Float = 0
    var z1L: Float = 0, z2L: Float = 0
    var z1R: Float = 0, z2R: Float = 0

    mutating func reset() {
        z1L = 0; z2L = 0; z1R = 0; z2R = 0
    }

    mutating func configureLowShelf(sampleRate: Double, freq: Double, gainDB: Double, slope: Double = 0.85) {
        let A = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * max(20.0, min(freq, sampleRate * 0.45)) / sampleRate
        let cosW = cos(w0)
        let sinW = sin(w0)
        let alpha = sinW / 2.0 * sqrt((A + 1.0 / A) * (1.0 / slope - 1.0) + 2.0)
        let twoSqrtAAlpha = 2.0 * sqrt(A) * alpha

        let rawB0 = A * ((A + 1.0) - (A - 1.0) * cosW + twoSqrtAAlpha)
        let rawB1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * cosW)
        let rawB2 = A * ((A + 1.0) - (A - 1.0) * cosW - twoSqrtAAlpha)
        let rawA0 = (A + 1.0) + (A - 1.0) * cosW + twoSqrtAAlpha
        let rawA1 = -2.0 * ((A - 1.0) + (A + 1.0) * cosW)
        let rawA2 = (A + 1.0) + (A - 1.0) * cosW - twoSqrtAAlpha

        let invA0 = 1.0 / rawA0
        b0 = Float(rawB0 * invA0)
        b1 = Float(rawB1 * invA0)
        b2 = Float(rawB2 * invA0)
        a1 = Float(rawA1 * invA0)
        a2 = Float(rawA2 * invA0)
    }

    mutating func configureHighShelf(sampleRate: Double, freq: Double, gainDB: Double, slope: Double = 0.85) {
        let A = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * max(20.0, min(freq, sampleRate * 0.45)) / sampleRate
        let cosW = cos(w0)
        let sinW = sin(w0)
        let alpha = sinW / 2.0 * sqrt((A + 1.0 / A) * (1.0 / slope - 1.0) + 2.0)
        let twoSqrtAAlpha = 2.0 * sqrt(A) * alpha

        let rawB0 = A * ((A + 1.0) + (A - 1.0) * cosW + twoSqrtAAlpha)
        let rawB1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * cosW)
        let rawB2 = A * ((A + 1.0) + (A - 1.0) * cosW - twoSqrtAAlpha)
        let rawA0 = (A + 1.0) - (A - 1.0) * cosW + twoSqrtAAlpha
        let rawA1 = 2.0 * ((A - 1.0) - (A + 1.0) * cosW)
        let rawA2 = (A + 1.0) - (A - 1.0) * cosW - twoSqrtAAlpha

        let invA0 = 1.0 / rawA0
        b0 = Float(rawB0 * invA0)
        b1 = Float(rawB1 * invA0)
        b2 = Float(rawB2 * invA0)
        a1 = Float(rawA1 * invA0)
        a2 = Float(rawA2 * invA0)
    }

    mutating func configurePeaking(sampleRate: Double, freq: Double, gainDB: Double, q: Double = 1.15) {
        let A = pow(10.0, gainDB / 40.0)
        let w0 = 2.0 * Double.pi * max(20.0, min(freq, sampleRate * 0.45)) / sampleRate
        let cosW = cos(w0)
        let sinW = sin(w0)
        let alpha = sinW / (2.0 * q)

        let rawB0 = 1.0 + alpha * A
        let rawB1 = -2.0 * cosW
        let rawB2 = 1.0 - alpha * A
        let rawA0 = 1.0 + alpha / A
        let rawA1 = -2.0 * cosW
        let rawA2 = 1.0 - alpha / A

        let invA0 = 1.0 / rawA0
        b0 = Float(rawB0 * invA0)
        b1 = Float(rawB1 * invA0)
        b2 = Float(rawB2 * invA0)
        a1 = Float(rawA1 * invA0)
        a2 = Float(rawA2 * invA0)
    }

    @inline(__always)
    mutating func processStereo(left: inout Float, right: inout Float) {
        let outL = b0 * left + z1L
        z1L = b1 * left - a1 * outL + z2L
        z2L = b2 * left - a2 * outL
        left = outL

        let outR = b0 * right + z1R
        z1R = b1 * right - a1 * outR + z2R
        z2R = b2 * right - a2 * outR
        right = outR
    }
}

// MARK: - Freeverb Comb & AllPass Filters
private final class CombFilter {
    private var buffer: [Float]
    private var index: Int = 0
    private var filterStore: Float = 0

    init(size: Int) {
        self.buffer = Array(repeating: 0, count: max(16, size))
    }

    func reset() {
        for i in 0..<buffer.count { buffer[i] = 0 }
        filterStore = 0
        index = 0
    }

    @inline(__always)
    func process(_ input: Float, feedback: Float, damp1: Float, damp2: Float) -> Float {
        let output = buffer[index]
        filterStore = output * damp2 + filterStore * damp1
        buffer[index] = input + filterStore * feedback
        index += 1
        if index >= buffer.count { index = 0 }
        return output
    }
}

private final class AllPassFilter {
    private var buffer: [Float]
    private var index: Int = 0

    init(size: Int) {
        self.buffer = Array(repeating: 0, count: max(16, size))
    }

    func reset() {
        for i in 0..<buffer.count { buffer[i] = 0 }
        index = 0
    }

    @inline(__always)
    func process(_ input: Float, feedback: Float = 0.5) -> Float {
        let bufOut = buffer[index]
        let output = -input + bufOut
        buffer[index] = input + bufOut * feedback
        index += 1
        if index >= buffer.count { index = 0 }
        return output
    }
}

// MARK: - Real-Time Stereo DSP Engine
final class DSPEngine {
    private let maxDelaySeconds: Double = 1.6
    private var sampleRate: Double = 48000.0

    // Thread-safe parameter handoff (single writer from UI, single reader from audio thread)
    private let paramLock = NSLock()
    private var pendingParams = DSPParameters.default
    private var activeParams = DSPParameters.default

    // Smoothed controls to eliminate clicks/zipper noise
    private var smoothInputGain: Float = 1.0
    private var smoothMasterGain: Float = 1.0
    private var smoothEchoMix: Float = 0.28
    private var smoothEchoFeedback: Float = 0.42
    private var smoothEchoDelaySamples: Float = 48000 * 0.28
    private var smoothReverbMix: Float = 0.22
    private var smoothStereoWidth: Float = 1.25
    private var smoothBassWarmth: Float = 0.25
    private var smoothMakeupGain: Float = 1.0

    // EQ Filters
    private var bassBoostFilter = BiquadFilter()
    private var eqBand1 = BiquadFilter() // 60 Hz
    private var eqBand2 = BiquadFilter() // 150 Hz
    private var eqBand3 = BiquadFilter() // 400 Hz
    private var eqBand4 = BiquadFilter() // 1 kHz
    private var eqBand5 = BiquadFilter() // 3.5 kHz
    private var eqBand6 = BiquadFilter() // 10 kHz
    private var lastEQSignature: [Float] = []

    // Stereo Echo Delay Buffers
    private var delayBufferL: [Float] = []
    private var delayBufferR: [Float] = []
    private var delayWriteIndex: Int = 0
    private var echoLPStateL: Float = 0
    private var echoLPStateR: Float = 0

    // Freeverb-style Stereo Reverb
    private var combL: [CombFilter] = []
    private var combR: [CombFilter] = []
    private var allPassL: [AllPassFilter] = []
    private var allPassR: [AllPassFilter] = []

    // Compressor state
    private var compEnvelope: Float = 0.0
    private var currentGainReductionDB: Float = 0.0

    // 8D Spatial Orbiting Engine state (Haas ITD + HRTF Head-Shadow + Equal-Power Orbit)
    private var eightDPhase: Double = 0.0
    private var eightDSmoothDepth: Float = 0.0
    private var eightDHeadLPStateL: Float = 0.0
    private var eightDHeadLPStateR: Float = 0.0
    private var itdBufferL: [Float] = Array(repeating: 0, count: 128)
    private var itdBufferR: [Float] = Array(repeating: 0, count: 128)
    private var itdWriteIdx: Int = 0
    private var latestEightDAngle: Float = 0.0
    private var latestEightDPan: Float = 0.0
    private var latestEightDActive: Bool = false

    // v2.0 Liquid Glass DSP states (Exciter, Karaoke Vocal Cut, Mono Bass, Night Mode)
    private var monoBassLPStateL: Float = 0.0
    private var monoBassLPStateR: Float = 0.0
    private var vocalCutLPState: Float = 0.0
    private var exciterLPStateL: Float = 0.0
    private var exciterLPStateR: Float = 0.0
    private var nightLPStateL: Float = 0.0
    private var nightLPStateR: Float = 0.0
    private var smoothExciter: Float = 0.25
    private var smoothVocalCut: Float = 0.0

    // Built-in Demo Groove Synth state
    private var demoSampleCounter: Int64 = 0
    private var kickPhase: Double = 0
    private var kickEnv: Float = 0
    private var snareEnv: Float = 0
    private var hatEnv: Float = 0
    private var bassPhase: Double = 0
    private var bassEnv: Float = 0
    private var chordPhase1: Double = 0
    private var chordPhase2: Double = 0
    private var chordPhase3: Double = 0
    private var chordEnv: Float = 0
    private var noiseSeed: UInt32 = 0x1234_5678

    // v2.1 Live Wi-Fi Audio Stream Buffer (for iPhone 15 Pro Safari — zero cost when no listener!)
    private let streamCapSamples = 48000 * 4 * 2 // 4 seconds of stereo Int16
    private var streamRing: [Int16] = Array(repeating: 0, count: 48000 * 4 * 2)
    private var streamWriteFrame: Int64 = 0
    private var audioStreamFrame: Int64 = 0
    private let streamLock = NSLock()
    private var streamListenersActive: Bool = false

    func setStreamListenersActive(_ active: Bool) {
        streamLock.lock()
        streamListenersActive = active
        streamLock.unlock()
    }

    var currentSampleRateValue: Int {
        Int(sampleRate.rounded())
    }

    func currentStreamWriteFrame() -> Int64 {
        streamLock.lock()
        let wf = streamWriteFrame
        streamLock.unlock()
        return wf
    }

    func readStreamPCM(fromFrame: Int64, maxFrames: Int) -> (data: Data, nextFrame: Int64) {
        let totalFrames = Int64(streamCapSamples / 2)
        streamLock.lock()
        let wf = streamWriteFrame
        var readFrame = fromFrame
        if wf - readFrame > totalFrames - 1024 {
            // Consumer fell behind — jump near live edge (~0.35s back)
            readFrame = max(0, wf - Int64(min(16800, Int(sampleRate * 0.35))))
        }
        let avail = wf - readFrame
        guard avail > 0 else {
            streamLock.unlock()
            return (Data(), readFrame)
        }
        let toRead = Int(min(avail, Int64(maxFrames)))
        var bytes = Data(count: toRead * 4) // 2 channels * Int16 (2 bytes)
        bytes.withUnsafeMutableBytes { rawOut in
            let dst = rawOut.bindMemory(to: Int16.self)
            for i in 0..<toRead {
                let frameIdx = Int((readFrame + Int64(i)) % totalFrames)
                dst[i * 2] = streamRing[frameIdx * 2]
                dst[i * 2 + 1] = streamRing[frameIdx * 2 + 1]
            }
        }
        streamLock.unlock()
        return (bytes, readFrame + Int64(toRead))
    }

    // Visualization Buffers (lock-protected fast memcpy for UI polling at 24Hz)
    private let meterLock = NSLock()
    private var peakL: Float = 0
    private var peakR: Float = 0
    private var rmsL: Float = 0
    private var rmsR: Float = 0
    private var clipProtected: Bool = false
    private var waveRing: [Float] = Array(repeating: 0, count: 128)
    private var waveWriteIdx: Int = 0
    private var waveDecimate: Int = 0
    private var spectrumAccum: [Float] = Array(repeating: 0, count: 28)
    private var spectrumSmoothed: [Float] = Array(repeating: 0, count: 28)
    private var spectrumStates: [Float] = Array(repeating: 0, count: 28)

    // Precomputed spectrum bank frequencies (28 log-spaced bands from 40 Hz to 14 kHz)
    private let bandFreqs: [Float] = [
        42, 56, 72, 92, 115, 145, 180, 225, 280, 350,
        440, 550, 690, 860, 1080, 1350, 1690, 2120, 2650, 3300,
        4150, 5200, 6500, 8100, 9800, 11500, 13200, 15000
    ]
    private var bandCoeffLP: [Float] = Array(repeating: 0.1, count: 28)

    init(sampleRate: Double = 48000.0) {
        reconfigure(sampleRate: sampleRate)
    }

    func updateParameters(_ params: DSPParameters) {
        paramLock.lock()
        pendingParams = params
        paramLock.unlock()
    }

    func reconfigure(sampleRate newRate: Double) {
        let clamped = max(22050.0, min(192000.0, newRate))
        sampleRate = clamped

        let maxSamples = Int(clamped * maxDelaySeconds) + 64
        delayBufferL = Array(repeating: 0, count: maxSamples)
        delayBufferR = Array(repeating: 0, count: maxSamples)
        delayWriteIndex = 0
        echoLPStateL = 0
        echoLPStateR = 0

        let scale = clamped / 44100.0
        let baseCombs = [1116, 1188, 1277, 1356]
        let baseAllPass = [556, 441]
        let stereoSpread = 23

        combL = baseCombs.map { CombFilter(size: Int(Double($0) * scale)) }
        combR = baseCombs.map { CombFilter(size: Int(Double($0 + stereoSpread) * scale)) }
        allPassL = baseAllPass.map { AllPassFilter(size: Int(Double($0) * scale)) }
        allPassR = baseAllPass.map { AllPassFilter(size: Int(Double($0 + stereoSpread) * scale)) }

        for i in 0..<bandFreqs.count {
            let f = Double(bandFreqs[i])
            let w = 2.0 * Double.pi * min(f, clamped * 0.44) / clamped
            bandCoeffLP[i] = Float(1.0 - exp(-w))
        }

        lastEQSignature = []
        updateEQIfNeeded(activeParams)
    }

    func resetState() {
        bassBoostFilter.reset()
        eqBand1.reset(); eqBand2.reset(); eqBand3.reset()
        eqBand4.reset(); eqBand5.reset(); eqBand6.reset()
        for i in 0..<delayBufferL.count { delayBufferL[i] = 0; delayBufferR[i] = 0 }
        combL.forEach { $0.reset() }
        combR.forEach { $0.reset() }
        allPassL.forEach { $0.reset() }
        allPassR.forEach { $0.reset() }
        compEnvelope = 0
        currentGainReductionDB = 0
        eightDPhase = 0
        eightDSmoothDepth = 0
        eightDHeadLPStateL = 0
        eightDHeadLPStateR = 0
        for i in 0..<itdBufferL.count { itdBufferL[i] = 0; itdBufferR[i] = 0 }
        itdWriteIdx = 0
        monoBassLPStateL = 0
        monoBassLPStateR = 0
        vocalCutLPState = 0
        exciterLPStateL = 0
        exciterLPStateR = 0
        nightLPStateL = 0
        nightLPStateR = 0
    }

    @inline(__always)
    private func dbToLinear(_ db: Float) -> Float {
        powf(10.0, db / 20.0)
    }

    @inline(__always)
    private func fastTanh(_ x: Float) -> Float {
        let clamped = max(-4.0, min(4.0, x))
        let x2 = clamped * clamped
        return clamped * (27.0 + x2) / (27.0 + 9.0 * x2)
    }

    private func updateEQIfNeeded(_ p: DSPParameters) {
        let sig: [Float] = [p.bassBoostDB, p.eq60Hz, p.eq150Hz, p.eq400Hz, p.eq1kHz, p.eq3500Hz, p.eq10kHz]
        guard sig != lastEQSignature else { return }
        lastEQSignature = sig

        bassBoostFilter.configureLowShelf(sampleRate: sampleRate, freq: 88.0, gainDB: Double(p.bassBoostDB), slope: 0.78)
        eqBand1.configureLowShelf(sampleRate: sampleRate, freq: 60.0, gainDB: Double(p.eq60Hz), slope: 0.9)
        eqBand2.configurePeaking(sampleRate: sampleRate, freq: 150.0, gainDB: Double(p.eq150Hz), q: 1.05)
        eqBand3.configurePeaking(sampleRate: sampleRate, freq: 400.0, gainDB: Double(p.eq400Hz), q: 1.15)
        eqBand4.configurePeaking(sampleRate: sampleRate, freq: 1000.0, gainDB: Double(p.eq1kHz), q: 1.2)
        eqBand5.configurePeaking(sampleRate: sampleRate, freq: 3500.0, gainDB: Double(p.eq3500Hz), q: 1.15)
        eqBand6.configureHighShelf(sampleRate: sampleRate, freq: 10000.0, gainDB: Double(p.eq10kHz), slope: 0.9)
    }

    @inline(__always)
    private func nextNoise() -> Float {
        noiseSeed = noiseSeed &* 1664525 &+ 1013904223
        let val = Float(noiseSeed & 0x00FF_FFFF) / Float(0x0080_0000) - 1.0
        return val
    }

    @inline(__always)
    private func renderDemoSample() -> (Float, Float) {
        let bpm = 112.0
        let samplesPerStep = Int64((60.0 / bpm / 4.0) * sampleRate) // 16th note
        let stepPos = demoSampleCounter % max(1, samplesPerStep)
        let step = Int((demoSampleCounter / max(1, samplesPerStep)) % 16)

        if stepPos == 0 {
            if step == 0 || step == 6 || step == 8 || step == 14 {
                kickEnv = 1.0
                kickPhase = 0
            }
            if step == 4 || step == 12 {
                snareEnv = 0.85
            }
            if step % 2 == 0 || step == 15 {
                hatEnv = (step % 4 == 2) ? 0.55 : 0.25
            }
            if step == 0 || step == 3 || step == 8 || step == 11 {
                bassEnv = 0.9
            }
            if step == 0 || step == 8 {
                chordEnv = 0.65
            }
        }

        // Punchy Kick
        let kickFreq = 46.0 + 115.0 * Double(kickEnv * kickEnv)
        kickPhase += 2.0 * Double.pi * kickFreq / sampleRate
        let kick = Float(sin(kickPhase)) * kickEnv * 0.72
        kickEnv *= Float(exp(-14.0 / sampleRate))

        // Crisp Snare
        let snare = nextNoise() * snareEnv * 0.26
        snareEnv *= Float(exp(-26.0 / sampleRate))

        // Hi-hat
        let hat = nextNoise() * hatEnv * 0.08
        hatEnv *= Float(exp(-75.0 / sampleRate))

        // Sub Bass Groove (A1 -> F1 -> G1 -> E1)
        let bassNotes: [Double] = [55.0, 55.0, 43.65, 49.0]
        let barStep = (step / 4) % 4
        let bFreq = bassNotes[barStep]
        bassPhase += 2.0 * Double.pi * bFreq / sampleRate
        let bassWave = Float(sin(bassPhase) + 0.35 * sin(bassPhase * 2.0))
        let bass = bassWave * bassEnv * 0.30
        bassEnv *= Float(exp(-5.0 / sampleRate))

        // Warm Stereo Chord Stab (A minor / F major feel)
        let f1: Double = (step < 8) ? 220.0 : 174.61
        let f2: Double = (step < 8) ? 261.63 : 220.0
        let f3: Double = (step < 8) ? 329.63 : 261.63
        chordPhase1 += 2.0 * Double.pi * f1 / sampleRate
        chordPhase2 += 2.0 * Double.pi * f2 / sampleRate
        chordPhase3 += 2.0 * Double.pi * f3 / sampleRate
        let chordL = Float(sin(chordPhase1) * 0.5 + sin(chordPhase2) * 0.35) * chordEnv * 0.16
        let chordR = Float(sin(chordPhase2) * 0.35 + sin(chordPhase3) * 0.5) * chordEnv * 0.16
        chordEnv *= Float(exp(-3.8 / sampleRate))

        demoSampleCounter += 1
        let mono = kick + snare + hat + bass
        return (mono + chordL, mono + chordR)
    }

    // MARK: - Main Real-Time Render Function (Stereo Float32, In-Place or Separate Buffers)
    func process(
        inL: UnsafePointer<Float>?,
        inR: UnsafePointer<Float>?,
        outL: UnsafeMutablePointer<Float>,
        outR: UnsafeMutablePointer<Float>,
        frameCount: Int,
        inputStride: Int = 1,
        outputStride: Int = 1
    ) {
        if paramLock.try() {
            activeParams = pendingParams
            paramLock.unlock()
        }
        let p = activeParams
        updateEQIfNeeded(p)

        let targetInputGain = dbToLinear(p.inputGainDB)
        let targetMasterGain = dbToLinear(p.masterGainDB)
        let targetEchoMix = p.echoEnabled ? p.echoMix : 0.0
        let targetEchoFeedback = min(0.88, max(0.0, p.echoFeedback))
        let targetDelaySamples = Float(min(maxDelaySeconds - 0.02, max(0.04, Double(p.echoTimeMs) / 1000.0)) * sampleRate)
        let targetReverbMix = p.reverbEnabled ? p.reverbMix : 0.0
        let targetStereoWidth = p.stereoWidth
        let targetWarmth = p.bassWarmth
        let targetMakeup = dbToLinear(p.compMakeupDB)
        let targetExciter = max(0.0, min(1.0, p.exciterAmount))
        let targetVocalCut = max(0.0, min(1.0, p.vocalCutAmount))

        // v2.0 One-pole crossover coefficients
        let monoBassLPCoeff = Float(1.0 - exp(-2.0 * Double.pi * 120.0 / sampleRate))
        let vocalCutLPCoeff = Float(1.0 - exp(-2.0 * Double.pi * 175.0 / sampleRate))
        let exciterLPCoeff = Float(1.0 - exp(-2.0 * Double.pi * 3200.0 / sampleRate))
        let nightLPCoeff = Float(1.0 - exp(-2.0 * Double.pi * 9200.0 / sampleRate))

        let smoothCoeff = Float(1.0 - exp(-1.0 / (0.012 * sampleRate)))
        let delaySmoothCoeff = Float(1.0 - exp(-1.0 / (0.060 * sampleRate)))

        // Echo low-pass filter coefficient
        let lpFreq = Double(max(400.0, min(14000.0, p.echoToneHz)))
        let echoLPCoeff = Float(1.0 - exp(-2.0 * Double.pi * lpFreq / sampleRate))

        // Reverb parameters
        let roomFeedback = 0.70 + 0.27 * min(0.95, max(0.0, p.reverbSize))
        let damp1 = min(0.95, max(0.0, p.reverbDamping)) * 0.65
        let damp2 = 1.0 - damp1

        // Compressor constants (Night Mode softens & levels dynamics automatically)
        let effectiveCompAmount = p.nightModeEnabled ? max(p.compAmount, 0.68) : p.compAmount
        let compAttack = Float(exp(-1.0 / (0.008 * sampleRate)))
        let compRelease = Float(exp(-1.0 / (0.140 * sampleRate)))
        let compThreshold: Float = 0.34 - (effectiveCompAmount * 0.20)
        let compRatio: Float = 1.0 + effectiveCompAmount * 4.5

        let delayLen = delayBufferL.count
        var blockPeakL: Float = 0
        var blockPeakR: Float = 0
        var sumSqL: Float = 0
        var sumSqR: Float = 0
        var clippedThisBlock = false
        let doStream = streamListenersActive
        let streamTotalFrames = Int64(streamCapSamples / 2)

        let bandCount = bandFreqs.count
        for b in 0..<bandCount { spectrumAccum[b] *= 0.65 }

        for i in 0..<frameCount {
            // 1. Read input or demo groove
            var dryL: Float = 0
            var dryR: Float = 0
            if let inL = inL, let inR = inR {
                dryL = inL[i * inputStride]
                dryR = inR[i * inputStride]
            }
            if p.demoBeatEnabled {
                let (dL, dR) = renderDemoSample()
                dryL += dL
                dryR += dR
            }

            // Smooth parameters
            smoothInputGain += (targetInputGain - smoothInputGain) * smoothCoeff
            smoothMasterGain += (targetMasterGain - smoothMasterGain) * smoothCoeff
            smoothEchoMix += (targetEchoMix - smoothEchoMix) * smoothCoeff
            smoothEchoFeedback += (targetEchoFeedback - smoothEchoFeedback) * smoothCoeff
            smoothEchoDelaySamples += (targetDelaySamples - smoothEchoDelaySamples) * delaySmoothCoeff
            smoothReverbMix += (targetReverbMix - smoothReverbMix) * smoothCoeff
            smoothStereoWidth += (targetStereoWidth - smoothStereoWidth) * smoothCoeff
            smoothBassWarmth += (targetWarmth - smoothBassWarmth) * smoothCoeff
            smoothMakeupGain += (targetMakeup - smoothMakeupGain) * smoothCoeff
            smoothExciter += (targetExciter - smoothExciter) * smoothCoeff
            smoothVocalCut += (targetVocalCut - smoothVocalCut) * smoothCoeff

            var sL = dryL
            var sR = dryR

            if !p.bypassed {
                // 2. Input Preamp
                sL *= smoothInputGain
                sR *= smoothInputGain

                // 3. XBass Boost + 6-Band Parametric EQ
                bassBoostFilter.processStereo(left: &sL, right: &sR)
                eqBand1.processStereo(left: &sL, right: &sR)
                eqBand2.processStereo(left: &sL, right: &sR)
                eqBand3.processStereo(left: &sL, right: &sR)
                eqBand4.processStereo(left: &sL, right: &sR)
                eqBand5.processStereo(left: &sL, right: &sR)
                eqBand6.processStereo(left: &sL, right: &sR)

                // Subtle harmonic warmth / saturation for fuller Bluetooth speaker punch
                if smoothBassWarmth > 0.005 {
                    let drive = 1.0 + smoothBassWarmth * 1.4
                    let wet = smoothBassWarmth * 0.32
                    sL = sL * (1.0 - wet) + fastTanh(sL * drive) * wet
                    sR = sR * (1.0 - wet) + fastTanh(sR * drive) * wet
                }

                // 3b. Air / High-Frequency Harmonic Exciter (makes small speakers sparkle)
                if smoothExciter > 0.005 {
                    exciterLPStateL += (sL - exciterLPStateL) * exciterLPCoeff
                    exciterLPStateR += (sR - exciterLPStateR) * exciterLPCoeff
                    let highL = sL - exciterLPStateL
                    let highR = sR - exciterLPStateR
                    let sparkL = fastTanh(highL * 2.4)
                    let sparkR = fastTanh(highR * 2.4)
                    sL += sparkL * smoothExciter * 0.42
                    sR += sparkR * smoothExciter * 0.42
                }

                // 3c. Vocal Cut / Karaoke Mode (strips center vocals >175 Hz, keeps sub-bass punch)
                if smoothVocalCut > 0.005 {
                    let mid = 0.5 * (sL + sR)
                    let side = 0.5 * (sL - sR)
                    vocalCutLPState += (mid - vocalCutLPState) * vocalCutLPCoeff
                    let midLow = vocalCutLPState
                    let midHigh = mid - midLow
                    let reducedMid = midLow + midHigh * (1.0 - smoothVocalCut * 0.94)
                    let sideBoost = 1.0 + smoothVocalCut * 0.28
                    sL = reducedMid + side * sideBoost
                    sR = reducedMid - side * sideBoost
                }

                // 4. Stereo Echo / Ping-Pong Delay (interpolated read + warm LP feedback)
                if delayLen > 64 {
                    var readPos = Float(delayWriteIndex) - smoothEchoDelaySamples
                    if readPos < 0 { readPos += Float(delayLen) }
                    let idx0 = Int(readPos) % delayLen
                    let idx1 = (idx0 + 1) % delayLen
                    let frac = readPos - floorf(readPos)

                    let rawDelL = delayBufferL[idx0] * (1.0 - frac) + delayBufferL[idx1] * frac
                    let rawDelR = delayBufferR[idx0] * (1.0 - frac) + delayBufferR[idx1] * frac

                    // Warm analog low-pass tone filter on repeats
                    echoLPStateL += (rawDelL - echoLPStateL) * echoLPCoeff
                    echoLPStateR += (rawDelR - echoLPStateR) * echoLPCoeff

                    let fbL = echoLPStateL * smoothEchoFeedback
                    let fbR = echoLPStateR * smoothEchoFeedback

                    if p.echoPingPong {
                        let monoIn = 0.5 * (sL + sR)
                        delayBufferL[delayWriteIndex] = max(-2.0, min(2.0, monoIn + fbR))
                        delayBufferR[delayWriteIndex] = max(-2.0, min(2.0, fbL))
                    } else {
                        delayBufferL[delayWriteIndex] = max(-2.0, min(2.0, sL + fbL))
                        delayBufferR[delayWriteIndex] = max(-2.0, min(2.0, sR + fbR))
                    }

                    delayWriteIndex += 1
                    if delayWriteIndex >= delayLen { delayWriteIndex = 0 }

                    if smoothEchoMix > 0.001 {
                        sL = sL * (1.0 - smoothEchoMix * 0.35) + echoLPStateL * smoothEchoMix
                        sR = sR * (1.0 - smoothEchoMix * 0.35) + echoLPStateR * smoothEchoMix
                    }
                }

                // 5. Space Reverb (Freeverb-style parallel combs + series all-pass)
                if smoothReverbMix > 0.001 {
                    let revIn = (sL + sR) * 0.022
                    var wetL: Float = 0
                    var wetR: Float = 0
                    for c in combL { wetL += c.process(revIn, feedback: roomFeedback, damp1: damp1, damp2: damp2) }
                    for c in combR { wetR += c.process(revIn, feedback: roomFeedback, damp1: damp1, damp2: damp2) }
                    for ap in allPassL { wetL = ap.process(wetL) }
                    for ap in allPassR { wetR = ap.process(wetR) }

                    sL = sL * (1.0 - smoothReverbMix * 0.30) + wetL * smoothReverbMix * 1.45
                    sR = sR * (1.0 - smoothReverbMix * 0.30) + wetR * smoothReverbMix * 1.45
                }

                // 6. Mid/Side Stereo Widener
                let mid = 0.5 * (sL + sR)
                let side = 0.5 * (sL - sR) * smoothStereoWidth
                sL = mid + side
                sR = mid - side

                // 6a. Sub-Bass Mono Maker (keeps <120 Hz tight & phase-accurate for speakers)
                if p.monoBassEnabled {
                    monoBassLPStateL += (sL - monoBassLPStateL) * monoBassLPCoeff
                    monoBassLPStateR += (sR - monoBassLPStateR) * monoBassLPCoeff
                    let highL = sL - monoBassLPStateL
                    let highR = sR - monoBassLPStateR
                    let lowMono = 0.5 * (monoBassLPStateL + monoBassLPStateR)
                    sL = lowMono + highL
                    sR = lowMono + highR
                }

                // 6b. 8D Spatial Orbiting Engine (Equal-Power Orbit + Haas ITD + Front/Back HRTF Filter)
                let target8DDepth: Float = p.eightDEnabled ? max(0.0, min(1.0, p.eightDDepth)) : 0.0
                eightDSmoothDepth += (target8DDepth - eightDSmoothDepth) * smoothCoeff

                if eightDSmoothDepth > 0.002 {
                    let speed = Double(max(0.04, min(0.60, p.eightDSpeedHz)))
                    let delta = 2.0 * Double.pi * speed / sampleRate
                    eightDPhase += delta
                    if eightDPhase >= 2.0 * Double.pi {
                        eightDPhase -= 2.0 * Double.pi
                    }

                    let orbitAngle: Double
                    let pan: Float
                    let frontness: Float

                    switch p.eightDPattern {
                    case 1: // Counter-Clockwise 360°
                        orbitAngle = -eightDPhase
                        pan = Float(sin(orbitAngle)) * eightDSmoothDepth
                        frontness = Float(0.5 * (cos(orbitAngle) + 1.0))
                    case 2: // Smooth Pendulum (L ⇄ R across front arc)
                        pan = Float(sin(eightDPhase)) * eightDSmoothDepth
                        orbitAngle = Double(pan) * (Double.pi * 0.5)
                        frontness = 0.72 + 0.28 * Float(cos(eightDPhase * 2.0))
                    default: // Clockwise 360°
                        orbitAngle = eightDPhase
                        pan = Float(sin(orbitAngle)) * eightDSmoothDepth
                        frontness = Float(0.5 * (cos(orbitAngle) + 1.0))
                    }

                    // Store into Haas ITD ring buffer (128 samples)
                    itdBufferL[itdWriteIdx] = sL
                    itdBufferR[itdWriteIdx] = sR

                    // Subtle Interaural Time Delay (up to 0.55 ms on far ear)
                    let maxITDSamples = Float(min(48.0, 0.00055 * sampleRate))
                    let delayL = max(0.0, pan) * maxITDSamples
                    let delayR = max(0.0, -pan) * maxITDSamples

                    let readPosL = Float(itdWriteIdx) - delayL
                    let wrappedL = readPosL < 0 ? readPosL + 128.0 : readPosL
                    let idxL0 = Int(wrappedL) & 127
                    let idxL1 = (idxL0 + 1) & 127
                    let fracL = wrappedL - floorf(wrappedL)
                    let delayedL = itdBufferL[idxL0] * (1.0 - fracL) + itdBufferL[idxL1] * fracL

                    let readPosR = Float(itdWriteIdx) - delayR
                    let wrappedR = readPosR < 0 ? readPosR + 128.0 : readPosR
                    let idxR0 = Int(wrappedR) & 127
                    let idxR1 = (idxR0 + 1) & 127
                    let fracR = wrappedR - floorf(wrappedR)
                    let delayedR = itdBufferR[idxR0] * (1.0 - fracR) + itdBufferR[idxR1] * fracR

                    itdWriteIdx = (itdWriteIdx + 1) & 127

                    // Front/Back HRTF head-shadow low-pass filter (muffles slightly when behind head)
                    let shadow = max(0.0, min(1.0, p.eightDHeadShadow)) * eightDSmoothDepth
                    let backFactor = (1.0 - frontness) * shadow
                    let cutoffHz = 18000.0 * pow(0.115, Double(backFactor)) // sweeps 18 kHz -> ~2.1 kHz behind head
                    let hrtfCoeff = Float(1.0 - exp(-2.0 * Double.pi * min(cutoffHz, sampleRate * 0.44) / sampleRate))

                    eightDHeadLPStateL += (delayedL - eightDHeadLPStateL) * hrtfCoeff
                    eightDHeadLPStateR += (delayedR - eightDHeadLPStateR) * hrtfCoeff

                    // Slight distance attenuation when orbiting behind listener
                    let rearGain = 1.0 - backFactor * 0.22

                    // Equal-power stereo panning
                    let monoMix = 0.5 * (eightDHeadLPStateL + eightDHeadLPStateR)
                    let panAngle = (pan + 1.0) * (Float.pi * 0.25)
                    let panGainL = cosf(panAngle) * 1.24
                    let panGainR = sinf(panAngle) * 1.24

                    // Blend stereo image smoothly with orbiting point-source for rich 8D feel
                    let orbitL = (eightDHeadLPStateL * 0.42 + monoMix * 0.58) * panGainL * rearGain
                    let orbitR = (eightDHeadLPStateR * 0.42 + monoMix * 0.58) * panGainR * rearGain

                    sL = sL * (1.0 - eightDSmoothDepth) + orbitL * eightDSmoothDepth
                    sR = sR * (1.0 - eightDSmoothDepth) + orbitR * eightDSmoothDepth

                    latestEightDAngle = Float(orbitAngle)
                    latestEightDPan = pan
                    latestEightDActive = true
                } else {
                    latestEightDActive = false
                    latestEightDPan = 0
                }

                // 7. DSP Compressor / Dynamics Punch
                if effectiveCompAmount > 0.01 {
                    let envIn = max(abs(sL), abs(sR))
                    if envIn > compEnvelope {
                        compEnvelope = compAttack * compEnvelope + (1.0 - compAttack) * envIn
                    } else {
                        compEnvelope = compRelease * compEnvelope + (1.0 - compRelease) * envIn
                    }

                    var gain: Float = 1.0
                    if compEnvelope > compThreshold && compEnvelope > 0.0001 {
                        let overDB = 20.0 * log10f(compEnvelope / compThreshold)
                        let reducedDB = overDB * (1.0 - 1.0 / compRatio)
                        gain = dbToLinear(-reducedDB)
                        currentGainReductionDB = currentGainReductionDB * 0.92 + reducedDB * 0.08
                    } else {
                        currentGainReductionDB *= 0.96
                    }

                    let nightMakeup: Float = p.nightModeEnabled ? 1.18 : 1.0
                    sL *= gain * smoothMakeupGain * nightMakeup
                    sR *= gain * smoothMakeupGain * nightMakeup
                } else {
                    currentGainReductionDB *= 0.95
                }

                // 7b. Night Mode gentle top-end softening for low-volume cozy listening
                if p.nightModeEnabled {
                    nightLPStateL += (sL - nightLPStateL) * nightLPCoeff
                    nightLPStateR += (sR - nightLPStateR) * nightLPCoeff
                    sL = sL * 0.55 + nightLPStateL * 0.45
                    sR = sR * 0.55 + nightLPStateR * 0.45
                }
            } else {
                currentGainReductionDB = 0
            }

            // 8. Master Output Volume & Safe Soft-Clip Limiter
            sL *= smoothMasterGain
            sR *= smoothMasterGain

            if p.limiterEnabled {
                if abs(sL) > 0.96 || abs(sR) > 0.96 {
                    clippedThisBlock = true
                }
                sL = fastTanh(sL) * 0.985
                sR = fastTanh(sR) * 0.985
            } else {
                sL = max(-1.0, min(1.0, sL))
                sR = max(-1.0, min(1.0, sR))
            }

            // Sanitize NaN/Inf
            if !sL.isFinite { sL = 0 }
            if !sR.isFinite { sR = 0 }

            outL[i * outputStride] = sL
            outR[i * outputStride] = sR

            // 8b. Feed live PCM Int16 ring buffer only when iPhone is actively streaming
            if doStream {
                let fIdx = Int(audioStreamFrame % streamTotalFrames)
                let iL = Int16(max(-32767.0, min(32767.0, sL * 32767.0)))
                let iR = Int16(max(-32767.0, min(32767.0, sR * 32767.0)))
                streamRing[fIdx * 2] = iL
                streamRing[fIdx * 2 + 1] = iR
                audioStreamFrame += 1
            }

            // 9. Metering & Visualizer Feed
            let aL = abs(sL)
            let aR = abs(sR)
            if aL > blockPeakL { blockPeakL = aL }
            if aR > blockPeakR { blockPeakR = aR }
            sumSqL += sL * sL
            sumSqR += sR * sR

            let monoOut = 0.5 * (sL + sR)
            waveDecimate += 1
            if waveDecimate >= 4 {
                waveDecimate = 0
                waveRing[waveWriteIdx] = monoOut
                waveWriteIdx = (waveWriteIdx + 1) & 127
            }

            // Lightweight pseudo-filterbank energy analyzer for 28 smooth spectrum bars
            var prevLP: Float = 0
            for b in 0..<bandCount {
                let c = bandCoeffLP[b]
                spectrumStates[b] += (monoOut - spectrumStates[b]) * c
                let bandVal = abs(spectrumStates[b] - prevLP)
                prevLP = spectrumStates[b]
                if bandVal > spectrumAccum[b] {
                    spectrumAccum[b] = bandVal
                }
            }
        }

        let invCount = 1.0 / Float(max(1, frameCount))
        if doStream && streamLock.try() {
            streamWriteFrame = audioStreamFrame
            streamLock.unlock()
        }
        let blockRMSL = sqrtf(sumSqL * invCount)
        let blockRMSR = sqrtf(sumSqR * invCount)

        if meterLock.try() {
            peakL = max(blockPeakL, peakL * 0.86)
            peakR = max(blockPeakR, peakR * 0.86)
            rmsL = blockRMSL * 0.45 + rmsL * 0.55
            rmsR = blockRMSR * 0.45 + rmsR * 0.55
            clipProtected = clippedThisBlock
            for b in 0..<bandCount {
                // Boost upper bands gently so visual spectrum looks balanced like a pro analyzer
                let tilt = 1.0 + Float(b) * 0.14
                let norm = min(1.0, spectrumAccum[b] * 2.8 * tilt)
                spectrumSmoothed[b] = max(norm, spectrumSmoothed[b] * 0.82)
            }
            meterLock.unlock()
        }
    }

    func readMeters() -> AudioMeterSnapshot {
        meterLock.lock()
        var wave = Array(repeating: Float(0), count: 128)
        for i in 0..<128 {
            wave[i] = waveRing[(waveWriteIdx + i) & 127]
        }
        let snap = AudioMeterSnapshot(
            leftPeak: peakL,
            rightPeak: peakR,
            leftRMS: rmsL,
            rightRMS: rmsR,
            gainReductionDB: currentGainReductionDB,
            spectrumBands: spectrumSmoothed,
            waveform: wave,
            isClippingProtected: clipProtected,
            eightDAngleRad: latestEightDAngle,
            eightDActive: latestEightDActive,
            eightDPan: latestEightDPan
        )
        meterLock.unlock()
        return snap
    }
}
