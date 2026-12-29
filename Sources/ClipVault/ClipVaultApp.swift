import AppKit
import ClipVaultCore
import Combine
import SwiftUI

@main
struct ClipVaultApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("ClipVault", systemImage: "doc.on.clipboard") {
            MenuBarView(
                model: appDelegate.model,
                settings: appDelegate.model.settings,
                store: appDelegate.model.store
            )
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
    }
}

@MainActor
final class AppModel: ObservableObject {
    let settings: SettingsStore
    let store: ClipboardStore

    @Published private(set) var screenshotFolder: URL = ScreenshotLocator.screenshotFolder()
    @Published private(set) var canPaste = PasteService.isPermitted
    @Published private(set) var hotKeyError: String?

    private var watcher: ScreenshotWatcher?
    private var hotKeys: HotKeyManager?
    private var panel: HistoryPanelController?
    private var cancellables: Set<AnyCancellable> = []
    private var paster: PasteService?

    init() {
        let settings = SettingsStore()
        self.settings = settings
        self.store = ClipboardStore(settings: settings)
    }

    func start() {
        store.startMonitoring()
        paster = PasteService()

        watcher = ScreenshotWatcher { [weak self] screenshot in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.settings.autoCopyScreenshots else { return }
                    self.store.captureScreenshot(screenshot)
                }
            }
        }

        settings.$autoCopyScreenshots
            .removeDuplicates()
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.watcher?.start()
                } else {
                    self.watcher?.stop()
                }
                self.refreshStatus()
            }
            .store(in: &cancellables)

        panel = HistoryPanelController(store: store, settings: settings) { [weak self] item in
            self?.paste(item)
        }

        let hotKeys = HotKeyManager()
        let pasteOK = hotKeys.register(keyCode: HotKeyManager.vKey, modifiers: .option) { [weak self] in
            self?.pasteCurrent()
        }
        let historyOK = hotKeys.register(keyCode: HotKeyManager.vKey, modifiers: [.option, .shift]) { [weak self] in
            self?.panel?.toggle()
        }
        if !pasteOK || !historyOK {
            hotKeyError = "A ClipVault shortcut is already in use by another app."
        }
        self.hotKeys = hotKeys
    }

    func stop() {
        watcher?.stop()
        store.stopMonitoring()
        hotKeys?.unregisterAll()
    }

    func showHistory() {
        // Let the menu bar popover dismiss before the panel takes key focus.
        if let key = NSApp.keyWindow, !(key is HistoryPanel) {
            key.close()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.panel?.show()
        }
    }

    func refreshStatus() {
        screenshotFolder = ScreenshotLocator.screenshotFolder()
        canPaste = PasteService.isPermitted
    }

    func requestPastePermission() {
        paster?.requestPermission()
        paster?.openAccessibilitySettings()
        canPaste = PasteService.isPermitted
    }

    private func pasteCurrent() {
        if let panel, panel.isVisible, let item = store.selectedItem {
            paste(item)
            return
        }
        store.pollPasteboard()
        sendPaste()
    }

    private func paste(_ item: ClipboardItem) {
        store.copyToPasteboard(item)
        panel?.hide()
        sendPaste()
    }

    private func sendPaste() {
        canPaste = PasteService.isPermitted
        paster?.paste()
    }
}
