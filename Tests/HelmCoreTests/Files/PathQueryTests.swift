import Foundation
import HelmCore
import Testing

struct PathQueryTests {
    private static let home = URL(fileURLWithPath: "/Users/al")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func entry(
        _ name: String, in folder: String = "/f", folder isDirectory: Bool = false, modified: Double? = nil
    ) -> PathEntry {
        let hint: URL.DirectoryHint = isDirectory ? .isDirectory : .notDirectory
        return PathEntry(
            url: URL(fileURLWithPath: folder).appending(path: name, directoryHint: hint),
            name: name, isDirectory: isDirectory, modified: modified.map(Date.init(timeIntervalSince1970:))
        )
    }

    @Test(arguments: [
        ("~", "/Users", "al", "/Users/"),
        ("~/", "/Users/al", "", "~/"),
        ("  ~/Docu", "/Users/al", "Docu", "~/"),
        ("/", "/", "", "/"),
        ("/Applications/", "/Applications", "", "/Applications/"),
        ("~/Documents/", "/Users/al/Documents", "", "~/Documents/"),
        ("~/My Files/re", "/Users/al/My Files", "re", "~/My Files/"),
        ("~/Documents/.", "/Users/al/Documents", "", "~/Documents/"),
        ("~/Documents/..", "/Users/al/Documents", "..", "~/Documents/"),
        ("~/Documents/../Dow", "/Users/al", "Dow", "~/Documents/../"),
        ("/tmp/./x/.hid", "/tmp/x", ".hid", "/tmp/./x/")
    ])
    func parsesAPath(query: String, folder: String, prefix: String, typedFolder: String) throws {
        let path = try #require(PathQuery(query, home: Self.home))
        #expect(path.folder.path == folder)
        #expect(path.prefix == prefix)
        #expect(path.typedFolder == typedFolder)
    }

    @Test(arguments: ["", "Documents", "~al", "~al/Documents", "Docs/", "a/b", " "])
    func otherQueriesAreNoPath(_ query: String) {
        #expect(PathQuery(query, home: Self.home) == nil)
    }

    @Test func completionKeepsTheTypedFolderAndEndsAFolderInASlash() throws {
        let path = try #require(PathQuery("~/Docu", home: Self.home))
        #expect(path.completion(name: "Documents", isDirectory: true) == "~/Documents/")
        #expect(path.completion(name: "Doc.pdf", isDirectory: false) == "~/Doc.pdf")
        let home = try #require(PathQuery("~", home: Self.home))
        #expect(home.completion(name: "al", isDirectory: true) == "/Users/al/")
    }

    @Test func rankMatchesNamePrefixesIgnoringCaseAndAccents() {
        let entries = ["Résumé.pdf", "readme.md", "Archive", "pre-read"].map { Self.entry($0) }
        #expect(PathListing(entries).rank(prefix: "re").map(\.name).sorted() == ["Résumé.pdf", "readme.md"])
        #expect(PathListing(entries).rank(prefix: "").count == 4)
    }

    @Test func rankPutsTheExactNameFirstThenTheNewestThenTheName() {
        let entries = [
            Self.entry("alpha-sub", modified: 10), Self.entry("Alpha Beta", modified: 30),
            Self.entry("alpha", modified: 1), Self.entry("alpha-b"), Self.entry("alpha-a")
        ]
        #expect(PathListing(entries).rank(prefix: "Alpha").map(\.name) == [
            "alpha", "Alpha Beta", "alpha-sub", "alpha-a", "alpha-b"
        ])
    }

    @Test func rankKeepsAtMostTheLimit() {
        let entries = (0..<80).map { Self.entry("file\($0)", modified: Double($0)) }
        let ranked = PathListing(entries).rank(prefix: "file")
        #expect(ranked.count == PathListing.limit)
        #expect(ranked.first?.name == "file79")
    }

    @Test func listerReadsChildrenWithHiddenOnesAndFoldersEndingInASlash() throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appending(path: "PathQueryTests-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: folder) }
        try manager.createDirectory(at: folder.appending(path: "Sub"), withIntermediateDirectories: true)
        try manager.createDirectory(at: folder.appending(path: "Tool.app"), withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: ".hidden"))
        try Data().write(to: folder.appending(path: "notes.md"))
        try manager.createSymbolicLink(
            at: folder.appending(path: "Link"), withDestinationURL: folder.appending(path: "Sub")
        )
        try manager.createSymbolicLink(atPath: folder.appending(path: "Relative").path, withDestinationPath: "Sub")
        try manager.createSymbolicLink(atPath: folder.appending(path: "Tmp").path, withDestinationPath: "/private/tmp")

        let entries = try #require(PathLister.entries(in: folder)).sorted { $0.name < $1.name }
        #expect(entries.map(\.name) == [".hidden", "Link", "Relative", "Sub", "Tmp", "Tool.app", "notes.md"])
        #expect(entries.map(\.isDirectory) == [false, true, true, true, true, false, false])
        #expect(entries.allSatisfy { $0.modified != nil })
        #expect(entries.first { $0.name == "Sub" }?.url.hasDirectoryPath == true)
        #expect(PathLister.entries(in: folder.appending(path: "missing")) == nil)
    }

    @Test(arguments: ["Link/", "Sub/Self/"])
    func listerReadsAFolderThroughALink(_ typed: String) throws {
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appending(path: "PathQueryTests-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: folder) }
        try manager.createDirectory(at: folder.appending(path: "Sub"), withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "Sub/child.txt"))
        try manager.createSymbolicLink(atPath: folder.appending(path: "Link").path, withDestinationPath: "Sub")
        try manager.createSymbolicLink(atPath: folder.appending(path: "Sub/Self").path, withDestinationPath: ".")

        let path = try #require(PathQuery(folder.path + "/" + typed, home: Self.home))
        let entries = try #require(PathLister.entries(in: path.folder))
        #expect(entries.map(\.name).sorted() == ["Self", "child.txt"])
        #expect(entries.first { $0.name == "child.txt" }?.url == path.folder.appending(path: "child.txt"))
    }

    @Test func aPathQueryShowsFilesFirstThenFallbacksAndNoResults() {
        let notes = RootItem(command: Command(
            id: CommandID("helm.notes"), title: "Documents Notes", icon: .symbol("note"), fallback: .takesQuery
        ))
        let preferences = [notes.id: ItemPreferences(item: notes.id, fallbackOrder: 1)]
        let listing: (URL) -> PathListing? = { folder in
            folder.path == "/Users/al"
                ? PathListing([Self.entry("Documents", in: "/Users/al", folder: true, modified: 1)]) : nil
        }
        let sections = RootSearch().sections(
            for: "~/Docu", items: [notes], frecency: [:], preferences: preferences, now: now,
            pathListing: listing, home: Self.home
        )
        #expect(sections.map(\.kind) == [.files, .fallback(term: "~/Docu")])
        #expect(sections.first?.title == "Files")
        let row = sections.first?.rows.first
        #expect(row?.title == "Documents")
        #expect(row?.subtitle == "~")

        let missing = RootSearch().sections(
            for: "~/Nope/x", items: [notes], frecency: [:], preferences: preferences, now: now,
            pathListing: listing, home: Self.home
        )
        #expect(missing.map(\.kind) == [.fallback(term: "~/Nope/x")])
    }

    @Test func tabOnATypedPathNeverOpensQuickAI() {
        let big = URL(fileURLWithPath: "/l/big/")
        let child = FileResult(url: big.appending(path: "file-1"), lastUsed: nil, home: Self.home)
        let tab = { (query: String, listed: Bool, selected: FileResult?) in
            PathQuery.tab(for: query, home: Self.home, isListed: { _ in listed }, selected: selected)
        }
        #expect(tab("/l/big/", false, nil) == .wait(big))
        #expect(tab("/l/big/", true, child) == .complete("/l/big/file-1"))
        #expect(tab("/l/big/file-1", true, child) == .stay)
        #expect(tab("/nonexist/fo", true, nil) == .stay)
        #expect(tab("/l/big/", true, FileResult(url: big, lastUsed: nil, home: Self.home)) == .stay)
        #expect(tab("hello", true, nil) == nil)
    }

    @Test func aPathQueryLeavesOutTheCalculatorAndColor() {
        let sections = RootSearch().sections(
            for: "/2", items: [], frecency: [:], now: now, pathListing: { _ in PathListing([Self.entry("2")]) },
            home: Self.home
        )
        #expect(sections.map(\.kind) == [.files])
    }

    @Test func anEmptyFolderShowsItselfUntilAPrefixIsTyped() {
        let search = { (query: String) in
            RootSearch().sections(
                for: query, items: [], frecency: [:], now: now, pathListing: { _ in PathListing([]) }, home: Self.home
            )
        }
        let row = search("~/Empty/").first?.rows.first
        #expect(row?.title == "Empty")
        #expect(row?.subtitle == "~")
        #expect(search("~/Empty/x").isEmpty)
    }
}
