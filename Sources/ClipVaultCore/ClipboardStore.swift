import AppKit
import Combine
import Foundation

public enum DeletionResult: Equatable {
    case removed
    case removedAndTrashed(URL)
    case removedSourceMissing
    case removedTrashFailed(String)
}

@MainActor
public final class ClipboardStore: ObservableObject {
    public typealias TrashHandler = (URL) throws -> Void

    @Published public private(set) var items: [ClipboardItem] = []
    @Published public var selectedID: ClipboardItem.ID?
    @Published public var statusMessage: String?

    public let settings: SettingsStore
    private let pasteboard: NSPasteboard
    private let limit: Int
    private let trash: TrashHandler
    private var lastChangeCount: Int
    private var pollTimer: Timer?

    public init(
        settings: SettingsStore,
        pasteboard: NSPasteboard = .general,
        limit: Int = 50,
        trash: @escaping TrashHandler = { url in
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    ) {
        self.settings = settings
        self.pasteboard = pasteboard
        self.limit = limit
        self.trash = trash
        self.lastChangeCount = pasteboard.changeCount
    }

    public var selectedItem: ClipboardItem? {
        items.first { $0.id == selectedID }
    }

    public func startMonitoring(interval: TimeInterval = 0.4) {
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollPasteboard() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    public func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    public func pollPasteboard() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        guard let content = readPasteboard() else { return }
        add(ClipboardItem(content: content))
    }

    public func add(_ item: ClipboardItem) {
        if let existingIndex = items.firstIndex(where: { $0.content == item.content }) {
            let existing = items.remove(at: existingIndex)
            var merged = item
            if merged.sourceFileURL == nil {
                merged.sourceFileURL = existing.sourceFileURL
            }
            items.insert(merged, at: 0)
            if selectedID == existing.id { selectedID = merged.id }
        } else {
            items.insert(item, at: 0)
        }
        if items.count > limit {
            items.removeLast(items.count - limit)
        }
        if selectedItem == nil {
            selectedID = items.first?.id
        }
    }

    public func captureScreenshot(_ screenshot: CapturedScreenshot) {
        // Preserve anything the user copied since the last poll.
        pollPasteboard()
        let item = ClipboardItem(content: .image(screenshot.image), sourceFileURL: screenshot.fileURL)
        write(item.content)
        add(item)
        selectedID = item.id
    }

    public func copyToPasteboard(_ item: ClipboardItem) {
        write(item.content)
        if let index = items.firstIndex(where: { $0.id == item.id }), index != 0 {
            let moved = items.remove(at: index)
            items.insert(moved, at: 0)
        }
        selectedID = item.id
    }

    @discardableResult
    public func delete(_ id: ClipboardItem.ID) -> DeletionResult? {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        let item = items.remove(at: index)
        if selectedID == id {
            selectedID = items.isEmpty ? nil : items[min(index, items.count - 1)].id
        }
        statusMessage = nil

        guard settings.deleteSourceFileWithHistory, let url = item.sourceFileURL else {
            return .removed
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            return .removedSourceMissing
        }
        do {
            try trash(url)
            return .removedAndTrashed(url)
        } catch {
            // The file may have vanished between the existence check and trashing.
            if !FileManager.default.fileExists(atPath: url.path) {
                return .removedSourceMissing
            }
            let message = "Couldn't move \(url.lastPathComponent) to the Trash: \(error.localizedDescription)"
            statusMessage = message
            return .removedTrashFailed(message)
        }
    }

    @discardableResult
    public func deleteSelected() -> DeletionResult? {
        guard let selectedID else { return nil }
        return delete(selectedID)
    }

    /// Clears the history list only; source files are left in place.
    public func clearHistory() {
        items.removeAll()
        selectedID = nil
        statusMessage = nil
    }

    public func selectLatest() {
        selectedID = items.first?.id
    }

    public func moveSelection(by offset: Int) {
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selectedID } ?? 0
        let next = min(max(current + offset, 0), items.count - 1)
        selectedID = items[next].id
    }

    private func write(_ content: ClipboardContent) {
        pasteboard.clearContents()
        switch content {
        case .text(let text):
            pasteboard.setString(text, forType: .string)
        case .image(let image):
            let entry = NSPasteboardItem()
            entry.setData(image.pngData, forType: .png)
            if let tiff = ImageLoader.tiffData(fromPNG: image.pngData) {
                entry.setData(tiff, forType: .tiff)
            }
            pasteboard.writeObjects([entry])
        }
        lastChangeCount = pasteboard.changeCount
    }

    private func readPasteboard() -> ClipboardContent? {
        let types = pasteboard.types ?? []
        let ignored: Set<String> = [
            "org.nspasteboard.ConcealedType",
            "org.nspasteboard.TransientType",
            "org.nspasteboard.AutoGeneratedType"
        ]
        if types.contains(where: { ignored.contains($0.rawValue) }) { return nil }

        if let text = pasteboard.string(forType: .string),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .text(text)
        }
        if types.contains(.fileURL) { return nil }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = pasteboard.data(forType: type), let image = ImageLoader.load(data: data) {
                return .image(image)
            }
        }
        return nil
    }
}
