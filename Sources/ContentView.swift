import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins

// MARK: - iOS 27 Liquid Glass + Electric Lime Palette
private enum LiquidTheme {
    static let lime = Color(red: 0.64, green: 1.00, blue: 0.12)        // #A3FF1F Electric Lime
    static let limeDeep = Color(red: 0.34, green: 0.84, blue: 0.08)    // #57D614 Rich Lime
    static let mint = Color(red: 0.24, green: 0.96, blue: 0.78)        // #3DF5C7 Clear Mint
    static let cyan = Color(red: 0.30, green: 0.88, blue: 1.00)        // #4CE0FF Frosted Cyan
    static let violet = Color(red: 0.72, green: 0.48, blue: 1.00)      // #B87AFF Glass Violet
    static let amber = Color(red: 1.00, green: 0.72, blue: 0.20)       // #FFB833 Warm Amber
    static let coral = Color(red: 1.00, green: 0.30, blue: 0.42)       // #FF4D6B Soft Coral
    static let textMuted = Color.white.opacity(0.62)
    static let textSoft = Color.white.opacity(0.84)

    static let specularBorder = LinearGradient(
        colors: [
            Color.white.opacity(0.42),
            Color.white.opacity(0.14),
            lime.opacity(0.18),
            Color.white.opacity(0.06)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func limeBorder(active: Bool) -> LinearGradient {
        LinearGradient(
            colors: active
                ? [lime.opacity(0.85), mint.opacity(0.45), Color.white.opacity(0.28)]
                : [Color.white.opacity(0.28), Color.white.opacity(0.08)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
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

// MARK: - Native macOS Behind-Window Liquid Glass Blur
private struct LiquidGlassBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = material
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.state = .active
    }
}

// Linear knob drag anchor (avoids @State macro plugin requirement in CLT swiftc)
private enum KnobDragCache {
    static var anchors: [String: Double] = [:]
}

// MARK: - Tactile Interactive Rotary Knob (Drag Vertical • Double-Click Reset)
private struct RotaryKnob: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    let valueText: String
    var tint: Color = LiquidTheme.lime
    var size: CGFloat = 58
    var onEdit: (() -> Void)? = nil

    private let startAngleDeg: Double = 135
    private let sweepDeg: Double = 270

    private var normalized: Double {
        let span = max(0.0001, range.upperBound - range.lowerBound)
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    private var indicatorAngleRad: Double {
        let deg = startAngleDeg + normalized * sweepDeg
        return deg * Double.pi / 180.0
    }

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                // Single lightweight tinted arc (zero blur/shadow thrash during drags)
                Circle()
                    .fill(tint.opacity(0.06 + normalized * 0.09))
                    .frame(width: size + 6, height: size + 6)

                // Background arc track
                ArcShape(startDeg: startAngleDeg, endDeg: startAngleDeg + sweepDeg)
                    .stroke(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                    .frame(width: size, height: size)

                // Active glowing value arc
                ArcShape(startDeg: startAngleDeg, endDeg: startAngleDeg + max(2.0, normalized * sweepDeg))
                    .stroke(tint, style: StrokeStyle(lineWidth: 4.8, lineCap: .round))
                    .frame(width: size, height: size)

                // Clear glass knob cap
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.06), Color.black.opacity(0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size - 13, height: size - 13)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.32), lineWidth: 0.9)
                    )

                // Specular top crescent sheen (iOS 27 liquid reflection)
                Ellipse()
                    .fill(LinearGradient(colors: [Color.white.opacity(0.30), .clear], startPoint: .top, endPoint: .bottom))
                    .frame(width: (size - 20) * 0.72, height: (size - 20) * 0.32)
                    .offset(y: -(size - 20) * 0.22)

                // Indicator dot
                let dotR = (size - 24) * 0.42
                Circle()
                    .fill(tint)
                    .frame(width: 6.5, height: 6.5)
                    .offset(
                        x: CGFloat(cos(indicatorAngleRad)) * dotR,
                        y: CGFloat(sin(indicatorAngleRad)) * dotR
                    )
            }
            .frame(width: size + 8, height: size + 8)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { drag in
                        let key = "\(label)_\(range.lowerBound)_\(range.upperBound)"
                        if KnobDragCache.anchors[key] == nil {
                            KnobDragCache.anchors[key] = value
                        }
                        let start = KnobDragCache.anchors[key] ?? value
                        let sensitivity = 150.0
                        let span = range.upperBound - range.lowerBound
                        let delta = (-Double(drag.translation.height) / sensitivity) * span
                        let nextVal = max(range.lowerBound, min(range.upperBound, start + delta))
                        value = nextVal
                        onEdit?()
                    }
                    .onEnded { _ in
                        let key = "\(label)_\(range.lowerBound)_\(range.upperBound)"
                        KnobDragCache.anchors.removeValue(forKey: key)
                    }
            )
            .onTapGesture(count: 2) {
                value = defaultValue
                onEdit?()
            }
            .help("Drag up/down to adjust • Double-click to reset")

            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                .tracking(0.6)
                .foregroundColor(Color.white.opacity(0.76))
                .lineLimit(1)

            Text(valueText)
                .font(.system(size: 9.8, weight: .bold, design: .monospaced))
                .foregroundColor(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(tint.opacity(0.12)))
                .overlay(Capsule().stroke(tint.opacity(0.28), lineWidth: 0.7))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - iPhone 15 Pro Remote & Live Audio Stream Popover (Wi-Fi + Tailscale 5G)
private struct IPhoneBridgePopover: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(LiquidTheme.lime)
                VStack(alignment: .leading, spacing: 1) {
                    Text("iPhone Remote & Live Audio")
                        .font(.system(size: 12.5, weight: .bold))
                    Text(app.mobileTailscaleURL != nil ? "Tailscale 5G Ready • Works Anywhere" : "Wi-Fi Ready • Add Tailscale for 5G")
                        .font(.system(size: 9.5))
                        .foregroundColor(app.mobileTailscaleURL != nil ? LiquidTheme.lime : .secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { app.isMobileServerRunning },
                    set: { _ in app.toggleMobileServer() }
                ))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(LiquidTheme.lime)
                .labelsHidden()
            }

            if app.isMobileServerRunning, !app.mobileURL.isEmpty {
                // Mode Switcher: Tailscale 5G vs Local Wi-Fi
                HStack(spacing: 6) {
                    Button {
                        app.setMobileNetworkMode(useTailscale: true)
                    } label: {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(app.mobileTailscaleURL != nil ? LiquidTheme.lime : Color.orange)
                                .frame(width: 6, height: 6)
                            Text("Tailscale (5G Anywhere)")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor((app.preferTailscaleURL && app.mobileTailscaleURL != nil) ? .black : .white.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Capsule().fill((app.preferTailscaleURL && app.mobileTailscaleURL != nil) ? LiquidTheme.lime : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .disabled(app.mobileTailscaleURL == nil)

                    Button {
                        app.setMobileNetworkMode(useTailscale: false)
                    } label: {
                        Text("Local Wi-Fi")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor((!app.preferTailscaleURL || app.mobileTailscaleURL == nil) ? .black : .white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Capsule().fill((!app.preferTailscaleURL || app.mobileTailscaleURL == nil) ? LiquidTheme.mint : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 12) {
                    if let qr = generateQR(from: app.mobileURL) {
                        Image(nsImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 108, height: 108)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(app.preferTailscaleURL && app.mobileTailscaleURL != nil ? "Scan on 5G / Any Wi-Fi" : "Scan on Same Wi-Fi")
                            .font(.system(size: 11, weight: .bold))
                        Text(app.mobileURL)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(LiquidTheme.lime)
                            .textSelection(.enabled)
                        HStack(spacing: 6) {
                            Button("Copy Link") {
                                app.copyMobileURL()
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(LiquidTheme.lime))
                            .buttonStyle(.plain)

                            Button(app.speakerMuted ? "Unmute Mac" : "Mute Mac") {
                                app.toggleSpeakerMute()
                            }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                            .buttonStyle(.plain)
                        }
                        HStack(spacing: 5) {
                            Circle()
                                .fill(app.mobileListenerCount > 0 ? LiquidTheme.lime : Color.gray)
                                .frame(width: 6, height: 6)
                            Text(app.mobileListenerCount > 0 ? "\(app.mobileListenerCount) iPhone streaming audio" : "Ready — tap 'Listen on iPhone'")
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                if app.mobileTailscaleURL == nil {
                    HStack(spacing: 8) {
                        Image(systemName: "network")
                            .font(.system(size: 11))
                            .foregroundColor(LiquidTheme.amber)
                        Text(app.isTailscaleInstalled ? "Open Tailscale & connect to get your 5G link!" : "Install Tailscale (free) on Mac & iPhone to use on 5G anywhere.")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if !app.isTailscaleInstalled {
                            Button("Get") {
                                app.openTailscaleDownload()
                            }
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(LiquidTheme.amber))
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(LiquidTheme.amber.opacity(0.12)))
                }
            } else {
                Text("Switch ON to get a scannable QR code for your iPhone 15 Pro — works on **Local Wi-Fi** and **Tailscale 5G Anywhere**!")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(width: 356)
    }

    private func generateQR(from string: String) -> NSImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }
}

private struct ArcShape: Shape {
    let startDeg: Double
    let endDeg: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.5
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg),
            clockwise: false
        )
        return path
    }
}

// MARK: - Root Studio View
struct ContentView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        let tintAlpha = max(0.06, 0.42 * (1.0 - app.glassTransparency * 0.78))

        ZStack {
            // Native macOS frosted glass behind window
            LiquidGlassBackdrop(material: app.glassTransparency > 0.75 ? .hudWindow : .popover)
                .ignoresSafeArea()

            // Clear lime-infused glass atmospheric wash
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.08, blue: 0.05).opacity(tintAlpha + 0.16),
                    Color(red: 0.03, green: 0.06, blue: 0.07).opacity(tintAlpha + 0.08),
                    Color(red: 0.04, green: 0.09, blue: 0.04).opacity(tintAlpha + 0.18)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Zero-blur GPU-cheap RadialGradient liquid lime & mint glows (identical look, ~50x faster!)
            GeometryReader { geo in
                ZStack {
                    RadialGradient(
                        colors: [LiquidTheme.lime.opacity(0.22), Color.clear],
                        center: .topLeading,
                        startRadius: 10,
                        endRadius: max(geo.size.width, 600) * 0.55
                    )
                    RadialGradient(
                        colors: [LiquidTheme.mint.opacity(0.17), Color.clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: max(geo.size.width, 600) * 0.50
                    )
                    RadialGradient(
                        colors: [LiquidTheme.limeDeep.opacity(0.16), Color.clear],
                        center: .bottomTrailing,
                        startRadius: 10,
                        endRadius: max(geo.size.width, 600) * 0.55
                    )
                }
            }
            .allowsHitTesting(false)
            .ignoresSafeArea()

            VStack(spacing: 0) {
                TopHeaderBar()
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 10)

                if let err = app.errorMessage {
                    ErrorBannerView(message: err, showPermissionButton: app.showPermissionHelp)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                }

                HStack(spacing: 14) {
                    // Left Glass Column
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            BluetoothSpeakerCard()
                            SpotifyControlCard()
                            AudioSourceCard()
                            PresetsGridCard()
                        }
                        .padding(.vertical, 8)
                        .padding(.bottom, 8)
                    }
                    .frame(width: 318)

                    // Right Liquid Glass DSP Rack
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 12) {
                            VisualizerDeck()
                            EightDModuleCard()
                            HStack(alignment: .top, spacing: 12) {
                                EchoModuleCard()
                                ReverbModuleCard()
                            }
                            HStack(alignment: .top, spacing: 12) {
                                GraphicEQAndToneCard()
                                DynamicsAndStageCard()
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.bottom, 8)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1180, minHeight: 770)
    }
}

// MARK: - Top Floating Glass Header Bar
private struct TopHeaderBar: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 10) {
            // Brand Pill
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [LiquidTheme.lime, LiquidTheme.limeDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 40, height: 40)
                        .shadow(color: LiquidTheme.lime.opacity(0.45), radius: 12, y: 2)
                    Image(systemName: "waveform.circle.fill")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(Color(red: 0.05, green: 0.12, blue: 0.02))
                }

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text("SOUND")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundColor(LiquidTheme.lime)
                        Text("STUDIO")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .tracking(1.4)
                        Text("2.0")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundColor(Color(red: 0.06, green: 0.12, blue: 0.02))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(LiquidTheme.lime.opacity(0.92)))
                    }
                    Text(app.statusText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(LiquidTheme.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Quick Mode Pills Cluster (iOS 27 Glass Bar)
            HStack(spacing: 6) {
                GlassModePill(
                    title: app.params.eightDEnabled ? "8D ON" : "8D",
                    icon: "arrow.triangle.2.circlepath.circle.fill",
                    active: app.params.eightDEnabled,
                    tint: LiquidTheme.mint
                ) { app.toggle8D() }

                GlassModePill(
                    title: "Karaoke",
                    icon: "music.mic",
                    active: app.params.vocalCutAmount > 0.5,
                    tint: LiquidTheme.cyan
                ) { app.toggleKaraoke() }

                GlassModePill(
                    title: "Night",
                    icon: "moon.fill",
                    active: app.params.nightModeEnabled,
                    tint: LiquidTheme.violet
                ) { app.toggleNightMode() }

                GlassModePill(
                    title: app.params.demoBeatEnabled ? "Stop Beat" : "Test Beat",
                    icon: app.params.demoBeatEnabled ? "stop.fill" : "waveform",
                    active: app.params.demoBeatEnabled,
                    tint: LiquidTheme.amber
                ) { app.toggleDemoBeat() }

                GlassModePill(
                    title: app.params.bypassed ? "DRY" : "DSP ON",
                    icon: app.params.bypassed ? "ear.trianglebadge.exclamationmark" : "sparkles",
                    active: !app.params.bypassed,
                    tint: app.params.bypassed ? LiquidTheme.amber : LiquidTheme.lime
                ) { app.toggleBypass() }

                // iPhone 15 Pro Wi-Fi Remote & Live Audio Stream Popover
                Button {
                    app.showIPhonePopover.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 11, weight: .bold))
                        Text(app.mobileListenerCount > 0 ? "\(app.mobileListenerCount) Live" : "iPhone")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(app.isMobileServerRunning ? Color(red: 0.04, green: 0.12, blue: 0.02) : .white.opacity(0.86))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(app.isMobileServerRunning ? LiquidTheme.lime : Color.white.opacity(0.08)))
                    .overlay(Capsule().stroke(app.isMobileServerRunning ? Color.white.opacity(0.55) : Color.white.opacity(0.16), lineWidth: 0.9))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $app.showIPhonePopover, arrowEdge: .bottom) {
                    IPhoneBridgePopover()
                        .environmentObject(app)
                }
                .help("Control Sound Studio & stream live 8D/Echo audio to iPhone 15 Pro")

                // Glass Clarity Popover Toggle
                Button {
                    app.showGlassPopover.toggle()
                } label: {
                    Image(systemName: "drop.halffull")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(LiquidTheme.lime)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.09)))
                        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $app.showGlassPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "sparkles")
                                .foregroundColor(LiquidTheme.lime)
                            Text("Liquid Glass Clarity")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Slider(value: $app.glassTransparency, in: 0.25...1.0)
                            .tint(LiquidTheme.lime)
                        HStack {
                            Text("Frosted")
                            Spacer()
                            Text("Ultra Clear")
                        }
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                    }
                    .padding(14)
                    .frame(width: 220)
                }
                .help("Adjust Liquid Glass transparency")
            }
            .padding(4)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().stroke(LiquidTheme.specularBorder, lineWidth: 1))

            // Primary Start / Stop Spotify DSP Capsule
            Button {
                app.toggleEngine()
            } label: {
                let live = app.isEngineRunning && !app.isDemoOnlyRunning
                HStack(spacing: 7) {
                    Circle()
                        .fill(live ? Color.white : Color(red: 0.04, green: 0.12, blue: 0.02))
                        .frame(width: 7, height: 7)
                    Text(live ? "Stop DSP" : "Start DSP")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                }
                .foregroundColor(live ? .white : Color(red: 0.05, green: 0.12, blue: 0.02))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(
                    Capsule().fill(
                        LinearGradient(
                            colors: live
                                ? [LiquidTheme.coral, Color(red: 0.78, green: 0.12, blue: 0.24)]
                                : [LiquidTheme.lime, LiquidTheme.mint],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                )
                .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                .shadow(color: (live ? LiquidTheme.coral : LiquidTheme.lime).opacity(0.42), radius: 12, y: 2)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.065))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(LiquidTheme.specularBorder, lineWidth: 1)
        )
    }
}

private struct GlassModePill: View {
    let title: String
    let icon: String
    let active: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                Text(title)
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
            }
            .foregroundColor(active ? Color(red: 0.04, green: 0.10, blue: 0.04) : .white.opacity(0.84))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(active ? tint : Color.white.opacity(0.07))
            )
            .overlay(
                Capsule().stroke(active ? Color.white.opacity(0.55) : Color.white.opacity(0.14), lineWidth: 0.9)
            )
            .shadow(color: active ? tint.opacity(0.40) : .clear, radius: 7)
        }
        .buttonStyle(.plain)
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
                .foregroundColor(LiquidTheme.amber)
            Text(message)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.94))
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
                .background(Capsule().fill(LiquidTheme.amber))
                .buttonStyle(.plain)
            }
            Button {
                app.errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.65))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LiquidTheme.amber.opacity(0.16)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LiquidTheme.amber.opacity(0.45), lineWidth: 1))
    }
}

// MARK: - Reusable iOS 27 Liquid Glass Card
private struct GlassCard<Content: View>: View {
    let title: String
    let icon: String
    var accent: Color = LiquidTheme.lime
    var trailing: AnyView? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.16))
                        .frame(width: 22, height: 22)
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(accent)
                }
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(1.0)
                    .foregroundColor(.white.opacity(0.90))
                Spacer()
                if let trailing { trailing }
            }
            content()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.105), Color.white.opacity(0.045)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(LiquidTheme.specularBorder, lineWidth: 1)
        )
    }
}

// MARK: - Left Card 1: Bluetooth Speaker Control
private struct BluetoothSpeakerCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "Bluetooth Speaker",
            icon: "dot.radiowaves.left.and.right",
            accent: LiquidTheme.lime,
            trailing: AnyView(
                HStack(spacing: 8) {
                    Button { app.openBluetoothSettings() } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 11))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Open Bluetooth Settings")
                    Button { app.refreshDevices() } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh speakers")
                }
            )
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("OUTPUT SPEAKER")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(LiquidTheme.textMuted)
                    Spacer()
                    if let dev = app.selectedOutputDevice {
                        Button("Set Mac Default") {
                            app.setAsSystemDefaultOutput(dev)
                        }
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(LiquidTheme.lime)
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
                            .foregroundColor((app.selectedOutputDevice?.isBoat ?? false) ? LiquidTheme.lime : LiquidTheme.mint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.selectedOutputDevice?.name ?? "No Output Device")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            if let dev = app.selectedOutputDevice {
                                Text("\(dev.isBoat ? "boAt • " : dev.isBluetooth ? "Bluetooth • " : "")\(Int(dev.sampleRate / 1000)) kHz • \(dev.outputChannels)ch")
                                    .font(.system(size: 10))
                                    .foregroundColor(LiquidTheme.textMuted)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LiquidTheme.limeBorder(active: app.selectedOutputDevice?.isBoat ?? false), lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
            }

            // Speaker Volume
            HStack(spacing: 8) {
                Button {
                    app.toggleSpeakerMute()
                } label: {
                    Image(systemName: app.speakerMuted ? "speaker.slash.fill" : (app.speakerVolume > 0.55 ? "speaker.wave.3.fill" : "speaker.wave.2.fill"))
                        .font(.system(size: 13))
                        .foregroundColor(app.speakerMuted ? LiquidTheme.coral : LiquidTheme.lime)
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
                .tint(LiquidTheme.lime)

                Text("\(Int((app.speakerVolume * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(LiquidTheme.lime)
                    .frame(width: 36, alignment: .trailing)
            }

            if let toast = app.bluetoothToast {
                Text(toast)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(LiquidTheme.mint)
                    .lineLimit(2)
            }

            if !app.bluetoothDevices.isEmpty {
                Divider().overlay(Color.white.opacity(0.10))
                VStack(spacing: 6) {
                    ForEach(app.bluetoothDevices.prefix(4)) { dev in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(dev.isConnected ? LiquidTheme.lime : Color.white.opacity(0.32))
                                .frame(width: 7, height: 7)
                                .shadow(color: dev.isConnected ? LiquidTheme.lime.opacity(0.8) : .clear, radius: 4)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(dev.name)
                                        .font(.system(size: 11.5, weight: dev.isBoat ? .bold : .medium))
                                        .foregroundColor(.white.opacity(0.94))
                                        .lineLimit(1)
                                    if dev.isBoat {
                                        Text("boAt")
                                            .font(.system(size: 8.5, weight: .black))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Capsule().fill(LiquidTheme.lime.opacity(0.22)))
                                            .foregroundColor(LiquidTheme.lime)
                                    }
                                }
                                Text(dev.isConnected ? "Connected" : "Paired • Tap to connect")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(LiquidTheme.textMuted)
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
                                .foregroundColor(dev.isConnected ? .white.opacity(0.85) : Color(red: 0.04, green: 0.12, blue: 0.02))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(dev.isConnected ? Color.white.opacity(0.12) : LiquidTheme.lime))
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(dev.isBoat ? LiquidTheme.lime.opacity(0.08) : Color.white.opacity(0.04)))
                    }
                }
            } else {
                Text("No paired Bluetooth speakers found. Pair your speaker in System Settings → Bluetooth, then click Refresh.")
                    .font(.system(size: 10.5))
                    .foregroundColor(LiquidTheme.textMuted)
            }
        }
    }
}

// MARK: - Left Card 2: Spotify Controller
private struct SpotifyControlCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "Spotify Controller",
            icon: "music.note.list",
            accent: LiquidTheme.mint,
            trailing: AnyView(
                Button("Open") {
                    app.spotifyOpenApp()
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(LiquidTheme.mint)
                .buttonStyle(.plain)
            )
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(colors: [LiquidTheme.lime.opacity(0.32), LiquidTheme.mint.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 44, height: 44)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.28), lineWidth: 1))
                        Image(systemName: app.spotifyTrack.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(LiquidTheme.lime)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.spotifyTrack.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(app.spotifyTrack.artist)
                            .font(.system(size: 11))
                            .foregroundColor(LiquidTheme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                }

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
                        .tint(LiquidTheme.lime)
                        HStack {
                            Text(formatTime(app.seekDraftSeconds))
                            Spacer()
                            Text(formatTime(app.spotifyTrack.duration))
                        }
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(LiquidTheme.textMuted)
                    }
                }

                HStack(spacing: 14) {
                    Button { app.spotifyToggleShuffle() } label: {
                        Image(systemName: "shuffle")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(app.spotifyTrack.isShuffling ? LiquidTheme.lime : LiquidTheme.textMuted)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button { app.spotifyPrev() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.90))
                    }
                    .buttonStyle(.plain)

                    Button { app.spotifyPlayPause() } label: {
                        Image(systemName: app.spotifyTrack.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(LinearGradient(colors: [LiquidTheme.lime, LiquidTheme.mint], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: LiquidTheme.lime.opacity(0.35), radius: 8)
                    }
                    .buttonStyle(.plain)

                    Button { app.spotifyNext() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.90))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button { app.spotifyToggleRepeat() } label: {
                        Image(systemName: "repeat")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(app.spotifyTrack.isRepeating ? LiquidTheme.lime : LiquidTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 7) {
                    Image(systemName: "speaker.fill")
                        .font(.system(size: 10))
                        .foregroundColor(LiquidTheme.textMuted)
                    Text("Spotify")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(LiquidTheme.textMuted)
                    Slider(
                        value: Binding(
                            get: { app.spotifyTrack.volume },
                            set: { app.spotifySetVolume($0) }
                        ),
                        in: 0...100
                    )
                    .tint(LiquidTheme.mint)
                    Text("\(Int(app.spotifyTrack.volume))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(LiquidTheme.mint)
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

// MARK: - Left Card 3: Audio Source
private struct AudioSourceCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(title: "Audio Source", icon: "waveform.and.magnifyingglass", accent: LiquidTheme.cyan) {
            VStack(spacing: 7) {
                ForEach(AudioCaptureMode.allCases) { mode in
                    let selected = app.captureMode == mode
                    Button {
                        app.switchCaptureMode(mode)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: mode.systemImage)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(selected ? LiquidTheme.lime : LiquidTheme.textMuted)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(mode.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(mode.subtitle)
                                    .font(.system(size: 9.5))
                                    .foregroundColor(LiquidTheme.textMuted)
                            }
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(selected ? LiquidTheme.lime : .white.opacity(0.28))
                        }
                        .padding(9)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(selected ? LiquidTheme.lime.opacity(0.14) : Color.white.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(selected ? LiquidTheme.lime.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(app.isSpotifyAudioActive ? LiquidTheme.lime : LiquidTheme.amber)
                        .frame(width: 6, height: 6)
                    Text(app.isSpotifyAudioActive ? "Spotify audio process detected" : "Play a track in Spotify or use All System Audio")
                        .font(.system(size: 9.5))
                        .foregroundColor(LiquidTheme.textMuted)
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
    }
}

// MARK: - Left Card 4: DSP Presets (+ Save / Delete Custom)
private struct PresetsGridCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "DSP Presets",
            icon: "slider.horizontal.3",
            accent: LiquidTheme.violet,
            trailing: AnyView(
                Button {
                    app.showSavePresetField.toggle()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: app.showSavePresetField ? "xmark" : "plus")
                        Text(app.showSavePresetField ? "Close" : "Save")
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(LiquidTheme.lime)
                }
                .buttonStyle(.plain)
            )
        ) {
            if app.showSavePresetField {
                HStack(spacing: 6) {
                    TextField("Preset name (e.g. Lime 8D)", text: $app.newPresetName)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11))
                    Button("Save") {
                        app.saveCustomPreset(name: app.newPresetName)
                        app.newPresetName = ""
                        app.showSavePresetField = false
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(red: 0.04, green: 0.12, blue: 0.02))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(LiquidTheme.lime))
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
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(pColor)
                    Text(preset.name)
                        .font(.system(size: 10.5, weight: isSelected ? .bold : .medium))
                        .foregroundColor(.white.opacity(isSelected ? 1.0 : 0.86))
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
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(isSelected ? pColor.opacity(0.22) : Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(isSelected ? pColor.opacity(0.75) : Color.white.opacity(0.10), lineWidth: 1))
    }
}

// MARK: - Right Top: Live Liquid Glass Spectrum & Waveform (Isolated MeterStore!)
private struct VisualizerDeck: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VisualizerDeckBody(meterStore: app.meterStore)
    }
}

private struct VisualizerDeckBody: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var meterStore: MeterStore

    var body: some View {
        let meters = meterStore.snapshot
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .foregroundColor(LiquidTheme.lime)
                    Text("LIVE LIQUID SPECTRUM & STEREO METER")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .tracking(1.0)
                        .foregroundColor(.white.opacity(0.92))
                }

                Spacer()

                // Active signal-chain badges
                HStack(spacing: 5) {
                    if app.params.monoBassEnabled {
                        ChainBadge(text: "MONO <120Hz", tint: LiquidTheme.mint)
                    }
                    if app.params.exciterAmount > 0.05 {
                        ChainBadge(text: "EXCITER", tint: LiquidTheme.lime)
                    }
                    if app.params.vocalCutAmount > 0.1 {
                        ChainBadge(text: "KARAOKE", tint: LiquidTheme.cyan)
                    }
                    if app.params.nightModeEnabled {
                        ChainBadge(text: "NIGHT", tint: LiquidTheme.violet)
                    }
                    if meters.isClippingProtected {
                        ChainBadge(text: "LIMITER", tint: LiquidTheme.amber)
                    }
                }

                Text(String(format: "GR -%.1f dB", meters.gainReductionDB))
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(LiquidTheme.lime.opacity(0.9))
            }

            HStack(spacing: 14) {
                Canvas { context, size in
                    let w = size.width
                    let h = size.height

                    for i in 1..<4 {
                        let y = h * CGFloat(i) / 4.0
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: y))
                        line.addLine(to: CGPoint(x: w, y: y))
                        context.stroke(line, with: .color(.white.opacity(0.06)), lineWidth: 1)
                    }

                    let bands = meters.spectrumBands
                    let count = max(1, bands.count)
                    let gap: CGFloat = 4
                    let barW = max(3, (w - gap * CGFloat(count - 1)) / CGFloat(count))

                    for i in 0..<count {
                        let val = CGFloat(min(1.0, max(0.035, bands[i])))
                        let barH = val * (h - 14)
                        let x = CGFloat(i) * (barW + gap)
                        let rect = CGRect(x: x, y: h - barH, width: barW, height: barH)
                        let t = Double(i) / Double(max(1, count - 1))
                        let barColor = t < 0.45 ? LiquidTheme.lime : (t < 0.78 ? LiquidTheme.mint : LiquidTheme.cyan)
                        context.fill(
                            Path(roundedRect: rect, cornerRadius: 4),
                            with: .color(barColor.opacity(0.78))
                        )
                    }

                    let wave = meters.waveform
                    if wave.count > 2 {
                        var path = Path()
                        let midY = h * 0.42
                        for i in 0..<wave.count {
                            let x = w * CGFloat(i) / CGFloat(wave.count - 1)
                            let y = midY - CGFloat(max(-1, min(1, wave[i]))) * (h * 0.34)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        context.stroke(path, with: .color(.white.opacity(0.84)), lineWidth: 1.5)
                    }
                }
                .frame(height: 112)
                .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.black.opacity(0.22)))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
                .drawingGroup()

                HStack(spacing: 6) {
                    VerticalPeakMeter(label: "L", level: meters.leftPeak)
                    VerticalPeakMeter(label: "R", level: meters.rightPeak)
                }
                .frame(height: 112)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(LiquidTheme.specularBorder, lineWidth: 1))
    }
}

private struct ChainBadge: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .black, design: .rounded))
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.15)))
            .overlay(Capsule().stroke(tint.opacity(0.35), lineWidth: 0.7))
    }
}

private struct VerticalPeakMeter: View {
    let label: String
    let level: Float

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.28))
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [LiquidTheme.coral, LiquidTheme.amber, LiquidTheme.lime], startPoint: .top, endPoint: .bottom))
                        .frame(height: geo.size.height * CGFloat(min(1, max(0.025, level))))
                }
            }
            .frame(width: 12)
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(LiquidTheme.textMuted)
        }
    }
}

// MARK: - 8D Spatial Orbiting Module (Radar + Rotary Knobs)
private struct EightDModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "8D Spatial Orbit Audio",
            icon: "arrow.triangle.2.circlepath.circle.fill",
            accent: LiquidTheme.mint,
            trailing: AnyView(
                HStack(spacing: 8) {
                    if app.params.eightDEnabled {
                        Text(String(format: "%.1fs / loop", 1.0 / max(0.05, Double(app.params.eightDSpeedHz))))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(LiquidTheme.lime)
                    }
                    Toggle("", isOn: Binding(get: { app.params.eightDEnabled }, set: { app.params.eightDEnabled = $0; app.activePresetID = "custom" }))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(LiquidTheme.lime)
                        .labelsHidden()
                }
            )
        ) {
            HStack(spacing: 18) {
                // Live 360° Liquid Glass Orbit Radar (isolated MeterStore so knobs never re-render!)
                EightDRadarView(meterStore: app.meterStore, enabled: app.params.eightDEnabled, depth: app.params.eightDDepth)

                VStack(spacing: 12) {
                    // Orbit Pattern Selector
                    HStack(spacing: 6) {
                        ForEach([(0, "360° Clockwise"), (1, "360° Reverse"), (2, "Pendulum L⇄R")], id: \.0) { code, label in
                            let active = app.params.eightDPattern == code
                            Button(label) {
                                app.params.eightDPattern = code
                                app.params.eightDEnabled = true
                                app.activePresetID = "custom"
                            }
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(active ? Color(red: 0.04, green: 0.12, blue: 0.02) : .white.opacity(0.80))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? LiquidTheme.lime : Color.white.opacity(0.07)))
                            .overlay(Capsule().stroke(active ? Color.white.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 0.8))
                            .buttonStyle(.plain)
                        }
                    }

                    // Tactile Rotary Knobs
                    HStack(spacing: 12) {
                        RotaryKnob(
                            label: "SPEED",
                            value: Binding(get: { Double(app.params.eightDSpeedHz) }, set: { app.params.eightDSpeedHz = Float($0) }),
                            range: 0.05...0.50,
                            defaultValue: 0.14,
                            valueText: String(format: "%.2f Hz", app.params.eightDSpeedHz),
                            tint: LiquidTheme.lime,
                            size: 56
                        ) { app.activePresetID = "custom" }

                        RotaryKnob(
                            label: "DEPTH",
                            value: Binding(get: { Double(app.params.eightDDepth) }, set: { app.params.eightDDepth = Float($0) }),
                            range: 0...1.0,
                            defaultValue: 0.90,
                            valueText: "\(Int(app.params.eightDDepth * 100))%",
                            tint: LiquidTheme.mint,
                            size: 56
                        ) { app.activePresetID = "custom" }

                        RotaryKnob(
                            label: "SHADOW",
                            value: Binding(get: { Double(app.params.eightDHeadShadow) }, set: { app.params.eightDHeadShadow = Float($0) }),
                            range: 0...1.0,
                            defaultValue: 0.65,
                            valueText: "\(Int(app.params.eightDHeadShadow * 100))%",
                            tint: LiquidTheme.cyan,
                            size: 56
                        ) { app.activePresetID = "custom" }
                    }
                }
            }
            .opacity(app.params.eightDEnabled ? 1.0 : 0.56)
        }
    }
}

// MARK: - Echo / Ping-Pong Delay Module (Rotary Knobs)
private struct EchoModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "Echo / Delay",
            icon: "wave.3.forward",
            accent: LiquidTheme.cyan,
            trailing: AnyView(
                Toggle("", isOn: Binding(get: { app.params.echoEnabled }, set: { app.params.echoEnabled = $0; app.activePresetID = "custom" }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(LiquidTheme.cyan)
                    .labelsHidden()
            )
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    RotaryKnob(
                        label: "TIME",
                        value: Binding(get: { Double(app.params.echoTimeMs) }, set: { app.params.echoTimeMs = Float($0) }),
                        range: 60...1200,
                        defaultValue: 280,
                        valueText: "\(Int(app.params.echoTimeMs))ms",
                        tint: LiquidTheme.cyan,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "FEEDBACK",
                        value: Binding(get: { Double(app.params.echoFeedback) }, set: { app.params.echoFeedback = Float($0) }),
                        range: 0...0.88,
                        defaultValue: 0.42,
                        valueText: "\(Int(app.params.echoFeedback * 100))%",
                        tint: LiquidTheme.mint,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "MIX",
                        value: Binding(get: { Double(app.params.echoMix) }, set: { app.params.echoMix = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.28,
                        valueText: "\(Int(app.params.echoMix * 100))%",
                        tint: LiquidTheme.lime,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "TONE",
                        value: Binding(get: { Double(app.params.echoToneHz) }, set: { app.params.echoToneHz = Float($0) }),
                        range: 800...12000,
                        defaultValue: 4200,
                        valueText: String(format: "%.1fk", app.params.echoToneHz / 1000),
                        tint: LiquidTheme.cyan,
                        size: 54
                    ) { app.activePresetID = "custom" }
                }

                HStack(spacing: 5) {
                    ForEach([(115, "Slap"), (240, "Room"), (420, "Hall"), (680, "Stadium")], id: \.0) { ms, label in
                        let active = abs(app.params.echoTimeMs - Float(ms)) < 15
                        Button(label) {
                            app.params.echoTimeMs = Float(ms)
                            app.params.echoEnabled = true
                            app.activePresetID = "custom"
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundColor(active ? Color(red: 0.04, green: 0.12, blue: 0.02) : .white.opacity(0.82))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(active ? LiquidTheme.cyan : Color.white.opacity(0.07)))
                        .buttonStyle(.plain)
                    }
                }

                Toggle(isOn: Binding(get: { app.params.echoPingPong }, set: { app.params.echoPingPong = $0; app.activePresetID = "custom" })) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 10, weight: .bold))
                        Text("Ping-Pong Stereo Bounce (L ⇄ R)")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundColor(LiquidTheme.textSoft)
                }
                .toggleStyle(.checkbox)
                .tint(LiquidTheme.cyan)
            }
            .opacity(app.params.echoEnabled ? 1.0 : 0.45)
        }
    }
}

private struct EightDRadarView: View {
    @ObservedObject var meterStore: MeterStore
    let enabled: Bool
    let depth: Float

    var body: some View {
        Canvas { context, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let r = min(cx, cy) - 18

            let orbitRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
            context.stroke(
                Path(ellipseIn: orbitRect),
                with: .color(LiquidTheme.lime.opacity(enabled ? 0.50 : 0.18)),
                style: StrokeStyle(lineWidth: 1.6, dash: [5, 4])
            )

            var hLine = Path()
            hLine.move(to: CGPoint(x: cx - r - 4, y: cy))
            hLine.addLine(to: CGPoint(x: cx + r + 4, y: cy))
            context.stroke(hLine, with: .color(.white.opacity(0.10)), lineWidth: 1)

            var vLine = Path()
            vLine.move(to: CGPoint(x: cx, y: cy - r - 4))
            vLine.addLine(to: CGPoint(x: cx, y: cy + r + 4))
            context.stroke(vLine, with: .color(.white.opacity(0.10)), lineWidth: 1)

            let headR: CGFloat = 13
            context.fill(
                Path(ellipseIn: CGRect(x: cx - headR, y: cy - headR, width: headR * 2, height: headR * 2)),
                with: .color(.white.opacity(0.20))
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: cx - headR, y: cy - headR, width: headR * 2, height: headR * 2)),
                with: .color(.white.opacity(0.55)),
                lineWidth: 1.2
            )
            var nose = Path()
            nose.move(to: CGPoint(x: cx - 4, y: cy - headR + 1))
            nose.addLine(to: CGPoint(x: cx, y: cy - headR - 5))
            nose.addLine(to: CGPoint(x: cx + 4, y: cy - headR + 1))
            context.fill(nose, with: .color(LiquidTheme.lime.opacity(0.9)))

            context.draw(Text("L").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white.opacity(0.5)), at: CGPoint(x: 9, y: cy))
            context.draw(Text("R").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white.opacity(0.5)), at: CGPoint(x: size.width - 9, y: cy))
            context.draw(Text("F").font(.system(size: 8.0, weight: .bold)).foregroundColor(.white.opacity(0.4)), at: CGPoint(x: cx, y: 8))
            context.draw(Text("B").font(.system(size: 8.0, weight: .bold)).foregroundColor(.white.opacity(0.4)), at: CGPoint(x: cx, y: size.height - 8))

            let angle = Double(meterStore.snapshot.eightDAngleRad)
            let d = CGFloat(enabled ? max(0.25, depth) : 0.0)
            let dotX = cx + CGFloat(sin(angle)) * r * d
            let dotY = cy - CGFloat(cos(angle)) * r * d

            if enabled {
                var ray = Path()
                ray.move(to: CGPoint(x: cx, y: cy))
                ray.addLine(to: CGPoint(x: dotX, y: dotY))
                context.stroke(ray, with: .color(LiquidTheme.lime.opacity(0.55)), lineWidth: 1.5)

                context.fill(
                    Path(ellipseIn: CGRect(x: dotX - 12, y: dotY - 12, width: 24, height: 24)),
                    with: .color(LiquidTheme.lime.opacity(0.28))
                )
            }
            context.fill(
                Path(ellipseIn: CGRect(x: dotX - 5.5, y: dotY - 5.5, width: 11, height: 11)),
                with: .color(enabled ? LiquidTheme.lime : .gray)
            )
        }
        .frame(width: 122, height: 122)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black.opacity(0.22)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(LiquidTheme.limeBorder(active: enabled), lineWidth: 1))
        .drawingGroup()
    }
}

// MARK: - Space Reverb & 3D Stage (Rotary Knobs)
private struct ReverbModuleCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "Space Reverb & Stage",
            icon: "sparkles.tv.fill",
            accent: LiquidTheme.violet,
            trailing: AnyView(
                Toggle("", isOn: Binding(get: { app.params.reverbEnabled }, set: { app.params.reverbEnabled = $0; app.activePresetID = "custom" }))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(LiquidTheme.violet)
                    .labelsHidden()
            )
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    RotaryKnob(
                        label: "SIZE",
                        value: Binding(get: { Double(app.params.reverbSize) }, set: { app.params.reverbSize = Float($0) }),
                        range: 0...0.95,
                        defaultValue: 0.52,
                        valueText: "\(Int(app.params.reverbSize * 100))%",
                        tint: LiquidTheme.violet,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "DAMP",
                        value: Binding(get: { Double(app.params.reverbDamping) }, set: { app.params.reverbDamping = Float($0) }),
                        range: 0...0.95,
                        defaultValue: 0.45,
                        valueText: "\(Int(app.params.reverbDamping * 100))%",
                        tint: LiquidTheme.cyan,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "MIX",
                        value: Binding(get: { Double(app.params.reverbMix) }, set: { app.params.reverbMix = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.22,
                        valueText: "\(Int(app.params.reverbMix * 100))%",
                        tint: LiquidTheme.mint,
                        size: 54
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "3D WIDTH",
                        value: Binding(get: { Double(app.params.stereoWidth) }, set: { app.params.stereoWidth = Float($0) }),
                        range: 0...2.0,
                        defaultValue: 1.25,
                        valueText: "\(Int(app.params.stereoWidth * 100))%",
                        tint: LiquidTheme.lime,
                        size: 54
                    ) { app.activePresetID = "custom" }
                }

                Divider().overlay(Color.white.opacity(0.08))

                Toggle(isOn: Binding(get: { app.params.monoBassEnabled }, set: { app.params.monoBassEnabled = $0; app.activePresetID = "custom" })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Sub-Bass Mono Maker (<120 Hz)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Keeps low bass tight & punchy while highs stay wide")
                            .font(.system(size: 9.2))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(LiquidTheme.lime)
            }
            .opacity(app.params.reverbEnabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - XBass, Exciter, Karaoke & 6-Band EQ
private struct GraphicEQAndToneCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(
            title: "XBass, Exciter & 6-Band EQ",
            icon: "dial.high.fill",
            accent: LiquidTheme.lime,
            trailing: AnyView(
                Button("Reset EQ") {
                    app.params.bassBoostDB = 0
                    app.params.bassWarmth = 0
                    app.params.exciterAmount = 0
                    app.params.vocalCutAmount = 0
                    app.params.eq60Hz = 0
                    app.params.eq150Hz = 0
                    app.params.eq400Hz = 0
                    app.params.eq1kHz = 0
                    app.params.eq3500Hz = 0
                    app.params.eq10kHz = 0
                    app.activePresetID = "custom"
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(LiquidTheme.textMuted)
                .buttonStyle(.plain)
            )
        ) {
            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    RotaryKnob(
                        label: "XBASS",
                        value: Binding(get: { Double(app.params.bassBoostDB) }, set: { app.params.bassBoostDB = Float($0) }),
                        range: 0...14,
                        defaultValue: 4.5,
                        valueText: String(format: "+%.1f", app.params.bassBoostDB),
                        tint: LiquidTheme.lime,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "WARMTH",
                        value: Binding(get: { Double(app.params.bassWarmth) }, set: { app.params.bassWarmth = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.25,
                        valueText: "\(Int(app.params.bassWarmth * 100))%",
                        tint: LiquidTheme.amber,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "EXCITER",
                        value: Binding(get: { Double(app.params.exciterAmount) }, set: { app.params.exciterAmount = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.25,
                        valueText: "\(Int(app.params.exciterAmount * 100))%",
                        tint: LiquidTheme.mint,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "VOCAL CUT",
                        value: Binding(get: { Double(app.params.vocalCutAmount) }, set: { app.params.vocalCutAmount = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.0,
                        valueText: "\(Int(app.params.vocalCutAmount * 100))%",
                        tint: LiquidTheme.cyan,
                        size: 52
                    ) { app.activePresetID = "custom" }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack(spacing: 10) {
                    EQBandColumn(label: "60Hz", value: Binding(get: { app.params.eq60Hz }, set: { app.params.eq60Hz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.lime)
                    EQBandColumn(label: "150", value: Binding(get: { app.params.eq150Hz }, set: { app.params.eq150Hz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.lime)
                    EQBandColumn(label: "400", value: Binding(get: { app.params.eq400Hz }, set: { app.params.eq400Hz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.mint)
                    EQBandColumn(label: "1K", value: Binding(get: { app.params.eq1kHz }, set: { app.params.eq1kHz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.mint)
                    EQBandColumn(label: "3.5K", value: Binding(get: { app.params.eq3500Hz }, set: { app.params.eq3500Hz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.cyan)
                    EQBandColumn(label: "10K", value: Binding(get: { app.params.eq10kHz }, set: { app.params.eq10kHz = $0; app.activePresetID = "custom" }), tint: LiquidTheme.violet)
                }
                .frame(height: 128)
            }
        }
    }
}

private struct EQBandColumn: View {
    let label: String
    @Binding var value: Float
    let tint: Color

    var body: some View {
        VStack(spacing: 5) {
            Text(String(format: "%+.0f", value))
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(value == 0 ? LiquidTheme.textMuted : tint)

            GeometryReader { geo in
                let h = geo.size.height
                let norm = CGFloat((value + 12.0) / 24.0)
                let yMid = h * 0.5
                let yPos = h * (1.0 - norm)

                ZStack {
                    Capsule()
                        .fill(Color.black.opacity(0.28))
                        .frame(width: 9)

                    Rectangle()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 18, height: 1)
                        .position(x: geo.size.width / 2, y: yMid)

                    Capsule()
                        .fill(tint)
                        .frame(width: 7, height: max(2, abs(yPos - yMid)))
                        .position(x: geo.size.width / 2, y: (yPos + yMid) / 2)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 15, height: 15)
                        .shadow(color: tint.opacity(0.8), radius: 5)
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
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(LiquidTheme.textMuted)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - DSP Dynamics & Master Output (Rotary Knobs)
private struct DynamicsAndStageCard: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        GlassCard(title: "DSP Dynamics & Master", icon: "bolt.shield.fill", accent: LiquidTheme.amber) {
            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    RotaryKnob(
                        label: "PUNCH",
                        value: Binding(get: { Double(app.params.compAmount) }, set: { app.params.compAmount = Float($0) }),
                        range: 0...1.0,
                        defaultValue: 0.35,
                        valueText: "\(Int(app.params.compAmount * 100))%",
                        tint: LiquidTheme.amber,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "MAKEUP",
                        value: Binding(get: { Double(app.params.compMakeupDB) }, set: { app.params.compMakeupDB = Float($0) }),
                        range: 0...10,
                        defaultValue: 1.5,
                        valueText: String(format: "+%.1f", app.params.compMakeupDB),
                        tint: LiquidTheme.amber,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "PREAMP",
                        value: Binding(get: { Double(app.params.inputGainDB) }, set: { app.params.inputGainDB = Float($0) }),
                        range: -12...12,
                        defaultValue: 0.0,
                        valueText: String(format: "%+.1f", app.params.inputGainDB),
                        tint: LiquidTheme.cyan,
                        size: 52
                    ) { app.activePresetID = "custom" }

                    RotaryKnob(
                        label: "MASTER",
                        value: Binding(get: { Double(app.params.masterGainDB) }, set: { app.params.masterGainDB = Float($0) }),
                        range: -20...6,
                        defaultValue: 0.0,
                        valueText: String(format: "%+.1f", app.params.masterGainDB),
                        tint: LiquidTheme.lime,
                        size: 52
                    ) { app.activePresetID = "custom" }
                }

                Divider().overlay(Color.white.opacity(0.08))

                Toggle(isOn: Binding(get: { app.params.nightModeEnabled }, set: { app.params.nightModeEnabled = $0; app.activePresetID = "custom" })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Night Mode Loudness Contour")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Rich, balanced sound & softer highs at low volume")
                            .font(.system(size: 9.2))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(LiquidTheme.violet)

                Toggle(isOn: Binding(get: { app.params.limiterEnabled }, set: { app.params.limiterEnabled = $0 })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Anti-Distortion Safe Limiter")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                        Text("Protects speakers from clipping on heavy bass & echo")
                            .font(.system(size: 9.2))
                            .foregroundColor(LiquidTheme.textMuted)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(LiquidTheme.lime)

                HStack(spacing: 8) {
                    Image(systemName: "hand.draw.fill")
                        .font(.system(size: 11))
                        .foregroundColor(LiquidTheme.lime)
                    Text("Tip: Knobs ko upar/neeche drag karo adjust karne ke liye, double-click se reset hota hai!")
                        .font(.system(size: 9.6))
                        .foregroundColor(LiquidTheme.textMuted)
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LiquidTheme.lime.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LiquidTheme.lime.opacity(0.20), lineWidth: 0.8))
            }
        }
    }
}
