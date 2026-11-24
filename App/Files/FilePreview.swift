import AppKit
import HelmCore
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// What the Search Files preview shows for the selected file, loaded off the main thread.
struct FilePreview: @unchecked Sendable {
    enum Body {
        /// Quick Look's thumbnail, or the file's icon when Quick Look draws none; `CGImage` is immutable.
        case image(CGImage, scale: CGFloat)
        /// The start of a text file, at most `TextPreview.byteLimit` bytes.
        case text(String)
        /// A folder's first visible children, sorted by name.
        case folder([FolderChild])
        /// Quick Look failed, so only the facts show.
        case empty
    }

    struct FolderChild: Hashable {
        let name: String
        let isFolder: Bool
    }

    static let folderLimit = 50
    private static let dateFormat: DateFormatter = {
        let format = DateFormatter()
        format.dateStyle = .medium
        format.timeStyle = .short
        format.doesRelativeDateFormatting = true
        return format
    }()
    private static let keys: Set<URLResourceKey> = [
        .contentTypeKey, .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey,
        .contentModificationDateKey, .localizedTypeDescriptionKey
    ]

    let url: URL
    let body: Body
    let facts: [InformationRow]

    /// `size` is the preview area in points. A task cancelled while Quick Look draws cancels the drawing too.
    nonisolated static func load(_ file: FileResult, size: CGSize, scale: CGFloat) async -> Self {
        var url = file.url
        // The URL caches what it read when the search listed it, so a file changed since would show old facts.
        url.removeAllCachedResourceValues()
        let values = try? url.resourceValues(forKeys: keys)
        // About four rows show above the footer, so the path, which the row already shows, comes last.
        var facts = [
            InformationRow(label: "Name", value: file.name),
            InformationRow(label: "Kind", value: values?.localizedTypeDescription ?? "Unknown")
        ]
        let body: Body
        if values?.isDirectory == true, values?.isPackage != true {
            let children = folderChildren(url)
            body = .folder(Array(children.prefix(folderLimit)))
            facts.append(InformationRow(label: "Items", value: children.count.formatted()))
        } else {
            if let bytes = values?.fileSize {
                facts.append(InformationRow(
                    label: "Size", value: ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
                ))
            }
            if let text = values?.contentType.flatMap({ textHead(url, type: $0) }) {
                body = .text(text)
            } else {
                body = await thumbnail(url, size: size, scale: scale).map { Body.image($0, scale: scale) } ?? .empty
            }
        }
        for (label, date) in [("Modified", values?.contentModificationDate), ("Created", values?.creationDate)] {
            guard let date else { continue }
            facts.append(InformationRow(label: label, value: dateFormat.string(from: date)))
        }
        facts.append(InformationRow(label: "Where", value: file.parentPath))
        return Self(url: url, body: body, facts: facts)
    }

    private static func folderChildren(_ url: URL) -> [FolderChild] {
        let children = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        )) ?? []
        return children.map { child in
            FolderChild(name: child.lastPathComponent, isFolder: child.hasDirectoryPath)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Rich text and HTML are text too, but their markup would show.
    private static func textHead(_ url: URL, type: UTType) -> String? {
        guard type.conforms(to: .text), !type.conforms(to: .rtf), !type.conforms(to: .html),
              let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: TextPreview.byteLimit)).flatMap(TextPreview.text(of:))
    }

    private static func thumbnail(_ url: URL, size: CGSize, scale: CGFloat) async -> CGImage? {
        let pending = ThumbnailRequest(
            request: QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale, representationTypes: .all)
        )
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                QLThumbnailGenerator.shared.generateBestRepresentation(for: pending.request) { thumbnail, _ in
                    continuation.resume(returning: thumbnail?.cgImage)
                }
            }
        } onCancel: {
            QLThumbnailGenerator.shared.cancel(pending.request)
        }
    }
}

/// `QLThumbnailGenerator` takes requests from any thread; the request type is just not marked `Sendable`.
private struct ThumbnailRequest: @unchecked Sendable {
    let request: QLThumbnailGenerator.Request
}

@MainActor
@Observable
final class FilePreviewModel {
    var preview: FilePreview?
}

/// The selected file's preview over its Information list, laid out as Clipboard History's detail pane.
struct FilePreviewView: View {
    let model: FilePreviewModel

    var body: some View {
        if let preview = model.preview {
            VStack(alignment: .leading, spacing: 0) {
                content(preview.body)
                    .frame(maxWidth: .infinity)
                    .frame(height: ClipboardDetailView.previewHeight)
                    .clipped()
                ScrollView {
                    InformationList(rows: preview.facts, identifier: "helm.files.preview")
                }
                .scrollIndicators(.never)
            }
            .accessibilityIdentifier("helm.files.preview")
        } else {
            Color.clear
        }
    }

    @ViewBuilder private func content(_ body: FilePreview.Body) -> some View {
        switch body {
        case .image(let image, let scale):
            // At its own size, so a small image or an icon is not blown up; a large one fits.
            Image(decorative: image, scale: scale)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: CGFloat(image.width) / scale, maxHeight: CGFloat(image.height) / scale)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .text(let text):
            ScrollView {
                Text(text)
                    .font(Font(Tokens.mono(size: 11)))
                    .foregroundStyle(Color(nsColor: Tokens.textPrimary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .accessibilityIdentifier("helm.files.preview.text")
            }
            .scrollIndicators(.never)
        case .folder(let children):
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(children, id: \.self) { child in
                        Label(child.name, systemImage: child.isFolder ? "folder" : "doc")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .font(.custom("InterVariable", size: 11))
                .foregroundStyle(Color(nsColor: Tokens.textPrimary))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("helm.files.preview.folder")
            }
            .scrollIndicators(.never)
        case .empty:
            Color.clear
        }
    }
}
