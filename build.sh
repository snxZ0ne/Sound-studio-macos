#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Sound Studio"
APP_BUNDLE="${PROJECT_DIR}/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"

echo "1/4 Generating app icon..."
rm -f "${PROJECT_DIR}/AppIcon_1024.png"
swift "${PROJECT_DIR}/make_icon.swift" "${PROJECT_DIR}/AppIcon_1024.png"

echo "2/4 Creating app bundle structure..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"
python3 -c "
import struct
data = open('${PROJECT_DIR}/AppIcon_1024.png', 'rb').read()
chunk = b'ic10' + struct.pack('>I', len(data) + 8) + data
icns = b'icns' + struct.pack('>I', len(chunk) + 8) + chunk
open('${RESOURCES_DIR}/AppIcon.icns', 'wb').write(icns)
"
rm -f "${PROJECT_DIR}/AppIcon_1024.png"

echo "3/4 Compiling native macOS Swift binary..."
swiftc \
  -swift-version 5 \
  -O \
  -parse-as-library \
  -target arm64-apple-macosx14.2 \
  -o "${MACOS_DIR}/${APP_NAME}" \
  "${PROJECT_DIR}/Sources/DSPModels.swift" \
  "${PROJECT_DIR}/Sources/DSPEngine.swift" \
  "${PROJECT_DIR}/Sources/CoreAudioManager.swift" \
  "${PROJECT_DIR}/Sources/BluetoothController.swift" \
  "${PROJECT_DIR}/Sources/SpotifyController.swift" \
  "${PROJECT_DIR}/Sources/MobileBridgeServer.swift" \
  "${PROJECT_DIR}/Sources/AppState.swift" \
  "${PROJECT_DIR}/Sources/ContentView.swift" \
  "${PROJECT_DIR}/Sources/main.swift" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Foundation \
  -framework CoreAudio \
  -framework AudioToolbox \
  -framework IOBluetooth \
  -framework Network \
  -framework CoreImage \
  -framework Combine

echo "4/4 Writing Info.plist & signing bundle..."
cat > "${CONTENTS}/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Sound Studio</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.soundstudio.mac</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Sound Studio</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.2.0</string>
    <key>CFBundleVersion</key>
    <string>6</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.2</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAudioCaptureUsageDescription</key>
    <string>Sound Studio captures Spotify or system audio to apply real-time Echo, 8D Spatial Audio, Reverb, Bass Boost, and DSP effects before sending it to your Bluetooth speaker.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>Sound Studio uses Bluetooth to detect, connect, and control your paired speakers.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Sound Studio controls Spotify playback (play/pause, next, previous, volume, and track info).</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Sound Studio hosts a local Wi-Fi remote and live audio stream so you can control and listen on your iPhone.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "${APP_BUNDLE}"
echo "SUCCESS: Built ${APP_BUNDLE}"
