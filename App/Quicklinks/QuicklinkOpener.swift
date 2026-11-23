import AppKit
import HelmCore

enum QuicklinkOpener {
    /// The payload is the filled link or the app's bundle id, so an error report keeps only the case name.
    enum OpenError: Error, CustomStringConvertible {
        case notALink(String)
        case appNotInstalled(String)

        var description: String {
            switch self {
            case .notALink(let link): "\(link) is not a URL or path"
            case .appNotInstalled(let bundleID): "\(bundleID) is not installed"
            }
        }
    }

    @MainActor
    static func open(_ quicklink: Quicklink, arguments: [String]) async throws {
        let template = LinkTemplate(lenient: quicklink.link)
        // Reading the pasteboard can raise macOS's paste alert, so only a link that uses it reads it.
        let clipboard = template.usesClipboard ? NSPasteboard.general.string(forType: .string) : nil
        let link = PlaceholderResolver(clipboard: clipboard).resolve(template, arguments: arguments)
        guard let url = Quicklink.url(for: link) else { throw OpenError.notALink(link) }
        // Helm's own deeplinks open in this Helm, not in whichever copy Launch Services picks for the scheme.
        if url.scheme == "helm", quicklink.openWith == nil, let delegate = NSApp.delegate {
            delegate.application?(NSApp, open: [url])
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        guard let bundleID = quicklink.openWith else {
            _ = try await NSWorkspace.shared.open(url, configuration: configuration)
            return
        }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            throw OpenError.appNotInstalled(bundleID)
        }
        _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration)
    }

    @MainActor
    static func icon(for quicklink: Quicklink) -> HelmCore.IconRef {
        let app = quicklink.openWith.flatMap(NSWorkspace.shared.urlForApplication(withBundleIdentifier:))
        return app.map(HelmCore.IconRef.file)
            ?? QuicklinkCommands.icon
    }
}
