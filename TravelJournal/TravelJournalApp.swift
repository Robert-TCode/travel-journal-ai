import SwiftUI
import Domain
import DataLayer
import Presentation

// Composition root: the only place that wires DataLayer implementations into Domain protocols.
@main
struct TravelJournalApp: App {
    private let dependencies: AppDependencies
    private let indexingCoordinator: IndexingCoordinator
    private let searchableEntries: SearchIndexingEntryRepository
    private let trips: any TripRepository
    #if DEBUG
    private let demoJournal: DemoJournalLoader
    #endif

    init() {
        let store: JournalStore
        do {
            store = try JournalStore.onDisk()
        } catch {
            fatalError("Couldn't open the journal store: \(error)")
        }
        let context = DeviceEntryContextProvider()
        let media = FileMediaStore()
        let liveIndexing = LiveIndexing()
        let entries = SearchIndexingEntryRepository(
            base: store.entries,
            trips: store.trips,
            searchIndex: SpotlightEntryIndex(media: media)
        )
        searchableEntries = entries
        trips = store.trips
        #if DEBUG
        demoJournal = DemoJournalLoader(entries: entries, trips: store.trips, media: media, places: context)
        #endif
        indexingCoordinator = IndexingCoordinator(
            contextProvider: context,
            transcriber: SpeechTranscriberService(media: media),
            indexer: FoundationModelsEntryIndexer(media: media),
            repository: entries,
            live: liveIndexing
        )
        let claude = ClaudeConfiguration.services()
        let cloudSwitch = UserDefaultsCloudModelSwitch(isAvailable: claude != nil)
        dependencies = AppDependencies(
            availability: SystemModelAvailabilityService(),
            entries: entries,
            trips: store.trips,
            tripLifecycle: TripLifecycle(repository: store.trips),
            indexingQueue: indexingCoordinator,
            context: context,
            media: media,
            recorder: AudioFileVoiceRecorder(),
            cameraRoll: PhotoLibraryCameraRoll(),
            liveIndexing: liveIndexing,
            searcher: RoutedMemorySearcher(onDevice: FoundationModelsMemorySearcher(), cloud: claude?.searcher, cloudSwitch: cloudSwitch),
            stories: TripStoryService(
                writer: RoutedTripStoryWriter(standard: Self.recapWriter(), cloud: claude?.storyWriter, cloudSwitch: cloudSwitch),
                repository: store.stories
            ),
            cloudSwitch: cloudSwitch,
            answerer: claude?.answerer
        )
    }

    /// Flip once the app is signed with `com.apple.developer.private-cloud-compute`. Without it PCC still reports itself
    /// available, and the first request stops the app inside FoundationModels instead of throwing.
    static let hasPrivateCloudComputeEntitlement = false

    private static func recapWriter() -> any TripStoryWriter {
        let onDevice = FoundationModelsTripStoryWriter()
        guard hasPrivateCloudComputeEntitlement else { return onDevice }
        let pcc = PrivateCloudComputeTripStoryWriter()
        Task { await pcc.refreshAvailability() }
        return FallbackTripStoryWriter(preferred: pcc, fallback: onDevice, isPreferredAvailable: { pcc.isAvailable })
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-photoEval") {
                EvalProgressView(runner: PhotoEvalRunner())
            } else if ProcessInfo.processInfo.arguments.contains("-searchEval") {
                EvalProgressView(runner: SearchEvalRunner(entries: searchableEntries, trips: trips))
            } else if ProcessInfo.processInfo.arguments.contains("-storyEval") {
                EvalProgressView(runner: StoryEvalRunner(entries: searchableEntries, trips: trips))
            } else {
                app
            }
            #else
            app
            #endif
        }
    }

    private var app: some View {
        RootView(dependencies: dependencies)
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-demoJournal") {
                    await demoJournal.loadMissingTrips()
                }
                #endif
                await indexingCoordinator.resumePendingEntries()
            }
            .task(priority: .background) { await searchableEntries.reindexAll() }
    }
}
