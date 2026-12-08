import CoreSpotlight
import Domain
import Foundation
import os
import UniformTypeIdentifiers

/// Entries in the app's Core Spotlight index. The same index feeds the system search and `SpotlightSearchTool`,
/// so what is set here is exactly what both can match.
public struct SpotlightEntryIndex: EntrySearchIndex {
    /// A named index: Apple reserves `CSSearchableIndex.default()` for prototyping.
    static let indexName = "Journal"
    private let media: any MediaStore
    private let logger = Logger(subsystem: "TravelJournal", category: "search")

    public init(media: any MediaStore) {
        self.media = media
    }

    public func index(_ entries: [SearchableEntry]) async throws {
        guard !entries.isEmpty else { return }
        do {
            try await CSSearchableIndex(name: Self.indexName).indexSearchableItems(entries.map(item(for:)))
            logger.info("indexed \(entries.count) entries for search")
        } catch {
            // Callers ignore the failure so saving never depends on search; the log is the only trace of it.
            logger.error("search indexing failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    public func remove(entryIDs: [UUID]) async throws {
        guard !entryIDs.isEmpty else { return }
        do {
            try await CSSearchableIndex(name: Self.indexName).deleteSearchableItems(withIdentifiers: entryIDs.map(\.uuidString))
        } catch {
            logger.error("search removal failed: \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    func item(for searchable: SearchableEntry) -> CSSearchableItem {
        let entry = searchable.entry
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        let words = [entry.text, entry.transcript, entry.spokenInVideo].compactMap { $0 }.filter { !$0.isEmpty }

        attributes.title = Self.title(for: entry)
        attributes.contentDescription = words.first
        attributes.textContent = words.joined(separator: "\n")
        attributes.keywords = entry.tags + entry.categories.map(\.rawValue) + Self.momentWords(for: entry)
            + [entry.landmark].compactMap { $0 }
        attributes.containerTitle = searchable.tripName
        attributes.containerIdentifier = entry.tripID.uuidString
        attributes.namedLocation = [entry.landmark, entry.placeName].compactMap { $0 }.joined(separator: ", ")
        attributes.contentCreationDate = entry.createdAt
        if let coordinate = entry.coordinate {
            attributes.latitude = NSNumber(value: coordinate.latitude)
            attributes.longitude = NSNumber(value: coordinate.longitude)
        }
        attributes.thumbnailURL = entry.photoNames.first.map(media.photoURL(named:))

        // The entry's own id, so a search result maps straight back to a stored entry.
        return CSSearchableItem(
            uniqueIdentifier: entry.id.uuidString,
            domainIdentifier: entry.tripID.uuidString,
            attributeSet: attributes
        )
    }

    /// Weather and time of day come from the device, not the model, so they are reliable and free to index:
    /// "rainy day" or "sunset" can match without the model ever tagging them.
    static func momentWords(for entry: Entry) -> [String] {
        let phase: [String] = switch entry.dayPhase {
        case .dawn: ["sunrise"]
        case .day: []
        case .goldenHour: ["golden hour", "sunset"]
        case .dusk: ["sunset"]
        case .night: ["night"]
        case nil: []
        }
        // Both the adjective and the noun: the model searches "rain" for "rainy day".
        let weather: [String] = switch entry.weather {
        case .clear: entry.dayPhase == .night ? ["clear"] : ["clear", "sunny"]
        case .cloudy: ["cloudy", "cloud"]
        case .rainy: ["rainy", "rain"]
        case .snowy: ["snowy", "snow"]
        case .windy: ["windy", "wind"]
        case .foggy: ["foggy", "fog"]
        case .stormy: ["stormy", "storm"]
        case nil: []
        }
        return weather + phase
    }

    /// The first line of the note, so a result reads like the memory itself.
    public static func title(for entry: Entry) -> String {
        let firstLine = [entry.text, entry.transcript ?? ""]
            .lazy
            .compactMap { $0.split(whereSeparator: \.isNewline).first.map(String.init) }
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if let firstLine {
            return firstLine.count > 80 ? String(firstLine.prefix(79)) + "…" : firstLine
        }
        if entry.audioName != nil { return "Voice note" }
        return entry.videoName != nil ? "Video" : "Photo"
    }
}
