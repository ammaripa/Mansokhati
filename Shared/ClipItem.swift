import Foundation

struct ClipItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var text: String
    var createdAt: Date
    var isFavorite: Bool

    init(id: UUID = UUID(), text: String, createdAt: Date = Date(), isFavorite: Bool = false) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.isFavorite = isFavorite
    }

    var isLink: Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.")
    }

    var symbolName: String {
        if isLink { return "link" }
        if text.contains("\n") { return "text.alignright" }
        return "doc.on.clipboard"
    }
}
