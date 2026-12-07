/// Writes on device unless the cloud switch is on. `writer` follows the switch too, so the screen's disclosure
/// always names the model the next tap would use.
public struct RoutedTripStoryWriter: TripStoryWriter {
    private let onDevice: any TripStoryWriter
    private let cloud: (any TripStoryWriter)?
    private let cloudSwitch: any CloudModelSwitch

    public init(onDevice: any TripStoryWriter, cloud: (any TripStoryWriter)?, cloudSwitch: any CloudModelSwitch) {
        self.onDevice = onDevice
        self.cloud = cloud
        self.cloudSwitch = cloudSwitch
    }

    private var current: any TripStoryWriter {
        if let cloud, cloudSwitch.usesCloud { cloud } else { onDevice }
    }

    public var writer: TripStory.Writer { current.writer }

    public func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        try await current.write(trip: trip, entries: entries)
    }
}
