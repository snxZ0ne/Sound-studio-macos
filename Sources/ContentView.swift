import SwiftUI

// MARK: - Theme Palette
private enum StudioTheme {
    static let bgDeep = Color(red: 0.045, green: 0.052, blue: 0.075)
    static let bgPanel = Color(red: 0.082, green: 0.094, blue: 0.130)
    static let bgCard = Color(red: 0.105, green: 0.120, blue: 0.165)
    static let stroke = Color.white.opacity(0.08)
    static let strokeBright = Color.white.opacity(0.16)
    static let boatRed = Color(red: 1.0, green: 0.18, blue: 0.30)
    static let cyan = Color(red: 0.08, green: 0.84, blue: 1.0)
    static let violet = Color(red: 0.66, green: 0.34, blue: 0.98)
    static let emerald = Color(red: 0.12, green: 0.86, blue: 0.56)
    static let amber = Color(red: 1.0, green: 0.60, blue: 0.12)
    static let pink = Color(red: 0.96, green: 0.28, blue: 0.62)
    static let textMuted = Color.white.opacity(0.58)
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Root Studio View
struct ContentView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            // Atmospheric background
            LinearGradient(
                colors: [StudioTheme.bgDeep, Color(red: 0.06, green: 0.055, blue: 0.098), StudioTheme.bgDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Subtle corner glows
            Circle()
                .fill(StudioTheme.boatRed.opacity(0.11))
                .frame(width: 440, height: 440)
                .blur(radius: 120)
                .offset(x: -440, y: -300)
            Circle()
                .fill(StudioTheme.cyan.opacity(0.09))
                .frame(width: 460, height: 460)
                .blur(radius: 130)
                .offset(x: 420, y: 260)

            VStack(spacing: 0) {
                TopHeaderBar()
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 12)

                if let err = app.errorMessage {
                    ErrorBannerView(message: err, showPermissionButton: app.showPermissionHelp)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                }

                Divider().overlay(Color.white.opacity(0.07))

                HStack(spacing: 14) {
                    // Left Sidebar: boAt Bluetooth + Spotify + Source + Presets
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            BoatSpeakerControlCard()
                            SpotifyControlCard()
                            AudioSourceCard()
                            PresetsGridCard()
                        }
                        .padding(.vertical, 14)
                    }
                    .frame(width: 318)

                    // Right Main Rack: Live Visualizer + Echo/Reverb + XBass/EQ + Dynamics
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            VisualizerDeck()
                            EightDModuleCard()
                            HStack(alignment: .top, spacing: 12) {
                                EchoModuleCard()
                                ReverbModuleCard()
                            }
                            HStack(alignment: .top, spacing: 12) {
                                GraphicEQAndXBassCard()
                                DynamicsAndStageCard()
                            }
                        }
                        .padding(.vertical, 14)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1120, minHeight: 740)
    }
}

// MARK: - Top Header Bar
private struct TopHeaderBar: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 14) {
            // Brand Logo
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [StudioTheme.boatRed, Color(red: 0.72, green: 0.06, blue: 0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 40)
                        .shadow(color: StudioTheme.boatRed.opacity(0.45), radius: 10, y: 2)
                    Image(systemName: "hifispeaker.2.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("SOUND")
                            .font(.system(size: 19, weight: .black, design: .rounded))
                            .foregroundColor(StudioTheme.boatRed)
                        Text("STUDIO")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .tracking(1.4)
                    }
                    Text(app.statusText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(StudioTheme.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Live State Badge
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)
                    .shadow(color: statusDotColor.opacity(0.9), radius: 5)
                Text(statusBadgeText)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.92))
                    .tracking(0.8)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().stroke(statusDotColor.opacity(0.35), lineWidth: 1))

            // Quick 8D Orbit Toggle
            Button {
                app.toggle8D()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    Text(app.params.eightDEnabled ? "8D ON" : "8D")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(app.params.eightDEnabled ? StudioTheme.pink : .white.opacity(0.84))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9).fill(app.params.eightDEnabled ? StudioTheme.pink.opacity(0.20) : Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(app.params.eightDEnabled ? StudioTheme.pink.opacity(0.65) : StudioTheme.stroke, lineWidth: 1))
                .shadow(color: app.params.eightDEnabled ? StudioTheme.pink.opacity(0.35) : .clear, radius: 8)
            }
            .buttonStyle(.plain)
            .help("Toggle 360° 8D orbiting spatial audio")

            // Test Beat Toggle
            Button {
                app.toggleDemoBeat()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: app.params.demoBeatEnabled ? "stop.circle.fill" : "waveform.circle.fill")
                    Text(app.params.demoBeatEnabled ? "Stop Beat" : "Test Beat")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(app.params.demoBeatEnabled ? StudioTheme.amber : .white.opacity(0.88))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9).fill(app.params.demoBeatEnabled ? StudioTheme.amber.opacity(0.18) : Color.white.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(app.params.demoBeatEnabled ? StudioTheme.amber.opacity(0.55) : StudioTheme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Play a built-in bass & chord groove to test Echo, Reverb, and DSP immediately")

            // Bypass A/B Toggle
            Button {
                app.toggleBypass()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: app.params.bypassed ? "ear.trianglebadge.exclamationmark" : "sparkles")
                    Text(app.params.bypassed ? "BYPASSED" : "DSP ON")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(app.params.bypassed ? StudioTheme.amber : StudioTheme.cyan)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9).fill(app.params.bypassed ? StudioTheme.amber.opacity(0.15) : StudioTheme.cyan.opacity(0.14)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(app.params.bypassed ? StudioTheme.amber.opacity(0.5) : StudioTheme.cyan.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("Compare raw sound vs Echo & DSP sound")

            // Big Start / Stop DSP Button
            Button {
                app.toggleEngine()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: (app.isEngineRunning && !app.isDemoOnlyRunning) ? "power" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text((app.isEngineRunning && !app.isDemoOnlyRunning) ? "Stop DSP" : "Start Spotify DSP")
                        .font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(
                    LinearGradient(
                        colors: (app.isEngineRunning && !app.isDemoOnlyRunning)
                            ? [StudioTheme.boatRed, Color(red: 0.78, green: 0.08, blue: 0.22)]
                            : [StudioTheme.emerald, Color(red: 0.05, green: 0.62, blue: 0.45)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: ((app.isEngineRunning && !app.isDemoOnlyRunning) ? StudioTheme.boatRed : StudioTheme.emerald).opacity(0.35), radius: 10, y: 2)
            }
            .buttonStyle(.plain)
        }
    }

    private var statusDotColor: Color {
        if app.isEngineRunning && !app.isDemoOnlyRunning {
            return app.params.bypassed ? StudioTheme.amber : StudioTheme.emerald
        } else if app.isDemoOnlyRunning {
            return StudioTheme.amber
        }
        return Color.gray
    }

    private var statusBadgeText: String {
        if app.isEngineRunning && !app.isDemoOnlyRunning {
            return app.params.bypassed ? "DRY BYPASS" : "LIVE DSP ACTIVE"
        } else if app.isDemoOnlyRunning {
            return "DEMO BEAT"
        }
        return "STANDBY"
    }
}

// MARK: - Error / Permission Banner
private struct ErrorBannerView: View {
    @EnvironmentObject var app: AppState
    let message: String
    let showPermissionButton: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(StudioTheme.amber)
            Text(message)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(2)
            Spacer()
            if showPermissionButton {
                Button("Open Settings") {
                    app.openSystemAudioPermissions()
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(StudioTheme.amber))
                .buttonStyle(.plain)
            }
            Button {
                app.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10).fill(StudioTheme.amber.opacity(0.14)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(StudioTheme.amber.opacity(0.45), lineWidth: 1))
    }
}

// MARK: - Reusable Studio Card Container
private struct StudioCard<Content: View>: View {
    let title: String
    let icon: String
    var accent: Color = StudioTheme.cyan
    var trailing: AnyView? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(accent)
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundColor(.white.opacity(0.88))
                Spacer()
                if let trailing { trailing }
            }
            content()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(StudioTheme.bgPanel.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(StudioTheme.stroke, lineWidth: 1)
        )
    }
}

// MARK: - Left Card 1: boAt Bluetooth Speaker Control
private struct BoatSpeakerControlCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "Bluetooth Speaker",
            icon: "dot.radiowaves.left.and.right",
            accent: StudioTheme.boatRed,
            trailing: AnyView(
                HStack(spacing: 6) {
                    Button { app.openBluetoothSettings() } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 11))
                            .foregroundColor(StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Open Bluetooth Settings")
                    Button { app.refreshDevices() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh speakers")
                }
            )
        ) {
            // Output Speaker Picker
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("OUTPUT SPEAKER")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(StudioTheme.textMuted)
                    Spacer()
                    if let dev = app.selectedOutputDevice {
                        Button("Set Mac Default") {
                            app.setAsSystemDefaultOutput(dev)
                        }
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(StudioTheme.cyan)
                        .buttonStyle(.plain)
                    }
                }
                Menu {
                    ForEach(app.outputDevices) { dev in
                        Button {
                            app.selectOutputDevice(dev)
                        } label: {
                            HStack {
                                Text("\(dev.isBoat ? "🔊 " : dev.isBluetooth ? "ᛒ " : "")\(dev.name)")
                                if dev.uid == app.selectedOutputUID {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: (app.selectedOutputDevice?.isBluetooth ?? false) ? "hifispeaker.fill" : "macbook.and.iphone")
                            .foregroundColor((app.selectedOutputDevice?.isBoat ?? false) ? StudioTheme.boatRed : StudioTheme.cyan)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.selectedOutputDevice?.name ?? "No Output Device")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            if let dev = app.selectedOutputDevice {
                                Text("\(dev.isBoat ? "boAt Speaker • " : dev.isBluetooth ? "Bluetooth • " : "")\(Int(dev.sampleRate / 1000)) kHz • \(dev.outputChannels)ch")
                                    .font(.system(size: 10))
                                    .foregroundColor(StudioTheme.textMuted)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(StudioTheme.textMuted)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(StudioTheme.bgCard))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke((app.selectedOutputDevice?.isBoat ?? false) ? StudioTheme.boatRed.opacity(0.4) : StudioTheme.stroke, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
            }

            // Speaker Hardware Volume
            HStack(spacing: 8) {
                Button {
                    app.toggleSpeakerMute()
                } label: {
                    Image(systemName: app.speakerMuted ? "speaker.slash.fill" : (app.speakerVolume > 0.55 ? "speaker.wave.3.fill" : "speaker.wave.2.fill"))
                        .font(.system(size: 13))
                        .foregroundColor(app.speakerMuted ? StudioTheme.boatRed : StudioTheme.cyan)
                        .frame(width: 22)
                }
                .buttonStyle(.plain)

                Slider(
                    value: Binding(
                        get: { app.speakerVolume },
                        set: { app.updateSpeakerVolume($0) }
                    ),
                    in: 0...1
                )
                .tint(StudioTheme.boatRed)

                Text("\(Int((app.speakerVolume * 100).rounded()))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.86))
                    .frame(width: 36, alignment: .trailing)
            }

            if let toast = app.bluetoothToast {
                Text(toast)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(StudioTheme.emerald)
                    .lineLimit(2)
            }

            // Paired Bluetooth Devices (boAt prioritized)
            if !app.bluetoothDevices.isEmpty {
                Divider().overlay(Color.white.opacity(0.06))
                VStack(spacing: 6) {
                    ForEach(app.bluetoothDevices.prefix(4)) { dev in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(dev.isConnected ? StudioTheme.emerald : Color.gray.opacity(0.55))
                                .frame(width: 7, height: 7)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(dev.name)
                                        .font(.system(size: 11.5, weight: dev.isBoat ? .bold : .medium))
                                        .foregroundColor(.white.opacity(0.92))
                                        .lineLimit(1)
                                    if dev.isBoat {
                                        Text("boAt")
                                            .font(.system(size: 8.5, weight: .black))
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(StudioTheme.boatRed.opacity(0.26)))
                                            .foregroundColor(StudioTheme.boatRed)
                                    }
                                }
                                Text(dev.isConnected ? "Connected" : "Paired • Tap to connect")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(StudioTheme.textMuted)
                            }
                            Spacer()
                            if app.bluetoothBusyAddress == dev.id {
                                ProgressView().controlSize(.small)
                            } else {
                                Button(dev.isConnected ? "Disconnect" : "Connect") {
                                    if dev.isConnected {
                                        app.disconnectBluetooth(dev)
                                    } else {
                                        app.connectBluetooth(dev)
                                    }
                                }
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(dev.isConnected ? .white.opacity(0.8) : .black)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(dev.isConnected ? Color.white.opacity(0.10) : StudioTheme.emerald))
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(dev.isBoat ? StudioTheme.boatRed.opacity(0.08) : Color.white.opacity(0.03)))
                    }
                }
            } else {
                Text("No paired Bluetooth speakers found. Pair your speaker in System Settings → Bluetooth, then click Refresh.")
                    .font(.system(size: 10.5))
                    .foregroundColor(StudioTheme.textMuted)
            }
        }
    }
}

// MARK: - Left Card 2: Spotify Now Playing & Control
private struct SpotifyControlCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "Spotify Controller",
            icon: "music.note.list",
            accent: StudioTheme.emerald,
            trailing: AnyView(
                Button("Open") {
                    app.spotifyOpenApp()
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(StudioTheme.emerald)
                .buttonStyle(.plain)
            )
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(LinearGradient(colors: [StudioTheme.emerald.opacity(0.35), StudioTheme.cyan.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 44, height: 44)
                        Image(systemName: app.spotifyTrack.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(StudioTheme.emerald)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.spotifyTrack.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(app.spotifyTrack.artist)
                            .font(.system(size: 11))
                            .foregroundColor(StudioTheme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                }

                // Seek Bar
                if app.spotifyTrack.duration > 1 {
                    VStack(spacing: 2) {
                        Slider(
                            value: Binding(
                                get: { min(app.spotifyTrack.duration, max(0, app.seekDraftSeconds)) },
                                set: { app.seekDraftSeconds = $0 }
                            ),
                            in: 0...max(1, app.spotifyTrack.duration),
                            onEditingChanged: { editing in
                                app.isSeekingSpotify = editing
                                if !editing { app.spotifyCommitSeek() }
                            }
                        )
                        .tint(StudioTheme.emerald)
                        HStack {
                            Text(formatTime(app.seekDraftSeconds))
                            Spacer()
                            Text(formatTime(app.spotifyTrack.duration))
                        }
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(StudioTheme.textMuted)
                    }
                }

                // Transport Buttons + Shuffle/Repeat
                HStack(spacing: 14) {
                    Button { app.spotifyToggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(app.spotifyTrack.isShuffling ? StudioTheme.emerald : StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Shuffle")

                    Spacer()

                    Button { app.spotifyPrev() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)

                    Button { app.spotifyPlayPause() } label: {
                        Image(systemName: app.spotifyTrack.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 36))
                            .foregroundColor(StudioTheme.emerald)
                    }
                    .buttonStyle(.plain)

                    Button { app.spotifyNext() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button { app.spotifyToggleRepeat() } label: {
                        Image(systemName: "repeat")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(app.spotifyTrack.isRepeating ? StudioTheme.emerald : StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Repeat")
                }

                // Spotify App Volume
                HStack(spacing: 7) {
                    Image(systemName: "speaker.fill")
                        .font(.system(size: 10))
                        .foregroundColor(StudioTheme.textMuted)
                    Text("Spotify")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(StudioTheme.textMuted)
                    Slider(
                        value: Binding(
                            get: { app.spotifyTrack.volume },
                            set: { app.spotifySetVolume($0) }
                        ),
                        in: 0...100
                    )
                    .tint(StudioTheme.emerald)
                    Text("\(Int(app.spotifyTrack.volume))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: 24, alignment: .trailing)
                }
            }
        }
    }

    private func formatTime(_ sec: Double) -> String {
        guard sec.isFinite && sec >= 0 else { return "0:00" }
        let total = Int(sec)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Left Card 3: Audio Capture Source
private struct AudioSourceCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(title: "Audio Source", icon: "waveform.and.magnifyingglass", accent: StudioTheme.cyan) {
            VStack(spacing: 7) {
                ForEach(AudioCaptureMode.allCases) { mode in
                    let selected = app.captureMode == mode
                    Button {
                        app.switchCaptureMode(mode)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: mode.systemImage)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(selected ? StudioTheme.cyan : StudioTheme.textMuted)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(mode.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(mode.subtitle)
                                    .font(.system(size: 9.5))
                                    .foregroundColor(StudioTheme.textMuted)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(selected ? StudioTheme.cyan : .white.opacity(0.25))
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 9).fill(selected ? StudioTheme.cyan.opacity(0.12) : Color.white.opacity(0.03)))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? StudioTheme.cyan.opacity(0.45) : StudioTheme.stroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(app.isSpotifyAudioActive ? StudioTheme.emerald : StudioTheme.amber)
                        .frame(width: 6, height: 6)
                    Text(app.isSpotifyAudioActive ? "Spotify audio process detected" : "Play a track in Spotify or use All System Audio")
                        .font(.system(size: 9.5))
                        .foregroundColor(StudioTheme.textMuted)
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
    }
}

// MARK: - Left Card 4: One-Click DSP Presets (+ Custom Save)
private struct PresetsGridCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "DSP Presets",
            icon: "slider.horizontal.3",
            accent: StudioTheme.violet,
            trailing: AnyView(
                Button {
                    app.showSavePresetField.toggle()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: app.showSavePresetField ? "xmark" : "plus")
                        Text(app.showSavePresetField ? "Close" : "Save")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(StudioTheme.amber)
                }
                .buttonStyle(.plain)
            )
        ) {
            if app.showSavePresetField {
                HStack(spacing: 6) {
                    TextField("Preset name (e.g. Night 8D)", text: $app.newPresetName)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11))
                    Button("Save") {
                        app.saveCustomPreset(name: app.newPresetName)
                        app.newPresetName = ""
                        app.showSavePresetField = false
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(StudioTheme.amber))
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                ForEach(DSPPreset.builtIn) { preset in
                    presetTile(preset, isCustom: false)
                }
                ForEach(app.customPresets) { preset in
                    presetTile(preset, isCustom: true)
                }
            }
        }
    }

    private func presetTile(_ preset: DSPPreset, isCustom: Bool) -> some View {
        let isSelected = app.activePresetID == preset.id
        let pColor = Color(hex: preset.accentHex)
        return HStack(spacing: 4) {
            Button {
                app.applyPreset(preset)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: preset.icon)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(pColor)
                    Text(preset.name)
                        .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                        .foregroundColor(.white.opacity(isSelected ? 1.0 : 0.85))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isCustom {
                Button {
                    app.deleteCustomPreset(preset)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 9))
                        .foregroundColor(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
                .help("Delete custom preset")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? pColor.opacity(0.20) : Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(isSelected ? pColor.opacity(0.75) : StudioTheme.stroke, lineWidth: 1))
    }
}

// MARK: - 8D Spatial Orbiting Audio Module (Live 360° Head Radar)
private struct EightDModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "8D Spatial Orbit Audio",
            icon: "arrow.triangle.2.circlepath.circle.fill",
            accent: StudioTheme.pink,
            trailing: AnyView(
                HStack(spacing: 8) {
                    if app.params.eightDEnabled {
                        Text(String(format: "%.1fs / loop", 1.0 / max(0.05, Double(app.params.eightDSpeedHz))))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(StudioTheme.pink)
                    }
                    Toggle("", isOn: Binding(get: { app.params.eightDEnabled }, set: { app.params.eightDEnabled = $0; app.activePresetID = "custom" }))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(StudioTheme.pink)
                        .labelsHidden()
                }
            )
        ) {
            HStack(spacing: 16) {
                // Live 360° Orbit Radar
                Canvas { context, size in
                    let cx = size.width / 2
                    let cy = size.height / 2
                    let r = min(cx, cy) - 18

                    // Outer dashed orbit ring
                    let orbitRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                    context.stroke(
                        Path(ellipseIn: orbitRect),
                        with: .color(StudioTheme.pink.opacity(app.params.eightDEnabled ? 0.45 : 0.16)),
                        style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])
                    )

                    // Crosshair guides
                    var hLine = Path()
                    hLine.move(to: CGPoint(x: cx - r - 4, y: cy))
                    hLine.addLine(to: CGPoint(x: cx + r + 4, y: cy))
                    context.stroke(hLine, with: .color(.white.opacity(0.08)), lineWidth: 1)

                    var vLine = Path()
                    vLine.move(to: CGPoint(x: cx, y: cy - r - 4))
                    vLine.addLine(to: CGPoint(x: cx, y: cy + r + 4))
                    context.stroke(vLine, with: .color(.white.opacity(0.08)), lineWidth: 1)

                    // Listener head center
                    let headR: CGFloat = 13
                    context.fill(
                        Path(ellipseIn: CGRect(x: cx - headR, y: cy - headR, width: headR * 2, height: headR * 2)),
                        with: .color(.white.opacity(0.18))
                    )
                    context.stroke(
                        Path(ellipseIn: CGRect(x: cx - headR, y: cy - headR, width: headR * 2, height: headR * 2)),
                        with: .color(.white.opacity(0.45)),
                        lineWidth: 1.2
                    )
                    // Nose indicator (Front = top)
                    var nose = Path()
                    nose.move(to: CGPoint(x: cx - 4, y: cy - headR + 1))
                    nose.addLine(to: CGPoint(x: cx, y: cy - headR - 5))
                    nose.addLine(to: CGPoint(x: cx + 4, y: cy - headR + 1))
                    context.fill(nose, with: .color(.white.opacity(0.65)))

                    // L / R labels
                    context.draw(Text("L").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white.opacity(0.45)), at: CGPoint(x: 9, y: cy))
                    context.draw(Text("R").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white.opacity(0.45)), at: CGPoint(x: size.width - 9, y: cy))
                    context.draw(Text("F").font(.system(size: 8.0, weight: .bold)).foregroundColor(.white.opacity(0.35)), at: CGPoint(x: cx, y: 8))
                    context.draw(Text("B").font(.system(size: 8.0, weight: .bold)).foregroundColor(.white.opacity(0.35)), at: CGPoint(x: cx, y: size.height - 8))

                    // Orbiting Glowing Sound Source Dot
                    let angle = Double(app.meters.eightDAngleRad)
                    let depth = CGFloat(app.params.eightDEnabled ? max(0.25, app.params.eightDDepth) : 0.0)
                    let dotX = cx + CGFloat(sin(angle)) * r * depth
                    let dotY = cy - CGFloat(cos(angle)) * r * depth

                    if app.params.eightDEnabled {
                        // Line from head to sound source
                        var ray = Path()
                        ray.move(to: CGPoint(x: cx, y: cy))
                        ray.addLine(to: CGPoint(x: dotX, y: dotY))
                        context.stroke(ray, with: .color(StudioTheme.pink.opacity(0.45)), lineWidth: 1.5)

                        // Halo
                        context.fill(
                            Path(ellipseIn: CGRect(x: dotX - 11, y: dotY - 11, width: 22, height: 22)),
                            with: .color(StudioTheme.pink.opacity(0.28))
                        )
                    }
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotX - 5.5, y: dotY - 5.5, width: 11, height: 11)),
                        with: .color(app.params.eightDEnabled ? StudioTheme.pink : .gray)
                    )
                }
                .frame(width: 126, height: 126)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.34)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(StudioTheme.pink.opacity(app.params.eightDEnabled ? 0.35 : 0.08), lineWidth: 1))

                // 8D Controls
                VStack(spacing: 9) {
                    // Orbit Pattern Picker
                    HStack(spacing: 6) {
                        ForEach([(0, "360° Clockwise"), (1, "360° Reverse"), (2, "Pendulum L⇄R")], id: \.0) { code, label in
                            let active = app.params.eightDPattern == code
                            Button(label) {
                                app.params.eightDPattern = code
                                app.params.eightDEnabled = true
                                app.activePresetID = "custom"
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(active ? .white : .white.opacity(0.75))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(active ? StudioTheme.pink.opacity(0.85) : Color.white.opacity(0.06)))
                            .buttonStyle(.plain)
                        }
                    }

                    LabeledSlider(
                        title: "Rotation Speed",
                        valueText: String(format: "%.2f Hz", app.params.eightDSpeedHz),
                        value: Binding(get: { Double(app.params.eightDSpeedHz) }, set: { app.params.eightDSpeedHz = Float($0); app.activePresetID = "custom" }),
                        range: 0.05...0.50,
                        tint: StudioTheme.pink
                    )

                    HStack(spacing: 14) {
                        LabeledSlider(
                            title: "8D Intensity (Depth)",
                            valueText: "\(Int(app.params.eightDDepth * 100))%",
                            value: Binding(get: { Double(app.params.eightDDepth) }, set: { app.params.eightDDepth = Float($0); app.activePresetID = "custom" }),
                            range: 0...1.0,
                            tint: StudioTheme.pink
                        )

                        LabeledSlider(
                            title: "Front/Back Head Shadow",
                            valueText: "\(Int(app.params.eightDHeadShadow * 100))%",
                            value: Binding(get: { Double(app.params.eightDHeadShadow) }, set: { app.params.eightDHeadShadow = Float($0); app.activePresetID = "custom" }),
                            range: 0...1.0,
                            tint: StudioTheme.violet
                        )
                    }
                }
            }
            .opacity(app.params.eightDEnabled ? 1.0 : 0.55)
        }
    }
}

// MARK: - Right Top: Live Spectrum & Waveform Visualizer
private struct VisualizerDeck: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundColor(StudioTheme.cyan)
                    Text("LIVE DSP SPECTRUM & STEREO METER")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundColor(.white.opacity(0.88))
                }
                Spacer()
                if app.meters.isClippingProtected {
                    Text("LIMITER ACTIVE")
                        .font(.system(size: 9.5, weight: .black))
                        .foregroundColor(StudioTheme.amber)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(StudioTheme.amber.opacity(0.18)))
                }
                Text(String(format: "GR: -%.1f dB", app.meters.gainReductionDB))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(StudioTheme.textMuted)
            }

            HStack(spacing: 14) {
                // Spectrum + Waveform Canvas
                Canvas { context, size in
                    let w = size.width
                    let h = size.height

                    // Subtle grid lines
                    for i in 1..<4 {
                        let y = h * CGFloat(i) / 4.0
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: w, y: y))
                        context.stroke(line, with: .color(.white.opacity(0.045)), lineWidth: 1)
                    }

                    // 28 Spectrum Bars
                    let bands = app.meters.spectrumBands
                    let count = max(1, bands.count)
                    let gap: CGFloat = 4
                    let barW = max(3, (w - gap * CGFloat(count - 1)) / CGFloat(count))

                    for i in 0..<count {
                        let val = CGFloat(min(1.0, max(0.03, bands[i])))
                        let barH = val * (h - 14)
                        let x = CGFloat(i) * (barW + gap)
                        let rect = CGRect(x: x, y: h - barH, width: barW, height: barH)
                        let t = Double(i) / Double(max(1, count - 1))
                        let barColor = t < 0.32 ? StudioTheme.boatRed : (t < 0.68 ? StudioTheme.violet : StudioTheme.cyan)
                        context.fill(
                            Path(roundedRect: rect, cornerRadius: 3),
                            with: .linearGradient(
                                Gradient(colors: [barColor.opacity(0.95), barColor.opacity(0.28)]),
                                startPoint: CGPoint(x: x, y: h - barH),
                                endPoint: CGPoint(x: x, y: h)
                            )
                        )
                    }

                    // Overlaid Stereo Waveform
                    let wave = app.meters.waveform
                    if wave.count > 2 {
                        var path = Path()
                        let midY = h * 0.42
                        for i in 0..<wave.count {
                            let x = w * CGFloat(i) / CGFloat(wave.count - 1)
                            let y = midY - CGFloat(max(-1, min(1, wave[i]))) * (h * 0.34)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        context.stroke(path, with: .color(.white.opacity(0.72)), lineWidth: 1.5)
                    }
                }
                .frame(height: 118)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.32)))

                // L / R Vertical Peak Meters
                HStack(spacing: 6) {
                    VerticalPeakMeter(label: "L", level: app.meters.leftPeak)
                    VerticalPeakMeter(label: "R", level: app.meters.rightPeak)
                }
                .frame(height: 118)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StudioTheme.bgPanel.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(StudioTheme.strokeBright, lineWidth: 1))
    }
}

private struct VerticalPeakMeter: View {
    let label: String
    let level: Float

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.4))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [StudioTheme.boatRed, StudioTheme.amber, StudioTheme.emerald], startPoint: .top, endPoint: .bottom))
                        .frame(height: geo.size.height * CGFloat(min(1, max(0.02, level))))
                }
            }
            .frame(width: 12)
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(StudioTheme.textMuted)
        }
    }
}

// MARK: - Echo / Ping-Pong Delay Module
private struct EchoModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "Echo / Delay Engine",
            icon: "wave.3.forward",
            accent: StudioTheme.cyan,
            trailing: AnyView(
                Toggle("", isOn: Binding(get: { app.params.echoEnabled }, set: { app.params.echoEnabled = $0; app.activePresetID = "custom" }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(StudioTheme.cyan)
                    .labelsHidden()
            )
        ) {
            VStack(spacing: 10) {
                LabeledSlider(
                    title: "Delay Time",
                    valueText: "\(Int(app.params.echoTimeMs)) ms",
                    value: Binding(get: { Double(app.params.echoTimeMs) }, set: { app.params.echoTimeMs = Float($0); app.activePresetID = "custom" }),
                    range: 60...1200,
                    tint: StudioTheme.cyan
                )

                // Quick rhythmic echo buttons
                HStack(spacing: 5) {
                    ForEach([(115, "Slap"), (240, "Room"), (420, "Hall"), (680, "Stadium")], id: \.0) { ms, label in
                        let active = abs(app.params.echoTimeMs - Float(ms)) < 15
                        Button(label) {
                            app.params.echoTimeMs = Float(ms)
                            app.params.echoEnabled = true
                            app.activePresetID = "custom"
                        }
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(active ? .black : .white.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(active ? StudioTheme.cyan : Color.white.opacity(0.06)))
                        .buttonStyle(.plain)
                    }
                }

                LabeledSlider(
                    title: "Feedback (Repeats)",
                    valueText: "\(Int(app.params.echoFeedback * 100))%",
                    value: Binding(get: { Double(app.params.echoFeedback) }, set: { app.params.echoFeedback = Float($0); app.activePresetID = "custom" }),
                    range: 0...0.88,
                    tint: StudioTheme.cyan
                )

                LabeledSlider(
                    title: "Echo Mix (Wet)",
                    valueText: "\(Int(app.params.echoMix * 100))%",
                    value: Binding(get: { Double(app.params.echoMix) }, set: { app.params.echoMix = Float($0); app.activePresetID = "custom" }),
                    range: 0...1.0,
                    tint: StudioTheme.cyan
                )

                LabeledSlider(
                    title: "Warm Tone Filter",
                    valueText: "\(String(format: "%.1f", app.params.echoToneHz / 1000)) kHz",
                    value: Binding(get: { Double(app.params.echoToneHz) }, set: { app.params.echoToneHz = Float($0); app.activePresetID = "custom" }),
                    range: 800...12000,
                    tint: StudioTheme.cyan
                )

                Toggle(isOn: Binding(get: { app.params.echoPingPong }, set: { app.params.echoPingPong = $0; app.activePresetID = "custom" })) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 10, weight: .bold))
                        Text("Ping-Pong Stereo Bounce (L ⇄ R)")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.88))
                }
                .toggleStyle(.checkbox)
                .tint(StudioTheme.cyan)
            }
            .opacity(app.params.echoEnabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - Space Reverb Module
private struct ReverbModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "Space Reverb",
            icon: "sparkles.tv.fill",
            accent: StudioTheme.violet,
            trailing: AnyView(
                Toggle("", isOn: Binding(get: { app.params.reverbEnabled }, set: { app.params.reverbEnabled = $0; app.activePresetID = "custom" }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(StudioTheme.violet)
                    .labelsHidden()
            )
        ) {
            VStack(spacing: 12) {
                LabeledSlider(
                    title: "Room Size / Decay",
                    valueText: "\(Int(app.params.reverbSize * 100))%",
                    value: Binding(get: { Double(app.params.reverbSize) }, set: { app.params.reverbSize = Float($0); app.activePresetID = "custom" }),
                    range: 0...0.95,
                    tint: StudioTheme.violet
                )

                LabeledSlider(
                    title: "Damping (Softness)",
                    valueText: "\(Int(app.params.reverbDamping * 100))%",
                    value: Binding(get: { Double(app.params.reverbDamping) }, set: { app.params.reverbDamping = Float($0); app.activePresetID = "custom" }),
                    range: 0...0.95,
                    tint: StudioTheme.violet
                )

                LabeledSlider(
                    title: "Reverb Mix (Wet)",
                    valueText: "\(Int(app.params.reverbMix * 100))%",
                    value: Binding(get: { Double(app.params.reverbMix) }, set: { app.params.reverbMix = Float($0); app.activePresetID = "custom" }),
                    range: 0...1.0,
                    tint: StudioTheme.violet
                )

                Divider().overlay(Color.white.opacity(0.06))

                // Stereo Stage Width inside Reverb card for balanced height
                LabeledSlider(
                    title: "3D Stereo Width",
                    valueText: "\(Int(app.params.stereoWidth * 100))%",
                    value: Binding(get: { Double(app.params.stereoWidth) }, set: { app.params.stereoWidth = Float($0); app.activePresetID = "custom" }),
                    range: 0...2.0,
                    tint: StudioTheme.emerald
                )
                HStack {
                    Text("Mono").font(.system(size: 9)).foregroundColor(StudioTheme.textMuted)
                    Spacer()
                    Text("Normal").font(.system(size: 9)).foregroundColor(StudioTheme.textMuted)
                    Spacer()
                    Text("Ultra 3D").font(.system(size: 9)).foregroundColor(StudioTheme.emerald)
                }
            }
            .opacity(app.params.reverbEnabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - XBass & 6-Band Graphic EQ
private struct GraphicEQAndXBassCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(
            title: "XBass & 6-Band EQ",
            icon: "dial.high.fill",
            accent: StudioTheme.boatRed,
            trailing: AnyView(
                Button("Reset EQ") {
                    app.params.bassBoostDB = 0
                    app.params.bassWarmth = 0
                    app.params.eq60Hz = 0
                    app.params.eq150Hz = 0
                    app.params.eq400Hz = 0
                    app.params.eq1kHz = 0
                    app.params.eq3500Hz = 0
                    app.params.eq10kHz = 0
                    app.activePresetID = "custom"
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(StudioTheme.textMuted)
                .buttonStyle(.plain)
            )
        ) {
            VStack(spacing: 12) {
                LabeledSlider(
                    title: "XBass Boost",
                    valueText: String(format: "+%.1f dB", app.params.bassBoostDB),
                    value: Binding(get: { Double(app.params.bassBoostDB) }, set: { app.params.bassBoostDB = Float($0); app.activePresetID = "custom" }),
                    range: 0...14,
                    tint: StudioTheme.boatRed
                )

                LabeledSlider(
                    title: "Harmonic Warmth (Punch)",
                    valueText: "\(Int(app.params.bassWarmth * 100))%",
                    value: Binding(get: { Double(app.params.bassWarmth) }, set: { app.params.bassWarmth = Float($0); app.activePresetID = "custom" }),
                    range: 0...1.0,
                    tint: StudioTheme.amber
                )

                Divider().overlay(Color.white.opacity(0.06))

                // 6-Band Graphic EQ Vertical Bars
                HStack(spacing: 10) {
                    EQBandColumn(label: "60Hz", value: Binding(get: { app.params.eq60Hz }, set: { app.params.eq60Hz = $0; app.activePresetID = "custom" }), tint: StudioTheme.boatRed)
                    EQBandColumn(label: "150", value: Binding(get: { app.params.eq150Hz }, set: { app.params.eq150Hz = $0; app.activePresetID = "custom" }), tint: StudioTheme.boatRed)
                    EQBandColumn(label: "400", value: Binding(get: { app.params.eq400Hz }, set: { app.params.eq400Hz = $0; app.activePresetID = "custom" }), tint: StudioTheme.amber)
                    EQBandColumn(label: "1K", value: Binding(get: { app.params.eq1kHz }, set: { app.params.eq1kHz = $0; app.activePresetID = "custom" }), tint: StudioTheme.emerald)
                    EQBandColumn(label: "3.5K", value: Binding(get: { app.params.eq3500Hz }, set: { app.params.eq3500Hz = $0; app.activePresetID = "custom" }), tint: StudioTheme.cyan)
                    EQBandColumn(label: "10K", value: Binding(get: { app.params.eq10kHz }, set: { app.params.eq10kHz = $0; app.activePresetID = "custom" }), tint: StudioTheme.violet)
                }
                .frame(height: 150)
            }
        }
    }
}

private struct EQBandColumn: View {
    let label: String
    @Binding var value: Float
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%+.0f", value))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(value == 0 ? StudioTheme.textMuted : tint)

            GeometryReader { geo in
                let h = geo.size.height
                let norm = CGFloat((value + 12.0) / 24.0) // 0..1
                let yMid = h * 0.5
                let yPos = h * (1.0 - norm)

                ZStack {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 10)

                    // Center 0 dB tick
                    Rectangle()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 18, height: 1)
                        .position(x: geo.size.width / 2, y: yMid)

                    // Active fill from center to thumb
                    RoundedRectangle(cornerRadius: 4)
                        .fill(tint)
                        .frame(width: 8, height: max(2, abs(yPos - yMid)))
                        .position(x: geo.size.width / 2, y: (yPos + yMid) / 2)

                    // Draggable thumb knob
                    Circle()
                        .fill(Color.white)
                        .frame(width: 15, height: 15)
                        .shadow(color: tint.opacity(0.75), radius: 5)
                        .position(x: geo.size.width / 2, y: yPos)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let clampedY = max(0, min(h, drag.location.y))
                            let db = Float(1.0 - clampedY / h) * 24.0 - 12.0
                            value = (db * 2.0).rounded() / 2.0
                        }
                )
            }

            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .foregroundColor(StudioTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - DSP Dynamics & Output Limiter
private struct DynamicsAndStageCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        StudioCard(title: "DSP Dynamics & Master", icon: "bolt.shield.fill", accent: StudioTheme.amber) {
            VStack(spacing: 12) {
                LabeledSlider(
                    title: "Compressor Punch",
                    valueText: "\(Int(app.params.compAmount * 100))%",
                    value: Binding(get: { Double(app.params.compAmount) }, set: { app.params.compAmount = Float($0); app.activePresetID = "custom" }),
                    range: 0...1.0,
                    tint: StudioTheme.amber
                )

                LabeledSlider(
                    title: "DSP Makeup Gain",
                    valueText: String(format: "+%.1f dB", app.params.compMakeupDB),
                    value: Binding(get: { Double(app.params.compMakeupDB) }, set: { app.params.compMakeupDB = Float($0); app.activePresetID = "custom" }),
                    range: 0...10,
                    tint: StudioTheme.amber
                )

                LabeledSlider(
                    title: "Input Preamp",
                    valueText: String(format: "%+.1f dB", app.params.inputGainDB),
                    value: Binding(get: { Double(app.params.inputGainDB) }, set: { app.params.inputGainDB = Float($0); app.activePresetID = "custom" }),
                    range: -12...12,
                    tint: StudioTheme.cyan
                )

                LabeledSlider(
                    title: "Master DSP Output",
                    valueText: String(format: "%+.1f dB", app.params.masterGainDB),
                    value: Binding(get: { Double(app.params.masterGainDB) }, set: { app.params.masterGainDB = Float($0); app.activePresetID = "custom" }),
                    range: -20...6,
                    tint: StudioTheme.emerald
                )

                Divider().overlay(Color.white.opacity(0.06))

                Toggle(isOn: Binding(get: { app.params.limiterEnabled }, set: { app.params.limiterEnabled = $0 })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Anti-Distortion Safe Limiter")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Protects your speaker from clipping on heavy bass & echo")
                            .font(.system(size: 9.5))
                            .foregroundColor(StudioTheme.textMuted)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(StudioTheme.emerald)

                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(StudioTheme.cyan)
                    Text("Tip: Spotify on rakho, speaker select karo, aur Start Spotify DSP dabao. Bina speaker ke Test Beat se bhi Echo & 8D check kar sakte ho!")
                        .font(.system(size: 9.8))
                        .foregroundColor(StudioTheme.textMuted)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.035)))
            }
        }
    }
}

// MARK: - Reusable Labeled Slider
private struct LabeledSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.84))
                Spacer()
                Text(valueText)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(tint)
            }
            Slider(value: $value, in: range)
                .tint(tint)
        }
    }
}
