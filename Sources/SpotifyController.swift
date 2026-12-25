import Foundation
import AppKit

final class SpotifyController {
    private let queue = DispatchQueue(label: "com.soundstudio.spotify", qos: .utility)

    func isSpotifyRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
    }

    func openOrFocusSpotify() {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").first {
            app.activate()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func fetchState(completion: @escaping (SpotifyTrackInfo) -> Void) {
        guard isSpotifyRunning() else {
            completion(SpotifyTrackInfo(isRunning: false, isPlaying: false, title: "Spotify Band Hai", artist: "Play dabao ya Spotify open karo"))
            return
        }

        queue.async {
            let script = """
            tell application "Spotify"
                set pState to (player state as string)
                set sVol to sound volume
                set shuf to shuffling
                set rep to repeating
                if pState is "stopped" then
                    return "STOPPED|||" & sVol & "|||" & shuf & "|||" & rep
                end if
                set tName to name of current track
                set tArtist to artist of current track
                set tAlbum to album of current track
                set tDur to duration of current track
                set tPos to player position
                return pState & "|||" & sVol & "|||" & shuf & "|||" & rep & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & tDur & "|||" & tPos
            end tell
            """
            let raw = self.runAppleScript(script)
            var info = SpotifyTrackInfo()
            info.isRunning = true

            if let output = raw {
                let parts = output.components(separatedBy: "|||")
                if parts.count >= 4 {
                    let state = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    info.isPlaying = (state == "playing")
                    info.volume = Double(parts[1].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 80
                    info.isShuffling = parts[2].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "true"
                    info.isRepeating = parts[3].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "true"

                    if parts.count >= 9 {
                        info.title = parts[4]
                        info.artist = parts[5]
                        info.album = parts[6]
                        let durMs = Double(parts[7].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                        info.duration = durMs > 1000 ? durMs / 1000.0 : durMs
                        info.position = Double(parts[8].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                    } else {
                        info.title = "Spotify Ready"
                        info.artist = "Play a track to add Echo & DSP"
                    }
                }
            } else {
                info.title = "Spotify Permission Needed"
                info.artist = "Allow Automation control in macOS prompt"
            }

            DispatchQueue.main.async {
                completion(info)
            }
        }
    }

    func playPause() {
        guard isSpotifyRunning() else { openOrFocusSpotify(); return }
        runAsync("tell application \"Spotify\" to playpause")
    }

    func nextTrack() {
        guard isSpotifyRunning() else { return }
        runAsync("tell application \"Spotify\" to next track")
    }

    func previousTrack() {
        guard isSpotifyRunning() else { return }
        runAsync("tell application \"Spotify\" to previous track")
    }

    func setVolume(_ volume: Double) {
        guard isSpotifyRunning() else { return }
        let clamped = Int(max(0, min(100, volume.rounded())))
        runAsync("tell application \"Spotify\" to set sound volume to \(clamped)")
    }

    func seek(to seconds: Double) {
        guard isSpotifyRunning() else { return }
        let safe = max(0, seconds)
        runAsync("tell application \"Spotify\" to set player position to \(safe)")
    }

    func toggleShuffle(_ enabled: Bool) {
        guard isSpotifyRunning() else { return }
        runAsync("tell application \"Spotify\" to set shuffling to \(enabled ? "true" : "false")")
    }

    func toggleRepeat(_ enabled: Bool) {
        guard isSpotifyRunning() else { return }
        runAsync("tell application \"Spotify\" to set repeating to \(enabled ? "true" : "false")")
    }

    private func runAsync(_ source: String) {
        queue.async { [weak self] in
            _ = self?.runAppleScript(source)
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        var errorDict: NSDictionary?
        guard let appleScript = NSAppleScript(source: source) else { return nil }
        let result = appleScript.executeAndReturnError(&errorDict)
        if errorDict != nil { return nil }
        return result.stringValue
    }
}
