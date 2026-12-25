# Sound Studio (macOS)

A native macOS real-time **Echo, 8D Spatial Audio, Bass Boost & DSP studio** for **Spotify** and **Bluetooth speakers** (including boAt, JBL, Sony, Marshall, and more) — built in pure Swift/SwiftUI with zero third-party audio drivers (no BlackHole required).

> **Disclaimer:** This is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Spotify or any speaker manufacturer.

---

## Features

- **Bluetooth Speaker Control**
  - Lists paired Bluetooth speakers and auto-highlights audio devices (including `boAt` / `Stone` / `Rockerz` / `Airdopes` / `PartyPal` / `Aavante` models)
  - Direct **Connect / Disconnect**, output speaker routing, **Set Mac Default** shortcut, and hardware volume + mute control
- **Spotify Controller**
  - Live track title, artist, seek bar, **Play / Pause**, **Next / Previous**, **Shuffle / Repeat**, and Spotify volume control via AppleScript
- **Direct Audio Capture (Zero Virtual Driver)**
  - Uses macOS **CoreAudio Process Tap** (`AudioHardwareCreateProcessTap`) to tap **Spotify Only** or **All System Audio**
  - Automatically mutes dry Spotify audio only while DSP is active and restores normal audio on stop/quit
- **Real-Time Echo & DSP Engine**
  - **Stereo Echo / Ping-Pong Delay:** 60–1200 ms (`Slap`, `Room`, `Hall`, `Stadium`), feedback, wet mix, warm low-pass tone filter, and `L ⇄ R` Ping-Pong stereo bounce
  - **Space Reverb:** Algorithmic Schroeder/Freeverb-style reverb (room size, damping, wet mix)
  - **XBass & 6-Band EQ:** `60 Hz`, `150`, `400`, `1K`, `3.5K`, `10K` vertical EQ faders + XBass boost + harmonic warmth
  - **DSP Dynamics & Limiter:** Mid/Side stereo widener (0–200%), compressor punch, makeup gain, input preamp, master output, and soft-clip anti-distortion limiter
- **8D Spatial Orbit Audio**
  - Psychoacoustic 360° orbiting engine combining **equal-power panning**, **Haas Interaural Time Delay (0.55 ms)**, and **front/back HRTF head-shadow filtering**
  - Modes: `360° Clockwise`, `360° Reverse`, and `Pendulum L⇄R`
  - Live **360° Orbit Radar** synced to real-time audio position + header quick `8D` toggle
- **Presets & Visualizer**
  - 8 built-in presets (`Bass Extreme`, `Concert Echo Hall`, `Night Vibe / Lo-Fi`, `Party / DJ Punch`, `Vocal Crystal`, `8D Audio Orbit`, `3D Spatial Stage`, `Flat / Pure`)
  - **Save / Delete Custom Presets** persisted locally via `UserDefaults`
  - Live spectrum analyzer, stereo waveform, L/R peak meters, **DSP ON / BYPASSED (A/B compare)**, and built-in **Test Beat** generator

---

## Requirements

- **macOS 14.2+** (uses CoreAudio Process Tap API)
- **Apple Silicon** (tested on `arm64`, Swift 5 mode via Apple Command Line Tools — full Xcode not required)
- **Python 3** (used by `build.sh` to package `AppIcon.icns`)
- **Spotify.app** (optional for testing — built-in **Test Beat** works standalone)

---

## Build & Run

```bash
chmod +x build.sh
./build.sh
open "Sound Studio.app"
```

To build a release archive to attach to GitHub Releases:

```bash
zip -r "Sound-Studio-v1.1.0-macOS.zip" "Sound Studio.app"
```

---

## macOS Permissions

On first launch, allow these prompts so all features work:

1. **Screen & System Audio Recording** — captures Spotify / system audio for real-time Echo, 8D & DSP processing
2. **Bluetooth** — lists, connects, and disconnects paired speakers
3. **Automation (Spotify)** — reads now-playing metadata and controls playback

---

## Project Structure

```text
SoundStudio/
├── Sources/
│   ├── DSPModels.swift          # Parameters, Codable migration, built-in presets
│   ├── DSPEngine.swift          # Real-time lock-free EQ, XBass, Echo, Reverb, 8D & Limiter
│   ├── CoreAudioManager.swift   # CoreAudio Process Tap, Aggregate Device, hardware volume
│   ├── BluetoothController.swift# IOBluetooth speaker discovery & connect/disconnect
│   ├── SpotifyController.swift  # AppleScript Spotify playback & metadata bridge
│   ├── AppState.swift           # Central ObservableObject state & preset persistence
│   ├── ContentView.swift        # Native dark-mode SwiftUI studio UI & 8D radar
│   └── main.swift               # App lifecycle & safe CoreAudio teardown on exit
├── make_icon.swift              # Procedural 1024x1024 CoreGraphics app icon generator
├── build.sh                     # Compiles binary, packages icon & Info.plist, ad-hoc signs
├── .gitignore
└── README.md
```

---

## Notes & Limitations

- Proprietary vendor app features (such as internal speaker LED light modes over vendor-specific BLE protocols) are not supported.
- **8D Audio** sounds most immersive on headphones/earphones or wide stereo Bluetooth speakers.
