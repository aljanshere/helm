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
}
