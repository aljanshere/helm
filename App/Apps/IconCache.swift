import AppKit

/// App icons drawn once at 44 by 44 pixels off the main thread, keyed by path and modification date.
@MainActor
final class IconCache {
    static let shared = IconCache()
    private nonisolated static let pixels = 44

    private let cache = NSCache<NSString, NSImage>()

    /// The cached icon, or nil after starting a load that calls `loaded` on the main actor.
    func icon(for url: URL, loaded: @escaping @MainActor (NSImage) -> Void) -> NSImage? {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let key = "\(url.path)|\(modified?.timeIntervalSince1970 ?? 0)"
        if let image = cache.object(forKey: key as NSString) { return image }
        let path = url.path
        Task.detached(priority: .userInitiated) {
            var rect = CGRect(x: 0, y: 0, width: Self.pixels, height: Self.pixels)
            guard let cgImage = NSWorkspace.shared.icon(forFile: path)
                .cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return }
            await MainActor.run {
                let image = NSImage(cgImage: cgImage, size: NSSize(width: Self.pixels / 2, height: Self.pixels / 2))
                self.cache.setObject(image, forKey: key as NSString)
                loaded(image)
            }
        }
        return nil
    }
}
