import SwiftUI
import UIKit

extension Notification.Name {
    static let mansokhatiKeyboardWillAppear =
        Notification.Name("mansokhatiKeyboardWillAppear")
}

final class KeyboardViewController: UIInputViewController {
    // The keyboard process stays alive between uses, so SwiftUI's onAppear
    // does not fire again when switching back to this keyboard. Post a
    // notification on every appearance so the view reloads the history
    // without the user tapping the refresh button.
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        NotificationCenter.default.post(
            name: .mansokhatiKeyboardWillAppear, object: nil)
    }

    private var allDocumentText: String {
        (textDocumentProxy.documentContextBeforeInput ?? "")
            + (textDocumentProxy.selectedText ?? "")
            + (textDocumentProxy.documentContextAfterInput ?? "")
    }

    private func deleteAllDocumentText() {
        let afterCount = textDocumentProxy.documentContextAfterInput?.count ?? 0
        if afterCount > 0 {
            textDocumentProxy.adjustTextPosition(byCharacterOffset: afterCount)
        }
        for _ in 0..<allDocumentText.count {
            textDocumentProxy.deleteBackward()
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        // Capture whatever is currently copied when the keyboard opens.
        // This needs "Allow Full Access" for the keyboard.
        if UIPasteboard.general.hasStrings, let text = UIPasteboard.general.string {
            SharedStore.add(text: text)
        }

        let rootView = KeyboardView(
            hasFullAccess: hasFullAccess,
            onInsert: { [weak self] text in
                self?.textDocumentProxy.insertText(text)
            },
            onNextKeyboard: { [weak self] in
                self?.advanceToNextInputMode()
            },
            onSelectAll: { [weak self] in
                guard let self else { return }
                // iOS gives keyboards no API to highlight a selection in
                // the host app, so Select All arms an internal state:
                // Copy/Cut/Paste then act on the whole document.
                let afterCount =
                    self.textDocumentProxy.documentContextAfterInput?.count ?? 0
                if afterCount > 0 {
                    self.textDocumentProxy.adjustTextPosition(
                        byCharacterOffset: afterCount)
                }
                // Give immediate visible effect: the whole document is
                // copied and saved, ready for Cut/Paste to act on it.
                let text = self.allDocumentText
                if !text.isEmpty {
                    UIPasteboard.general.string = text
                    SharedStore.add(text: text)
                }
            },
            onCopy: { [weak self] all in
                guard let self else { return }
                let text = all ? self.allDocumentText
                    : (self.textDocumentProxy.selectedText ?? self.allDocumentText)
                guard !text.isEmpty else { return }
                UIPasteboard.general.string = text
                SharedStore.add(text: text)
            },
            onCut: { [weak self] all in
                guard let self else { return }
                if !all, let selected = self.textDocumentProxy.selectedText,
                   !selected.isEmpty {
                    UIPasteboard.general.string = selected
                    SharedStore.add(text: selected)
                    self.textDocumentProxy.deleteBackward()
                } else {
                    let text = self.allDocumentText
                    guard !text.isEmpty else { return }
                    UIPasteboard.general.string = text
                    SharedStore.add(text: text)
                    self.deleteAllDocumentText()
                }
            },
            onPaste: { [weak self] replaceAll in
                guard let self,
                      let text = UIPasteboard.general.string,
                      !text.isEmpty else { return }
                if replaceAll { self.deleteAllDocumentText() }
                self.textDocumentProxy.insertText(text)
            }
        )
        .environment(\.layoutDirection, .rightToLeft)

        let hostingController = UIHostingController(rootView: rootView)
        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            view.heightAnchor.constraint(equalToConstant: 330)
        ])
        hostingController.didMove(toParent: self)
    }
}

struct KeyboardView: View {
    let hasFullAccess: Bool
    let onInsert: (String) -> Void
    let onNextKeyboard: () -> Void
    let onSelectAll: () -> Void
    let onCopy: (Bool) -> Void
    let onCut: (Bool) -> Void
    let onPaste: (Bool) -> Void

    @State private var items: [ClipItem] = SharedStore.load()
    @State private var favoritesOnly = false
    @State private var allSelected = false

    private func toolbarButton(_ title: String, _ symbol: String,
                               active: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(active ? Color.accentColor.opacity(0.35)
                                     : Color.secondary.opacity(0.15))
                )
        }
        .buttonStyle(.plain)
    }

    private func captureAndReload() {
        if UIPasteboard.general.hasStrings,
           let text = UIPasteboard.general.string {
            SharedStore.add(text: text)
        }
        items = SharedStore.load()
    }

    private var visibleItems: [ClipItem] {
        items.filter { !favoritesOnly || $0.isFavorite }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onNextKeyboard) {
                    Image(systemName: "globe")
                        .font(.title3)
                }
                .accessibilityLabel("لوحة مفاتيح أخرى")

                Picker("", selection: $favoritesOnly) {
                    Text("السجل").tag(false)
                    Text("المفضلة").tag(true)
                }
                .pickerStyle(.segmented)

                Button {
                    if UIPasteboard.general.hasStrings,
                       let text = UIPasteboard.general.string {
                        SharedStore.add(text: text)
                    }
                    items = SharedStore.load()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("تحديث وحفظ المنسوخ الحالي")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            HStack(spacing: 8) {
                toolbarButton(allSelected ? "تم التحديد ✓" : "تحديد الكل", "selection.pin.in.out",
                              active: allSelected) {
                    allSelected.toggle()
                    if allSelected {
                        onSelectAll()
                        items = SharedStore.load()
                    }
                }
                toolbarButton("نسخ", "doc.on.doc") {
                    onCopy(allSelected)
                    allSelected = false
                    captureAndReload()
                }
                toolbarButton("قص", "scissors") {
                    onCut(allSelected)
                    allSelected = false
                    captureAndReload()
                }
                toolbarButton("لصق", "doc.on.clipboard") {
                    onPaste(allSelected)
                    allSelected = false
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            if !hasFullAccess {
                Text("فعّل Allow Full Access من الإعدادات > عام > لوحة المفاتيح > منسوخاتي عشان يظهر السجل هنا")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }

            Divider()

            if visibleItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard")
                        .foregroundStyle(.secondary)
                    Text(favoritesOnly ? "لا توجد مفضلة بعد" : "انسخ نصًا وسيظهر هنا")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(visibleItems) { item in
                            Button {
                                onInsert(item.text)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: item.symbolName)
                                        .foregroundStyle(.tint)
                                    Text(item.text)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if item.isFavorite {
                                        Image(systemName: "star.fill")
                                            .foregroundStyle(.yellow)
                                            .font(.caption)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color.secondary.opacity(0.12))
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    SharedStore.toggleFavorite(id: item.id)
                                    items = SharedStore.load()
                                } label: {
                                    Label(item.isFavorite ? "إزالة من المفضلة" : "إضافة للمفضلة",
                                          systemImage: item.isFavorite ? "star.slash" : "star")
                                }
                                Button(role: .destructive) {
                                    SharedStore.delete(id: item.id)
                                    items = SharedStore.load()
                                } label: {
                                    Label("حذف", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
        .onAppear { captureAndReload() }
        .onReceive(NotificationCenter.default.publisher(
            for: .mansokhatiKeyboardWillAppear)) { _ in
            captureAndReload()
        }
    }
}
