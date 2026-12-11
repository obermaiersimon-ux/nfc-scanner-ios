import Foundation
import SwiftUI

/// Technische Informationen über einen gescannten Tag.
struct TagInfo: Codable, Hashable {
    var technology: String          // z. B. "MIFARE Ultralight / NTAG"
    var chip: String?               // z. B. "NTAG215"
    var uid: String                 // z. B. "04:A2:3B:..."
    var capacity: Int               // max. NDEF-Größe in Bytes
    var usedBytes: Int
    var isWritable: Bool
    var isNDEFFormatted: Bool
    var records: [StoredRecord]

    var parsedRecords: [ParsedRecord] { records.map(NDEFParser.parse) }

    var displayName: String { chip ?? technology }

    /// Kurze Zusammenfassung des Inhalts für Listen.
    var summary: String {
        guard isNDEFFormatted else { return "Nicht NDEF-formatiert" }
        let parsed = parsedRecords.filter { $0.kind != .empty }
        guard let first = parsed.first else { return "Leer" }
        let more = parsed.count > 1 ? " (+\(parsed.count - 1))" : ""
        return "\(first.title): \(first.value)\(more)"
    }

    var shareText: String {
        var lines = ["NFC-Tag: \(displayName)", "UID: \(uid)",
                     "Speicher: \(usedBytes) von \(capacity) Bytes",
                     "Beschreibbar: \(isWritable ? "Ja" : "Nein")"]
        for record in parsedRecords {
            lines.append("\(record.title): \(record.value)")
            for (k, v) in record.details { lines.append("  \(k): \(v)") }
        }
        return lines.joined(separator: "\n")
    }
}

struct HistoryEntry: Codable, Identifiable, Hashable {
    enum Action: String, Codable {
        case read, write, erase
        var label: String {
            switch self {
            case .read: return "Gelesen"
            case .write: return "Beschrieben"
            case .erase: return "Gelöscht"
            }
        }
        var systemImage: String {
            switch self {
            case .read: return "wave.3.right"
            case .write: return "square.and.pencil"
            case .erase: return "trash"
            }
        }
    }

    var id = UUID()
    var date = Date()
    var action: Action
    var tag: TagInfo
}

/// Speichert den Verlauf lokal auf dem Gerät (JSON im Dokumente-Ordner).
final class HistoryStore: ObservableObject {
    @Published private(set) var entries: [HistoryEntry] = []

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("verlauf.json")
    }()

    init() { load() }

    func add(_ entry: HistoryEntry) {
        entries.insert(entry, at: 0)
        if entries.count > 500 { entries.removeLast(entries.count - 500) }
        save()
    }

    func delete(at offsets: IndexSet, in list: [HistoryEntry]) {
        let ids = offsets.map { list[$0].id }
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    func deleteAll() {
        entries.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
