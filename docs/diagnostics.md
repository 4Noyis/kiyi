# Connection diagnostics · 1.8 Preview, build 27

Open **Details** after a failed connection check. Kıyı shows one suggestion below the existing API and Gateway results. It removes the suggestion when the check succeeds. A successful check does not confirm that you can sign in, join a channel or use voice. Voice uses a separate UDP path.

## What runs

| Trigger | Checks |
| --- | --- |
| Start, automatic retry, wake or network change | Existing Discord API and Gateway requests through the local proxy |
| Retest with a usable path (also ⌘R while the panel is open) | The same pair plus a direct HTTPS HEAD request to Apple and two system DNS lookups |
| Sleep, no network path or Stop | No new requests. Pending diagnostics are cancelled. |

A manual request during a Discord launch waits for the handoff. Multiple requests during the same handoff coalesce. Additional checks have a shared 2.5-second budget and never gate the Discord launch. A missing tool or an inconclusive lookup is treated as unknown. Only the latest check is retained in memory. See [privacy and network scope](../PRIVACY.md).

## Reading the panel

Open **Details** with ⌘D. API and Gateway each expose their result as one VoiceOver item. A missing HTTP response is not an HTTP status of zero. Once a check completes, a failed result has one localized suggestion. If a step involves stopping the proxy, finish any calls first.

## Interpreting a suggestion

- **Network** indicates a missing macOS route or a failure to reach both Discord endpoints and the independent Apple test. A failed Apple check alone does not establish an internet outage.
- **DNS** means a lookup did not resolve the name of an endpoint with no HTTP response. System DNS results can come from a cache. They do not establish the cause of the failure.
- **API or Gateway** identifies which check failed when the other succeeded. A Gateway HTTP 101 response counts as a successful upgrade even if the connection later reaches the time limit.
- **Proxy, TLS or timeout** describes the failing stage. When both proxied checks report connection or SOCKS errors, Kıyı suggests restarting the proxy before investigating the wider network. A single failed endpoint does not by itself indicate that the proxy is down. A server error or rate limit can also explain a failed check.
- **Both checks failed** is the fallback when the results do not support a more specific suggestion.

## Verification

Run `./factory.sh` and `./Tools/test-package.sh` on macOS. These use local fixtures. They cover response classification, independent DNS results, cancellation, coalescing, retries, profile recovery and all eight localizations. The [desktop test](recovery.md#additional-optional-tests) checks that the panel grows for guidance and shrinks after recovery.

To deliberately exercise a manual Retest in an isolated session, run the following commands from the repository root after building. The command contacts Apple and Discord and performs system DNS lookups. It uses port 18752 and does not launch the Discord client. Without the flag, only the existing Discord checks run.

```bash
out=$(mktemp -d)
swiftc Sources/{Engine,Diagnostics,Alerts,Session,Startup,Routing,DiscordRelay,Connectivity}.swift Tests/LiveRecovery.swift -o "$out/recovery"
"$out/recovery" --retest
```

## Build 16 field check

On Apple Silicon, Discord started normally and relaunched once through the proxy. The tester confirmed that voice chat worked. A direct run of the diagnostic code against the active listener returned API 200 and Gateway 101. Apple HTTPS and both system lookups succeeded. Nine Discord connections remained open across the check. The desktop automation timed out on the running menu, so a physical click on Retest was not verified. The separate panel test covered showing and clearing the failure guidance.
