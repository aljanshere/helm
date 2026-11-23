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
    /// The image file's size, or the copied file's.
    let fileBytes: Int?

    private static let thumbnailSize = 1200

    nonisolated static func load(_ entry: ClipboardEntry, from repository: ClipboardRepository) throws -> Self? {
        guard let detail = try repository.detail(of: entry.id) else { return nil }
        let copiedFile = entry.filePath.map(URL.init(fileURLWithPath:))
        guard let file = detail.shownImage, let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            let bytes = (try? copiedFile?.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            return Self(entry: entry, detail: detail, thumbnail: nil, pixelSize: nil, fileBytes: bytes)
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

/// A preview over an Information list of rows on alternate fills.
struct ClipboardDetailView: View {
    static let previewHeight: CGFloat = 216
    /// Fg 2 %, so a striped row reads 34 over the dark pane's 30 and 241 over the light pane's 246 [V helm-vm2].
    private static let stripe = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return (isDark ? NSColor.white : NSColor.black).withAlphaComponent(0.02)
    }
    private static let copiedFormat: DateFormatter = {
        let format = DateFormatter()
        format.dateStyle = .medium
        format.timeStyle = .medium
        format.doesRelativeDateFormatting = true
        return format
    }()

    let model: ClipboardDetailModel

    var body: some View {
        if let content = model.content {
            VStack(alignment: .leading, spacing: 0) {
                preview(content)
                    .frame(maxWidth: .infinity)
                    .frame(height: Self.previewHeight)
                    .clipped()
                ScrollView {
                    information(content)
                        .padding(.horizontal, 16)
                        .padding(.top, 16)
                        .padding(.bottom, 8)
                }
                // A legacy scroller would take a column from the table, which spans the pane in the target.
                .scrollIndicators(.never)
            }
            .accessibilityIdentifier("helm.clipboard.detail")
        } else {
            Color.clear
        }
    }

    @ViewBuilder private func preview(_ content: ClipboardDetailContent) -> some View {
        if let thumbnail = content.thumbnail {
            // At 1x, so a small image shows at its own size; a large one fits.
            let size = content.pixelSize ?? CGSize(width: thumbnail.width, height: thumbnail.height)
            Image(decorative: thumbnail, scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: size.width, maxHeight: size.height)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if case .color = content.entry.kind, let color = ColorValue(content.detail.preview ?? "") {
            VStack(alignment: .leading, spacing: 13) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: ContentIcon.color(color)))
                    .frame(width: 180, height: 120)
                Text(content.detail.preview ?? "")
                    .font(.custom("InterVariable", size: 11))
                    .foregroundStyle(Color.black)
                    .padding(.leading, 4)
            }
            .padding(4)
            .padding(.bottom, 13)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                Text(content.detail.preview ?? "")
                    .font(Font(Tokens.mono(size: 11)))
                    .foregroundStyle(Color(nsColor: Tokens.textPrimary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
            }
        }
    }

    private func information(_ content: ClipboardDetailContent) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Information")
                .font(.custom("InterVariable", size: 11))
                .foregroundStyle(Color(nsColor: Tokens.textSecondary))
                .padding(.leading, 8)
            VStack(spacing: 0) {
                ForEach(Array(rows(content).enumerated()), id: \.element.label) { index, row in
                    HStack(spacing: 6) {
                        Text(row.label).foregroundStyle(Color(nsColor: Tokens.textSecondary))
                        Spacer(minLength: 16)
                        if let icon = row.icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                        Text(row.value)
                            .foregroundStyle(Color(nsColor: Tokens.textPrimary))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityIdentifier("helm.clipboard.detail.\(row.label)")
                    }
                    .font(.custom("InterVariable", size: 11))
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: index.isMultiple(of: 2) ? Self.stripe : .clear))
                    )
                }
            }
        }
    }

    private struct Row {
        let label: String
        let value: String
        var icon: NSImage?
    }

    private func rows(_ content: ClipboardDetailContent) -> [Row] {
        let entry = content.entry
        let app = Self.app(entry.sourceBundleID)
        var rows = [Row(label: "Source", value: app.name, icon: app.icon), Row(label: "Type", value: Self.type(entry))]
        switch entry.kind {
        case .text:
            rows.append(Row(label: "Characters", value: (content.detail.characterCount ?? 0).formatted()))
            rows.append(Row(label: "Words", value: (content.detail.wordCount ?? 0).formatted()))
        case .email: rows.append(Row(label: "Email", value: content.detail.preview ?? entry.title))
        case .link: rows.append(Row(label: "URL", value: content.detail.preview ?? entry.title))
        case .file:
            let path = entry.filePath.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? entry.title
            rows.append(Row(label: "Path", value: path))
        case .image, .color: break
        }
        if let size = content.pixelSize {
            rows.append(Row(label: "Dimensions", value: "\(Int(size.width))×\(Int(size.height))"))
        }
        if let bytes = content.fileBytes {
            rows.append(Row(
                label: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            ))
        }
        rows.append(Row(label: "Copied", value: Self.copiedFormat.string(from: entry.lastCopiedAt)))
        return rows
    }

    private static func type(_ entry: ClipboardEntry) -> String {
        switch entry.kind {
        case .text: "Text"
        case .link: "Link"
        case .email: "Email"
        case .color: "Color"
        case .image: "Image"
        case .file: "File"
        }
    }

    private static func app(_ bundleID: String?) -> (name: String, icon: NSImage?) {
        guard let bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return (bundleID ?? "Unknown", nil)
        }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return (name, NSWorkspace.shared.icon(forFile: url.path))
    }
}
