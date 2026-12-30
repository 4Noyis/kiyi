import Foundation

@MainActor
enum DiagnosticTests {
    static func run() {
        let ok = Measurement("200 0.02")
        let upgraded = Measurement("101 0.01", exitStatus: 28)
        let timeout = Measurement("000 0", exitStatus: 28)
        let refused = Measurement("000 0", exitStatus: 7)
        let proxy = Measurement("000 0", exitStatus: 97)
        let missing = Measurement("000 0", exitStatus: 6)
        let tls = Measurement("000 0", exitStatus: 60)
        let manual = ManualResult(apple: .passed, apiDNS: .passed, gatewayDNS: .failed)
        let down = ManualResult(apple: .failed, apiDNS: .failed, gatewayDNS: .failed)

        func issue(_ api: Measurement, _ gateway: Measurement, _ extra: ManualResult? = nil) -> ConnectionIssue? {
            ConnectionIssue.diagnose(online: true, results: [.api: api, .gateway: gateway], manual: extra)
        }
        precondition(Measurement("999 0.01").code == 0)
        precondition(Measurement("200 nan").milliseconds == nil)
        precondition(upgraded.failure == nil && upgraded.milliseconds == 10)
        precondition(issue(ok, upgraded, down) == nil)
        precondition(ConnectionIssue.diagnose(online: false, results: [:], manual: nil) == .offline)
        precondition(ConnectionIssue.diagnose(online: true, results: [:], manual: nil) == .tool)
        precondition(issue(timeout, timeout, down) == .unavailable)
        precondition(issue(timeout, timeout) == .timeout)
        precondition(issue(ok, timeout, manual) == .dns)
        precondition(issue(timeout, upgraded, manual) == .api)
        precondition(issue(ok, timeout) == .gateway)
        precondition(issue(missing, upgraded) == .dns)
        precondition(issue(ok, ok, manual) == .gateway)
        precondition(issue(tls, upgraded) == .tls)
        precondition(issue(refused, refused, down) == .proxy)
        precondition(issue(proxy, proxy) == .proxy)
        precondition(issue(proxy, proxy, down) == .proxy)
        precondition(issue(proxy, refused, down) == .proxy)
        precondition(issue(refused, proxy) == .proxy)
        precondition(issue(ok, proxy) == .gateway)
        precondition(issue(proxy, upgraded) == .api)
        precondition(issue(ok, timeout, down) == .dns)
        precondition(issue(timeout, upgraded, down) == .dns)
        precondition(issue(tls, timeout, down) == .tls)
        precondition(issue(Measurement("429 0.01"), tls, down) == .limited)
        precondition(issue(Measurement("429 0.03"), upgraded) == .limited)
        precondition(issue(ok, Measurement("502 0.03")) == .server)
        precondition(issue(Measurement("403 0.03"), ok) == .both)

        let apple = ManualDiagnostics.Target.apple
        precondition(apple.arguments.last == "https://www.apple.com/")
        precondition(apple.arguments.contains("--head") && !apple.arguments.contains("--location"))
        precondition(apple.parse("301", status: 0) == .passed)
        precondition(apple.parse("000", status: 28) == .failed)
        precondition(apple.parse("000", status: 1) == .unknown)
        let dns = ManualDiagnostics.Target.apiDNS
        precondition(dns.arguments.last == "discord.com")
        precondition(ManualDiagnostics.Target.gatewayDNS.arguments.last == "gateway.discord.gg")
        precondition(dns.parse("name: a\nip_address: 192.0.2.1\n", status: 0) == .passed)
        precondition(dns.parse("ipv6_address: 2001:db8::1\n", status: 0) == .passed)
        precondition(dns.parse("\n", status: 0) == .failed)
        precondition(dns.parse("unexpected", status: 0) == .unknown)
        precondition(dns.parse("", status: 1) == .unknown)
        print("OK: HTTP, WebSocket, transport, Apple and endpoint-specific DNS evidence")
    }
}
