import DataLayer
import Domain
import Foundation

/// Claude is available when Signing.local.xcconfig names the relay and its app token (see Proxy/README.md);
/// otherwise everything runs on device, so a fresh clone runs without any account.
enum ClaudeConfiguration {
    static func services(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> ClaudeServices? {
        guard let host = info["ClaudeRelayHost"] as? String, !host.isEmpty,
              let token = info["ClaudeAppToken"] as? String, !token.isEmpty,
              let relay = URL(string: "https://\(host)")
        else { return nil }
        return ClaudeServices(relay: relay, appToken: token)
    }
}
