# Sound Studio v2.0 (macOS — Liquid Glass Edition)

A native macOS real-time **Echo, 8D Spatial Audio, Karaoke Vocal Cut, Air Exciter, Bass Boost & DSP studio** for **Spotify** and **Bluetooth speakers** — redesigned with an **iOS 27 Liquid Glass + Electric Lime** transparent frosted interface and **tactile rotary knobs**, with zero third-party audio drivers (no BlackHole required).

> **Disclaimer:** This is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Spotify or any speaker manufacturer.

---

## What's New in v2.0 — Liquid Glass Edition

- **iOS 27 Liquid Glass Theme:** Real behind-window macOS frosted translucency (`NSVisualEffectView`), clear glass cards with specular edge highlights, floating pill toolbar, and **Electric Lime + Clear Mint** accents
- **Glass Clarity Control:** Live **Frosted ↔ Ultra Clear** transparency slider right in the header popover
- **Interactive Hardware Rotary Knobs:** Linear vertical-drag + double-click-to-reset knobs with glowing radial arcs across **8D Orbit**, **Echo**, **Reverb & Stage**, **XBass / Exciter / Vocal Cut**, and **Dynamics & Master**
- **Air / Harmonic Exciter:** Adds crisp high-frequency harmonic sparkle (>3.2 kHz) to dull Bluetooth speakers
- **Karaoke / Vocal Cut Mode:** Strips center-panned vocals (>175 Hz) while keeping stereo instrumentation & sub-bass punch intact
- **Sub-Bass Mono Maker (<120 Hz):** Keeps low bass tight and phase-accurate when 3D Width or 8D is active
- **Night Mode Loudness Contour:** Smooth dynamic leveling + gentle top-end softening for rich low-volume listening
- **Live Signal-Chain Badges:** Displays active DSP processors (`MONO <120Hz`, `EXCITER`, `KARAOKE`, `NIGHT`, `LIMITER`) above the spectrum visualizer
- **2 New Signature Presets:** `Liquid Lime` and `Karaoke Mode` (10 built-in presets total)

---

## Features

- **Bluetooth Speaker Control:** Auto-highlights audio devices (including `boAt`, `Stone`, `Rockerz`, `Airdopes`, `PartyPal`, `JBL`, `Sony`), Connect/Disconnect, **Set Mac Default**, hardware volume & mute
- **Spotify Controller:** Live track metadata, seek bar, Play/Pause, Next/Prev, Shuffle/Repeat, Spotify volume
- **Zero-Driver Audio Capture:** Uses macOS **CoreAudio Process Tap** (`AudioHardwareCreateProcessTap`) for **Spotify Only** or **All System Audio**
- **8D Spatial Orbit Audio:** Equal-power 360° orbit + Haas ITD (0.55 ms) + front/back HRTF head-shadow filter + live **360° Orbit Radar**
- **Echo, Reverb, XBass, 6-Band EQ & Limiter:** Ping-pong delay, Schroeder/Freeverb reverb, harmonic warmth, compressor punch, anti-distortion soft-clip limiter
- **Custom Presets & Test Beat:** Save/delete custom presets locally + built-in demo groove to audition DSP without Spotify open

---

## Requirements

- **macOS 14.2+** (CoreAudio Process Tap API)
- **Apple Silicon** (`arm64`, Swift Command Line Tools — full Xcode not required)
- **Python 3** (packages `AppIcon.icns`)
- **Spotify.app** (optional — built-in **Test Beat** works standalone)

---

## Build & Run

```bash
chmod +x build.sh
./build.sh
open "Sound Studio.app"
```

---

## macOS Permissions

On first launch, allow:
1. **Screen & System Audio Recording** — captures Spotify / system audio for real-time DSP
2. **Bluetooth** — discovers, connects, and disconnects paired speakers
3. **Automation (Spotify)** — reads now-playing track info and controls playback

---

## Project Structure

```text
SoundStudio/
├── Sources/
│   ├── DSPModels.swift          # Parameters, backward-compatible Codable, 10 built-in presets
│   ├── DSPEngine.swift          # Lock-free EQ, XBass, Exciter, Karaoke, Mono Bass, Echo, Reverb, 8D & Limiter
│   ├── CoreAudioManager.swift   # CoreAudio Process Tap, Aggregate Device, hardware volume
│   ├── BluetoothController.swift# IOBluetooth speaker discovery & connect/disconnect
│   ├── SpotifyController.swift  # AppleScript Spotify playback & metadata bridge
│   ├── AppState.swift           # ObservableObject state, glass clarity & preset persistence
│   ├── ContentView.swift        # iOS 27 Liquid Glass UI, RotaryKnob, 8D radar & visualizer
│   └── main.swift               # Transparent glass window chrome & safe CoreAudio teardown
├── make_icon.swift              # Procedural Liquid Glass Lime app icon generator
├── build.sh                     # Compiles binary, packages icon & Info.plist, ad-hoc signs
├── .gitignore
└── README.md
```
