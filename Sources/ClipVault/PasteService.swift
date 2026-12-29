import AppKit
import ApplicationServices
import Carbon.HIToolbox
import os

let clipVaultLog = Logger(subsystem: "com.local.clipvault", category: "app")

@MainActor
final class PasteService {
    private var targetApp: NSRunningApplication?
    private var observer: NSObjectProtocol?
    private var isShowingAlert = false
    private var isPasting = false

    init() {
        remember(NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.remember(app) }
        }
    }

    deinit {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    static var isPermitted: Bool {
        AXIsProcessTrusted() || CGPreflightPostEventAccess()
    }

    private func remember(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              app.activationPolicy == .regular
        else { return }
        targetApp = app
    }

    func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            _ = CGRequestPostEventAccess()
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func paste() {
        guard !isPasting else { return }
        remember(NSWorkspace.shared.frontmostApplication)
        guard Self.isPermitted else {
            clipVaultLog.error("Paste blocked: Accessibility permission missing")
            showPermissionAlert()
            return
        }

        let target = targetApp.flatMap { $0.isTerminated ? nil : $0 }
        if let target, NSWorkspace.shared.frontmostApplication?.processIdentifier != target.processIdentifier {
            NSApp.yieldActivation(to: target)
            target.activate(options: [])
        }
        isPasting = true
        waitAndPost(target: target, attempt: 0)
    }

    private func waitAndPost(target: NSRunningApplication?, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let focused = target == nil || frontmost == target?.processIdentifier
            let held = CGEventSource.flagsState(.hidSystemState)
                .intersection([.maskAlternate, .maskShift, .maskControl, .maskCommand])
            // Wait for focus to return and for the user to release ⌥ so the paste isn't ⌥⌘V.
            if (!focused || !held.isEmpty) && attempt < 12 {
                self.waitAndPost(target: target, attempt: attempt + 1)
                return
            }
            Self.postCommandV()
            self.isPasting = false
        }
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval
        )
        let key = CGKeyCode(kVK_ANSI_V)
        // 0x000008 marks the left Command key, which some apps require.
        let flags = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x000008)
        let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cgSessionEventTap)
        up?.post(tap: .cgSessionEventTap)
    }

    private func showPermissionAlert() {
        guard !isShowingAlert else { return }
        isShowingAlert = true
        defer { isShowingAlert = false }

        let alert = NSAlert()
        alert.messageText = "ClipVault needs Accessibility access to paste"
        alert.informativeText = "The item is on your clipboard, so you can press ⌘V now. To let ClipVault paste for you, turn on ClipVault in System Settings → Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            requestPermission()
            openAccessibilitySettings()
        } else {
            targetApp?.activate(options: [])
        }
    }
}
