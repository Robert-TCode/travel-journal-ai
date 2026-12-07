import Domain

final class FixedCloudSwitch: CloudModelSwitch, @unchecked Sendable {
    let isAvailable = true
    var usesCloud: Bool

    init(usesCloud: Bool) {
        self.usesCloud = usesCloud
    }
}
