import Domain
import Foundation
import SwiftData

/// Enums are stored as raw values, so renaming a Swift case doesn't silently break stored data.
@Model
final class EntryRecord {
    @Attribute(.unique) var id: UUID
    var tripID: UUID
    var text: String
    var photoNames: [String] = []
    var audioName: String?
    var transcript: String?
    var videoName: String?
    var videoTranscript: String?
    var createdAt: Date
    var latitude: Double?
    var longitude: Double?
    var placeName: String?
    var weather: String?
    var dayPhase: String?
    var nearbyPlaces: [String] = []
    var landmark: String?
    var tags: [String]
    /// Optional so stores written before categories existed still open.
    var categories: [String]?
    var indexingStatus: String
    var indexingFailure: String?
    /// Parallel arrays, one element per saved answer; optional so stores written before answers existed still open.
    var savedAnswerQuestions: [String]?
    var savedAnswerTexts: [String]?
    var savedAnswerDates: [Date]?

    init(_ entry: Entry) {
        id = entry.id
        tripID = entry.tripID
        text = entry.text
        createdAt = entry.createdAt
        tags = []
        indexingStatus = ""
        update(from: entry)
    }

    func update(from entry: Entry) {
        text = entry.text
        photoNames = entry.photoNames
        audioName = entry.audioName
        transcript = entry.transcript
        videoName = entry.videoName
        videoTranscript = entry.videoTranscript
        latitude = entry.coordinate?.latitude
        longitude = entry.coordinate?.longitude
        placeName = entry.placeName
        weather = entry.weather?.rawValue
        dayPhase = entry.dayPhase?.rawValue
        nearbyPlaces = entry.nearbyPlaces
        landmark = entry.landmark
        tags = entry.tags
        categories = entry.categories.map(\.rawValue)
        indexingStatus = entry.indexingStatus.rawValue
        indexingFailure = entry.indexingFailure?.rawValue
        savedAnswerQuestions = entry.savedAnswers.map(\.question)
        savedAnswerTexts = entry.savedAnswers.map(\.text)
        savedAnswerDates = entry.savedAnswers.map(\.createdAt)
    }

    var entry: Entry {
        Entry(
            id: id,
            tripID: tripID,
            text: text,
            photoNames: photoNames,
            audioName: audioName,
            transcript: transcript,
            videoName: videoName,
            videoTranscript: videoTranscript,
            createdAt: createdAt,
            coordinate: latitude.flatMap { latitude in
                longitude.map { Coordinate(latitude: latitude, longitude: $0) }
            },
            placeName: placeName,
            weather: weather.flatMap(WeatherCondition.init(rawValue:)),
            dayPhase: dayPhase.flatMap(DayPhase.init(rawValue:)),
            nearbyPlaces: nearbyPlaces,
            landmark: landmark,
            tags: tags,
            categories: (categories ?? []).compactMap(EntryCategory.init(rawValue:)),
            indexingStatus: Entry.IndexingStatus(rawValue: indexingStatus) ?? .pending,
            indexingFailure: indexingFailure.flatMap(IndexingFailure.init(rawValue:)),
            savedAnswers: savedAnswers
        )
    }

    private var savedAnswers: [SavedAnswer] {
        let questions = savedAnswerQuestions ?? []
        let texts = savedAnswerTexts ?? []
        let dates = savedAnswerDates ?? []
        return questions.indices.compactMap { index in
            guard texts.indices.contains(index), dates.indices.contains(index) else { return nil }
            return SavedAnswer(question: questions[index], text: texts[index], createdAt: dates[index])
        }
    }
}
