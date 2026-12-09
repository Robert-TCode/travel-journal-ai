import Domain
import Foundation
import Testing

private final class TestSwitch: CloudModelSwitch, @unchecked Sendable {
    var isAvailable = true
    var usesCloud = false
}

private struct FixedSearcher: MemorySearcher {
    let id: UUID
    func search(_ question: String) async throws -> [UUID] { [id] }
}

private struct NamedWriter: TripStoryWriter {
    let writer: TripStory.Writer
    func write(trip: Trip, entries: [Entry]) async throws -> TripStory.Draft {
        TripStory.Draft(title: "\(writer)", summary: "S", highlights: [])
    }
}

@Suite("Cloud routing")
struct CloudRoutingTests {
    private let local = UUID()
    private let remote = UUID()

    /// Read on every search, not at init: flipping the switch on the Trips screen applies to the next search.
    @Test func searchFollowsTheSwitchEachTime() async throws {
        let toggle = TestSwitch()
        let sut = RoutedMemorySearcher(onDevice: FixedSearcher(id: local), cloud: FixedSearcher(id: remote), cloudSwitch: toggle)

        #expect(try await sut.search("q") == [local])
        toggle.usesCloud = true
        #expect(try await sut.search("q") == [remote])
    }

    @Test func searchStaysOnDeviceWithoutACloudModel() async throws {
        let toggle = TestSwitch()
        toggle.usesCloud = true
        let sut = RoutedMemorySearcher(onDevice: FixedSearcher(id: local), cloud: nil, cloudSwitch: toggle)

        #expect(try await sut.search("q") == [local])
    }

    /// The story screen discloses `writer` before the tap, so it must name the model the tap will use.
    @Test func storyWriterAndItsDisclosureFollowTheSwitch() async throws {
        let toggle = TestSwitch()
        let sut = RoutedTripStoryWriter(standard: NamedWriter(writer: .onDevice), cloud: NamedWriter(writer: .claude), cloudSwitch: toggle)

        #expect(sut.writer == .onDevice)
        #expect(try await sut.write(trip: Trip(name: "Japan"), entries: []).title == "\(TripStory.Writer.onDevice)")
        toggle.usesCloud = true
        #expect(sut.writer == .claude)
        #expect(try await sut.write(trip: Trip(name: "Japan"), entries: []).title == "\(TripStory.Writer.claude)")
    }

    /// Availability is read on every call: PCC can become ready, or stop being so, while the app runs.
    @Test func theRecapUsesPCCOnlyWhileItIsAvailable() async throws {
        let toggle = TestSwitch()
        toggle.isAvailable = false
        let sut = FallbackTripStoryWriter(
            preferred: NamedWriter(writer: .privateCloudCompute),
            fallback: NamedWriter(writer: .onDevice),
            isPreferredAvailable: { toggle.isAvailable }
        )

        #expect(sut.writer == .onDevice)
        #expect(try await sut.write(trip: Trip(name: "Japan"), entries: []).title == "\(TripStory.Writer.onDevice)")
        toggle.isAvailable = true
        #expect(sut.writer == .privateCloudCompute)
        #expect(try await sut.write(trip: Trip(name: "Japan"), entries: []).title == "\(TripStory.Writer.privateCloudCompute)")
    }
}
