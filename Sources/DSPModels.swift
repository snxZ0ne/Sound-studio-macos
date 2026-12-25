import Foundation

// MARK: - Capture Mode
enum AudioCaptureMode: String, CaseIterable, Identifiable, Codable {
    case spotifyOnly = "Spotify Only"
    case systemAudio = "All System Audio"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .spotifyOnly: return "Taps Spotify audio directly"
        case .systemAudio: return "Spotify, YouTube, Apple Music & all apps"
        }
    }

    var systemImage: String {
        switch self {
        case .spotifyOnly: return "music.note"
        case .systemAudio: return "speaker.wave.3.fill"
        }
    }
}

// MARK: - DSP Parameters (Pure Value Type, Real-Time Safe)
struct DSPParameters: Codable, Equatable {
    // Master & Routing
    var bypassed: Bool = false
    var inputGainDB: Float = 0.0          // -12 to +12 dB
    var masterGainDB: Float = 0.0         // -24 to +6 dB

    // XBass Boost & Harmonic Exciter
    var bassBoostDB: Float = 4.5          // 0 to +14 dB
    var bassWarmth: Float = 0.25          // 0 to 1.0 (soft saturation)

    // 6-Band Equalizer (dB, -12 to +12)
    var eq60Hz: Float = 1.5
    var eq150Hz: Float = 1.0
    var eq400Hz: Float = -0.5
    var eq1kHz: Float = 0.0
    var eq3500Hz: Float = 1.5
    var eq10kHz: Float = 2.0

    // Stereo Echo / Ping-Pong Delay
    var echoEnabled: Bool = true
    var echoTimeMs: Float = 280.0         // 60 to 1200 ms
    var echoFeedback: Float = 0.42        // 0 to 0.88
    var echoMix: Float = 0.28             // 0 to 1.0
    var echoToneHz: Float = 4200.0        // 800 to 12000 Hz (warm analog roll-off)
    var echoPingPong: Bool = true

    // Algorithmic Space Reverb (Freeverb-style)
    var reverbEnabled: Bool = true
    var reverbSize: Float = 0.52          // 0 to 0.95
    var reverbDamping: Float = 0.45       // 0 to 0.95
    var reverbMix: Float = 0.22           // 0 to 1.0

    // Stereo Widener & DSP Dynamics
    var stereoWidth: Float = 1.25         // 0 (mono) to 2.0 (ultra wide)
    var compAmount: Float = 0.35          // 0 to 1.0 (DSP punch / leveling)
    var compMakeupDB: Float = 1.5         // 0 to +12 dB
    var limiterEnabled: Bool = true

    // 8D Spatial Orbiting Audio
    var eightDEnabled: Bool = false
    var eightDSpeedHz: Float = 0.14       // 0.05 to 0.50 Hz (full 360° orbit speed)
    var eightDDepth: Float = 0.90         // 0 to 1.0 (panning & spatial intensity)
    var eightDHeadShadow: Float = 0.65    // 0 to 1.0 (front/back HRTF low-pass occlusion)
    var eightDPattern: Int = 0            // 0 = 360° Clockwise, 1 = 360° Counter-CW, 2 = Pendulum L⇄R

    // v2.0 Liquid Glass New Studio Features
    var exciterAmount: Float = 0.25       // 0 to 1.0 (High-freq Air & Harmonic Sparkle)
    var vocalCutAmount: Float = 0.0       // 0 to 1.0 (Karaoke center vocal reduction >160Hz)
    var nightModeEnabled: Bool = false    // Dynamic leveling + warm low-volume contour
    var monoBassEnabled: Bool = true      // Tight centered sub-bass (<120Hz) for speakers

    // Built-in Demo Beat (test DSP without Spotify playing)
    var demoBeatEnabled: Bool = false

    static let `default` = DSPParameters()

    init(
        bypassed: Bool = false,
        inputGainDB: Float = 0.0,
        masterGainDB: Float = 0.0,
        bassBoostDB: Float = 4.5,
        bassWarmth: Float = 0.25,
        eq60Hz: Float = 1.5,
        eq150Hz: Float = 1.0,
        eq400Hz: Float = -0.5,
        eq1kHz: Float = 0.0,
        eq3500Hz: Float = 1.5,
        eq10kHz: Float = 2.0,
        echoEnabled: Bool = true,
        echoTimeMs: Float = 280.0,
        echoFeedback: Float = 0.42,
        echoMix: Float = 0.28,
        echoToneHz: Float = 4200.0,
        echoPingPong: Bool = true,
        reverbEnabled: Bool = true,
        reverbSize: Float = 0.52,
        reverbDamping: Float = 0.45,
        reverbMix: Float = 0.22,
        stereoWidth: Float = 1.25,
        compAmount: Float = 0.35,
        compMakeupDB: Float = 1.5,
        limiterEnabled: Bool = true,
        eightDEnabled: Bool = false,
        eightDSpeedHz: Float = 0.14,
        eightDDepth: Float = 0.90,
        eightDHeadShadow: Float = 0.65,
        eightDPattern: Int = 0,
        exciterAmount: Float = 0.25,
        vocalCutAmount: Float = 0.0,
        nightModeEnabled: Bool = false,
        monoBassEnabled: Bool = true,
        demoBeatEnabled: Bool = false
    ) {
        self.bypassed = bypassed
        self.inputGainDB = inputGainDB
        self.masterGainDB = masterGainDB
        self.bassBoostDB = bassBoostDB
        self.bassWarmth = bassWarmth
        self.eq60Hz = eq60Hz
        self.eq150Hz = eq150Hz
        self.eq400Hz = eq400Hz
        self.eq1kHz = eq1kHz
        self.eq3500Hz = eq3500Hz
        self.eq10kHz = eq10kHz
        self.echoEnabled = echoEnabled
        self.echoTimeMs = echoTimeMs
        self.echoFeedback = echoFeedback
        self.echoMix = echoMix
        self.echoToneHz = echoToneHz
        self.echoPingPong = echoPingPong
        self.reverbEnabled = reverbEnabled
        self.reverbSize = reverbSize
        self.reverbDamping = reverbDamping
        self.reverbMix = reverbMix
        self.stereoWidth = stereoWidth
        self.compAmount = compAmount
        self.compMakeupDB = compMakeupDB
        self.limiterEnabled = limiterEnabled
        self.eightDEnabled = eightDEnabled
        self.eightDSpeedHz = eightDSpeedHz
        self.eightDDepth = eightDDepth
        self.eightDHeadShadow = eightDHeadShadow
        self.eightDPattern = eightDPattern
        self.exciterAmount = exciterAmount
        self.vocalCutAmount = vocalCutAmount
        self.nightModeEnabled = nightModeEnabled
        self.monoBassEnabled = monoBassEnabled
        self.demoBeatEnabled = demoBeatEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DSPParameters.default
        bypassed = try c.decodeIfPresent(Bool.self, forKey: .bypassed) ?? d.bypassed
        inputGainDB = try c.decodeIfPresent(Float.self, forKey: .inputGainDB) ?? d.inputGainDB
        masterGainDB = try c.decodeIfPresent(Float.self, forKey: .masterGainDB) ?? d.masterGainDB
        bassBoostDB = try c.decodeIfPresent(Float.self, forKey: .bassBoostDB) ?? d.bassBoostDB
        bassWarmth = try c.decodeIfPresent(Float.self, forKey: .bassWarmth) ?? d.bassWarmth
        eq60Hz = try c.decodeIfPresent(Float.self, forKey: .eq60Hz) ?? d.eq60Hz
        eq150Hz = try c.decodeIfPresent(Float.self, forKey: .eq150Hz) ?? d.eq150Hz
        eq400Hz = try c.decodeIfPresent(Float.self, forKey: .eq400Hz) ?? d.eq400Hz
        eq1kHz = try c.decodeIfPresent(Float.self, forKey: .eq1kHz) ?? d.eq1kHz
        eq3500Hz = try c.decodeIfPresent(Float.self, forKey: .eq3500Hz) ?? d.eq3500Hz
        eq10kHz = try c.decodeIfPresent(Float.self, forKey: .eq10kHz) ?? d.eq10kHz
        echoEnabled = try c.decodeIfPresent(Bool.self, forKey: .echoEnabled) ?? d.echoEnabled
        echoTimeMs = try c.decodeIfPresent(Float.self, forKey: .echoTimeMs) ?? d.echoTimeMs
        echoFeedback = try c.decodeIfPresent(Float.self, forKey: .echoFeedback) ?? d.echoFeedback
        echoMix = try c.decodeIfPresent(Float.self, forKey: .echoMix) ?? d.echoMix
        echoToneHz = try c.decodeIfPresent(Float.self, forKey: .echoToneHz) ?? d.echoToneHz
        echoPingPong = try c.decodeIfPresent(Bool.self, forKey: .echoPingPong) ?? d.echoPingPong
        reverbEnabled = try c.decodeIfPresent(Bool.self, forKey: .reverbEnabled) ?? d.reverbEnabled
        reverbSize = try c.decodeIfPresent(Float.self, forKey: .reverbSize) ?? d.reverbSize
        reverbDamping = try c.decodeIfPresent(Float.self, forKey: .reverbDamping) ?? d.reverbDamping
        reverbMix = try c.decodeIfPresent(Float.self, forKey: .reverbMix) ?? d.reverbMix
        stereoWidth = try c.decodeIfPresent(Float.self, forKey: .stereoWidth) ?? d.stereoWidth
        compAmount = try c.decodeIfPresent(Float.self, forKey: .compAmount) ?? d.compAmount
        compMakeupDB = try c.decodeIfPresent(Float.self, forKey: .compMakeupDB) ?? d.compMakeupDB
        limiterEnabled = try c.decodeIfPresent(Bool.self, forKey: .limiterEnabled) ?? d.limiterEnabled
        eightDEnabled = try c.decodeIfPresent(Bool.self, forKey: .eightDEnabled) ?? d.eightDEnabled
        eightDSpeedHz = try c.decodeIfPresent(Float.self, forKey: .eightDSpeedHz) ?? d.eightDSpeedHz
        eightDDepth = try c.decodeIfPresent(Float.self, forKey: .eightDDepth) ?? d.eightDDepth
        eightDHeadShadow = try c.decodeIfPresent(Float.self, forKey: .eightDHeadShadow) ?? d.eightDHeadShadow
        eightDPattern = try c.decodeIfPresent(Int.self, forKey: .eightDPattern) ?? d.eightDPattern
        exciterAmount = try c.decodeIfPresent(Float.self, forKey: .exciterAmount) ?? d.exciterAmount
        vocalCutAmount = try c.decodeIfPresent(Float.self, forKey: .vocalCutAmount) ?? d.vocalCutAmount
        nightModeEnabled = try c.decodeIfPresent(Bool.self, forKey: .nightModeEnabled) ?? d.nightModeEnabled
        monoBassEnabled = try c.decodeIfPresent(Bool.self, forKey: .monoBassEnabled) ?? d.monoBassEnabled
        demoBeatEnabled = try c.decodeIfPresent(Bool.self, forKey: .demoBeatEnabled) ?? d.demoBeatEnabled
    }
}

// MARK: - Presets
struct DSPPreset: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let shortTag: String
    let icon: String
    let accentHex: String
    let params: DSPParameters

    static let builtIn: [DSPPreset] = [
        DSPPreset(
            id: "liquid_lime_studio",
            name: "Liquid Lime",
            shortTag: "v2.0",
            icon: "drop.fill",
            accentHex: "#A3FF12",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.0,
                masterGainDB: 0.0,
                bassBoostDB: 6.5,
                bassWarmth: 0.34,
                eq60Hz: 4.0,
                eq150Hz: 2.0,
                eq400Hz: -1.0,
                eq1kHz: 0.5,
                eq3500Hz: 2.5,
                eq10kHz: 3.5,
                echoEnabled: true,
                echoTimeMs: 220,
                echoFeedback: 0.30,
                echoMix: 0.18,
                echoToneHz: 4800,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.56,
                reverbDamping: 0.40,
                reverbMix: 0.24,
                stereoWidth: 1.48,
                compAmount: 0.45,
                compMakeupDB: 2.0,
                limiterEnabled: true,
                exciterAmount: 0.46,
                vocalCutAmount: 0.0,
                nightModeEnabled: false,
                monoBassEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "karaoke_party",
            name: "Karaoke Mode",
            shortTag: "Sing",
            icon: "music.mic",
            accentHex: "#34F5C5",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.5,
                masterGainDB: 0.5,
                bassBoostDB: 5.0,
                bassWarmth: 0.22,
                eq60Hz: 3.0,
                eq150Hz: 1.5,
                eq400Hz: -1.0,
                eq1kHz: -2.0,
                eq3500Hz: 1.5,
                eq10kHz: 2.5,
                echoEnabled: true,
                echoTimeMs: 310,
                echoFeedback: 0.36,
                echoMix: 0.22,
                echoToneHz: 4200,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.68,
                reverbDamping: 0.42,
                reverbMix: 0.30,
                stereoWidth: 1.55,
                compAmount: 0.42,
                compMakeupDB: 2.0,
                limiterEnabled: true,
                exciterAmount: 0.25,
                vocalCutAmount: 0.92,
                nightModeEnabled: false,
                monoBassEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "bass_extreme",
            name: "Bass Extreme",
            shortTag: "XBass",
            icon: "speaker.wave.3.fill",
            accentHex: "#FF2D4B",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.0,
                masterGainDB: 0.0,
                bassBoostDB: 9.5,
                bassWarmth: 0.48,
                eq60Hz: 5.5,
                eq150Hz: 3.5,
                eq400Hz: -1.5,
                eq1kHz: -0.5,
                eq3500Hz: 2.0,
                eq10kHz: 3.0,
                echoEnabled: true,
                echoTimeMs: 140,
                echoFeedback: 0.22,
                echoMix: 0.14,
                echoToneHz: 3600,
                echoPingPong: false,
                reverbEnabled: true,
                reverbSize: 0.35,
                reverbDamping: 0.55,
                reverbMix: 0.14,
                stereoWidth: 1.35,
                compAmount: 0.55,
                compMakeupDB: 2.5,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "concert_echo_hall",
            name: "Concert Echo Hall",
            shortTag: "Echo+",
            icon: "waveform.path.ecg",
            accentHex: "#00D4FF",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: -1.0,
                masterGainDB: 0.0,
                bassBoostDB: 4.5,
                bassWarmth: 0.25,
                eq60Hz: 2.5,
                eq150Hz: 1.5,
                eq400Hz: -1.0,
                eq1kHz: 0.5,
                eq3500Hz: 2.5,
                eq10kHz: 3.5,
                echoEnabled: true,
                echoTimeMs: 420,
                echoFeedback: 0.54,
                echoMix: 0.42,
                echoToneHz: 3400,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.80,
                reverbDamping: 0.38,
                reverbMix: 0.42,
                stereoWidth: 1.60,
                compAmount: 0.40,
                compMakeupDB: 1.5,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "night_vibe_echo",
            name: "Night Vibe / Lo-Fi",
            shortTag: "Chill",
            icon: "moon.stars.fill",
            accentHex: "#A855F7",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: -1.5,
                masterGainDB: 0.0,
                bassBoostDB: 6.0,
                bassWarmth: 0.55,
                eq60Hz: 4.0,
                eq150Hz: 2.5,
                eq400Hz: 0.5,
                eq1kHz: -1.0,
                eq3500Hz: -2.5,
                eq10kHz: -3.5,
                echoEnabled: true,
                echoTimeMs: 560,
                echoFeedback: 0.58,
                echoMix: 0.46,
                echoToneHz: 1850,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.86,
                reverbDamping: 0.68,
                reverbMix: 0.48,
                stereoWidth: 1.45,
                compAmount: 0.35,
                compMakeupDB: 1.5,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "club_party_dsp",
            name: "Party / DJ Punch",
            shortTag: "Club",
            icon: "flame.fill",
            accentHex: "#FF8A00",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.5,
                masterGainDB: 0.5,
                bassBoostDB: 8.5,
                bassWarmth: 0.42,
                eq60Hz: 5.0,
                eq150Hz: 3.0,
                eq400Hz: -2.0,
                eq1kHz: 0.0,
                eq3500Hz: 3.0,
                eq10kHz: 4.0,
                echoEnabled: true,
                echoTimeMs: 240,
                echoFeedback: 0.34,
                echoMix: 0.22,
                echoToneHz: 4800,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.48,
                reverbDamping: 0.45,
                reverbMix: 0.20,
                stereoWidth: 1.50,
                compAmount: 0.72,
                compMakeupDB: 3.5,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "vocal_crystal",
            name: "Vocal Crystal",
            shortTag: "Clear",
            icon: "mic.fill",
            accentHex: "#10B981",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.0,
                masterGainDB: 0.0,
                bassBoostDB: 2.0,
                bassWarmth: 0.12,
                eq60Hz: 0.0,
                eq150Hz: -0.5,
                eq400Hz: -1.5,
                eq1kHz: 2.5,
                eq3500Hz: 4.0,
                eq10kHz: 2.5,
                echoEnabled: true,
                echoTimeMs: 115,
                echoFeedback: 0.18,
                echoMix: 0.12,
                echoToneHz: 5600,
                echoPingPong: false,
                reverbEnabled: true,
                reverbSize: 0.40,
                reverbDamping: 0.42,
                reverbMix: 0.18,
                stereoWidth: 1.15,
                compAmount: 0.45,
                compMakeupDB: 1.8,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "eight_d_orbit",
            name: "8D Audio Orbit",
            shortTag: "8D",
            icon: "arrow.triangle.2.circlepath.circle.fill",
            accentHex: "#EC4899",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: -0.5,
                masterGainDB: 0.0,
                bassBoostDB: 5.5,
                bassWarmth: 0.28,
                eq60Hz: 3.5,
                eq150Hz: 2.0,
                eq400Hz: -1.0,
                eq1kHz: 0.0,
                eq3500Hz: 2.5,
                eq10kHz: 4.0,
                echoEnabled: true,
                echoTimeMs: 320,
                echoFeedback: 0.40,
                echoMix: 0.24,
                echoToneHz: 4500,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.78,
                reverbDamping: 0.42,
                reverbMix: 0.36,
                stereoWidth: 1.55,
                compAmount: 0.35,
                compMakeupDB: 1.5,
                limiterEnabled: true,
                eightDEnabled: true,
                eightDSpeedHz: 0.14,
                eightDDepth: 0.92,
                eightDHeadShadow: 0.72,
                eightDPattern: 0,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "surround_3d",
            name: "3D Spatial Stage",
            shortTag: "3D",
            icon: "cube.transparent.fill",
            accentHex: "#38BDF8",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: -0.5,
                masterGainDB: 0.0,
                bassBoostDB: 5.0,
                bassWarmth: 0.25,
                eq60Hz: 3.0,
                eq150Hz: 1.5,
                eq400Hz: -1.0,
                eq1kHz: 0.5,
                eq3500Hz: 2.5,
                eq10kHz: 4.5,
                echoEnabled: true,
                echoTimeMs: 185,
                echoFeedback: 0.36,
                echoMix: 0.26,
                echoToneHz: 6200,
                echoPingPong: true,
                reverbEnabled: true,
                reverbSize: 0.68,
                reverbDamping: 0.32,
                reverbMix: 0.30,
                stereoWidth: 1.92,
                compAmount: 0.38,
                compMakeupDB: 1.5,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        ),
        DSPPreset(
            id: "flat_pure",
            name: "Flat / Pure",
            shortTag: "Flat",
            icon: "minus.circle.fill",
            accentHex: "#94A3B8",
            params: DSPParameters(
                bypassed: false,
                inputGainDB: 0.0,
                masterGainDB: 0.0,
                bassBoostDB: 0.0,
                bassWarmth: 0.0,
                eq60Hz: 0.0,
                eq150Hz: 0.0,
                eq400Hz: 0.0,
                eq1kHz: 0.0,
                eq3500Hz: 0.0,
                eq10kHz: 0.0,
                echoEnabled: false,
                echoTimeMs: 250,
                echoFeedback: 0.35,
                echoMix: 0.0,
                echoToneHz: 5000,
                echoPingPong: false,
                reverbEnabled: false,
                reverbSize: 0.45,
                reverbDamping: 0.5,
                reverbMix: 0.0,
                stereoWidth: 1.0,
                compAmount: 0.0,
                compMakeupDB: 0.0,
                limiterEnabled: true,
                demoBeatEnabled: false
            )
        )
    ]
}

// MARK: - Device & Media Models
struct AudioOutputDevice: Identifiable, Equatable, Hashable {
    let id: UInt32 // AudioObjectID
    let uid: String
    let name: String
    let isBluetooth: Bool
    let isBoat: Bool
    let sampleRate: Double
    let outputChannels: Int
}

struct BluetoothDeviceInfo: Identifiable, Equatable {
    let id: String // MAC address
    let name: String
    let isConnected: Bool
    let isBoat: Bool
    let isAudioLike: Bool
    let batteryHint: String?
}

struct SpotifyTrackInfo: Equatable {
    var isRunning: Bool = false
    var isPlaying: Bool = false
    var title: String = "Nothing Playing"
    var artist: String = "Open Spotify to start"
    var album: String = ""
    var duration: Double = 0
    var position: Double = 0
    var volume: Double = 80
    var isShuffling: Bool = false
    var isRepeating: Bool = false
}

enum BoatBrandMatcher {
    private static let boatKeywords = [
        "boat", "stone", "rockerz", "airdopes", "partypal", "aavante", "immortal", "nirvana", "blitz"
    ]
    private static let audioKeywords = [
        "speaker", "audio", "headphone", "earbud", "buds", "pod", "soundbar", "bar", "jbl", "sony", "bose", "marshall"
    ]

    static func isBoat(_ name: String) -> Bool {
        let lower = name.lowercased()
        return boatKeywords.contains { lower.contains($0) }
    }

    static func isAudioLike(_ name: String) -> Bool {
        let lower = name.lowercased()
        return isBoat(name) || audioKeywords.contains { lower.contains($0) }
    }
}

// MARK: - Visualizer Snapshot
struct AudioMeterSnapshot {
    var leftPeak: Float = 0
    var rightPeak: Float = 0
    var leftRMS: Float = 0
    var rightRMS: Float = 0
    var gainReductionDB: Float = 0
    var spectrumBands: [Float] = Array(repeating: 0, count: 28)
    var waveform: [Float] = Array(repeating: 0, count: 128)
    var isClippingProtected: Bool = false
    var eightDAngleRad: Float = 0
    var eightDActive: Bool = false
    var eightDPan: Float = 0 // -1 (left) to +1 (right)
}
