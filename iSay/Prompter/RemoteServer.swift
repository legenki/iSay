import Foundation
import Network

/// A tiny HTTP server on the local network, so a phone can drive the teleprompter.
/// Every URL carries a random token, so other devices on the same Wi-Fi can't control it by guessing.
final class RemoteServer: @unchecked Sendable {
    static let commands: Set<String> = ["toggle", "faster", "slower", "bigger", "smaller",
                                        "back", "forward", "restart", "mirror"]

    var onCommand: ((String) -> Void)?
    let token: String

    private let queue = DispatchQueue(label: "iSay.remote")
    private var listener: NWListener?

    init(token: String = RemoteServer.makeToken()) {
        self.token = token
    }

    static func makeToken() -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        return String((0..<8).map { _ in alphabet.randomElement()! })
    }

    func start(onReady: @escaping (URL?) -> Void) {
        stop()
        do {
            let listener = try NWListener(using: .tcp, on: .any)
            listener.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if let port = listener.port?.rawValue, let ip = Self.localIPv4() {
                        onReady(URL(string: "http://\(ip):\(port)/\(self.token)/"))
                    } else {
                        onReady(nil)
                    }
                case .failed:
                    onReady(nil)
                default: break
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            onReady(nil)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: HTTP

    enum Route: Equatable {
        case page
        case command(String)
        case forbidden
        case notFound
    }

    /// Parses the request line of an HTTP request into a route.
    static func route(for request: String, token: String) -> Route {
        guard let line = request.split(separator: "\r\n", maxSplits: 1).first ?? request.split(separator: "\n").first else {
            return .notFound
        }
        let parts = line.split(separator: " ")
        guard parts.count >= 2 else { return .notFound }
        let path = parts[1].split(separator: "?").first.map(String.init) ?? ""
        let segments = path.split(separator: "/").map(String.init)
        guard segments.first == token else { return .forbidden }
        if segments.count == 1 { return .page }
        if segments.count == 3, segments[1] == "cmd", commands.contains(segments[2]) { return .command(segments[2]) }
        return .notFound
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self, let data, let request = String(data: data, encoding: .utf8) else {
                conn.cancel(); return
            }
            let response: (status: String, type: String, body: String)
            switch Self.route(for: request, token: self.token) {
            case .page:
                response = ("200 OK", "text/html; charset=utf-8", Self.page)
            case .command(let name):
                DispatchQueue.main.async { self.onCommand?(name) }
                response = ("200 OK", "text/plain", "ok")
            case .forbidden:
                response = ("403 Forbidden", "text/plain", "forbidden")
            case .notFound:
                response = ("404 Not Found", "text/plain", "not found")
            }
            let body = Data(response.body.utf8)
            let head = "HTTP/1.1 \(response.status)\r\nContent-Type: \(response.type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
            conn.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in conn.cancel() })
        }
    }

    /// The Mac's IPv4 address on Wi-Fi or Ethernet.
    static func localIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var candidates: [(name: String, ip: String)] = []
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            guard let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                candidates.append((String(cString: ptr.pointee.ifa_name), String(cString: host)))
            }
        }
        return (candidates.first { $0.name.hasPrefix("en") } ?? candidates.first)?.ip
    }

    static let page = """
    <!doctype html><html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,user-scalable=no">
    <meta name="theme-color" content="#1F1A17"><title>iSay · Remote</title>
    <style>
    *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
    body{margin:0;min-height:100vh;background:#1F1A17;color:#EDE6D6;font:16px -apple-system,system-ui,sans-serif;
      display:flex;flex-direction:column;padding:20px;gap:14px}
    h1{font-size:15px;font-weight:600;margin:0 0 4px;opacity:.7;text-align:center;letter-spacing:.04em}
    button{border:0;border-radius:18px;background:#2C2622;color:#EDE6D6;font:inherit;font-size:18px;padding:18px 8px}
    button:active{background:#3A322D;transform:scale(.98)}
    #play{background:#7D6E99;font-size:24px;font-weight:600;padding:44px 8px}
    #play:active{background:#5F5278}
    .row{display:grid;grid-template-columns:1fr 1fr;gap:14px}
    #msg{text-align:center;font-size:13px;opacity:.55;min-height:1em}
    </style></head><body>
    <h1>iSay · TELEPROMPTER REMOTE</h1>
    <button id="play" data-c="toggle">▶︎ ❚❚  Play / Pause</button>
    <div class="row"><button data-c="back">↑ Back</button><button data-c="forward">↓ Forward</button></div>
    <div class="row"><button data-c="slower">🐢 Slower</button><button data-c="faster">🐇 Faster</button></div>
    <div class="row"><button data-c="smaller">A− Smaller</button><button data-c="bigger">A+ Larger</button></div>
    <div class="row"><button data-c="restart">⟲ Restart</button><button data-c="mirror">⇋ Mirror</button></div>
    <div id="msg"></div>
    <script>
    const msg=document.getElementById('msg');
    document.querySelectorAll('button').forEach(b=>b.addEventListener('click',()=>{
      fetch('cmd/'+b.dataset.c,{cache:'no-store'}).then(r=>{msg.textContent=r.ok?'':'Error '+r.status})
        .catch(()=>{msg.textContent='Can’t reach the Mac'});
      if(navigator.vibrate)navigator.vibrate(10);
    }));
    </script></body></html>
    """
}
