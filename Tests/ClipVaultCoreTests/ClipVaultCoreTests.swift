import AppKit
import Foundation
import Testing
@testable import ClipVaultCore

private final class EphemeralDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    private var registered: [String: Any] = [:]

    init() { super.init(suiteName: nil)! }

    override func register(defaults registrationDictionary: [String: Any]) {
        registered.merge(registrationDictionary) { _, new in new }
    }
    override func object(forKey defaultName: String) -> Any? {
        values[defaultName] ?? registered[defaultName]
    }
    override func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value
    }
    override func set(_ value: Bool, forKey defaultName: String) {
        values[defaultName] = value
    }
    override func bool(forKey defaultName: String) -> Bool {
        (object(forKey: defaultName) as? Bool) ?? false
    }
    override func string(forKey defaultName: String) -> String? {
        object(forKey: defaultName) as? String
    }
}

private func makeDefaults() -> UserDefaults {
    EphemeralDefaults()
}

private func makeTempDir() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("clipvault-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func makePNG(width: Int = 8, height: Int = 6) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    return rep.representation(using: .png, properties: [:])!
}

private final class Collector: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [CapturedScreenshot] = []
    func append(_ value: CapturedScreenshot) { lock.withLock { storage.append(value) } }
    var values: [CapturedScreenshot] { lock.withLock { storage } }
}

@Test func settingsDefaultOnAndPersist() {
    let defaults = makeDefaults()
    let settings = SettingsStore(defaults: defaults)
    #expect(settings.autoCopyScreenshots)
    #expect(settings.deleteSourceFileWithHistory)

    settings.autoCopyScreenshots = false
    settings.deleteSourceFileWithHistory = false
    let reloaded = SettingsStore(defaults: defaults)
    #expect(!reloaded.autoCopyScreenshots)
    #expect(!reloaded.deleteSourceFileWithHistory)
}

@Test func screenshotFolderResolution() {
    let defaults = makeDefaults()
    let home = URL(fileURLWithPath: "/Users/tester", isDirectory: true)
    #expect(ScreenshotLocator.screenshotFolder(defaults: defaults, home: home).path == "/Users/tester/Desktop")

    defaults.set("~/Pictures/Shots", forKey: "location")
    #expect(ScreenshotLocator.screenshotFolder(defaults: defaults, home: home).path == "/Users/tester/Pictures/Shots")

    defaults.set("/tmp/shots", forKey: "location")
    #expect(ScreenshotLocator.screenshotFolder(defaults: defaults, home: home).path == "/tmp/shots")
}

@Test func screenshotDetection() throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }

    #expect(ScreenshotLocator.isScreenshot(dir.appendingPathComponent("Screenshot 2026-12-29 at 6.05.00 PM.png")))
    #expect(ScreenshotLocator.isScreenshot(dir.appendingPathComponent("Screenshot 1.HEIC")))
    #expect(ScreenshotLocator.isScreenshot(dir.appendingPathComponent("Screenshot 1.jpg")))
    #expect(!ScreenshotLocator.isScreenshot(dir.appendingPathComponent(".Screenshot 1.png")))
    #expect(!ScreenshotLocator.isScreenshot(dir.appendingPathComponent("Screenshot 1.pdf")))
    #expect(ScreenshotLocator.isScreenshot(dir.appendingPathComponent("Capture 1.png"), customPrefix: "Capture "))

    let localized = dir.appendingPathComponent("Bildschirmfoto 1.png")
    try makePNG().write(to: localized)
    #expect(!ScreenshotLocator.isScreenshot(localized))

    let flag = try PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0)
    let status = flag.withUnsafeBytes {
        setxattr(localized.path, "com.apple.metadata:kMDItemIsScreenCapture", $0.baseAddress, flag.count, 0, 0)
    }
    #expect(status == 0)
    #expect(ScreenshotLocator.isScreenshot(localized))
}

@Test func watcherCapturesOnlyNewScreenshots() async throws {
    let dir = try makeTempDir()
    defer { try? FileManager.default.removeItem(at: dir) }
    try makePNG().write(to: dir.appendingPathComponent("Screenshot old.png"))

    let collector = Collector()
    let watcher = ScreenshotWatcher(
        folderProvider: { dir },
        customPrefixProvider: { nil },
        debounce: 0.05,
        handler: { collector.append($0) }
    )
    watcher.start()
    defer { watcher.stop() }

    try makePNG().write(to: dir.appendingPathComponent("holiday.png"))
    let hidden = dir.appendingPathComponent(".Screenshot new.png")
    try makePNG().write(to: hidden)
    try FileManager.default.moveItem(at: hidden, to: dir.appendingPathComponent("Screenshot new.png"))

    for _ in 0..<60 where collector.values.isEmpty {
        try await Task.sleep(nanoseconds: 50_000_000)
    }
    try await Task.sleep(nanoseconds: 400_000_000)

    #expect(collector.values.map(\.fileURL.lastPathComponent) == ["Screenshot new.png"])
    #expect(collector.values.first?.image.pixelSize == CGSize(width: 8, height: 6))
}

@MainActor
private struct Fixture {
    let dir: URL
    let settings: SettingsStore
    let pasteboard: NSPasteboard
    let store: ClipboardStore
    let trashed: Box

    final class Box { var urls: [URL] = [] }

    init() throws {
        dir = try makeTempDir()
        settings = SettingsStore(defaults: makeDefaults())
        pasteboard = NSPasteboard(name: NSPasteboard.Name("clipvault.tests.\(UUID().uuidString)"))
        let box = Box()
        trashed = box
        store = ClipboardStore(settings: settings, pasteboard: pasteboard) { url in
            box.urls.append(url)
            try FileManager.default.removeItem(at: url)
        }
    }

    func screenshot(_ name: String, width: Int = 8) throws -> CapturedScreenshot {
        let url = dir.appendingPathComponent(name)
        let data = makePNG(width: width)
        try data.write(to: url)
        return CapturedScreenshot(fileURL: url, image: ImageLoader.load(data: data)!)
    }

    func tearDown() {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: dir)
    }
}

@MainActor
@Test func captureWritesPasteboardWithoutDuplicate() throws {
    let f = try Fixture()
    defer { f.tearDown() }
    let shot = try f.screenshot("Screenshot a.png")

    f.store.captureScreenshot(shot)
    f.store.pollPasteboard()

    #expect(f.store.items.count == 1)
    #expect(f.store.items.first?.sourceFileURL == shot.fileURL)
    #expect(f.pasteboard.data(forType: .png) == shot.image.pngData)
    #expect(f.pasteboard.data(forType: .tiff) != nil)
}

@MainActor
@Test func deleteTrashesLinkedFile() throws {
    let f = try Fixture()
    defer { f.tearDown() }
    let shot = try f.screenshot("Screenshot a.png")
    f.store.captureScreenshot(shot)

    #expect(f.store.deleteSelected() == .removedAndTrashed(shot.fileURL))
    #expect(f.store.items.isEmpty)
    #expect(f.trashed.urls == [shot.fileURL])
}

@MainActor
@Test func deleteKeepsFileWhenSettingOff() throws {
    let f = try Fixture()
    defer { f.tearDown() }
    let shot = try f.screenshot("Screenshot a.png")
    f.store.captureScreenshot(shot)
    f.settings.deleteSourceFileWithHistory = false

    #expect(f.store.deleteSelected() == .removed)
    #expect(f.trashed.urls.isEmpty)
    #expect(FileManager.default.fileExists(atPath: shot.fileURL.path))
}

@MainActor
@Test func missingSourceFileKeepsCachedImageAndDeletesCleanly() throws {
    let f = try Fixture()
    defer { f.tearDown() }
    let shot = try f.screenshot("Screenshot a.png")
    f.store.captureScreenshot(shot)
    try FileManager.default.removeItem(at: shot.fileURL)

    let item = try #require(f.store.items.first)
    #expect(!item.sourceFileExists)
    f.pasteboard.clearContents()
    f.store.copyToPasteboard(item)
    #expect(f.pasteboard.data(forType: .png) == shot.image.pngData)

    #expect(f.store.delete(item.id) == .removedSourceMissing)
    #expect(f.store.items.isEmpty)
    #expect(f.trashed.urls.isEmpty)
}

@MainActor
@Test func selectionMovesAfterDelete() throws {
    let f = try Fixture()
    defer { f.tearDown() }
    let a = ClipboardItem(content: .text("a"))
    let b = ClipboardItem(content: .text("b"))
    f.store.add(a)
    f.store.add(b)
    f.store.selectLatest()
    #expect(f.store.selectedID == b.id)
    f.store.deleteSelected()
    #expect(f.store.selectedID == a.id)
}
