extension Entry {
    /// The recording joins the memory and indexing starts over: the tags so far didn't know what was said.
    /// They stay until the new ones replace them, so a failed re-index loses nothing.
    public func attachingVoiceNote(named audioName: String) -> Entry {
        var entry = self
        entry.audioName = audioName
        entry.transcript = nil
        entry.indexingStatus = .pending
        entry.indexingFailure = nil
        return entry
    }
}
