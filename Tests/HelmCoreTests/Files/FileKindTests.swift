import HelmCore
import Testing

struct FileKindTests {
    @Test func allTypesKeepsThePredicate() {
        #expect(FileKind.restricting(#"kMDItemFSName == "*a*"cd"#, to: nil) == #"kMDItemFSName == "*a*"cd"#)
    }

    @Test func kindAddsItsContentTypes() {
        #expect(FileKind.restricting("kMDItemLastUsedDate >= $time.today(-7)", to: .image)
            == #"(kMDItemLastUsedDate >= $time.today(-7)) && (kMDItemContentTypeTree == "public.image")"#)
    }

    @Test func theMenuListsTheKindsInOrder() {
        #expect(FileKind.allCases.map(\.title)
            == ["Directory", "File", "Archive", "Document", "Image", "Video", "Audio", "Text", "Other"])
    }

    @Test(arguments: [
        (FileKind.directory, #"kMDItemContentTypeTree == "public.folder""#),
        (.file, #"kMDItemContentTypeTree != "public.folder""#),
        (.archive, #"kMDItemContentTypeTree == "public.archive""#),
        (.document,
         #"kMDItemContentTypeTree == "public.composite-content" || kMDItemContentTypeTree == "com.adobe.pdf""#),
        (.image, #"kMDItemContentTypeTree == "public.image""#),
        (.video, #"kMDItemContentTypeTree == "public.movie""#),
        (.audio, #"kMDItemContentTypeTree == "public.audio""#),
        (.text, #"kMDItemContentTypeTree == "public.text" || kMDItemContentTypeTree == "public.source-code""#),
        (.other, """
            kMDItemContentTypeTree != "public.folder" && kMDItemContentTypeTree != "public.archive" \
            && kMDItemContentTypeTree != "public.composite-content" && kMDItemContentTypeTree != "com.adobe.pdf" \
            && kMDItemContentTypeTree != "public.image" && kMDItemContentTypeTree != "public.movie" \
            && kMDItemContentTypeTree != "public.audio" && kMDItemContentTypeTree != "public.text" \
            && kMDItemContentTypeTree != "public.source-code"
            """)
    ])
    func eachKindAddsItsClause(_ kind: FileKind, _ clause: String) {
        let recent = "kMDItemLastUsedDate >= $time.today(-7)"
        #expect(FileKind.restricting(recent, to: kind) == "(\(recent)) && (\(clause))")
    }
}
