import Domain
import Foundation

/// Remembers the developer switch across launches. Off by default: nothing costs money until it's turned on.
public final class UserDefaultsCloudModelSwitch: CloudModelSwitch {
    private static let key = "usesClaude"
    public let isAvailable: Bool

    public init(isAvailable: Bool) {
        self.isAvailable = isAvailable
    }

    public var usesCloud: Bool {
        get { isAvailable && UserDefaults.standard.bool(forKey: Self.key) }
        set { UserDefaults.standard.set(newValue, forKey: Self.key) }
    }
}
