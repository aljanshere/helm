import Foundation
import HelmCore
import Testing

struct FileNameQueryTests {
    private static func holds(_ text: String, _ path: String) -> Bool {
        FileNameQuery(text).holds(
            FileResult(url: URL(fileURLWithPath: path), lastUsed: nil, home: URL(fileURLWithPath: "/Users/al"))
        )
    }

    @Test func theNameIsTheTextAfterTheLastSlash() {
        let split = { (text: String) -> String in
            let query = FileNameQuery(text)
            return "\(query.name)|\(query.folder ?? "nil")"
        }
        #expect(split(" preview.mp4 ") == "preview.mp4|nil")
        #expect(split("out/preview.mp4") == "preview.mp4|out")
        #expect(split("proj/out/ prev ") == "prev|proj/out")
        #expect(split("out/") == "|out")
        #expect(split("google.com/search") == "search|google.com")
    }

    @Test func theFolderMustEndWithTheTypedFolderAtASlash() {
        #expect(Self.holds("x", "/Users/al/anywhere/x"))
        #expect(Self.holds("out/x", "/Users/al/proj/out/x"))
        #expect(Self.holds("proj/out/x", "/Users/al/proj/out/x"))
        #expect(!Self.holds("out/x", "/Users/al/proj/checkout/x"))
        #expect(!Self.holds("out/x", "/Users/al/out/sub/x"))
        #expect(!Self.holds("other/out/x", "/Users/al/proj/out/x"))
    }

    @Test func theFolderIgnoresCaseAndDiacritics() {
        #expect(Self.holds("Resume/x", "/Users/al/Résumé/x"))
        #expect(Self.holds("OUT/x", "/Users/al/out/x"))
    }

    @Test func aFolderFromTheRootIsNotReadAsADoubleSlash() {
        #expect(Self.holds("/Users/al/out/x", "/Users/al/out/x"))
        #expect(!Self.holds("/Users/al/out/x", "/Users/al/other/x"))
    }

    @Test func aFolderAsATerminalPrintsItIsResolved() {
        let folder = { (text: String) -> String in FileNameQuery(text).folder ?? "nil" }
        #expect(folder("./out/x") == "out")
        #expect(folder("../out/x") == "out")
        #expect(folder("../../proj/out/x") == "proj/out")
        #expect(folder("out//x") == "out")
        #expect(folder("proj/./out/x") == "proj/out")
        #expect(folder("proj/tmp/../out/x") == "proj/out")
        #expect(folder("./out/") == "out")
        #expect(folder("./x") == "nil")
        #expect(folder("../x") == "nil")
        #expect(folder("/x") == "/")
        #expect(folder("//Users/al//out/x") == "/Users/al/out")
        #expect(folder(".config/x") == ".config")
    }

    @Test func aResolvedFolderKeepsTheFilesInIt() {
        #expect(Self.holds("./out/x", "/Users/al/proj/out/x"))
        #expect(Self.holds("../out/x", "/Users/al/proj/out/x"))
        #expect(Self.holds("out//x", "/Users/al/proj/out/x"))
        #expect(Self.holds("./proj/out/x", "/Users/al/proj/out/x"))
        #expect(!Self.holds("./out/x", "/Users/al/other/x"))
        #expect(Self.holds("./x", "/Users/al/anywhere/x"))
    }

    @Test func aHomeFolderIsTheWholeParentPath() {
        #expect(Self.holds("~/proj/out/x", "/Users/al/proj/out/x"))
        #expect(Self.holds("~/x", "/Users/al/x"))
        #expect(!Self.holds("~/x", "/Users/al/proj/x"))
        #expect(!Self.holds("~/proj/out/x", "/Users/al/other/proj/out/x"))
        #expect(!Self.holds("~/proj/out/x", "/Users/bo/proj/out/x"))
    }
}
