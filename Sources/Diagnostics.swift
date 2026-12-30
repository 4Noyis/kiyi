import Foundation

/// Supplementary evidence never controls the proxy, profile or Discord relay.
struct ManualResult: Equatable {
    enum Outcome { case passed, failed, unknown }
    var apple: Outcome = .unknown
    var apiDNS: Outcome = .unknown
    var gatewayDNS: Outcome = .unknown
}

enum ConnectionIssue: CaseIterable {
    case offline, tool, unavailable, dns, tls, proxy, timeout, api, gateway, limited, server, both

    static func diagnose(online: Bool, results: [Probe: Measurement],
                         manual: ManualResult?) -> Self? {
        guard online else { return .offline }
        guard let api = results[.api], let gateway = results[.gateway] else { return .tool }
        let apiOK = api.code == Probe.api.expected
        let gatewayOK = gateway.code == Probe.gateway.expected
        if apiOK && gatewayOK { return nil }

        let responses = [api, gateway]
        if responses.contains(where: { $0.code == 429 }) { return .limited }
        if responses.contains(where: { $0.failure == .tls }) { return .tls }
        if responses.contains(where: { (500...599).contains($0.code) }) { return .server }

        // Both checks use the same local listener. Mixed connection and SOCKS
        // failures still point to that path, even when the direct check fails.
        if responses.allSatisfy({ $0.failure == .connection || $0.failure == .proxy }) {
            return .proxy
        }
        if responses.allSatisfy({ $0.code == 0 }), manual?.apple == .failed { return .unavailable }

        // Correlate a lookup only with its own endpoint when no HTTP reply arrived.
        if (api.code == 0 && manual?.apiDNS == .failed) ||
            (gateway.code == 0 && manual?.gatewayDNS == .failed) ||
            responses.contains(where: { $0.failure == .resolution }) { return .dns }
        if apiOK { return .gateway }
        if gatewayOK { return .api }
        if responses.allSatisfy({ $0.code == 0 }) {
            if responses.allSatisfy({ $0.failure == .timeout }) { return .timeout }
        }
        return .both
    }
}

/// Only a user-initiated Retest can start these short-lived processes.
@MainActor
final class ManualDiagnostics {
    enum Target: CaseIterable {
        case apple, apiDNS, gatewayDNS

        var arguments: [String] {
            switch self {
            case .apple:
                return ["-q", "--noproxy", "*", "--head", "--silent", "--max-time", "2",
                        "--output", "/dev/null", "--write-out", "%{http_code}", "https://www.apple.com/"]
            case .apiDNS, .gatewayDNS:
                return ["-q", "host", "-a", "name", self == .apiDNS ? "discord.com" : "gateway.discord.gg"]
            }
        }

        func parse(_ output: String, status: Int32) -> ManualResult.Outcome {
            if self == .apple {
                guard status == 0 else {
                    return [6, 7, 28, 35, 60].contains(status) ? .failed : .unknown
                }
                return (200...599).contains(Int(output) ?? 0) ? .passed : .unknown
            }
            guard status == 0 else { return .unknown }
            if output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .failed }
            let found = output.split(whereSeparator: \.isNewline).contains {
                $0.hasPrefix("ip_address: ") || $0.hasPrefix("ipv6_address: ")
            }
            return found ? .passed : .unknown
        }
    }

    private let curl: URL
    private let resolver: URL
    private let timeout: Duration
    private var pending: [Target: Process] = [:]
    private var deadline: Task<Void, Never>?
    private var result = ManualResult()
    private var completion: ((ManualResult) -> Void)?

    init(curl: URL = URL(fileURLWithPath: "/usr/bin/curl"),
         resolver: URL = URL(fileURLWithPath: "/usr/bin/dscacheutil"),
         timeout: Duration = .milliseconds(2500)) {
        self.curl = curl
        self.resolver = resolver
        self.timeout = timeout
    }

    func start(_ receive: @escaping (ManualResult) -> Void) {
        cancel()
        completion = receive
        for target in Target.allCases {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = target == .apple ? curl : resolver
            process.arguments = target.arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { [weak self] process in
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let value = target.parse(String(decoding: data, as: UTF8.self), status: process.terminationStatus)
                Task { @MainActor in
                    guard let self, self.pending[target] === process else { return }
                    self.pending[target] = nil
                    switch target {
                    case .apple: self.result.apple = value
                    case .apiDNS: self.result.apiDNS = value
                    case .gatewayDNS: self.result.gatewayDNS = value
                    }
                    if self.pending.isEmpty { self.finish() }
                }
            }
            do {
                try process.run()
                pending[target] = process
            } catch {
                // A missing tool provides no evidence about the network.
                continue
            }
        }
        guard !pending.isEmpty else { finish(); return }
        deadline = Task { [weak self, timeout] in
            do { try await Task.sleep(for: timeout) } catch { return }
            self?.finish()
        }
    }

    private func finish() {
        let value = result
        let receive = completion
        cancel()
        receive?(value)
    }

    func cancel() {
        deadline?.cancel()
        deadline = nil
        completion = nil
        result = ManualResult()
        for process in pending.values where process.isRunning { process.terminate() }
        pending.removeAll()
    }
}
