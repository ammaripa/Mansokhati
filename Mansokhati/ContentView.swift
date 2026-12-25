import SwiftUI
import UIKit

@MainActor
final class ClipStore: ObservableObject {
    @Published var items: [ClipItem] = []
    @Published var lastCopiedID: UUID?

    func reload() {
        items = SharedStore.load()
    }

    /// iOS does not let a normal app watch the clipboard in the background,
    /// so we capture whatever is currently copied whenever the app opens
    /// or returns to the foreground.
    func captureCurrentClipboard() {
        if UIPasteboard.general.hasStrings,
           let text = UIPasteboard.general.string {
            SharedStore.add(text: text)
        }
        reload()
    }

    func addManually(_ text: String) {
        SharedStore.add(text: text)
        reload()
    }

    func copy(_ item: ClipItem) {
        UIPasteboard.general.string = item.text
        lastCopiedID = item.id
        // Move it to the top of the history.
        SharedStore.add(text: item.text)
        reload()
    }

    func toggleFavorite(_ item: ClipItem) {
        SharedStore.toggleFavorite(id: item.id)
        reload()
    }

    func delete(_ item: ClipItem) {
        SharedStore.delete(id: item.id)
        reload()
    }

    func clearHistory() {
        SharedStore.clearHistory()
        reload()
    }
}

struct ContentView: View {
    @StateObject private var store = ClipStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            ClipListView(store: store, favoritesOnly: false)
                .tabItem { Label("السجل", systemImage: "clock.arrow.circlepath") }

            ClipListView(store: store, favoritesOnly: true)
                .tabItem { Label("المفضلة", systemImage: "star.fill") }

            AboutView()
                .tabItem { Label("حول", systemImage: "info.circle") }
        }
        .onAppear {
            store.reload()
            store.captureCurrentClipboard()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                store.captureCurrentClipboard()
            }
        }
    }
}

struct ClipListView: View {
    @ObservedObject var store: ClipStore
    let favoritesOnly: Bool

    @State private var searchText = ""
    @State private var showingAddSheet = false
    @State private var showingClearConfirmation = false

    private var visibleItems: [ClipItem] {
        store.items.filter { item in
            (!favoritesOnly || item.isFavorite)
                && (searchText.isEmpty || item.text.localizedCaseInsensitiveContains(searchText))
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if visibleItems.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle(favoritesOnly ? "المفضلة" : "منسوخاتي")
            .searchable(text: $searchText, prompt: "ابحث في المنسوخات")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        store.captureCurrentClipboard()
                    } label: {
                        Label("حفظ المنسوخ الحالي", systemImage: "doc.on.clipboard")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showingAddSheet = true
                        } label: {
                            Label("إضافة نص يدويًا", systemImage: "plus")
                        }
                        if !favoritesOnly {
                            Button(role: .destructive) {
                                showingClearConfirmation = true
                            } label: {
                                Label("مسح السجل (عدا المفضلة)", systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                AddClipView { text in
                    store.addManually(text)
                }
            }
            .confirmationDialog(
                "مسح كل السجل؟ المفضلة لن تُحذف.",
                isPresented: $showingClearConfirmation,
                titleVisibility: .visible
            ) {
                Button("مسح السجل", role: .destructive) { store.clearHistory() }
                Button("إلغاء", role: .cancel) {}
            }
        }
    }

    private var list: some View {
        List(visibleItems) { item in
            Button {
                store.copy(item)
            } label: {
                ClipRow(item: item, justCopied: store.lastCopiedID == item.id)
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    store.toggleFavorite(item)
                } label: {
                    Label(
                        item.isFavorite ? "إزالة من المفضلة" : "المفضلة",
                        systemImage: item.isFavorite ? "star.slash" : "star.fill"
                    )
                }
                .tint(.yellow)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button(role: .destructive) {
                    store.delete(item)
                } label: {
                    Label("حذف", systemImage: "trash")
                }
                ShareLink(item: item.text) {
                    Label("مشاركة", systemImage: "square.and.arrow.up")
                }
            }
            .contextMenu {
                Button {
                    store.copy(item)
                } label: { Label("نسخ", systemImage: "doc.on.doc") }
                Button {
                    store.toggleFavorite(item)
                } label: {
                    Label(
                        item.isFavorite ? "إزالة من المفضلة" : "إضافة للمفضلة",
                        systemImage: item.isFavorite ? "star.slash" : "star"
                    )
                }
                ShareLink(item: item.text) {
                    Label("مشاركة", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    store.delete(item)
                } label: { Label("حذف", systemImage: "trash") }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: favoritesOnly ? "star" : "doc.on.clipboard")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(favoritesOnly ? "لا توجد عناصر مفضلة بعد" : "لا يوجد شيء منسوخ بعد")
                .font(.headline)
            Text(
                favoritesOnly
                    ? "اسحب أي عنصر في السجل واختر النجمة لتثبيته هنا."
                    : "انسخ أي نص من أي تطبيق، ثم افتح منسوخاتي وسيُحفظ هنا تلقائيًا."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            if !favoritesOnly {
                Button {
                    store.captureCurrentClipboard()
                } label: {
                    Label("حفظ المنسوخ الحالي", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
            }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    let justCopied: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbolName)
                .foregroundStyle(.tint)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.text)
                    .font(.body)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Text(item.createdAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if item.isFavorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(.yellow)
            }
            if justCopied {
                Label("تم النسخ", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .labelStyle(.iconOnly)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

struct AddClipView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    let onSave: (String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("النص") {
                    TextEditor(text: $text)
                        .frame(minHeight: 140)
                }
            }
            .navigationTitle("إضافة نص")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        onSave(text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}


struct AboutView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("منسوخاتي")
                    .font(.largeTitle.bold())
                Text("سجل منسوخاتك ومفضلتك، دائمًا بيدك من الكيبورد.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Divider()
                    .padding(.vertical, 8)

                VStack(spacing: 6) {
                    Text("تطوير")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Ammar Alrefaee")
                        .font(.title3.bold())
                    Link(destination: URL(string: "https://twitter.com/ammaripa")!) {
                        Label("@ammaripa", systemImage: "at")
                            .font(.headline)
                    }
                }

                Spacer()

                Text("© Ammar Alrefaee — جميع الحقوق محفوظة")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .navigationTitle("حول")
        }
    }
}
