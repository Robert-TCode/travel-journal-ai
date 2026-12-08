import Domain
import Foundation
import Testing
@testable import Presentation

@MainActor
@Suite("Capture dock: saving")
struct CaptureSavingTests {
    private let tripID = UUID()
    private let entries = MockEntryRepository()
    private let queue = MockIndexingQueue()

    private func makeSUT(
        entries: MockEntryRepository? = nil,
        media: MockMediaStore = MockMediaStore(),
        recorder: MockVoiceRecorder = MockVoiceRecorder(),
        cameraRoll: SpyCameraRoll? = nil
    ) -> CaptureViewModel {
        CaptureViewModel(tripID: tripID, dependencies: .test(
            entries: entries ?? self.entries, indexingQueue: queue, media: media, recorder: recorder, cameraRoll: cameraRoll
        ))
    }

    @Test func aNoteIsSavedVerbatimTrimmedAndHandedToIndexing() async {
        let sut = makeSUT()
        sut.noteText = "  Walked 20k steps, feet hurt  "

        await sut.save()

        #expect(entries.savedEntries.map(\.text) == ["Walked 20k steps, feet hurt"])
        #expect(entries.savedEntries.first?.tripID == tripID)
        #expect(entries.savedEntries.first?.indexingStatus == .pending)
        #expect(queue.enqueuedEntries.map(\.id) == entries.savedEntries.map(\.id))
        #expect(sut.noteText.isEmpty)
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func aBlankDraftCannotBeSaved(_ text: String) async {
        let sut = makeSUT()
        sut.noteText = text

        await sut.save()

        #expect(!sut.canSave)
        #expect(entries.savedEntries.isEmpty)
    }

    @Test func aFailedSaveKeepsTheDraftAndSaysSo() async {
        let failing = MockEntryRepository(failing: true)
        let sut = makeSUT(entries: failing)
        sut.noteText = "Ramen"

        await sut.save()

        #expect(sut.saveFailed)
        #expect(sut.noteText == "Ramen")
        #expect(queue.enqueuedEntries.isEmpty)
    }

    /// Ending the trip takes the dock away; what was still in it becomes a memory first.
    @Test func endingTheTripSavesWhatIsStillInTheDraft() async {
        let sut = makeSUT()
        sut.noteText = "Last sunset at the pier"

        let canEnd = await sut.saveDraftBeforeEnding()

        #expect(canEnd)
        #expect(entries.savedEntries.map(\.text) == ["Last sunset at the pier"])
        #expect(!sut.hasDraft)
    }

    @Test func endingTheTripWithAnEmptyDraftSavesNothing() async {
        let sut = makeSUT()

        #expect(await sut.saveDraftBeforeEnding())
        #expect(entries.savedEntries.isEmpty)
    }

    /// If the draft can't be stored, the trip stays open so the draft isn't lost with the dock.
    @Test func aDraftThatFailsToSaveKeepsTheTripOpen() async {
        let sut = makeSUT(entries: MockEntryRepository(failing: true))
        sut.noteText = "Ramen"

        #expect(await sut.saveDraftBeforeEnding() == false)
        #expect(sut.noteText == "Ramen")
        #expect(sut.saveFailed)
    }
}

@MainActor
@Suite("Capture dock: photos and videos")
struct CaptureMediaTests {
    private let tripID = UUID()
    private let entries = MockEntryRepository()
    private let media = MockMediaStore()

    private func makeSUT(entries: MockEntryRepository? = nil, media: MockMediaStore? = nil, cameraRoll: SpyCameraRoll? = nil) -> CaptureViewModel {
        CaptureViewModel(tripID: tripID, dependencies: .test(entries: entries ?? self.entries, media: media ?? self.media, cameraRoll: cameraRoll))
    }

    private func temporaryVideo() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: url)
        return url
    }

    /// Save first: with nothing typed, the photo is a memory the moment the camera closes.
    @Test func aPhotoWithAnEmptyDraftIsSavedAtOnce() async {
        let cameraRoll = SpyCameraRoll()
        let sut = makeSUT(cameraRoll: cameraRoll)

        await sut.addPhoto(Data("photo".utf8))

        #expect(entries.savedEntries.map(\.photoNames) == [["photo-1.jpg"]])
        #expect(entries.savedEntries.first?.text == "")
        #expect(cameraRoll.photos == [Data("photo".utf8)])
        #expect(sut.pendingPhotos.isEmpty)
    }

    /// Words typed first: the photo joins them, and Save keeps them as one memory.
    @Test func aPhotoTakenWhileWritingJoinsTheDraft() async {
        let sut = makeSUT()
        sut.noteText = "Black ice cream"

        await sut.addPhoto(Data("first".utf8))
        await sut.addPhoto(Data("second".utf8))
        #expect(entries.savedEntries.isEmpty)
        await sut.save()

        #expect(entries.savedEntries.count == 1)
        #expect(entries.savedEntries.first?.photoNames == ["photo-1.jpg", "photo-2.jpg"])
        #expect(entries.savedEntries.first?.text == "Black ice cream")
        #expect(sut.pendingPhotos.isEmpty)
    }

    /// ✕ never throws a capture away: the photo leaves the draft as a memory of its own.
    @Test func splittingOffAPhotoSavesItAlone() async {
        let sut = makeSUT()
        sut.noteText = "Lunch"
        await sut.addPhoto(Data("photo".utf8))

        await sut.splitOff(sut.pendingPhotos[0])

        #expect(entries.savedEntries.map(\.photoNames) == [["photo-1.jpg"]])
        #expect(entries.savedEntries.first?.text == "")
        #expect(sut.pendingPhotos.isEmpty)
        #expect(sut.noteText == "Lunch")
    }

    /// A photo whose save failed waits in the draft for Save, and the store keeps no orphan copy.
    @Test func aPhotoThatFailedToSaveWaitsInTheDraft() async {
        let sut = makeSUT(entries: MockEntryRepository(failing: true))

        await sut.addPhoto(Data("photo".utf8))

        #expect(sut.saveFailed)
        #expect(sut.pendingPhotos.count == 1)
        #expect(media.deletedPhotos == ["photo-1.jpg"])
    }

    @Test func aVideoWithAnEmptyDraftIsSavedAndItsTemporaryFileRemoved() async throws {
        let video = try temporaryVideo()
        let sut = makeSUT()

        await sut.addVideo(at: video)

        #expect(entries.savedEntries.map(\.videoName) == ["video.mov"])
        #expect(!FileManager.default.fileExists(atPath: video.path()))
    }

    /// An entry holds one video: in a draft, a second one sends the first off as its own memory.
    @Test func aSecondVideoInADraftSavesTheFirstAlone() async throws {
        let first = try temporaryVideo()
        let second = try temporaryVideo()
        let sut = makeSUT()
        sut.noteText = "Ferry"

        await sut.addVideo(at: first)
        await sut.addVideo(at: second)

        #expect(entries.savedEntries.map(\.videoName) == ["video.mov"])
        #expect(entries.savedEntries.first?.text == "")
        #expect(sut.pendingVideo?.url == second)
    }
}

@MainActor
@Suite("Capture dock: voice")
struct CaptureVoiceTests {
    private let tripID = UUID()
    private let entries = MockEntryRepository()
    private let queue = MockIndexingQueue()

    private func makeSUT(recorder: MockVoiceRecorder = MockVoiceRecorder()) -> CaptureViewModel {
        CaptureViewModel(tripID: tripID, dependencies: .test(entries: entries, indexingQueue: queue, recorder: recorder))
    }

    /// Hold and release right away: finishing waits for the microphone to start rather than racing it.
    @Test func aReleaseRightAfterTheHoldStillSaves() async {
        let sut = makeSUT()

        sut.beginVoice()
        await sut.finishVoice()

        #expect(entries.savedEntries.map(\.audioName) == ["voice.m4a"])
        #expect(queue.enqueuedEntries.count == 1)
        #expect(!sut.voice.isRecording)
    }

    @Test func aRecordingWhileWritingJoinsTheDraft() async {
        let sut = makeSUT()
        sut.noteText = "Onsen"

        sut.beginVoice()
        await sut.finishVoice()
        #expect(entries.savedEntries.isEmpty)
        #expect(sut.pendingVoiceNote != nil)
        await sut.save()

        #expect(entries.savedEntries.first?.text == "Onsen")
        #expect(entries.savedEntries.first?.audioName == "voice.m4a")
        #expect(sut.pendingVoiceNote == nil)
    }

    /// Save while still holding: what was said so far is kept with the words.
    @Test func savingMidRecordingKeepsTheVoiceNote() async {
        let sut = makeSUT()
        sut.noteText = "Shrine"
        sut.beginVoice()

        await sut.save()

        #expect(entries.savedEntries.first?.audioName == "voice.m4a")
        #expect(entries.savedEntries.first?.text == "Shrine")
    }

    @Test func aTooShortRecordingKeepsNothingAndSaysSo() async {
        let sut = makeSUT(recorder: MockVoiceRecorder(recording: nil))

        sut.beginVoice()
        await sut.finishVoice()

        #expect(entries.savedEntries.isEmpty)
        #expect(sut.voice.tooShort)
    }

    @Test func slidingAwayCancelsTheRecording() async {
        let recorder = MockVoiceRecorder()
        let sut = makeSUT(recorder: recorder)

        sut.beginVoice()
        await sut.cancelVoice()

        #expect(recorder.wasCancelled)
        #expect(entries.savedEntries.isEmpty)
        #expect(!sut.voice.isRecording)
    }

    @Test func aMicrophoneThatIsOffSaysSo() async {
        let sut = makeSUT(recorder: MockVoiceRecorder(startError: VoiceRecorderError.microphoneAccessDenied))

        sut.beginVoice()
        await sut.finishVoice()

        #expect(sut.voice.microphoneDenied)
        #expect(entries.savedEntries.isEmpty)
    }
}

@MainActor
@Suite("Capture dock: a note for the photo just taken")
struct CaptureLinkTests {
    private let tripID = UUID()
    private let entries = MockEntryRepository()
    private let queue = MockIndexingQueue()

    private func makeSUT(linkLifetime: Duration = .seconds(300)) -> CaptureViewModel {
        CaptureViewModel(
            tripID: tripID,
            dependencies: .test(entries: entries, indexingQueue: queue, recorder: MockVoiceRecorder()),
            linkLifetime: linkLifetime
        )
    }

    private func temporaryVideo() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
        try Data("video".utf8).write(to: url)
        return url
    }

    /// One memory, not two: the words go onto the stored photo, which is indexed again so its tags hear them.
    @Test func wordsWrittenAfterAPhotoJoinIt() async throws {
        let sut = makeSUT()
        await sut.addPhoto(Data("onsen".utf8))
        let photo = try #require(entries.savedEntries.first)
        #expect(sut.linkedCapture?.entryID == photo.id)

        sut.noteText = "So quiet up here"
        await sut.save()

        let stored = try #require(entries.entry(withID: photo.id))
        #expect(Set(entries.savedEntries.map(\.id)) == [photo.id])
        #expect(stored.text == "So quiet up here")
        #expect(stored.photoNames == photo.photoNames)
        #expect(queue.enqueuedEntries.map(\.id) == [photo.id])
        #expect(queue.reindexedEntries.map(\.id) == [photo.id])
        #expect(sut.linkedCapture == nil)
        #expect(sut.noteText.isEmpty)
    }

    @Test func aVoiceNoteRecordedAfterAPhotoJoinsIt() async throws {
        let sut = makeSUT()
        await sut.addPhoto(Data("onsen".utf8))
        let photo = try #require(entries.savedEntries.first)

        sut.beginVoice()
        await sut.finishVoice()

        let stored = try #require(entries.entry(withID: photo.id))
        #expect(Set(entries.savedEntries.map(\.id)) == [photo.id])
        #expect(stored.audioName == "voice.m4a")
        #expect(stored.indexingStatus == .pending)
        #expect(queue.reindexedEntries.map(\.id) == [photo.id])
    }

    /// A video keeps its own sound: a voice note after it is a memory of its own.
    @Test func aVoiceNoteNeverJoinsAVideo() async throws {
        let sut = makeSUT()
        await sut.addVideo(at: try temporaryVideo())
        let video = try #require(entries.savedEntries.first)

        sut.beginVoice()
        await sut.finishVoice()

        #expect(entries.entry(withID: video.id)?.audioName == nil)
        #expect(entries.savedEntries.count == 2)
        #expect(sut.linkedCapture == nil)
    }

    @Test func keepingItSeparateMakesTheNoteAMemoryOfItsOwn() async throws {
        let sut = makeSUT()
        await sut.addPhoto(Data("onsen".utf8))
        let photo = try #require(entries.savedEntries.first)

        sut.detachLink()
        sut.noteText = "Dinner was late"
        await sut.save()

        #expect(entries.entry(withID: photo.id)?.text == "")
        #expect(entries.savedEntries.last?.text == "Dinner was late")
        #expect(entries.savedEntries.last?.id != photo.id)
        #expect(queue.reindexedEntries.isEmpty)
    }

    /// Deleted from the timeline before the words were saved: the words are kept anyway, as their own memory.
    @Test func wordsForADeletedPhotoBecomeAMemoryOfTheirOwn() async throws {
        let sut = makeSUT()
        await sut.addPhoto(Data("onsen".utf8))
        let photo = try #require(entries.savedEntries.first)
        try await entries.delete(entryID: photo.id)

        sut.noteText = "So quiet up here"
        await sut.save()

        #expect(entries.savedEntries.last?.text == "So quiet up here")
        #expect(entries.savedEntries.last?.id != photo.id)
        #expect(!sut.saveFailed)
    }

    /// Typed first, the photo joins the draft instead: there is nothing to link.
    @Test func aPhotoThatJoinsADraftIsNotLinked() async {
        let sut = makeSUT()
        sut.noteText = "Black ice cream"

        await sut.addPhoto(Data("ice cream".utf8))

        #expect(sut.linkedCapture == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func theLinkEndsOnItsOwn() async {
        let sut = makeSUT(linkLifetime: .milliseconds(1))
        await sut.addPhoto(Data("onsen".utf8))

        while sut.linkedCapture != nil {
            await Task.yield()
        }

        sut.noteText = "Later that day"
        await sut.save()
        #expect(entries.savedEntries.count == 2)
    }
}
