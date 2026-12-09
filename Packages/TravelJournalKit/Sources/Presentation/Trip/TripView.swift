import DesignSystem
import Domain
import SwiftUI

/// One trip as a timeline, a day at a time. Ongoing, it opens at today with the capture dock under it;
/// ended, it opens at the start with the recap on top.
struct TripView: View {
    private let dependencies: AppDependencies
    @State private var viewModel: TripViewModel
    @State private var capture: CaptureViewModel
    @State private var scrollPosition: ScrollPosition
    @State private var camera: CameraPicker.Mode?
    @State private var isSearching = false
    @State private var isConfirmingEnd = false
    @State private var isRenaming = false
    @State private var nameDraft = ""

    init(trip: Trip, dependencies: AppDependencies) {
        self.dependencies = dependencies
        _viewModel = State(initialValue: TripViewModel(trip: trip, dependencies: dependencies))
        _capture = State(initialValue: CaptureViewModel(tripID: trip.id, dependencies: dependencies))
        _scrollPosition = State(initialValue: ScrollPosition(edge: trip.isOngoing ? .bottom : .top))
    }

    private var trip: Trip { viewModel.trip }

    var body: some View {
        VStack(spacing: 0) {
            header
            timeline
        }
        .dsScreenBackground()
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if trip.isOngoing {
                dock
            }
        }
        .fullScreenCover(item: $camera) { mode in
            CameraPicker(
                mode: mode,
                onPhoto: { data in Task { await capture.addPhoto(data) } },
                onVideo: { url in Task { await capture.addVideo(at: url) } }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $isSearching) {
            SearchSheet(dependencies: dependencies, currentTripID: trip.id)
        }
        .confirmationDialog("End \(trip.name)?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End trip", role: .destructive) {
                Task {
                    guard await capture.saveDraftBeforeEnding() else { return }
                    _ = await viewModel.endTrip()
                }
            }
        } message: {
            Text("Its memories stay here. New memories will need a new trip.")
        }
        .alert("Rename trip", isPresented: $isRenaming) {
            TextField("Trip name", text: $nameDraft)
            Button("Save") { Task { await viewModel.rename(to: nameDraft) } }
            Button("Cancel", role: .cancel) {}
        }
        // An alert rather than a dock status: an ended trip has no dock, and can still be renamed.
        .alert("Couldn't rename the trip.", isPresented: $viewModel.renameFailed) {
            Button("OK", role: .cancel) {}
        }
        .alert("Couldn't end the trip.", isPresented: $viewModel.endFailed) {
            Button("OK", role: .cancel) {}
        }
        .onChange(of: trip.isOngoing) { wasOngoing, isOngoing in
            // The recap is offered on top of an ended trip. Scrolling from the End trip action instead, animated while
            // the dialog was dismissing, kept the ended trip off screen until the next touch.
            if wasOngoing && !isOngoing { scrollPosition.scrollTo(edge: .top) }
        }
        .onChange(of: viewModel.entries.count) { old, new in
            // A new memory lands at the bottom; follow it there.
            if trip.isOngoing && new > old {
                withAnimation { scrollPosition.scrollTo(edge: .bottom) }
            }
        }
        // Leaving mid-sentence keeps what was said rather than dropping it.
        .onDisappear {
            if capture.voice.isRecording {
                Task { await capture.finishVoice() }
            }
        }
        .task { await viewModel.observeTrip() }
        .task { await viewModel.observeEntries() }
        .task { await viewModel.observeAvailability() }
    }

    // MARK: Header

    private var header: some View {
        SkyHeader(title: trip.name, subtitle: subtitle, sky: viewModel.sky)
            .contentShape(Rectangle())
            .onTapGesture(perform: beginRename)
            .accessibilityAction(named: "Rename trip", beginRename)
            .animation(.default, value: viewModel.sky)
    }

    private func beginRename() {
        nameDraft = trip.name
        isRenaming = true
    }

    private var subtitle: String {
        guard viewModel.hasLoadedEntries else { return trip.dateRangeText }
        let count = viewModel.entries.count
        let parts = [trip.dateRangeText, "\(count) \(count == 1 ? "memory" : "memories")"] + viewModel.places.prefix(3)
        return parts.joined(separator: " · ")
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Search", systemImage: "magnifyingglass") { isSearching = true }
        }
        if trip.isOngoing {
            ToolbarItem(placement: .topBarTrailing) {
                Button("End trip") { isConfirmingEnd = true }
            }
        }
    }

    // MARK: Timeline

    private var timeline: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                if trip.isOngoing, case .unavailable(let reason) = viewModel.availability {
                    SmartTagsUnavailableBanner(reason: reason)
                        .padding(.vertical, Spacing.m)
                }
                if !trip.isOngoing && !viewModel.entries.isEmpty {
                    RecapSection(viewModel: viewModel)
                        .padding(.vertical, Spacing.m)
                }
                if viewModel.hasLoadedEntries && viewModel.entries.isEmpty {
                    emptyTimeline
                } else {
                    days
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.l)
        }
        .scrollPosition($scrollPosition)
        .scrollDismissesKeyboard(.interactively)
    }

    private var days: some View {
        let days = viewModel.days()
        let starred = viewModel.starredEntryIDs
        let media = TimelineMedia(photoURLs: viewModel.photoURLs(of:), videoURL: viewModel.videoURL(of:), displayed: viewModel.displayed)
        return ForEach(days) { day in
            Section {
                ForEach(day.moments) { moment in
                    let isLast = day.id == days.last?.id && moment.id == day.moments.last?.id
                    MomentRow(moment: moment, rail: isLast ? .endsHere : .through, dayPlace: day.place, media: media, isStarred: { starred.contains($0.id) })
                }
            } header: {
                DayHeader(
                    "Day \(day.number)",
                    detail: day.detail,
                    sky: day.sky,
                    isToday: day.isToday,
                    rail: day.id == days.first?.id ? .startsHere : .through
                )
            }
        }
    }

    @ViewBuilder
    private var emptyTimeline: some View {
        if trip.isOngoing {
            DayHeader("Day \(trip.dayNumber(of: .now))", detail: "Today", sky: Sky(at: .now), isToday: true, rail: .startsHere)
            TimelineRow(rail: .endsHere) {
                Text("Nothing here yet. Write, snap or record below.")
                    .font(.dsBody)
                    .foregroundStyle(Palette.secondaryInk)
                    .padding(.vertical, Spacing.s)
            }
        } else {
            Text("No memories in this trip.")
                .font(.dsBody)
                .foregroundStyle(Palette.secondaryInk)
                .padding(.vertical, Spacing.l)
        }
    }

    // MARK: Dock

    private var dock: some View {
        CaptureDock(
            text: $capture.noteText,
            prompt: capture.hasAttachments ? "Add a few words (optional)" : "What happened?",
            voice: capture.voice.startedAt.map { .recording(since: $0) } ?? .idle,
            onSave: capture.canSave ? { Task { await capture.save() } } : nil,
            onPhoto: { openCamera(.photo) },
            onVideo: { openCamera(.video) },
            onVoiceBegin: capture.beginVoice,
            onVoiceFinish: { Task { await capture.finishVoice() } },
            onVoiceCancel: { Task { await capture.cancelVoice() } }
        ) {
            if let linked = capture.linkedCapture, !capture.hasAttachments {
                LinkedCaptureChip(linked.isVideo ? "Adding to this video" : "Adding to this photo", onDetach: capture.detachLink) {
                    if let thumbnail = linked.thumbnail {
                        Image(uiImage: thumbnail).resizable().scaledToFill()
                    } else {
                        Palette.fill
                    }
                }
            }
            if capture.hasAttachments {
                DraftAttachments(
                    photos: capture.pendingPhotos,
                    video: capture.pendingVideo,
                    hasVoiceNote: capture.pendingVoiceNote != nil,
                    onSplitOff: { photo in Task { await capture.splitOff(photo) } },
                    onSplitOffVideo: { Task { await capture.splitOffVideo() } },
                    onSplitOffVoiceNote: { Task { await capture.splitOffVoiceNote() } }
                )
            }
            captureStatus
        }
    }

    private func openCamera(_ mode: CameraPicker.Mode) {
        guard CameraPicker.isAvailable else { return }
        camera = mode
    }

    @ViewBuilder
    private var captureStatus: some View {
        if capture.saveFailed {
            StatusLabel("Couldn't save. Try again.", systemImage: "exclamationmark.triangle")
        } else if capture.voice.microphoneDenied {
            StatusLabel("Microphone is off. Allow it for Travel Journal in Settings.", systemImage: "mic.slash")
        } else if capture.voice.failed {
            StatusLabel("Couldn't start recording. Try again in a moment.", systemImage: "mic.badge.xmark")
        } else if capture.voice.tooShort {
            StatusLabel("Too short to keep. Hold a little longer.", systemImage: "waveform.slash")
        }
    }
}

#Preview("Ongoing") {
    NavigationStack {
        TripView(trip: PreviewTripRepository.sampleTrips[0], dependencies: .preview())
    }
}

#Preview("Ended") {
    NavigationStack {
        TripView(trip: PreviewTripRepository.sampleTrips[1], dependencies: .preview())
    }
}
