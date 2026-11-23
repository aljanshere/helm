/// The Search Files type filter, in the order its menu lists the kinds. Each kind is one Spotlight clause on
/// `kMDItemContentTypeTree`, the file's content type and every type it conforms to.
public enum FileKind: String, CaseIterable, Sendable {
    case directory, file, archive, document, image, video, audio, text, other

    public var title: String {
        switch self {
        case .directory: "Directory"
        case .file: "File"
        case .archive: "Archive"
        case .document: "Document"
        case .image: "Image"
        case .video: "Video"
        case .audio: "Audio"
        case .text: "Text"
        case .other: "Other"
        }
    }

    public var symbol: String {
        switch self {
        case .directory: "folder"
        case .file: "doc"
        case .archive: "archivebox"
        case .document: "doc.richtext"
        case .image: "photo"
        case .video: "film"
        case .audio: "music.note"
        case .text: "doc.plaintext"
        case .other: "questionmark.square"
        }
    }

    private static let folder = "public.folder"

    /// The content types of the kinds that name types. Directory, File, and Other are defined by these.
    private var contentTypes: [String] {
        switch self {
        case .directory: [Self.folder]
        case .archive: ["public.archive"]
        case .document: ["public.composite-content", "com.adobe.pdf"]
        case .image: ["public.image"]
        case .video: ["public.movie"]
        case .audio: ["public.audio"]
        case .text: ["public.text", "public.source-code"]
        case .file, .other: []
        }
    }

    /// On a multi-valued attribute, `!=` matches only when no value is equal.
    private var clause: String {
        switch self {
        case .file: return Self.excluding([Self.folder])
        case .other: return Self.excluding(Self.allCases.flatMap(\.contentTypes))
        default: return contentTypes.map { "kMDItemContentTypeTree == \"\($0)\"" }.joined(separator: " || ")
        }
    }

    private static func excluding(_ types: [String]) -> String {
        types.map { "kMDItemContentTypeTree != \"\($0)\"" }.joined(separator: " && ")
    }

    /// `predicate` limited to this kind, or `predicate` itself without a kind.
    public static func restricting(_ predicate: String, to kind: FileKind?) -> String {
        guard let kind else { return predicate }
        return "(\(predicate)) && (\(kind.clause))"
    }
}

extension SettingKey where Value == FileKind? {
    /// The Search Files type filter, kept across opens and launches. Empty is All Types.
    public static var fileKindFilter: Self {
        Self(
            name: "file_kind_filter",
            defaultValue: nil,
            parse: { text in text.isEmpty ? .some(nil) : FileKind(rawValue: text).map { .some($0) } },
            format: { $0?.rawValue ?? "" }
        )
    }
}
