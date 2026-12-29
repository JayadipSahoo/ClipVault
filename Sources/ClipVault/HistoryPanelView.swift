import AppKit
import ClipVaultCore
import SwiftUI

struct HistoryPanelView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var settings: SettingsStore
    let onPaste: (ClipboardItem) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Clipboard History")
                    .font(.headline)
                Spacer()
                Text("\(store.items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 44)
            .padding(.trailing, 16)
            .padding(.vertical, 12)

            Divider()

            if store.items.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("Nothing copied yet")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(store.items) { item in
                                HistoryRow(
                                    item: item,
                                    isSelected: item.id == store.selectedID,
                                    deletesSourceFile: settings.deleteSourceFileWithHistory,
                                    onSelect: { store.selectedID = item.id },
                                    onPaste: { onPaste(item) },
                                    onDelete: { store.delete(item.id) }
                                )
                                .id(item.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: store.selectedID) { _, id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }

            if let message = store.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
            }

            Divider()
            Text("↑↓ Select   Click/↩ Paste   ⌫ Delete   esc Close")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background(.regularMaterial)
    }
}

private struct HistoryRow: View {
    let item: ClipboardItem
    let isSelected: Bool
    let deletesSourceFile: Bool
    let onSelect: () -> Void
    let onPaste: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            preview
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .lineLimit(2)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(item.createdAt, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let url = item.sourceFileURL {
                        SourceFileBadge(url: url)
                    }
                }
            }
            Spacer(minLength: 0)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
            .help(deleteHelp)
            .accessibilityLabel("Delete \(item.title)")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.22) : (isHovering ? Color.primary.opacity(0.06) : .clear))
        )
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture {
            onSelect()
            onPaste()
        }
    }

    private var deleteHelp: String {
        if item.sourceFileURL != nil && deletesSourceFile {
            return "Remove from history and move file to Trash"
        }
        return "Remove from history"
    }

    @ViewBuilder
    private var preview: some View {
        switch item.content {
        case .image(let image):
            Image(nsImage: image.thumbnail)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 56, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        case .text:
            Image(systemName: "text.alignleft")
                .foregroundStyle(.secondary)
                .frame(width: 56, height: 44)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.05)))
        }
    }
}

private struct SourceFileBadge: View {
    let url: URL

    var body: some View {
        let exists = FileManager.default.fileExists(atPath: url.path)
        HStack(spacing: 3) {
            Image(systemName: exists ? "folder" : "questionmark.folder")
            Text(exists ? "Finder" : "File missing")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .help(exists ? url.path : "\(url.path) was moved or deleted")
    }
}
