import Foundation


/// Searches on device unless the cloud switch is on, decided per search so flipping the switch takes effect at once.
public struct RoutedMemorySearcher: MemorySearcher {
    private let onDevice: any MemorySearcher
    private let cloud: (any MemorySearcher)?
    private let cloudSwitch: any CloudModelSwitch

    public init(onDevice: any MemorySearcher, cloud: (any MemorySearcher)?, cloudSwitch: any CloudModelSwitch) {
        self.onDevice = onDevice
        self.cloud = cloud
        self.cloudSwitch = cloudSwitch
    }

    public func search(_ question: String) async throws -> [UUID] {
        if let cloud, cloudSwitch.usesCloud {
            return try await cloud.search(question)
        }
        return try await onDevice.search(question)
    }
}
