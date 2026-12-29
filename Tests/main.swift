import Foundation

precondition(Measurement("101 0.125").milliseconds == 125)
precondition(Measurement("000 0.000").milliseconds == nil)
precondition(Measurement("invalid").code == 0)
precondition(Profile.allCases.map(\.title) == ["Auto", "Light", "Power"])
precondition(Profile(saved: "standard") == .power && Profile(saved: "power") == .power)
precondition(Profile(saved: nil) == nil && Profile(saved: "unknown") == nil)
precondition(Profile.power.options == ["--split", "1+s", "--disorder", "3+s", "--tlsrec", "3+s", "--mod-http", "hcsmix,dcsmix"])
for profile in [Profile.light, .power] {
    let engine = Engine(port: 18748, profile: profile)
    precondition(engine.desktop == ["--proxy-server=socks5://127.0.0.1:18748", "--disable-quic"])
    for key in ["ALL_PROXY", "HTTP_PROXY", "HTTPS_PROXY", "http_proxy", "https_proxy"] {
        precondition(engine.environment[key] == "http://127.0.0.1:18748")
    }
    precondition(engine.environment["NODE_USE_ENV_PROXY"] == "1")
    precondition(engine.environment["NO_PROXY"] == "localhost,127.0.0.1,::1")
    for probe in Probe.allCases {
        let args = probe.arguments(for: engine)
        precondition(args.contains("socks5h://127.0.0.1:18748"))
        precondition(probe.expected == (probe == .api ? 200 : 101))
        precondition(args.contains("Upgrade: websocket") == (probe == .gateway))
    }
    print(engine.args.joined(separator: " "))
}
