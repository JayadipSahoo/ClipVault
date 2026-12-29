import Foundation

public struct CapturedScreenshot: @unchecked Sendable {
    public let fileURL: URL
    public let image: ClipboardImage
}

/// Watches a folder for newly created screenshot files.
public final class ScreenshotWatcher: @unchecked Sendable {
    public typealias Handler = (CapturedScreenshot) -> Void

    private let queue = DispatchQueue(label: "com.clipvault.screenshot-watcher", qos: .userInitiated)
    private let folderProvider: () -> URL
    private let customPrefixProvider: () -> String?
    private let debounce: TimeInterval
    private let maxAttempts: Int
    private let handler: Handler

    private var source: DispatchSourceFileSystemObject?
    private var locationTimer: DispatchSourceTimer?
    private var pendingScan: DispatchWorkItem?
    private var folder: URL?
    private var knownFiles: Set<String> = []
    private var inFlight: Set<String> = []
    private var startedAt = Date()
    private var running = false
    private var generation = 0

    public init(
        folderProvider: @escaping () -> URL = { ScreenshotLocator.screenshotFolder() },
        customPrefixProvider: @escaping () -> String? = { ScreenshotLocator.customNamePrefix() },
        debounce: TimeInterval = 0.2,
        maxAttempts: Int = 10,
        handler: @escaping Handler
    ) {
        self.folderProvider = folderProvider
        self.customPrefixProvider = customPrefixProvider
        self.debounce = debounce
        self.maxAttempts = maxAttempts
        self.handler = handler
    }

    deinit {
        source?.cancel()
        locationTimer?.cancel()
    }

    public var watchedFolder: URL? {
        queue.sync { folder }
    }

    public func start() {
        queue.sync {
            guard !running else { return }
            running = true
            attach(to: folderProvider())

            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 5, repeating: 5)
            timer.setEventHandler { [weak self] in self?.refreshLocation() }
            timer.resume()
            locationTimer = timer
        }
    }

    public func stop() {
        queue.sync {
            running = false
            locationTimer?.cancel()
            locationTimer = nil
            detach()
        }
    }

    private func refreshLocation() {
        guard running else { return }
        let target = folderProvider()
        if source == nil || target.standardizedFileURL != folder?.standardizedFileURL {
            detach()
            attach(to: target)
        }
    }

    private func attach(to url: URL) {
        generation += 1
        folder = url
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        guard let existing = listFiles(in: url) else {
            close(fd)
            return
        }

        knownFiles = existing
        inFlight = []
        startedAt = Date()

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete, .revoke],
            queue: queue
        )
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }
            let events = source.data
            if !events.isDisjoint(with: [.rename, .delete, .revoke]) {
                self.detach()
                self.attach(to: self.folderProvider())
                return
            }
            self.scheduleScan()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source

        // Catch anything created between the initial listing and the source starting.
        scheduleScan()
    }

    private func detach() {
        generation += 1
        pendingScan?.cancel()
        pendingScan = nil
        source?.cancel()
        source = nil
        folder = nil
        knownFiles = []
        inFlight = []
    }

    private func scheduleScan() {
        pendingScan?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.scan() }
        pendingScan = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }

    private func listFiles(in folder: URL) -> Set<String>? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
        return Set(names.filter { !$0.hasPrefix(".") })
    }

    private func scan() {
        guard running, source != nil, let folder, let current = listFiles(in: folder) else { return }
        let added = current.subtracting(knownFiles)
        knownFiles = current

        let customPrefix = customPrefixProvider()
        for name in added.sorted() {
            let url = folder.appendingPathComponent(name)
            guard ScreenshotLocator.isSupportedImage(url), !inFlight.contains(name) else { continue }
            guard isRecentlyCreated(url) else { continue }
            inFlight.insert(name)
            process(url, customPrefix: customPrefix, attempt: 0, previousSize: nil, generation: generation)
        }
    }

    /// Skip older files that were merely moved or renamed into the folder.
    private func isRecentlyCreated(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .isRegularFileKey]),
              values.isRegularFile == true
        else { return false }
        guard let created = values.creationDate else { return true }
        return created >= startedAt.addingTimeInterval(-2)
    }

    private func process(_ url: URL, customPrefix: String?, attempt: Int, previousSize: Int?, generation: Int) {
        guard running, generation == self.generation else { return }
        let name = url.lastPathComponent

        func finish() { inFlight.remove(name) }
        func retry(size: Int?) {
            guard attempt + 1 < maxAttempts else { return finish() }
            queue.asyncAfter(deadline: .now() + debounce) { [weak self] in
                self?.process(url, customPrefix: customPrefix, attempt: attempt + 1, previousSize: size, generation: generation)
            }
        }

        guard FileManager.default.fileExists(atPath: url.path) else { return finish() }

        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size == previousSize else { return retry(size: size) }

        guard ScreenshotLocator.isScreenshot(url, customPrefix: customPrefix) else {
            // Metadata can land slightly after the file itself.
            if attempt < 3 { return retry(size: size) }
            return finish()
        }

        guard let data = try? Data(contentsOf: url), data.count == size,
              let image = ImageLoader.load(data: data)
        else { return retry(size: size) }

        finish()
        handler(CapturedScreenshot(fileURL: url, image: image))
    }
}
