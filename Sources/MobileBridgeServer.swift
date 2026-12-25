import Foundation
import Network
import Darwin

final class MobileBridgeServer {
    private let dspEngine: DSPEngine
    private let queue = DispatchQueue(label: "com.soundstudio.mobilebridge", qos: .userInitiated)
    private var listener: NWListener?
    private var streamConnections: [ObjectIdentifier: StreamSession] = [:]

    private(set) var port: UInt16 = 8765
    private(set) var isRunning: Bool = false

    var onGetStateJSON: (() -> [String: Any])?
    var onCommand: (([String: Any]) -> Void)?
    var onListenerCountChanged: ((Int) -> Void)?

    private final class StreamSession {
        let connection: NWConnection
        var cursorFrame: Int64
        var timer: DispatchSourceTimer?
        var isClosed = false

        init(connection: NWConnection, startFrame: Int64) {
            self.connection = connection
            self.cursorFrame = startFrame
        }
    }

    init(dspEngine: DSPEngine) {
        self.dspEngine = dspEngine
    }

    deinit {
        stop()
    }

    static func isTailscaleCGNAT(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        return parts[0] == 100 && parts[1] >= 64 && parts[1] <= 127
    }

    static func tailscaleIP() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let addr = current.pointee.ifa_addr.pointee
            if (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING),
               addr.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(current.pointee.ifa_addr, socklen_t(addr.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: hostname)
                    let name = String(cString: current.pointee.ifa_name)
                    if name.hasPrefix("utun") && isTailscaleCGNAT(ip) {
                        return ip
                    }
                    if isTailscaleCGNAT(ip) {
                        return ip
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return nil
    }

    static func isTailscaleInstalled() -> Bool {
        FileManager.default.fileExists(atPath: "/Applications/Tailscale.app")
    }

    static func localWiFiIP() -> String {
        let address = "127.0.0.1"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return address }
        defer { freeifaddrs(ifaddr) }

        var fallbackIP: String?
        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let addr = current.pointee.ifa_addr.pointee
            if (flags & (IFF_UP | IFF_RUNNING | IFF_LOOPBACK)) == (IFF_UP | IFF_RUNNING),
               addr.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(current.pointee.ifa_addr, socklen_t(addr.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: hostname)
                    let name = String(cString: current.pointee.ifa_name)
                    if name == "en0" || name == "en1" {
                        return ip
                    }
                    if !ip.hasPrefix("169.254.") && !isTailscaleCGNAT(ip) {
                        fallbackIP = ip
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return fallbackIP ?? address
    }

    var wifiURLString: String {
        "http://\(Self.localWiFiIP()):\(port)"
    }

    var tailscaleURLString: String? {
        Self.tailscaleIP().map { "http://\($0):\(port)" }
    }

    var urlString: String {
        tailscaleURLString ?? wifiURLString
    }

    func start(preferredPort: UInt16 = 8765, completion: ((Bool, String) -> Void)? = nil) {
        stop()
        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let nwPort = NWEndpoint.Port(rawValue: preferredPort) ?? 8765
            let newListener = try NWListener(using: params, on: nwPort)
            port = preferredPort

            newListener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isRunning = true
                    completion?(true, self.urlString)
                case .failed(let err):
                    self.isRunning = false
                    completion?(false, "Server error: \(err.localizedDescription)")
                case .cancelled:
                    self.isRunning = false
                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] conn in
                self?.handleNewConnection(conn)
            }

            listener = newListener
            newListener.start(queue: queue)
        } catch {
            completion?(false, "Port \(preferredPort) start nahi hua: \(error.localizedDescription)")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        for (_, session) in streamConnections {
            session.isClosed = true
            session.timer?.cancel()
            session.connection.cancel()
        }
        streamConnections.removeAll()
        dspEngine.setStreamListenersActive(false)
        DispatchQueue.main.async { [weak self] in
            self?.onListenerCountChanged?(0)
        }
    }

    private func handleNewConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        readHTTPRequest(conn: conn, buffer: Data())
    }

    private func readHTTPRequest(conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            if error != nil { conn.cancel(); return }

            var acc = buffer
            if let data { acc.append(data) }

            let sep = Data("\r\n\r\n".utf8)
            if let headerRange = acc.range(of: sep) {
                let headerData = acc.subdata(in: 0..<headerRange.lowerBound)
                let bodyStart = headerRange.upperBound
                let headerStr = String(data: headerData, encoding: .utf8) ?? ""
                let lines = headerStr.components(separatedBy: "\r\n")
                let reqLine = lines.first?.components(separatedBy: " ") ?? []
                let method = reqLine.count > 0 ? reqLine[0] : "GET"
                let rawPath = reqLine.count > 1 ? reqLine[1] : "/"
                let path = rawPath.components(separatedBy: "?").first ?? "/"

                var contentLength = 0
                var rangeHeader: String?
                for line in lines.dropFirst() {
                    let lower = line.lowercased()
                    if lower.hasPrefix("content-length:") {
                        let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                        contentLength = Int(val) ?? 0
                    } else if lower.hasPrefix("range:") {
                        rangeHeader = line.dropFirst("range:".count).trimmingCharacters(in: .whitespaces)
                    }
                }

                let currentBodyLen = acc.count - bodyStart
                if currentBodyLen < contentLength && !isComplete {
                    self.readHTTPRequest(conn: conn, buffer: acc)
                    return
                }

                let bodyData = acc.subdata(in: bodyStart..<acc.count)
                self.routeRequest(conn: conn, method: method, path: path, body: bodyData, rangeHeader: rangeHeader)
            } else if !isComplete && acc.count < 32768 {
                self.readHTTPRequest(conn: conn, buffer: acc)
            } else {
                conn.cancel()
            }
        }
    }

    private func routeRequest(conn: NWConnection, method: String, path: String, body: Data, rangeHeader: String? = nil) {
        if method == "OPTIONS" {
            sendResponse(conn: conn, status: "204 No Content", contentType: "text/plain", body: Data())
            return
        }

        switch (method, path) {
        case ("GET", "/"), ("GET", "/index.html"):
            let html = Data(Self.mobileHTML.utf8)
            sendResponse(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8", body: html)

        case ("GET", "/api/state"):
            DispatchQueue.main.async { [weak self] in
                guard let self else { conn.cancel(); return }
                var dict = self.onGetStateJSON?() ?? [:]
                dict["sampleRate"] = self.dspEngine.currentSampleRateValue
                dict["listeners"] = self.streamConnections.count
                let data = (try? JSONSerialization.data(withJSONObject: dict)) ?? Data("{}".utf8)
                self.queue.async {
                    self.sendResponse(conn: conn, status: "200 OK", contentType: "application/json", body: data)
                }
            }

        case ("POST", "/api/control"):
            if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
                DispatchQueue.main.async { [weak self] in
                    self?.onCommand?(obj)
                }
            }
            sendResponse(conn: conn, status: "200 OK", contentType: "application/json", body: Data("{\"ok\":true}".utf8))

        case ("HEAD", "/stream.wav"):
            let hdr = "HTTP/1.1 200 OK\r\nContent-Type: audio/wav\r\nAccept-Ranges: bytes\r\nCache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            conn.send(content: Data(hdr.utf8), completion: .contentProcessed { _ in conn.cancel() })

        case ("GET", "/stream.wav"):
            startWAVStream(conn: conn, rangeHeader: rangeHeader)

        case ("GET", "/stream.pcm"):
            startPCMStream(conn: conn)

        default:
            sendResponse(conn: conn, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
        }
    }

    static func makeWAVHeader(sampleRate: UInt32, channels: UInt16 = 2, bitsPerSample: UInt16 = 16) -> Data {
        let dataSize: UInt32 = 0x7FFF_F000
        let riffSize: UInt32 = dataSize &+ 36
        let byteRate: UInt32 = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign: UInt16 = channels * (bitsPerSample / 8)

        var header = Data()
        header.append(contentsOf: "RIFF".utf8)
        var leRiff = riffSize.littleEndian
        header.append(Data(bytes: &leRiff, count: 4))
        header.append(contentsOf: "WAVE".utf8)
        header.append(contentsOf: "fmt ".utf8)
        var fmtSize: UInt32 = UInt32(16).littleEndian
        header.append(Data(bytes: &fmtSize, count: 4))
        var audioFmt: UInt16 = UInt16(1).littleEndian // PCM
        header.append(Data(bytes: &audioFmt, count: 2))
        var ch = channels.littleEndian
        header.append(Data(bytes: &ch, count: 2))
        var sr = sampleRate.littleEndian
        header.append(Data(bytes: &sr, count: 4))
        var br = byteRate.littleEndian
        header.append(Data(bytes: &br, count: 4))
        var ba = blockAlign.littleEndian
        header.append(Data(bytes: &ba, count: 2))
        var bps = bitsPerSample.littleEndian
        header.append(Data(bytes: &bps, count: 2))
        header.append(contentsOf: "data".utf8)
        var ds = dataSize.littleEndian
        header.append(Data(bytes: &ds, count: 4))
        return header
    }

    private func startWAVStream(conn: NWConnection, rangeHeader: String?) {
        let sr = UInt32(max(8000, dspEngine.currentSampleRateValue))
        let wavHeader = Self.makeWAVHeader(sampleRate: sr)

        // iOS Safari AVPlayer probes with "Range: bytes=0-1" before live playback!
        if let rh = rangeHeader, rh.lowercased().hasPrefix("bytes=0-1") {
            let probe = wavHeader.prefix(2)
            let hdr = "HTTP/1.1 206 Partial Content\r\nContent-Type: audio/wav\r\nContent-Range: bytes 0-1/2147479588\r\nContent-Length: 2\r\nAccept-Ranges: bytes\r\nCache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            var resp = Data(hdr.utf8)
            resp.append(probe)
            conn.send(content: resp, completion: .contentProcessed { _ in conn.cancel() })
            return
        }

        let id = ObjectIdentifier(conn)
        // Start slightly behind live edge so iOS buffers cleanly for lock-screen background play
        let startFrame = max(0, dspEngine.currentStreamWriteFrame() - Int64(Double(sr) * 0.25))
        let session = StreamSession(connection: conn, startFrame: startFrame)
        streamConnections[id] = session
        dspEngine.setStreamListenersActive(true)
        let count = streamConnections.count
        DispatchQueue.main.async { [weak self] in
            self?.onListenerCountChanged?(count)
        }

        // Send infinite-length raw WAV stream (NO chunked encoding — iOS AVPlayer prefers raw stream!)
        let header = "HTTP/1.1 200 OK\r\nContent-Type: audio/wav\r\nAccept-Ranges: none\r\nCache-Control: no-store, no-cache\r\nPragma: no-cache\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
        var initial = Data(header.utf8)
        initial.append(wavHeader)

        conn.send(content: initial, completion: .contentProcessed { [weak self] err in
            guard let self else { return }
            if err != nil {
                self.closeStream(id: id)
                return
            }

            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(40))
            timer.setEventHandler { [weak self] in
                guard let self, let sess = self.streamConnections[id], !sess.isClosed else { return }
                let (pcm, nextFrame) = self.dspEngine.readStreamPCM(fromFrame: sess.cursorFrame, maxFrames: 4096)
                sess.cursorFrame = nextFrame
                guard !pcm.isEmpty else { return }

                sess.connection.send(content: pcm, completion: .contentProcessed { [weak self] sendErr in
                    if sendErr != nil {
                        self?.closeStream(id: id)
                    }
                })
            }
            session.timer = timer
            timer.resume()
        })
    }

    private func sendResponse(conn: NWConnection, status: String, contentType: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nAccess-Control-Allow-Headers: Content-Type\r\nConnection: close\r\n\r\n"
        var payload = Data(header.utf8)
        payload.append(body)
        conn.send(content: payload, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func startPCMStream(conn: NWConnection) {
        let sr = dspEngine.currentSampleRateValue
        let id = ObjectIdentifier(conn)

        // Start slightly behind live edge for smooth zero-dropout Wi-Fi start
        let startFrame = max(0, dspEngine.currentStreamWriteFrame() - Int64(sr / 10))
        let session = StreamSession(connection: conn, startFrame: startFrame)
        streamConnections[id] = session
        dspEngine.setStreamListenersActive(true)
        let count = streamConnections.count
        DispatchQueue.main.async { [weak self] in
            self?.onListenerCountChanged?(count)
        }

        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nTransfer-Encoding: chunked\r\nCache-Control: no-store\r\nX-Sample-Rate: \(sr)\r\nX-Channels: 2\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Expose-Headers: X-Sample-Rate, X-Channels\r\nConnection: keep-alive\r\n\r\n"

        conn.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] err in
            guard let self else { return }
            if err != nil {
                self.closeStream(id: id)
                return
            }

            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + .milliseconds(25), repeating: .milliseconds(40))
            timer.setEventHandler { [weak self] in
                guard let self, let sess = self.streamConnections[id], !sess.isClosed else { return }
                let (pcm, nextFrame) = self.dspEngine.readStreamPCM(fromFrame: sess.cursorFrame, maxFrames: 4096)
                sess.cursorFrame = nextFrame
                guard !pcm.isEmpty else { return }

                let chunkHeader = String(format: "%x\r\n", pcm.count)
                var chunk = Data(chunkHeader.utf8)
                chunk.append(pcm)
                chunk.append(Data("\r\n".utf8))

                sess.connection.send(content: chunk, completion: .contentProcessed { [weak self] sendErr in
                    if sendErr != nil {
                        self?.closeStream(id: id)
                    }
                })
            }
            session.timer = timer
            timer.resume()
        })
    }

    private func closeStream(id: ObjectIdentifier) {
        guard let session = streamConnections.removeValue(forKey: id) else { return }
        session.isClosed = true
        session.timer?.cancel()
        session.connection.cancel()
        let count = streamConnections.count
        dspEngine.setStreamListenersActive(count > 0)
        DispatchQueue.main.async { [weak self] in
            self?.onListenerCountChanged?(count)
        }
    }

    // MARK: - iOS 27 Liquid Glass + Electric Lime Mobile Remote & Live Audio Web App
    private static let mobileHTML: String = #"""
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
<meta name="apple-mobile-web-app-title" content="Sound Studio" />
<meta name="theme-color" content="#08120c" />
<title>Sound Studio • iPhone</title>
<style>
  :root {
    --lime: #a3ff1f;
    --mint: #3df5c7;
    --cyan: #4ce0ff;
    --violet: #b87aff;
    --amber: #ffb833;
    --coral: #ff4d6b;
    --glass: rgba(255,255,255,0.085);
    --stroke: rgba(255,255,255,0.20);
  }
  * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
  body {
    margin: 0;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Rounded", sans-serif;
    color: #f5fff7;
    background:
      radial-gradient(circle at 12% 4%, rgba(163,255,31,0.26), transparent 44%),
      radial-gradient(circle at 92% 18%, rgba(61,245,199,0.20), transparent 40%),
      radial-gradient(circle at 50% 96%, rgba(87,214,20,0.18), transparent 46%),
      #060d09;
    min-height: 100vh;
    padding: calc(env(safe-area-inset-top) + 14px) 14px calc(env(safe-area-inset-bottom) + 28px);
  }
  .wrap { max-width: 440px; margin: 0 auto; display: flex; flex-direction: column; gap: 12px; }
  .brand {
    display: flex; align-items: center; justify-content: space-between;
    padding: 12px 14px; border-radius: 22px;
    background: var(--glass); border: 1px solid var(--stroke);
    backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px);
  }
  .logo { font-weight: 900; font-size: 18px; letter-spacing: 0.5px; }
  .logo span { color: var(--lime); }
  .badge {
    font-size: 10px; font-weight: 800; padding: 4px 9px; border-radius: 99px;
    background: rgba(163,255,31,0.18); color: var(--lime); border: 1px solid rgba(163,255,31,0.4);
  }
  .card {
    padding: 14px; border-radius: 22px;
    background: linear-gradient(145deg, rgba(255,255,255,0.11), rgba(255,255,255,0.04));
    border: 1px solid var(--stroke);
    backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
  }
  .title {
    font-size: 11px; font-weight: 800; letter-spacing: 1px; text-transform: uppercase;
    color: rgba(255,255,255,0.72); margin-bottom: 10px;
    display: flex; align-items: center; justify-content: space-between;
  }
  .listen-btn {
    width: 100%; border: none; border-radius: 999px; padding: 14px 18px;
    font-size: 15px; font-weight: 900; letter-spacing: 0.3px; cursor: pointer;
    color: #071403; background: linear-gradient(135deg, var(--lime), var(--mint));
    box-shadow: 0 8px 24px rgba(163,255,31,0.28);
    transition: transform .12s ease;
  }
  .listen-btn.on {
    color: #fff; background: linear-gradient(135deg, var(--coral), #c2183a);
    box-shadow: 0 8px 24px rgba(255,77,107,0.32);
  }
  .listen-btn:active { transform: scale(0.97); }
  .hint { font-size: 11px; color: rgba(255,255,255,0.60); margin-top: 8px; text-align: center; }
  .track { font-size: 16px; font-weight: 800; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .artist { font-size: 12px; color: rgba(255,255,255,0.62); margin-top: 2px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .transport { display: flex; justify-content: center; gap: 18px; margin-top: 12px; align-items: center; }
  .tbtn {
    border: 1px solid rgba(255,255,255,0.18); background: rgba(255,255,255,0.09);
    color: #fff; border-radius: 99px; width: 46px; height: 46px; font-size: 18px; font-weight: 800;
  }
  .tbtn.play { width: 58px; height: 58px; background: var(--lime); color: #071403; border-color: rgba(255,255,255,0.6); font-size: 22px; }
  .pills { display: grid; grid-template-columns: repeat(4, 1fr); gap: 7px; }
  .pill {
    border: 1px solid rgba(255,255,255,0.16); background: rgba(255,255,255,0.07);
    color: rgba(255,255,255,0.88); border-radius: 99px; padding: 9px 4px;
    font-size: 11.5px; font-weight: 800; text-align: center;
  }
  .pill.active { background: var(--lime); color: #071403; border-color: rgba(255,255,255,0.6); }
  .presets { display: grid; grid-template-columns: repeat(2, 1fr); gap: 7px; }
  .preset {
    border: 1px solid rgba(255,255,255,0.14); background: rgba(255,255,255,0.06);
    color: #fff; border-radius: 13px; padding: 10px; font-size: 12px; font-weight: 700; text-align: left;
  }
  .preset.active { border-color: var(--lime); background: rgba(163,255,31,0.18); color: var(--lime); }
  .slider-row { margin-bottom: 11px; }
  .slider-row:last-child { margin-bottom: 0; }
  .s-head { display: flex; justify-content: space-between; font-size: 12px; font-weight: 700; margin-bottom: 5px; }
  .s-val { color: var(--lime); font-family: ui-monospace, monospace; }
  input[type=range] {
    width: 100%; -webkit-appearance: none; appearance: none; height: 6px; border-radius: 99px;
    background: rgba(255,255,255,0.16); outline: none;
  }
  input[type=range]::-webkit-slider-thumb {
    -webkit-appearance: none; width: 22px; height: 22px; border-radius: 50%;
    background: var(--lime); border: 2px solid #fff; box-shadow: 0 2px 10px rgba(163,255,31,0.5);
  }
</style>
</head>
<body>
<div class="wrap">
  <div class="brand">
    <div class="logo"><span>SOUND</span> STUDIO</div>
    <div class="badge" id="statusBadge">CONNECTED</div>
  </div>

  <div class="card">
    <div class="title"><span>Live iPhone Audio Stream</span><span id="streamStat">OFF</span></div>
    <button class="listen-btn" id="listenBtn">🔊 Listen on iPhone</button>
    <div class="pills" style="grid-template-columns:1fr 1fr; margin-top:9px;">
      <button class="pill active" id="mBg" onclick="setStreamMode('bg')">🔒 Background Mode</button>
      <button class="pill" id="mLow" onclick="setStreamMode('low')">⚡ Low-Latency</button>
    </div>
    <div class="hint" id="streamHint">Background Mode keeps playing when iPhone is locked or in other apps!</div>
    <audio id="bgAudio" playsinline preload="none" style="display:none"></audio>
  </div>

  <div class="card">
    <div class="title"><span>Now Playing (Mac Spotify)</span><span id="engineTag">DSP</span></div>
    <div class="track" id="trackTitle">—</div>
    <div class="artist" id="trackArtist">Connecting to Mac...</div>
    <div class="transport">
      <button class="tbtn" onclick="cmd({action:'spotifyPrev'})">⏮</button>
      <button class="tbtn play" id="playBtn" onclick="cmd({action:'spotifyPlayPause'})">▶</button>
      <button class="tbtn" onclick="cmd({action:'spotifyNext'})">⏭</button>
    </div>
  </div>

  <div class="card">
    <div class="title"><span>Quick Modes</span></div>
    <div class="pills">
      <button class="pill" id="p8d" onclick="cmd({action:'toggle8D'})">8D</button>
      <button class="pill" id="pKar" onclick="cmd({action:'toggleKaraoke'})">Karaoke</button>
      <button class="pill" id="pNight" onclick="cmd({action:'toggleNight'})">Night</button>
      <button class="pill" id="pByp" onclick="cmd({action:'toggleBypass'})">DSP ON</button>
    </div>
  </div>

  <div class="card">
    <div class="title"><span>DSP &amp; Echo Knobs</span></div>
    <div class="slider-row">
      <div class="s-head"><span>XBass Boost</span><span class="s-val" id="vBass">0 dB</span></div>
      <input type="range" id="sBass" min="0" max="14" step="0.5" oninput="setP('bassBoostDB',+this.value,'vBass',this.value+' dB')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Echo Mix</span><span class="s-val" id="vEchoMix">0%</span></div>
      <input type="range" id="sEchoMix" min="0" max="1" step="0.01" oninput="setP('echoMix',+this.value,'vEchoMix',Math.round(this.value*100)+'%')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Echo Delay Time</span><span class="s-val" id="vEchoMs">280 ms</span></div>
      <input type="range" id="sEchoMs" min="60" max="1200" step="10" oninput="setP('echoTimeMs',+this.value,'vEchoMs',this.value+' ms')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Space Reverb</span><span class="s-val" id="vRev">0%</span></div>
      <input type="range" id="sRev" min="0" max="1" step="0.01" oninput="setP('reverbMix',+this.value,'vRev',Math.round(this.value*100)+'%')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>8D Rotation Speed</span><span class="s-val" id="v8dSpd">0.14 Hz</span></div>
      <input type="range" id="s8dSpd" min="0.05" max="0.5" step="0.01" oninput="setP('eightDSpeedHz',+this.value,'v8dSpd',(+this.value).toFixed(2)+' Hz')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Air Exciter (Sparkle)</span><span class="s-val" id="vExc">0%</span></div>
      <input type="range" id="sExc" min="0" max="1" step="0.01" oninput="setP('exciterAmount',+this.value,'vExc',Math.round(this.value*100)+'%')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Vocal Cut (Karaoke)</span><span class="s-val" id="vVoc">0%</span></div>
      <input type="range" id="sVoc" min="0" max="1" step="0.01" oninput="setP('vocalCutAmount',+this.value,'vVoc',Math.round(this.value*100)+'%')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>3D Stereo Width</span><span class="s-val" id="vWidth">125%</span></div>
      <input type="range" id="sWidth" min="0" max="2" step="0.05" oninput="setP('stereoWidth',+this.value,'vWidth',Math.round(this.value*100)+'%')" />
    </div>
    <div class="slider-row">
      <div class="s-head"><span>Speaker Volume (Mac)</span><span class="s-val" id="vSpk">75%</span></div>
      <input type="range" id="sSpk" min="0" max="1" step="0.01" oninput="setP('speakerVolume',+this.value,'vSpk',Math.round(this.value*100)+'%')" />
    </div>
  </div>

  <div class="card">
    <div class="title"><span>Presets</span></div>
    <div class="presets" id="presetGrid"></div>
  </div>

  <div class="card">
    <div class="title"><span>Engine</span></div>
    <div class="pills" style="grid-template-columns:1fr 1fr;">
      <button class="pill" id="pBeat" onclick="cmd({action:'toggleDemoBeat'})">Test Beat</button>
      <button class="pill" id="pMute" onclick="cmd({action:'speakerMute'})">Mute Mac</button>
    </div>
  </div>
</div>

<script>
let dragging = false;
let streamAbort = null;
let audioCtx = null;
let isListening = false;
let streamMode = 'bg'; // 'bg' uses native HTML5 <audio> WAV for iPhone Lock Screen & background play!
const bgAudio = document.getElementById('bgAudio');

function setStreamMode(mode) {
  if (streamMode === mode) return;
  streamMode = mode;
  document.getElementById('mBg').classList.toggle('active', mode === 'bg');
  document.getElementById('mLow').classList.toggle('active', mode === 'low');
  if (isListening) {
    stopStream();
    setTimeout(startStream, 150);
  } else {
    document.getElementById('streamHint').textContent = mode === 'bg'
      ? 'Background Mode keeps playing when iPhone is locked or in other apps!'
      : 'Low-Latency Mode (~0.3s delay) — keep Safari open while listening.';
  }
}

function updateMediaSession(s) {
  if (!('mediaSession' in navigator)) return;
  try {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: s.trackTitle || 'Sound Studio Live',
      artist: (s.trackArtist || 'Live DSP Stream') + (s.eightDEnabled ? ' • 8D' : ''),
      album: 'Sound Studio DSP'
    });
    navigator.mediaSession.playbackState = isListening ? 'playing' : 'paused';
    navigator.mediaSession.setActionHandler('play', () => { if (!isListening) startStream(); cmd({action:'spotifyPlayPause'}); });
    navigator.mediaSession.setActionHandler('pause', () => cmd({action:'spotifyPlayPause'}));
    navigator.mediaSession.setActionHandler('nexttrack', () => cmd({action:'spotifyNext'}));
    navigator.mediaSession.setActionHandler('previoustrack', () => cmd({action:'spotifyPrev'}));
  } catch (e) {}
}

async function cmd(body) {
  try {
    await fetch('/api/control', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    setTimeout(pollState, 120);
  } catch (e) {}
}

let sendTimer = null;
function setP(key, val, labelId, txt) {
  dragging = true;
  document.getElementById(labelId).textContent = txt;
  clearTimeout(sendTimer);
  sendTimer = setTimeout(() => {
    cmd({ action: 'setParam', key, value: val });
    dragging = false;
  }, 55);
}

async function pollState() {
  try {
    const r = await fetch('/api/state', { cache: 'no-store' });
    const s = await r.json();
    document.getElementById('statusBadge').textContent = s.isEngineRunning ? 'DSP LIVE' : 'STANDBY';
    document.getElementById('trackTitle').textContent = s.trackTitle || '—';
    document.getElementById('trackArtist').textContent = s.trackArtist || '';
    document.getElementById('playBtn').textContent = s.isPlaying ? '⏸' : '▶';
    document.getElementById('engineTag').textContent = (s.sampleRate/1000).toFixed(0) + ' kHz';

    document.getElementById('p8d').classList.toggle('active', !!s.eightDEnabled);
    document.getElementById('pKar').classList.toggle('active', (s.vocalCutAmount || 0) > 0.5);
    document.getElementById('pNight').classList.toggle('active', !!s.nightModeEnabled);
    document.getElementById('pByp').classList.toggle('active', !s.bypassed);
    document.getElementById('pByp').textContent = s.bypassed ? 'DRY' : 'DSP ON';
    document.getElementById('pBeat').classList.toggle('active', !!s.demoBeatEnabled);
    document.getElementById('pMute').classList.toggle('active', !!s.speakerMuted);
    document.getElementById('pMute').textContent = s.speakerMuted ? 'Mac Muted' : 'Mute Mac';
    updateMediaSession(s);

    if (!dragging) {
      setSlider('sBass', 'vBass', s.bassBoostDB, s.bassBoostDB.toFixed(1) + ' dB');
      setSlider('sEchoMix', 'vEchoMix', s.echoMix, Math.round(s.echoMix*100) + '%');
      setSlider('sEchoMs', 'vEchoMs', s.echoTimeMs, Math.round(s.echoTimeMs) + ' ms');
      setSlider('sRev', 'vRev', s.reverbMix, Math.round(s.reverbMix*100) + '%');
      setSlider('s8dSpd', 'v8dSpd', s.eightDSpeedHz, s.eightDSpeedHz.toFixed(2) + ' Hz');
      setSlider('sExc', 'vExc', s.exciterAmount, Math.round(s.exciterAmount*100) + '%');
      setSlider('sVoc', 'vVoc', s.vocalCutAmount, Math.round(s.vocalCutAmount*100) + '%');
      setSlider('sWidth', 'vWidth', s.stereoWidth, Math.round(s.stereoWidth*100) + '%');
      setSlider('sSpk', 'vSpk', s.speakerVolume, Math.round(s.speakerVolume*100) + '%');
    }

    const pg = document.getElementById('presetGrid');
    if (s.presets && pg.children.length !== s.presets.length) {
      pg.innerHTML = '';
      for (const p of s.presets) {
        const b = document.createElement('button');
        b.className = 'preset';
        b.dataset.id = p.id;
        b.textContent = p.name;
        b.onclick = () => cmd({ action: 'applyPreset', id: p.id });
        pg.appendChild(b);
      }
    }
    for (const el of pg.children) {
      el.classList.toggle('active', el.dataset.id === s.activePresetID);
    }
  } catch (e) {
    document.getElementById('statusBadge').textContent = 'OFFLINE';
  }
}

function setSlider(id, lid, val, txt) {
  if (val === undefined || val === null) return;
  document.getElementById(id).value = val;
  document.getElementById(lid).textContent = txt;
}

// Low-latency live PCM stereo Web Audio player for iPhone 15 Pro Safari
document.getElementById('listenBtn').addEventListener('click', async () => {
  if (isListening) {
    stopStream();
  } else {
    await startStream();
  }
});

function stopStream() {
  isListening = false;
  if (bgAudio) {
    try { bgAudio.pause(); bgAudio.removeAttribute('src'); bgAudio.load(); } catch (e) {}
  }
  if (streamAbort) { streamAbort.abort(); streamAbort = null; }
  if (audioCtx) { audioCtx.close().catch(()=>{}); audioCtx = null; }
  if ('mediaSession' in navigator) {
    try { navigator.mediaSession.playbackState = 'paused'; } catch (e) {}
  }
  const btn = document.getElementById('listenBtn');
  btn.textContent = '🔊 Listen on iPhone';
  btn.classList.remove('on');
  document.getElementById('streamStat').textContent = 'OFF';
  document.getElementById('streamHint').textContent = streamMode === 'bg'
    ? 'Background Mode keeps playing when iPhone is locked or in other apps!'
    : 'Low-Latency Mode (~0.3s delay) — keep Safari open while listening.';
}

async function startStream() {
  isListening = true;
  const btn = document.getElementById('listenBtn');
  btn.textContent = '⏹ Stop iPhone Audio';
  btn.classList.add('on');
  document.getElementById('streamStat').textContent = 'CONNECTING…';

  if (streamMode === 'bg') {
    try {
      // Cache-bust ensures iOS AVPlayer opens a fresh live WAV stream every time
      bgAudio.src = '/stream.wav?t=' + Date.now();
      bgAudio.load();
      await bgAudio.play();
      document.getElementById('streamStat').textContent = 'LIVE • BG READY';
      document.getElementById('streamHint').textContent = 'Playing via native iOS audio! You can lock your iPhone or switch apps.';
      if ('mediaSession' in navigator) navigator.mediaSession.playbackState = 'playing';
      bgAudio.onerror = () => {
        if (isListening) {
          document.getElementById('streamStat').textContent = 'STREAM ERR';
          stopStream();
        }
      };
    } catch (e) {
      document.getElementById('streamStat').textContent = 'TAP AGAIN';
      stopStream();
    }
    return;
  }

  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    audioCtx = new AudioCtx();
    await audioCtx.resume();

    streamAbort = new AbortController();
    const res = await fetch('/stream.pcm', { signal: streamAbort.signal, cache: 'no-store' });
    const sr = parseInt(res.headers.get('X-Sample-Rate') || '48000', 10);
    document.getElementById('streamStat').textContent = 'LIVE • ' + (sr/1000).toFixed(0) + 'kHz';
    document.getElementById('streamHint').textContent = 'Streaming processed DSP audio live! Tip: Mute Mac if using earphones.';

    const reader = res.body.getReader();
    let leftover = new Uint8Array(0);
    let nextTime = audioCtx.currentTime + 0.25;

    while (isListening) {
      const { value, done } = await reader.read();
      if (done || !isListening) break;

      const merged = new Uint8Array(leftover.length + value.length);
      merged.set(leftover, 0);
      merged.set(value, leftover.length);

      const frameBytes = 4; // Int16 stereo
      const usableLen = Math.floor(merged.length / frameBytes) * frameBytes;
      leftover = merged.slice(usableLen);
      const frames = usableLen / frameBytes;
      if (frames < 1) continue;

      const dv = new DataView(merged.buffer, merged.byteOffset, usableLen);
      const buf = audioCtx.createBuffer(2, frames, sr);
      const chL = buf.getChannelData(0);
      const chR = buf.getChannelData(1);
      const inv = 1 / 32768;
      for (let i = 0; i < frames; i++) {
        chL[i] = dv.getInt16(i * 4, true) * inv;
        chR[i] = dv.getInt16(i * 4 + 2, true) * inv;
      }

      const src = audioCtx.createBufferSource();
      src.buffer = buf;
      src.connect(audioCtx.destination);
      const now = audioCtx.currentTime;
      if (nextTime < now + 0.04) nextTime = now + 0.16;
      if (nextTime > now + 1.4) nextTime = now + 0.25; // keep latency snappy
      src.start(nextTime);
      nextTime += buf.duration;
    }
  } catch (e) {
    if (isListening) {
      document.getElementById('streamStat').textContent = 'ERROR';
      stopStream();
    }
  }
}

pollState();
setInterval(pollState, 1100);
</script>
</body>
</html>
"""#
}
