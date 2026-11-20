import AppKit

@MainActor
final class IconCache {
    static let shared = IconCache()
    private nonisolated static let pixels = Int(Tokens.fileIconSize * 2)

    private let cache = NSCache<NSString, NSImage>()

    func removeAll() {
        cache.removeAllObjects()
    }

    func icon(for url: URL, loaded: @escaping @MainActor (NSImage) -> Void) -> NSImage? {
        let path = url.path
        if let image = cache.object(forKey: path as NSString) { return image }
        Task.detached(priority: .userInitiated) {
            var rect = CGRect(x: 0, y: 0, width: Self.pixels, height: Self.pixels)
            guard let cgImage = NSWorkspace.shared.icon(forFile: path)
                .cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return }
            await MainActor.run {
                let image = NSImage(cgImage: cgImage, size: NSSize(width: Self.pixels / 2, height: Self.pixels / 2))
                self.cache.setObject(image, forKey: path as NSString)
                loaded(image)
            }
        }
        return nil
    }
}
