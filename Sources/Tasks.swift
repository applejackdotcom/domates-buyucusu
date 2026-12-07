import SwiftUI

// MARK: - Görevler (büyücüye sağ tıklayınca açılır)

struct TaskItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var done = false
    var created = Date()
    var doneAt: Date?
}

final class TaskStore: ObservableObject {
    @Published private(set) var items: [TaskItem] = []
    private let url: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DomatesBuyucusu", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("gorevler.json")
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url) { items = (try? dec.decode([TaskItem].self, from: data)) ?? [] }
    }

    var openCount: Int { items.filter { !$0.done }.count }
    /// Açıklar üstte (eklenme sırasıyla), bitenler altta (en son biten üstte)
    var sorted: [TaskItem] {
        items.filter { !$0.done } + items.filter { $0.done }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) }
    }

    func add(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        items.append(TaskItem(title: t))
        save()
    }

    /// İşaretlenince true döner (kutlama için)
    @discardableResult
    func toggle(_ id: UUID) -> Bool {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return false }
        items[i].done.toggle()
        items[i].doneAt = items[i].done ? Date() : nil
        save()
        return items[i].done
    }

    func delete(_ id: UUID) { items.removeAll { $0.id == id }; save() }
    func clearDone() { items.removeAll { $0.done }; save() }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(items) { try? data.write(to: url, options: .atomic) }
    }
}

struct TaskListView: View {
    @ObservedObject var store: TaskStore
    var onChecked: (TaskItem) -> Void
    var onMenu: () -> Void
    @State private var newTitle = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Görevler").font(.system(size: 14, weight: .bold, design: .rounded))
                Text(store.openCount == 0 ? "" : "\(store.openCount) açık")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(action: onMenu) { Image(systemName: "ellipsis.circle").font(.system(size: 15)) }
                    .buttonStyle(.borderless).help("Zamanlayıcı ve ayarlar")
            }
            HStack(spacing: 6) {
                TextField("Yeni görev yaz, Enter’a bas…", text: $newTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .onSubmit(add)
                Button(action: add) { Image(systemName: "plus.circle.fill").font(.system(size: 18)) }
                    .buttonStyle(.borderless)
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if store.items.isEmpty {
                Text("Henüz görev yok. Bugün ne yapacaksın?")
                    .font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(store.sorted) { item in row(item) }
                    }
                }
                .frame(maxHeight: 280)
                .fixedSize(horizontal: false, vertical: true)
            }
            if store.items.contains(where: { $0.done }) {
                Button("Bitenleri temizle") { withAnimation { store.clearDone() } }
                    .buttonStyle(.link).font(.caption)
            }
        }
        .padding(14)
        .frame(width: 300)
        .onAppear { focused = true }
    }

    private func add() {
        withAnimation(.easeOut(duration: 0.15)) { store.add(newTitle) }
        newTitle = ""
    }

    private func row(_ item: TaskItem) -> some View {
        HStack(spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    if store.toggle(item.id) { onChecked(item) }
                }
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17))
                    .foregroundStyle(item.done ? Color.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            Text(item.title)
                .strikethrough(item.done)
                .foregroundStyle(item.done ? .secondary : .primary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { withAnimation { store.delete(item.id) } } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.borderless).foregroundStyle(.tertiary).help("Sil")
        }
        .padding(.vertical, 4).padding(.horizontal, 4)
        .contentShape(Rectangle())
    }
}
