import Foundation
import UIKit

/// Storage shared between the app, the keyboard extension and the share
/// extension through an App Group. Everything stays on the device.
enum SharedStore {
    static let appGroupID = "group.com.ammar.mansokhati"
    static let maxHistoryItems = 200

    /// Prefer the shared App Group container so the app and its extensions
    /// see one history. Sideload signing often strips the App Group
    /// entitlement, in which case that container is nil — fall back to this
    /// process's own Documents folder so saving still works instead of
    /// silently dropping every clip.
    private static var fileURL: URL? {
        if let groupContainer = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return groupContainer.appendingPathComponent("clips.json")
        }
        return FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("clips.json")
    }

    static var usesSharedContainer: Bool {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
    }

    // Without an App Group entitlement (stripped by sideload signing) the
    // app and keyboard cannot share a file container. A named pasteboard
    // acts as the transport between them, separate from the general
    // clipboard. Both copies carry a timestamp; the newest one wins as a
    // whole, so favorites and deletions propagate instead of resurrecting.
    private static let transportName = UIPasteboard.Name("com.ammar.mansokhati.history.v1")
    private static let transportType = "com.ammar.mansokhati.clips"

    private struct Envelope: Codable {
        var updatedAt: Date
        var items: [ClipItem]
    }

    private static func decode(_ data: Data?) -> Envelope? {
        guard let data else { return nil }
        if let envelope = try? JSONDecoder().decode(Envelope.self, from: data) {
            return envelope
        }
        // Older builds stored a bare array.
        if let items = try? JSONDecoder().decode([ClipItem].self, from: data) {
            return Envelope(updatedAt: .distantPast, items: items)
        }
        return nil
    }

    static func load() -> [ClipItem] {
        let local = decode(fileURL.flatMap { try? Data(contentsOf: $0) })
        // Only extensions read the transport. The main app is the source
        // of truth, and reading a pasteboard written by another process
        // can trigger iOS paste-permission handling that hangs launch.
        let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
        let transport = isExtension ? decode(
            UIPasteboard(name: transportName, create: false)?
                .data(forPasteboardType: transportType)
        ) : nil
        let newest = [local, transport].compactMap { $0 }
            .max { $0.updatedAt < $1.updatedAt }
        return (newest?.items ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    static func save(_ items: [ClipItem]) {
        let envelope = Envelope(updatedAt: Date(), items: items)
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        if let fileURL {
            try? data.write(to: fileURL, options: [.atomic])
        }
        if let board = UIPasteboard(name: transportName, create: true) {
            board.setData(data, forPasteboardType: transportType)
        }
    }

    /// Adds text to the history. If the same text already exists it is
    /// moved to the top (keeping its favorite state) instead of duplicated.
    /// Returns true when the history changed.
    @discardableResult
    static func add(text rawText: String) -> Bool {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }

        var items = load()
        // Already at the top: do nothing. Saving here would rewrite the
        // transport pasteboard, which fires UIPasteboard.changedNotification
        // again and loops capture/save forever, hanging the app.
        if items.first?.text == text { return false }
        if let index = items.firstIndex(where: { $0.text == text }) {
            var existing = items.remove(at: index)
            existing.createdAt = Date()
            items.insert(existing, at: 0)
        } else {
            items.insert(ClipItem(text: text), at: 0)
        }
        save(trimmed(items))
        return true
    }

    static func toggleFavorite(id: UUID) {
        var items = load()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isFavorite.toggle()
        save(items)
    }

    static func delete(id: UUID) {
        save(load().filter { $0.id != id })
    }

    /// Removes everything except favorites.
    static func clearHistory() {
        save(load().filter { $0.isFavorite })
    }

    private static func trimmed(_ items: [ClipItem]) -> [ClipItem] {
        let favorites = items.filter { $0.isFavorite }
        let regular = Array(items.filter { !$0.isFavorite }.prefix(maxHistoryItems))
        return (favorites + regular).sorted { $0.createdAt > $1.createdAt }
    }
}
