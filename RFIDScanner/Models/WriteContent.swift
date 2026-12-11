import Foundation
import CoreNFC

/// Inhalte, die auf einen Tag geschrieben werden können.
enum WriteKind: String, CaseIterable, Identifiable {
    case text, url, phone, email, sms, contact, wifi, location

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: return "Text"
        case .url: return "Link"
        case .phone: return "Telefon"
        case .email: return "E-Mail"
        case .sms: return "SMS"
        case .contact: return "Kontakt"
        case .wifi: return "WLAN"
        case .location: return "Standort"
        }
    }

    var subtitle: String {
        switch self {
        case .text: return "Beliebige Notiz"
        case .url: return "Webseite öffnen"
        case .phone: return "Nummer anrufen"
        case .email: return "Mail vorbereiten"
        case .sms: return "Nachricht senden"
        case .contact: return "Visitenkarte"
        case .wifi: return "Zugangsdaten teilen"
        case .location: return "Ort in Karten"
        }
    }

    var systemImage: String {
        switch self {
        case .text: return "text.alignleft"
        case .url: return "link"
        case .phone: return "phone.fill"
        case .email: return "envelope.fill"
        case .sms: return "message.fill"
        case .contact: return "person.crop.circle.fill"
        case .wifi: return "wifi"
        case .location: return "mappin.and.ellipse"
        }
    }
}

enum WiFiSecurity: String, CaseIterable, Identifiable {
    case wpa2 = "WPA2/WPA3"
    case open = "Offen"
    var id: String { rawValue }
}

/// Formulardaten für alle Inhaltstypen.
struct WriteForm {
    var text = ""
    var url = ""
    var phone = ""
    var email = ""
    var emailSubject = ""
    var emailBody = ""
    var smsNumber = ""
    var smsBody = ""
    var firstName = ""
    var lastName = ""
    var contactPhone = ""
    var contactEmail = ""
    var company = ""
    var website = ""
    var ssid = ""
    var wifiPassword = ""
    var wifiSecurity: WiFiSecurity = .wpa2
    var latitude = ""
    var longitude = ""

    /// Liefert eine Fehlermeldung, wenn Pflichtfelder fehlen.
    func validationError(for kind: WriteKind) -> String? {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch kind {
        case .text: return blank(text) ? "Bitte gib einen Text ein." : nil
        case .url: return blank(url) ? "Bitte gib eine Adresse ein." : nil
        case .phone: return blank(phone) ? "Bitte gib eine Telefonnummer ein." : nil
        case .email: return blank(email) ? "Bitte gib eine E-Mail-Adresse ein." : nil
        case .sms: return blank(smsNumber) ? "Bitte gib eine Telefonnummer ein." : nil
        case .contact: return blank(firstName) && blank(lastName) ? "Bitte gib einen Namen ein." : nil
        case .wifi:
            if blank(ssid) { return "Bitte gib den WLAN-Namen ein." }
            if wifiSecurity == .wpa2 && wifiPassword.count < 8 { return "Das WLAN-Passwort muss mindestens 8 Zeichen haben." }
            return nil
        case .location:
            guard let lat = Double(latitude.replacingOccurrences(of: ",", with: ".")),
                  let lon = Double(longitude.replacingOccurrences(of: ",", with: ".")),
                  (-90...90).contains(lat), (-180...180).contains(lon) else {
                return "Bitte gib gültige Koordinaten ein (z. B. 48.137 und 11.575)."
            }
            return nil
        }
    }

    /// Baut die NDEF-Datensätze für den gewählten Typ.
    func records(for kind: WriteKind) -> [StoredRecord] {
        switch kind {
        case .text:
            return [Self.textRecord(text)]
        case .url:
            var value = url.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.contains("://") { value = "https://" + value }
            return [Self.uriRecord(value)]
        case .phone:
            return [Self.uriRecord("tel:" + Self.cleanNumber(phone))]
        case .email:
            var comps = URLComponents()
            comps.scheme = "mailto"
            comps.path = email.trimmingCharacters(in: .whitespaces)
            var items: [URLQueryItem] = []
            if !emailSubject.isEmpty { items.append(URLQueryItem(name: "subject", value: emailSubject)) }
            if !emailBody.isEmpty { items.append(URLQueryItem(name: "body", value: emailBody)) }
            comps.queryItems = items.isEmpty ? nil : items
            return [Self.uriRecord(comps.string ?? "mailto:" + email)]
        case .sms:
            var value = "sms:" + Self.cleanNumber(smsNumber)
            if !smsBody.isEmpty,
               let encoded = smsBody.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                value += "?body=" + encoded
            }
            return [Self.uriRecord(value)]
        case .contact:
            return [StoredRecord(tnf: NDEFParser.tnfMedia, type: Data("text/vcard".utf8), payload: Data(vCard.utf8))]
        case .wifi:
            return [StoredRecord(tnf: NDEFParser.tnfMedia, type: Data("application/vnd.wfa.wsc".utf8), payload: wifiPayload)]
        case .location:
            let lat = latitude.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
            let lon = longitude.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
            return [Self.uriRecord("geo:\(lat),\(lon)")]
        }
    }

    // MARK: - Bausteine

    static func cleanNumber(_ s: String) -> String {
        s.filter { $0.isNumber || $0 == "+" }
    }

    static func textRecord(_ text: String, language: String = "de") -> StoredRecord {
        let lang = Data(language.utf8)
        var payload = Data([UInt8(lang.count)])
        payload.append(lang)
        payload.append(Data(text.utf8))
        return StoredRecord(tnf: NDEFParser.tnfWellKnown, type: Data("T".utf8), payload: payload)
    }

    static func uriRecord(_ uri: String) -> StoredRecord {
        // Längstes passendes Präfix suchen, um Speicherplatz zu sparen
        var code = 0
        var bestLength = 0
        for (index, prefix) in NDEFParser.uriPrefixes.enumerated() where !prefix.isEmpty {
            if uri.lowercased().hasPrefix(prefix), prefix.count > bestLength {
                code = index
                bestLength = prefix.count
            }
        }
        var payload = Data([UInt8(code)])
        payload.append(Data(String(uri.dropFirst(bestLength)).utf8))
        return StoredRecord(tnf: NDEFParser.tnfWellKnown, type: Data("U".utf8), payload: payload)
    }

    var vCard: String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: ",", with: "\\,")
             .replacingOccurrences(of: ";", with: "\\;")
        }
        let first = firstName.trimmingCharacters(in: .whitespaces)
        let last = lastName.trimmingCharacters(in: .whitespaces)
        var lines = [
            "BEGIN:VCARD",
            "VERSION:3.0",
            "N:\(esc(last));\(esc(first));;;",
            "FN:\(esc([first, last].filter { !$0.isEmpty }.joined(separator: " ")))"
        ]
        if !company.isEmpty { lines.append("ORG:\(esc(company))") }
        if !contactPhone.isEmpty { lines.append("TEL;TYPE=CELL:\(Self.cleanNumber(contactPhone))") }
        if !contactEmail.isEmpty { lines.append("EMAIL:\(contactEmail)") }
        if !website.isEmpty { lines.append("URL:\(website)") }
        lines.append("END:VCARD")
        return lines.joined(separator: "\r\n")
    }

    var wifiPayload: Data {
        func tlv(_ type: UInt16, _ value: Data) -> Data {
            var d = Data([UInt8(type >> 8), UInt8(type & 0xFF),
                          UInt8(value.count >> 8), UInt8(value.count & 0xFF)])
            d.append(value)
            return d
        }
        let isOpen = wifiSecurity == .open
        var credential = Data()
        credential.append(tlv(0x1026, Data([0x01])))                                  // Network Index
        credential.append(tlv(0x1045, Data(ssid.utf8)))                               // SSID
        let auth: [UInt8] = isOpen ? [0x00, 0x01] : [0x00, 0x20]
        let encryption: [UInt8] = isOpen ? [0x00, 0x01] : [0x00, 0x08]
        credential.append(tlv(0x1003, Data(auth)))         // Auth: Open / WPA2-Personal
        credential.append(tlv(0x100F, Data(encryption)))   // Encryption: None / AES
        credential.append(tlv(0x1027, Data((isOpen ? "" : wifiPassword).utf8)))       // Network Key
        credential.append(tlv(0x1020, Data(repeating: 0xFF, count: 6)))               // MAC (Broadcast)
        var payload = tlv(0x104A, Data([0x10]))                                       // Version 1.0
        payload.append(tlv(0x100E, credential))
        return payload
    }
}

extension Array where Element == StoredRecord {
    /// Geschätzte Größe der NDEF-Nachricht in Bytes.
    var estimatedSize: Int { ndefMessage.length }
}
