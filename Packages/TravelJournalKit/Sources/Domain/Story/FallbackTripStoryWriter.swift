/// `preferred` whenever it is available at the time of the call, `fallback` otherwise.
public struct FallbackTripStoryWriter: TripStoryWriter {
    private let preferred: any TripStoryWriter
    private let fallback: any TripStoryWriter
    private let isPreferredAvailable: @Sendable () -> Bool

    public init(preferred: any TripStoryWriter, fallback: any TripStoryWriter, isPreferredAvailable: @escaping @Sendable () -> Bool) {
        self.preferred = preferred
        self.fallback = fallback
        self.isPreferredAvailable = isPreferredAvailable
    }

    private var current: any TripStoryWriter { isPreferredAvailable() ? preferred : fallback }

    public var writer: TripStory.Writer { current.writer }

    public func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        try await current.write(trip: trip, entries: entries)
    }
}
