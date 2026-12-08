import Foundation
import Testing
import Domain

@Suite("Entry replacing its topics")
struct EntryReplacingTopicsTests {
    private let entry = Entry(tripID: UUID(), text: "Ramen near the station", tags: ["ramen", "station", "happy"], indexingStatus: .done)

    @Test func replacesTheTopicsAndKeepsTheMoodLast() {
        #expect(entry.replacingTopics(["ramen", "shoyu"]).tags == ["ramen", "shoyu", "happy"])
    }

    @Test func removingEveryTopicStillKeepsTheMood() {
        #expect(entry.replacingTopics([]).tags == ["happy"])
    }

    @Test func cleansTypedTagsLikeTheModelsSoSearchSeesOne() {
        #expect(entry.replacingTopics(["Ramen", " ramen ", "Shoyu Broth", "  "]).tags == ["ramen", "shoyu broth", "happy"])
    }

    @Test func aTypedMoodWordNeverBecomesASecondMood() {
        #expect(entry.replacingTopics(["ramen", "Tired"]).tags == ["ramen", "happy"])
    }

    @Test func touchesNothingButTheTags() {
        let edited = entry.replacingTopics(["noodles"])

        #expect(edited.id == entry.id)
        #expect(edited.text == entry.text)
        #expect(edited.indexingStatus == .done)
    }
}
