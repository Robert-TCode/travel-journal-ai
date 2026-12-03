import Domain

extension Entry {
    /// Why a failed entry has no tags, in the user's terms.
    var indexingFailureText: String {
        switch indexingFailure {
        case .tooLong: "Too long to tag"
        case .unsupportedLanguage: "Not tagged: only English is supported"
        case .declined: "Not tagged automatically"
        case .noContent: audioName == nil ? "Not tagged" : "Not tagged: couldn't transcribe"
        case .unexpected, nil: "Not tagged"
        }
    }
}
