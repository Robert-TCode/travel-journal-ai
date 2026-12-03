import DataLayer
import Domain
import Foundation

/// Claude writes trip stories when Signing.local.xcconfig names the relay and its app token (see Proxy/README.md);
/// otherwise the on-device model does, so a fresh clone runs without any account.
enum ClaudeConfiguration {
    static func writer(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) -> ClaudeTripStoryWriter? {
        guard let host = info["ClaudeRelayHost"] as? String, !host.isEmpty,
              let token = info["ClaudeAppToken"] as? String, !token.isEmpty,
              let relay = URL(string: "https://\(host)")
        else { return nil }
        return ClaudeTripStoryWriter(relay: relay, appToken: token)
    }
}
