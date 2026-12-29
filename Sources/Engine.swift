import Foundation

enum Profile: String, CaseIterable {
    case automatic, light, power

    init?(saved: String?) {
        guard let saved else { return nil }
        // Preserve both saved preferences from builds predating the Power name.
        self.init(rawValue: saved == "standard" ? "power" : saved)
    }

    var title: String {
        switch self {
        case .automatic: return "Auto"
        case .light: return "Light"
        case .power: return "Power"
        }
    }

    var options: [String] {
        switch self {
        case .automatic: return Profile.light.options
        case .power:
            return ["--split", "1+s", "--disorder", "3+s", "--tlsrec", "3+s", "--mod-http", "hcsmix,dcsmix"]
        case .light:
            return ["--split", "1+s", "--tlsrec", "1+s"]
        }
    }
}

struct Engine {
    let port: Int
    let profile: Profile

    var endpoint: String { "127.0.0.1:\(port)" }

    var args: [String] {
        ["-i", "socks5://127.0.0.1", "-i", "http://127.0.0.1", "-p", String(port)] + profile.options
    }

    var desktop: [String] { ["--proxy-server=socks5://"+endpoint, "--disable-quic"] }

    var environment: [String: String] {
        let proxy = "http://" + endpoint
        return [
            "ALL_PROXY": proxy, "HTTP_PROXY": proxy, "HTTPS_PROXY": proxy,
            "http_proxy": proxy, "https_proxy": proxy, "NO_PROXY": "localhost,127.0.0.1,::1",
            "NODE_USE_ENV_PROXY": "1"
        ]
    }
}

enum Probe: CaseIterable {
    case api, gateway

    var expected: Int { self == .api ? 200 : 101 }

    func arguments(for engine: Engine) -> [String] {
        let common = [
            "-q", "--noproxy", "", "--proxy", "socks5h://" + engine.endpoint,
            "--http1.1", "-s", "--max-time", self == .gateway ? "4" : "8",
            "-o", "/dev/null", "-w", "%{http_code} %{time_starttransfer}"
        ]
        switch self {
        case .api:
            return common + ["https://discord.com/api/v10/gateway"]
        case .gateway:
            var uuid = UUID().uuid
            let key = withUnsafeBytes(of: &uuid) { Data($0).base64EncodedString() }
            return common + [
                "-H", "Connection: Upgrade", "-H", "Upgrade: websocket",
                "-H", "Sec-WebSocket-Version: 13", "-H", "Sec-WebSocket-Key: " + key,
                "https://gateway.discord.gg/?v=10&encoding=json"
            ]
        }
    }
}

struct Measurement {
    let code: Int
    let milliseconds: Int?
    let failure: Failure?

    enum Failure: String {
        case resolution, connection, timeout, tls, proxy, unknown
    }

    init(_ output: String, exitStatus: Int32 = 0) {
        let parts = output.split(separator: " ")
        let parsed = parts.first.flatMap { Int($0) } ?? 0
        code = (100...599).contains(parsed) ? parsed : 0
        // A WebSocket upgrade can return HTTP 101 and then hit curl's time limit.
        // Keep only coarse error categories. Never retain diagnostic output.
        if code != 0 {
            failure = nil
        } else {
            switch exitStatus {
            case 6: failure = .resolution
            case 7: failure = .connection
            case 28: failure = .timeout
            case 35, 60: failure = .tls
            case 97: failure = .proxy
            default: failure = .unknown
            }
        }
        if parts.count == 2, let seconds = Double(parts[1]), (0...60).contains(seconds), code != 0 {
            milliseconds = Int((seconds * 1000).rounded())
        } else {
            milliseconds = nil
        }
    }
}
