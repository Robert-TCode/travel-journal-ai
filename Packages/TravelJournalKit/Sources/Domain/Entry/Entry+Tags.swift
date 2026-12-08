extension Entry {
    /// The user's topics replace the current ones, cleaned like the model's so search still treats "Ramen" and "ramen" as one.
    /// The mood stays: it comes from a fixed vocabulary, so a typed mood word is dropped instead of becoming a second mood.
    public func replacingTopics(_ topics: [String]) -> Entry {
        var updated = self
        var kept: [String] = []
        for topic in topics.compactMap(Self.normalizedTag) where Mood(rawValue: topic) == nil && !kept.contains(topic) {
            kept.append(topic)
        }
        updated.tags = kept + tags.filter { Mood(rawValue: $0) != nil }
        return updated
    }
}
