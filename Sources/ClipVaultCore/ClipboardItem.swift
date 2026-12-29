import AppKit
import Foundation

public struct ClipboardImage: Equatable, @unchecked Sendable {
    /// Cached PNG bytes, so the entry stays usable if its source file disappears.
    public let pngData: Data
    public let pixelSize: CGSize
    public let thumbnail: NSImage

    public init(pngData: Data, pixelSize: CGSize, thumbnail: NSImage) {
        self.pngData = pngData
        self.pixelSize = pixelSize
        self.thumbnail = thumbnail
    }

    public static func == (lhs: ClipboardImage, rhs: ClipboardImage) -> Bool {
        lhs.pngData == rhs.pngData
    }
}

public enum ClipboardContent: Equatable {
    case text(String)
    case image(ClipboardImage)
}

public struct ClipboardItem: Identifiable, Equatable {
    public let id: UUID
    public var content: ClipboardContent
    public var createdAt: Date
    public var sourceFileURL: URL?

    public init(
        id: UUID = UUID(),
        content: ClipboardContent,
        createdAt: Date = Date(),
        sourceFileURL: URL? = nil
    ) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.sourceFileURL = sourceFileURL
    }

    public var title: String {
        if let sourceFileURL {
            return sourceFileURL.lastPathComponent
        }
        switch content {
        case .text(let text):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return String(trimmed.prefix(300))
        case .image(let image):
            return "Image \(Int(image.pixelSize.width))×\(Int(image.pixelSize.height))"
        }
    }

    public var sourceFileExists: Bool {
        guard let sourceFileURL else { return false }
        return FileManager.default.fileExists(atPath: sourceFileURL.path)
    }
}
