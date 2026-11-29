import ServiceManagement
import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: ClipboardStore
    let onPick: (ClipItem) -> Void
    let onQuit: () -> Void

    @State private var query = ""
    @State private var selection: UUID?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginMessage: String?
    @FocusState private var searchFocused: Bool

    private var filtered: [ClipItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return store.items }
        return store.items.filter {
            if case .text(let text) = $0.content { return text.localizedCaseInsensitiveContains(q) }
            return false
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Ara…", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit(pickSelected)
                .onKeyPress(.downArrow) { moveSelection(1); return .handled }
                .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
                .padding(10)

            Divider()

            if filtered.isEmpty {
                Text(store.items.isEmpty ? "Henüz kopyalanan bir şey yok." : "Eşleşen öğe yok.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list
            }

            Divider()
            footer
        }
        .frame(width: 340, height: 440)
        .onAppear {
            selection = filtered.first?.id
            DispatchQueue.main.async { searchFocused = true }
        }
        .onChange(of: query) { selection = filtered.first?.id }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { item in
                        ClipRow(item: item,
                                selected: item.id == selection,
                                onPin: { store.togglePin(item) },
                                onDelete: { store.remove(item) })
                            .id(item.id)
                            .contentShape(Rectangle())
                            .onTapGesture { onPick(item) }
                            .onHover { if $0 { selection = item.id } }
                    }
                }
            }
            .onChange(of: selection) {
                if let selection { proxy.scrollTo(selection) }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("Girişte başlat", isOn: $launchAtLogin)
                    .toggleStyle(.checkbox)
                    .onChange(of: launchAtLogin) { setLaunchAtLogin(launchAtLogin) }
                Spacer()
                Text("⌃⌘V").foregroundStyle(.secondary)
            }
            if let loginMessage {
                Text(loginMessage).font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Button("Geçmişi temizle") { store.clearUnpinned() }
                Spacer()
                Button("Çık", action: onQuit)
            }
        }
        .font(.system(size: 12))
        .padding(10)
    }

    private func moveSelection(_ step: Int) {
        let ids = filtered.map(\.id)
        guard !ids.isEmpty else { return }
        let current = selection.flatMap { ids.firstIndex(of: $0) } ?? -1
        selection = ids[min(max(current + step, 0), ids.count - 1)]
    }

    private func pickSelected() {
        if let item = filtered.first(where: { $0.id == selection }) ?? filtered.first {
            onPick(item)
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginMessage = SMAppService.mainApp.status == .requiresApproval
                ? "Sistem Ayarları › Genel › Giriş Öğeleri'nden onay ver."
                : nil
        } catch {
            loginMessage = "Ayarlanamadı: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct ClipRow: View {
    let item: ClipItem
    let selected: Bool
    let onPin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            content
            Spacer(minLength: 4)
            Button(action: onPin) {
                Image(systemName: item.pinned ? "pin.fill" : "pin")
            }
            .buttonStyle(.borderless)
            .help(item.pinned ? "Sabitlemeyi kaldır" : "Sabitle")
            Button(action: onDelete) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .help("Sil")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(selected ? Color.accentColor.opacity(0.22) : Color.clear)
    }

    @ViewBuilder
    private var content: some View {
        switch item.content {
        case .text(let text):
            Text(preview(text))
                .font(.system(size: 12))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .image(let image, _, _):
            HStack {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 90, maxHeight: 54)
                Text("Görsel \(Int(image.size.width))×\(Int(image.size.height))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func preview(_ text: String) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(300))
    }
}
