import Foundation
import SwiftUI
import AppKit
import Combine

// Dedicated high-frequency meter store so ONLY the visualizer & 8D radar redraw (not the whole UI!)
@MainActor
final class MeterStore: ObservableObject {
    @Published var snapshot: AudioMeterSnapshot = AudioMeterSnapshot()
}

@MainActor
final class AppState: ObservableObject {
    // Core Subsystems
    let dspEngine = DSPEngine()
    let meterStore = MeterStore()
    private lazy var audioManager = CoreAudioManager(dspEngine: dspEngine)
    private lazy var mobileServer = MobileBridgeServer(dspEngine: dspEngine)
    private let bluetooth = BluetoothController()
    private let spotify = SpotifyController()

    // DSP State
    @Published var params: DSPParameters = .default {
        didSet {
            dspEngine.updateParameters(params)
            if oldValue != params {
                schedulePersistParams()
            }
        }
    }
    @Published var activePresetID: String = "liquid_lime_studio"
    @Published var customPresets: [DSPPreset] = []
    @Published var showSavePresetField: Bool = false
    @Published var newPresetName: String = ""
    @Published var captureMode: AudioCaptureMode = .spotifyOnly
    @Published var glassTransparency: Double = 0.72 // 0.35 (frosted) to 1.0 (ultra-clear Liquid Glass)
    @Published var showGlassPopover: Bool = false

    // v2.2 iPhone 15 Pro Remote (Local Wi-Fi + Tailscale 5G Anywhere!)
    @Published var isMobileServerRunning: Bool = false
    @Published var mobileURL: String = ""
    @Published var mobileWiFiURL: String = ""
    @Published var mobileTailscaleURL: String? = nil
    @Published var preferTailscaleURL: Bool = true
    @Published var isTailscaleInstalled: Bool = MobileBridgeServer.isTailscaleInstalled()
    @Published var mobileListenerCount: Int = 0
    @Published var showIPhonePopover: Bool = false

    // Engine Status
    @Published var isEngineRunning: Bool = false
    @Published var isDemoOnlyRunning: Bool = false
    @Published var statusText: String = "Ready — Connect Bluetooth speaker & hit Start DSP"
    @Published var errorMessage: String?
    @Published var showPermissionHelp: Bool = false
    @Published var isSpotifyAudioActive: Bool = false

    // Devices
    @Published var outputDevices: [AudioOutputDevice] = []
    @Published var selectedOutputUID: String = ""
    @Published var speakerVolume: Double = 0.75
    @Published var speakerMuted: Bool = false
    @Published var bluetoothDevices: [BluetoothDeviceInfo] = []
    @Published var bluetoothBusyAddress: String?
    @Published var bluetoothToast: String?

    // Spotify
    @Published var spotifyTrack: SpotifyTrackInfo = SpotifyTrackInfo()
    @Published var isSeekingSpotify: Bool = false
    @Published var seekDraftSeconds: Double = 0

    private var spotifyTimer: Timer?
    private var deviceTimer: Timer?
    private var meterTimer: Timer?
    private var persistWorkItem: DispatchWorkItem?
    private let paramsStorageKey = "com.soundstudio.lastParams.v1"
    private let customPresetsStorageKey = "com.soundstudio.customPresets.v1"

    init() {
        loadCustomPresets()
        loadSavedParams()
        dspEngine.updateParameters(params)
        setupMobileServerCallbacks()
        refreshDevices()
        refreshSpotify()
        startTimers()
    }

    var selectedOutputDevice: AudioOutputDevice? {
        outputDevices.first { $0.uid == selectedOutputUID } ?? outputDevices.first
    }

    var primaryBoatBTDevice: BluetoothDeviceInfo? {
        bluetoothDevices.first { $0.isBoat } ?? bluetoothDevices.first { $0.isAudioLike && $0.isConnected } ?? bluetoothDevices.first { $0.isAudioLike }
    }

    // MARK: - Timers
    private func startTimers() {
        // 24 FPS isolated updates — silky visualizer with near-zero CPU/GPU overhead
        meterTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                // Skip publishing when engine is stopped and meters are silent
                if !self.isEngineRunning && self.meterStore.snapshot.leftPeak < 0.001 && self.meterStore.snapshot.rightPeak < 0.001 {
                    return
                }
                self.meterStore.snapshot = self.dspEngine.readMeters()
            }
        }

        spotifyTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshSpotify()
            }
        }

        deviceTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDevices()
            }
        }
    }

    func shutdown() {
        meterTimer?.invalidate()
        spotifyTimer?.invalidate()
        deviceTimer?.invalidate()
        persistWorkItem?.cancel()
        persistParamsNow()
        mobileServer.stop()
        audioManager.stopEngine()
        isEngineRunning = false
        isDemoOnlyRunning = false
    }

    // MARK: - iPhone 15 Pro Wi-Fi Remote & Live Audio Stream
    private func setupMobileServerCallbacks() {
        mobileServer.onGetStateJSON = { [weak self] in
            guard let self else { return [:] }
            return self.mobileStateJSON()
        }
        mobileServer.onCommand = { [weak self] cmd in
            self?.handleMobileCommand(cmd)
        }
        mobileServer.onListenerCountChanged = { [weak self] count in
            self?.mobileListenerCount = count
        }
    }

    func refreshNetworkEndpoints() {
        isTailscaleInstalled = MobileBridgeServer.isTailscaleInstalled()
        mobileWiFiURL = mobileServer.wifiURLString
        mobileTailscaleURL = mobileServer.tailscaleURLString
        if isMobileServerRunning {
            if preferTailscaleURL, let ts = mobileTailscaleURL {
                mobileURL = ts
            } else {
                mobileURL = mobileWiFiURL
            }
        }
    }

    func setMobileNetworkMode(useTailscale: Bool) {
        preferTailscaleURL = useTailscale
        refreshNetworkEndpoints()
    }

    func openTailscaleDownload() {
        if let url = URL(string: "https://tailscale.com/download/mac") {
            NSWorkspace.shared.open(url)
        }
    }

    func toggleMobileServer() {
        if isMobileServerRunning {
            mobileServer.stop()
            isMobileServerRunning = false
            mobileURL = ""
            mobileListenerCount = 0
        } else {
            mobileServer.start(preferredPort: 8765) { [weak self] ok, info in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if ok {
                        self.isMobileServerRunning = true
                        self.refreshNetworkEndpoints()
                        if self.mobileURL.isEmpty { self.mobileURL = info }
                        let mode = self.mobileTailscaleURL != nil ? "Tailscale 5G" : "Wi-Fi"
                        self.statusText = "iPhone Remote (\(mode)) → \(self.mobileURL)"
                    } else {
                        self.isMobileServerRunning = false
                        self.errorMessage = info
                    }
                }
            }
        }
    }

    func copyMobileURL() {
        guard !mobileURL.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(mobileURL, forType: .string)
        bluetoothToast = "Copied iPhone link!"
        clearToastLater()
    }

    private func mobileStateJSON() -> [String: Any] {
        let allPresets = (DSPPreset.builtIn + customPresets).map { ["id": $0.id, "name": $0.name] }
        return [
            "isEngineRunning": isEngineRunning,
            "activePresetID": activePresetID,
            "trackTitle": spotifyTrack.title,
            "trackArtist": spotifyTrack.artist,
            "isPlaying": spotifyTrack.isPlaying,
            "speakerVolume": speakerVolume,
            "speakerMuted": speakerMuted,
            "bypassed": params.bypassed,
            "demoBeatEnabled": params.demoBeatEnabled,
            "eightDEnabled": params.eightDEnabled,
            "eightDSpeedHz": params.eightDSpeedHz,
            "eightDDepth": params.eightDDepth,
            "bassBoostDB": params.bassBoostDB,
            "echoMix": params.echoMix,
            "echoTimeMs": params.echoTimeMs,
            "reverbMix": params.reverbMix,
            "exciterAmount": params.exciterAmount,
            "vocalCutAmount": params.vocalCutAmount,
            "stereoWidth": params.stereoWidth,
            "nightModeEnabled": params.nightModeEnabled,
            "monoBassEnabled": params.monoBassEnabled,
            "presets": allPresets
        ]
    }

    private func handleMobileCommand(_ cmd: [String: Any]) {
        guard let action = cmd["action"] as? String else { return }
        switch action {
        case "spotifyPlayPause": spotifyPlayPause()
        case "spotifyNext": spotifyNext()
        case "spotifyPrev": spotifyPrev()
        case "toggle8D": toggle8D()
        case "toggleKaraoke": toggleKaraoke()
        case "toggleNight": toggleNightMode()
        case "toggleBypass": toggleBypass()
        case "toggleDemoBeat": toggleDemoBeat()
        case "speakerMute": toggleSpeakerMute()
        case "applyPreset":
            if let id = cmd["id"] as? String,
               let preset = (DSPPreset.builtIn + customPresets).first(where: { $0.id == id }) {
                applyPreset(preset)
            }
        case "setParam":
            guard let key = cmd["key"] as? String,
                  let num = cmd["value"] as? NSNumber else { return }
            let val = num.floatValue
            switch key {
            case "bassBoostDB": params.bassBoostDB = max(0, min(14, val))
            case "echoMix": params.echoMix = max(0, min(1, val)); params.echoEnabled = val > 0.01
            case "echoTimeMs": params.echoTimeMs = max(60, min(1200, val))
            case "reverbMix": params.reverbMix = max(0, min(1, val)); params.reverbEnabled = val > 0.01
            case "eightDSpeedHz": params.eightDSpeedHz = max(0.05, min(0.5, val))
            case "eightDDepth": params.eightDDepth = max(0, min(1, val))
            case "exciterAmount": params.exciterAmount = max(0, min(1, val))
            case "vocalCutAmount": params.vocalCutAmount = max(0, min(1, val))
            case "stereoWidth": params.stereoWidth = max(0, min(2, val))
            case "speakerVolume": updateSpeakerVolume(num.doubleValue)
            default: break
            }
            if key != "speakerVolume" { activePresetID = "custom" }
        default: break
        }
    }

    // MARK: - Refresh Devices & Spotify
    func refreshDevices() {
        let outputs = audioManager.listOutputDevices()
        outputDevices = outputs

        // Auto-select boAt speaker if available, else current default output
        if selectedOutputUID.isEmpty || !outputs.contains(where: { $0.uid == selectedOutputUID }) {
            if let boatOut = outputs.first(where: { $0.isBoat }) {
                selectedOutputUID = boatOut.uid
            } else {
                let defID = audioManager.defaultOutputDeviceID()
                selectedOutputUID = outputs.first(where: { $0.id == defID })?.uid ?? outputs.first?.uid ?? ""
            }
        }

        if let dev = selectedOutputDevice {
            speakerVolume = Double(audioManager.getDeviceVolume(deviceID: dev.id))
            speakerMuted = audioManager.getDeviceMute(deviceID: dev.id)
        }

        bluetoothDevices = bluetooth.fetchPairedDevices()
        _ = audioManager.scanAudioProcesses()
        isSpotifyAudioActive = audioManager.isSpotifyProcessDetected
        refreshNetworkEndpoints()
    }

    func refreshSpotify() {
        spotify.fetchState { [weak self] info in
            guard let self else { return }
            self.spotifyTrack = info
            if !self.isSeekingSpotify {
                self.seekDraftSeconds = info.position
            }
        }
    }

    // MARK: - DSP Engine Controls
    func toggleEngine() {
        if isEngineRunning && !isDemoOnlyRunning {
            stopEngine()
        } else {
            startDSP(outputOnlyDemo: false)
        }
    }

    func startDSP(outputOnlyDemo: Bool) {
        errorMessage = nil
        showPermissionHelp = false

        guard let outDev = selectedOutputDevice else {
            errorMessage = "Koi output speaker nahi mila. Bluetooth speaker connect karo."
            return
        }

        if outputOnlyDemo {
            params.demoBeatEnabled = true
        }

        let result = audioManager.startEngine(
            outputDevice: outDev,
            captureMode: captureMode,
            outputOnlyDemo: outputOnlyDemo
        )

        switch result {
        case .success(let message):
            isEngineRunning = true
            isDemoOnlyRunning = outputOnlyDemo
            statusText = message
        case .failure(let err):
            isEngineRunning = false
            isDemoOnlyRunning = false
            errorMessage = err.localizedDescription
            statusText = "Engine paused — check setup"
            if err.localizedDescription.lowercased().contains("privacy") || err.localizedDescription.lowercased().contains("permission") || err.code != 1001 {
                showPermissionHelp = true
            }
        }
    }

    func stopEngine() {
        audioManager.stopEngine()
        isEngineRunning = false
        isDemoOnlyRunning = false
        params.demoBeatEnabled = false
        statusText = "Stopped — Original Spotify audio restored"
    }

    func toggleDemoBeat() {
        let next = !params.demoBeatEnabled
        params.demoBeatEnabled = next
        if next && !isEngineRunning {
            // Instantly play demo beat directly to speaker without needing Spotify or tap permission!
            startDSP(outputOnlyDemo: true)
        } else if !next && isDemoOnlyRunning {
            stopEngine()
        }
    }

    func selectOutputDevice(_ device: AudioOutputDevice) {
        selectedOutputUID = device.uid
        speakerVolume = Double(audioManager.getDeviceVolume(deviceID: device.id))
        speakerMuted = audioManager.getDeviceMute(deviceID: device.id)
        if isEngineRunning {
            startDSP(outputOnlyDemo: isDemoOnlyRunning)
        }
    }

    func setAsSystemDefaultOutput(_ device: AudioOutputDevice) {
        audioManager.setDefaultOutputDevice(deviceID: device.id)
        bluetoothToast = "\(device.name) set as Mac default speaker"
        clearToastLater()
    }

    func switchCaptureMode(_ mode: AudioCaptureMode) {
        guard captureMode != mode else { return }
        captureMode = mode
        if isEngineRunning && !isDemoOnlyRunning {
            startDSP(outputOnlyDemo: false)
        }
    }

    func applyPreset(_ preset: DSPPreset) {
        let keepDemo = params.demoBeatEnabled
        var next = preset.params
        next.demoBeatEnabled = keepDemo
        next.bypassed = false
        params = next
        activePresetID = preset.id
    }

    func toggleBypass() {
        params.bypassed.toggle()
    }

    func toggle8D() {
        params.eightDEnabled.toggle()
        if params.eightDEnabled && params.reverbMix < 0.18 {
            params.reverbEnabled = true
            params.reverbMix = 0.28
            params.reverbSize = max(params.reverbSize, 0.65)
        }
        activePresetID = "custom"
    }

    func toggleKaraoke() {
        if params.vocalCutAmount > 0.5 {
            params.vocalCutAmount = 0.0
        } else {
            params.vocalCutAmount = 0.90
            if params.echoMix < 0.15 {
                params.echoEnabled = true
                params.echoMix = 0.20
            }
        }
        activePresetID = "custom"
    }

    func toggleNightMode() {
        params.nightModeEnabled.toggle()
        activePresetID = "custom"
    }

    func toggleMonoBass() {
        params.monoBassEnabled.toggle()
        activePresetID = "custom"
    }

    func saveCustomPreset(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var copy = params
        copy.demoBeatEnabled = false
        copy.bypassed = false
        let newPreset = DSPPreset(
            id: "custom_\(UUID().uuidString.prefix(8))",
            name: trimmed,
            shortTag: "My DSP",
            icon: "star.fill",
            accentHex: "#F59E0B",
            params: copy
        )
        customPresets.append(newPreset)
        activePresetID = newPreset.id
        persistCustomPresets()
        bluetoothToast = "Saved preset: \(trimmed)"
        clearToastLater()
    }

    func deleteCustomPreset(_ preset: DSPPreset) {
        customPresets.removeAll { $0.id == preset.id }
        if activePresetID == preset.id {
            activePresetID = "custom"
        }
        persistCustomPresets()
    }

    func spotifyToggleShuffle() {
        spotifyTrack.isShuffling.toggle()
        spotify.toggleShuffle(spotifyTrack.isShuffling)
    }

    func spotifyToggleRepeat() {
        spotifyTrack.isRepeating.toggle()
        spotify.toggleRepeat(spotifyTrack.isRepeating)
    }

    // MARK: - Speaker Volume & Mute
    func updateSpeakerVolume(_ value: Double) {
        speakerVolume = value
        if let dev = selectedOutputDevice {
            audioManager.setDeviceVolume(deviceID: dev.id, volume: Float(value))
            if value > 0.01 && speakerMuted {
                speakerMuted = false
                audioManager.setDeviceMute(deviceID: dev.id, muted: false)
            }
        }
    }

    func toggleSpeakerMute() {
        speakerMuted.toggle()
        if let dev = selectedOutputDevice {
            audioManager.setDeviceMute(deviceID: dev.id, muted: speakerMuted)
        }
    }

    // MARK: - Bluetooth Actions
    func connectBluetooth(_ dev: BluetoothDeviceInfo) {
        bluetoothBusyAddress = dev.id
        bluetooth.connect(address: dev.id) { [weak self] _, message in
            guard let self else { return }
            self.bluetoothBusyAddress = nil
            self.bluetoothToast = message
            self.clearToastLater()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                self.refreshDevices()
            }
        }
    }

    func disconnectBluetooth(_ dev: BluetoothDeviceInfo) {
        bluetoothBusyAddress = dev.id
        bluetooth.disconnect(address: dev.id) { [weak self] _, message in
            guard let self else { return }
            self.bluetoothBusyAddress = nil
            self.bluetoothToast = message
            self.clearToastLater()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self.refreshDevices()
            }
        }
    }

    // MARK: - Spotify Controls
    func spotifyPlayPause() {
        spotify.playPause()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refreshSpotify()
        }
    }

    func spotifyNext() {
        spotify.nextTrack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshSpotify()
        }
    }

    func spotifyPrev() {
        spotify.previousTrack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshSpotify()
        }
    }

    func spotifySetVolume(_ vol: Double) {
        spotifyTrack.volume = vol
        spotify.setVolume(vol)
    }

    func spotifyCommitSeek() {
        spotify.seek(to: seekDraftSeconds)
        isSeekingSpotify = false
    }

    func spotifyOpenApp() {
        spotify.openOrFocusSpotify()
    }

    func openSystemAudioPermissions() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    private func clearToastLater() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
            self?.bluetoothToast = nil
        }
    }

    // MARK: - Persistence (debounced so dragging knobs stays silky 60 FPS)
    private func schedulePersistParams() {
        persistWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.persistParamsNow()
        }
        persistWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func persistParamsNow() {
        var copy = params
        copy.demoBeatEnabled = false
        if let data = try? JSONEncoder().encode(copy) {
            UserDefaults.standard.set(data, forKey: paramsStorageKey)
        }
    }

    private func persistCustomPresets() {
        if let data = try? JSONEncoder().encode(customPresets) {
            UserDefaults.standard.set(data, forKey: customPresetsStorageKey)
        }
    }

    private func loadCustomPresets() {
        if let data = UserDefaults.standard.data(forKey: customPresetsStorageKey),
           let decoded = try? JSONDecoder().decode([DSPPreset].self, from: data) {
            customPresets = decoded
        }
    }

    private func loadSavedParams() {
        let allPresets = DSPPreset.builtIn + customPresets
        if let data = UserDefaults.standard.data(forKey: paramsStorageKey),
           let decoded = try? JSONDecoder().decode(DSPParameters.self, from: data) {
            params = decoded
            if let matched = allPresets.first(where: { $0.params == decoded }) {
                activePresetID = matched.id
            } else {
                activePresetID = "custom"
            }
        } else {
            params = DSPPreset.builtIn[0].params
            activePresetID = DSPPreset.builtIn[0].id
        }
    }
}
