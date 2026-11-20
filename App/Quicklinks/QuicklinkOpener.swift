import AppKit
import HelmCore

enum QuicklinkOpener {
    struct OpenError: Error, CustomStringConvertible {
        let description: String
    }

    @MainActor
    static func open(_ quicklink: Quicklink, arguments: [String]) async throws {
        let template = LinkTemplate(lenient: quicklink.link)
        // Reading the pasteboard can raise macOS's paste alert, so only a link that uses it reads it.
        let clipboard = template.usesClipboard ? NSPasteboard.general.string(forType: .string) : nil
        let link = PlaceholderResolver(clipboard: clipboard).resolve(template, arguments: arguments)
        guard let url = Quicklink.url(for: link) else { throw OpenError(description: "\(link) is not a URL or path") }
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
            throw OpenError(description: "\(bundleID) is not installed")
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
