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
}
