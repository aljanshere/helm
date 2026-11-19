import AppKit
import HelmCore
import ImageIO
import SwiftUI

/// What the detail pane shows for the selected entry, loaded off the main thread.
struct ClipboardDetailContent: @unchecked Sendable {
    let entry: ClipboardEntry
    let detail: ClipboardDetail
    /// A thumbnail at most `thumbnailSize` pixels on its long side; `CGImage` is immutable.
    let thumbnail: CGImage?
    let pixelSize: CGSize?
    let fileBytes: Int?

    private static let thumbnailSize = 1200

    nonisolated static func load(_ entry: ClipboardEntry, from repository: ClipboardRepository) throws -> Self? {
        guard let detail = try repository.detail(of: entry.id) else { return nil }
        guard let file = detail.shownImage, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            return Self(entry: entry, detail: detail, thumbnail: nil, pixelSize: nil, fileBytes: nil)
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = properties?[kCGImagePropertyPixelWidth] as? Int
        let height = properties?[kCGImagePropertyPixelHeight] as? Int
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: thumbnailSize,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
        // A file that does not decode is not an image, so it gets no image size.
        let bytes = thumbnail == nil ? nil : (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        return Self(
            entry: entry, detail: detail, thumbnail: thumbnail,
            pixelSize: width.flatMap { width in height.map { CGSize(width: width, height: $0) } }, fileBytes: bytes
        )
    }
}

@MainActor
@Observable
final class ClipboardDetailModel {
    var content: ClipboardDetailContent?
}

struct ClipboardDetailView: View {
    let model: ClipboardDetailModel

    var body: some View {
        if let content = model.content {
            VStack(alignment: .leading, spacing: 0) {
                preview(content)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Divider()
                metadata(content)
                    .padding(12)
            }
            .accessibilityIdentifier("helm.clipboard.detail")
        } else {
            Color.clear
        }
    }

    @ViewBuilder private func preview(_ content: ClipboardDetailContent) -> some View {
        if let thumbnail = content.thumbnail {
            Image(decorative: thumbnail, scale: 2)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
        } else if case .color = content.entry.kind, let color = ColorValue(content.detail.preview ?? "") {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(
                        red: Double(color.red) / 255, green: Double(color.green) / 255,
                        blue: Double(color.blue) / 255, opacity: Double(color.alpha) / 255
                    ))
                    .frame(height: 64)
                Text(content.detail.preview ?? "").font(.system(size: 13, design: .monospaced))
            }
            .padding(12)
        } else {
            ScrollView {
                Text(content.detail.preview ?? "")
                    .font(.system(size: 12, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
        }
    }

    private func metadata(_ content: ClipboardDetailContent) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            ForEach(rows(content), id: \.label) { row in
                GridRow {
                    Text(row.label).foregroundStyle(.secondary)
                    Text(row.value).accessibilityIdentifier("helm.clipboard.detail.\(row.label)")
                }
            }
        }
        .font(.system(size: 12))
    }

    private func rows(_ content: ClipboardDetailContent) -> [(label: String, value: String)] {
        let entry = content.entry
        var rows: [(String, String)] = [
            ("Application", Self.appName(entry.sourceBundleID)), ("Content type", entry.kind.rawValue.capitalized)
        ]
        if let characters = content.detail.characterCount, entry.kind != .file {
            rows.append(("Characters", characters.formatted()))
            rows.append(("Words", (content.detail.wordCount ?? 0).formatted()))
        }
        // The picture takes the place of the path, so the path moves here.
        if entry.kind == .file, content.thumbnail != nil, let paths = content.detail.preview {
            rows.append(("Path", paths))
        }
        if let size = content.pixelSize { rows.append(("Dimensions", "\(Int(size.width))×\(Int(size.height))")) }
        if let bytes = content.fileBytes {
            rows.append(("Image size", ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)))
        }
        rows += [
            ("Times copied", entry.copyCount.formatted()),
            ("Last copied", entry.lastCopiedAt.formatted(date: .abbreviated, time: .shortened)),
            ("First copied", entry.firstCopiedAt.formatted(date: .abbreviated, time: .shortened))
        ]
        return rows
    }

    private static func appName(_ bundleID: String?) -> String {
        guard let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return bundleID ?? "Unknown"
        }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
