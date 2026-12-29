import AppKit
import ClipVaultCore
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: SettingsStore
    @ObservedObject var store: ClipboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("ClipVault", systemImage: "doc.on.clipboard")
                    .font(.headline)
                Spacer()
                Text("\(store.items.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                model.showHistory()
            } label: {
                HStack {
                    Text("Open Clipboard History")
                    Spacer()
                    Text("⌥⇧V").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            .controlSize(.large)

            Divider()

            Toggle("Auto-copy new screenshots to clipboard", isOn: $settings.autoCopyScreenshots)
            Text("Watching \((model.screenshotFolder.path as NSString).abbreviatingWithTildeInPath)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .opacity(settings.autoCopyScreenshots ? 1 : 0.5)

            Toggle(
                "Also delete file from Finder when deleting screenshot from history",
                isOn: $settings.deleteSourceFileWithHistory
            )

            Divider()

            HStack {
                Text("Paste current clipboard")
                Spacer()
                Text("⌥V").foregroundStyle(.secondary)
            }
            .font(.callout)

            if !model.canPaste {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Allow Accessibility access so ⌥V can paste into other apps.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Grant Access…") { model.requestPastePermission() }
                        .controlSize(.small)
                }
            }

            if let error = model.hotKeyError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()

            HStack {
                Button("Clear History") { store.clearHistory() }
                    .disabled(store.items.isEmpty)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .toggleStyle(.switch)
        .padding(16)
        .frame(width: 340)
        .onAppear { model.refreshStatus() }
    }
}
