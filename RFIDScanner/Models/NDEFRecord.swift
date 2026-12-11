import Foundation
import CoreNFC

/// Ein NDEF-Datensatz in einer speicherbaren Form (für Verlauf und Kopieren).
struct StoredRecord: Codable, Hashable {
    var tnf: UInt8
    var type: Data
    var identifier: Data
    var payload: Data

    init(tnf: UInt8, type: Data, identifier: Data = Data(), payload: Data) {
        self.tnf = tnf
        self.type = type
        self.identifier = identifier
        self.payload = payload
    }

    init(_ payload: NFCNDEFPayload) {
        self.tnf = payload.typeNameFormat.rawValue
        self.type = payload.type
        self.identifier = payload.identifier
        self.payload = payload.payload
    }

    var nfcPayload: NFCNDEFPayload {
        NFCNDEFPayload(
            format: NFCTypeNameFormat(rawValue: tnf) ?? .unknown,
            type: type,
            identifier: identifier,
            payload: payload
        )
    }

    var typeString: String { String(data: type, encoding: .utf8) ?? type.hexString }
}

extension Array where Element == StoredRecord {
    var ndefMessage: NFCNDEFMessage {
        NFCNDEFMessage(records: map { $0.nfcPayload })
    }
}

/// Eine für Menschen lesbare Darstellung eines Datensatzes.
struct ParsedRecord: Identifiable, Hashable {
    enum Kind: String {
        case text, url, phone, email, sms, location, contact, wifi, smartPoster, mime, empty, unknown
    }

    let id = UUID()
    let kind: Kind
    let title: String
    let value: String
    /// Zusätzliche Details (z. B. WLAN-Passwort, Sprache)
    var details: [(String, String)] = []
    /// Link, der sich öffnen lässt (Web, Telefon, Mail, Karten …)
    var actionURL: URL?

    static func == (lhs: ParsedRecord, rhs: ParsedRecord) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var systemImage: String {
        switch kind {
        case .text: return "text.alignleft"
        case .url: return "link"
        case .phone: return "phone.fill"
        case .email: return "envelope.fill"
        case .sms: return "message.fill"
        case .location: return "mappin.and.ellipse"
        case .contact: return "person.crop.circle.fill"
        case .wifi: return "wifi"
        case .smartPoster: return "rectangle.on.rectangle"
        case .mime: return "doc.fill"
        case .empty: return "circle.dashed"
        case .unknown: return "questionmark.square.dashed"
        }
    }
}

extension Data {
    var hexString: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
    var compactHex: String { map { String(format: "%02X", $0) }.joined(separator: ":") }
}
