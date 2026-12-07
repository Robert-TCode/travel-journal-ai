import Domain

/// Everything the screens need, built once in the composition root.
public struct AppDependencies: Sendable {
    let availability: any AIModelAvailabilityService
    let entries: any EntryRepository
    let trips: any TripRepository
    let tripLifecycle: TripLifecycle
    let indexingQueue: any IndexingQueue
    let context: any EntryContextProvider
    let media: any MediaStore
    let recorder: any VoiceRecorder
    /// Nil keeps captures only in the app (previews, tests).
    let cameraRoll: (any CameraRoll)?
    let liveIndexing: LiveIndexing
    let searcher: any MemorySearcher
    let stories: TripStoryService
    let cloudSwitch: any CloudModelSwitch
    /// Nil when no cloud model is configured: asking about a memory needs one.
    let answerer: (any MemoryAnswerer)?

    public init(
        availability: any AIModelAvailabilityService,
        entries: any EntryRepository,
        trips: any TripRepository,
        tripLifecycle: TripLifecycle,
        indexingQueue: any IndexingQueue,
        context: any EntryContextProvider,
        media: any MediaStore,
        recorder: any VoiceRecorder,
        cameraRoll: (any CameraRoll)? = nil,
        liveIndexing: LiveIndexing,
        searcher: any MemorySearcher,
        stories: TripStoryService,
        cloudSwitch: any CloudModelSwitch = OnDeviceOnly(),
        answerer: (any MemoryAnswerer)? = nil
    ) {
        self.availability = availability
        self.entries = entries
        self.trips = trips
        self.tripLifecycle = tripLifecycle
        self.indexingQueue = indexingQueue
        self.context = context
        self.media = media
        self.recorder = recorder
        self.cameraRoll = cameraRoll
        self.liveIndexing = liveIndexing
        self.searcher = searcher
        self.stories = stories
        self.cloudSwitch = cloudSwitch
        self.answerer = answerer
    }
}
