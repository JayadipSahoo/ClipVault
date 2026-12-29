import AppKit
import Carbon.HIToolbox
import ClipVaultCore
import SwiftUI

final class HistoryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class HistoryPanelController: NSObject, NSWindowDelegate {
    private let store: ClipboardStore
    private let onPaste: (ClipboardItem) -> Void
    private let panel: HistoryPanel
    private var keyMonitor: Any?

    init(store: ClipboardStore, settings: SettingsStore, onPaste: @escaping (ClipboardItem) -> Void) {
        self.store = store
        self.onPaste = onPaste
        panel = HistoryPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: true
        )
        super.init()

        panel.title = "ClipVault"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.minSize = NSSize(width: 320, height: 300)
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.delegate = self
        panel.contentView = NSHostingView(
            rootView: HistoryPanelView(store: store, settings: settings, onPaste: onPaste)
        )
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        isVisible ? hide() : show()
    }

    func show() {
        store.pollPasteboard()
        store.selectLatest()
        store.statusMessage = nil
        position()
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func hide() {
        removeKeyMonitor()
        panel.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    func windowWillClose(_ notification: Notification) {
        removeKeyMonitor()
    }

    private func position() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: frame.midX - size.width / 2,
            y: frame.midY - size.height / 2 + frame.height * 0.08
        ))
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let handled = MainActor.assumeIsolated { self.handle(event) }
            return handled ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === panel else { return false }
        switch Int(event.keyCode) {
        case kVK_Delete, kVK_ForwardDelete:
            // Ignore key repeat so holding the key can't wipe several screenshots.
            if !event.isARepeat {
                store.deleteSelected()
            }
            return true
        case kVK_DownArrow:
            store.moveSelection(by: 1)
            return true
        case kVK_UpArrow:
            store.moveSelection(by: -1)
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if let item = store.selectedItem { onPaste(item) }
            return true
        case kVK_Escape:
            hide()
            return true
        default:
            return false
        }
    }
}
