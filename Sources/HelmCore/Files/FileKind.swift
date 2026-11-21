/// The Search Files type filter. Each kind keeps the files whose content type conforms to one of its types.
public enum FileKind: String, CaseIterable, Sendable {
    case folder, document, image, video, audio, application

    public var title: String {
        switch self {
        case .folder: "Folders"
        case .document: "Documents"
        case .image: "Images"
        case .video: "Videos"
        case .audio: "Audio"
        case .application: "Applications"
        }
    }

    public var symbol: String {
        switch self {
        case .folder: "folder"
        case .document: "doc"
        case .image: "photo"
        case .video: "film"
        case .audio: "music.note"
        case .application: "app"
        }
    }

    private var contentTypes: [String] {
        switch self {
        case .folder: ["public.folder"]
        case .document: ["public.text", "public.composite-content", "com.adobe.pdf"]
        case .image: ["public.image"]
        case .video: ["public.movie"]
        case .audio: ["public.audio"]
        case .application: ["com.apple.application-bundle"]
        }
    }

    /// `predicate` limited to this kind, or `predicate` itself without a kind.
    public static func restricting(_ predicate: String, to kind: FileKind?) -> String {
        guard let kind else { return predicate }
        let types = kind.contentTypes.map { "kMDItemContentTypeTree == \"\($0)\"" }.joined(separator: " || ")
        return "(\(predicate)) && (\(types))"
    }
}
