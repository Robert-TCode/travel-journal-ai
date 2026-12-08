import Domain
@testable import Presentation

extension AppDependencies {
    /// Everything stubbed; a test passes only what it looks at. Nothing here reaches a model or the network.
    static func test(
        availability: any AIModelAvailabilityService = MockAvailabilityService(),
        entries: any EntryRepository = MockEntryRepository(),
        trips: FakeTripRepository = FakeTripRepository(),
        indexingQueue: any IndexingQueue = MockIndexingQueue(),
        context: any EntryContextProvider = StubContextProvider(),
        media: any MediaStore = MockMediaStore(),
        recorder: any VoiceRecorder = MockVoiceRecorder(),
        cameraRoll: (any CameraRoll)? = nil,
        searcher: any MemorySearcher = StubMemorySearcher(),
        stories: TripStoryService = .stub(),
        cloudSwitch: any CloudModelSwitch = OnDeviceOnly()
    ) -> AppDependencies {
        AppDependencies(
            availability: availability,
            entries: entries,
            trips: trips,
            tripLifecycle: TripLifecycle(repository: trips),
            indexingQueue: indexingQueue,
            context: context,
            media: media,
            recorder: recorder,
            cameraRoll: cameraRoll,
            liveIndexing: LiveIndexing(),
            searcher: searcher,
            stories: stories,
            cloudSwitch: cloudSwitch
        )
    }
}
