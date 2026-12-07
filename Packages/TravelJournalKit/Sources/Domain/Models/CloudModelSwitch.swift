/// The developer switch between the on-device model and Claude. Claude costs money on every request, so features that
/// can use either stay on device unless the switch is on, and the one that needs the cloud only appears when it is.
public protocol CloudModelSwitch: AnyObject, Sendable {
    /// False when the app has no cloud model configured: the switch is hidden and stays off.
    var isAvailable: Bool { get }
    var usesCloud: Bool { get set }
}

/// For builds without a cloud model, previews and tests.
public final class OnDeviceOnly: CloudModelSwitch {
    public init() {}
    public var isAvailable: Bool { false }
    public var usesCloud: Bool {
        get { false }
        set {}
    }
}
