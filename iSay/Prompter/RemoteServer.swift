import Foundation
import Network

/// A tiny HTTP server on the local network, so a phone can drive the teleprompter.
/// Every URL carries a random token, so other devices on the same Wi-Fi can't control it by guessing.
final class RemoteServer: @unchecked Sendable {
    static let commands: Set<String> = ["toggle", "faster", "slower", "bigger", "smaller",
                                        "back", "forward", "restart", "mirror"]

    /// All three are called on the main thread. Set them before `start`.
    var onOpen: (@MainActor () -> Void)?
    var onCommand: (@MainActor (String) -> Void)?
    var state: (@MainActor () -> RemoteState)?
    /// Whether iSay has the Local Network permission. The server starts without it, so a denial
    /// would otherwise go unnoticed.
    var onAccess: (@MainActor (Bool) -> Void)?
    let token: String

    private let queue = DispatchQueue(label: "iSay.remote")
    private var listener: NWListener?
    /// Kept between starts, so the address the phone has stays good.
    private var port: NWEndpoint.Port?
    private var browser: NWBrowser?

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
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: port ?? .any)
            listener.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
            listener.stateUpdateHandler = { [weak self, weak listener] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.port = listener?.port
                    if let port = listener?.port?.rawValue, let ip = Self.localIPv4() {
                        onReady(URL(string: "http://\(ip):\(port)/\(self.token)/"))
                    } else {
                        onReady(nil)
                    }
                case .failed where self.port != nil:
                    // Someone took the port meanwhile.
                    self.port = nil
                    self.start(onReady: onReady)
                case .failed:
                    onReady(nil)
                default: break
                }
            }
            listener.start(queue: queue)
            self.listener = listener
            requestAccess()
        } catch {
            onReady(nil)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
    }

    /// Waiting for connections never makes macOS ask for the Local Network permission; looking for
    /// a Bonjour service does. Nothing is advertised and the results aren't used.
    private func requestAccess() {
        let browser = NWBrowser(for: .bonjour(type: "_isay._tcp", domain: nil), using: .tcp)
        browser.stateUpdateHandler = { [weak self] state in
            let allowed: Bool
            switch state {
            case .ready: allowed = true
            case .waiting, .failed: allowed = false
            default: return
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let browser = self.browser else { return }
                    self.onAccess?(allowed)
                    guard !allowed else { return }
                    // The answer may come any time later, in the alert or in System Settings.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                        guard let self, self.browser === browser else { return }
                        browser.cancel()
                        self.requestAccess()
                    }
                }
            }
        }
        self.browser = browser
        browser.start(queue: queue)
    }

    // MARK: HTTP

    enum Route: Equatable {
        case page
        case state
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
        if segments.count == 2, segments[1] == "state" { return .state }
        if segments.count == 3, segments[1] == "cmd", commands.contains(segments[2]) { return .command(segments[2]) }
        return .notFound
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            guard let self, let data, let request = String(data: data, encoding: .utf8) else {
                conn.cancel(); return
            }
            switch Self.route(for: request, token: self.token) {
            case .page:
                Self.send(conn, "200 OK", "text/html; charset=utf-8", Data(RemotePage.html.utf8))
                DispatchQueue.main.async { MainActor.assumeIsolated { self.onOpen?() } }
            case .state:
                self.sendState(conn)
            case .command(let name):
                self.sendState(conn, after: name)
            case .forbidden:
                Self.send(conn, "403 Forbidden", "text/plain", Data("forbidden".utf8))
            case .notFound:
                Self.send(conn, "404 Not Found", "text/plain", Data("not found".utf8))
            }
        }
    }

    /// Runs the command, if any, and answers with the state it led to.
    private func sendState(_ conn: NWConnection, after command: String? = nil) {
        DispatchQueue.main.async {
            let body = MainActor.assumeIsolated {
                if let command { self.onCommand?(command) }
                return self.state.flatMap { try? JSONEncoder().encode($0()) }
            }
            Self.send(conn, "200 OK", "application/json", body ?? Data("{}".utf8))
        }
    }

    private static func send(_ conn: NWConnection, _ status: String, _ type: String, _ body: Data) {
        let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in conn.cancel() })
    }

    /// This device's IPv4 address on Wi-Fi or Ethernet.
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
}
