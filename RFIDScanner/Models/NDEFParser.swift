import Foundation

/// Wandelt rohe NDEF-Datensätze in lesbare Inhalte um.
enum NDEFParser {

    // TNF-Werte laut NFC Forum
    static let tnfEmpty: UInt8 = 0x00
    static let tnfWellKnown: UInt8 = 0x01
    static let tnfMedia: UInt8 = 0x02
    static let tnfAbsoluteURI: UInt8 = 0x03
    static let tnfExternal: UInt8 = 0x04

    static let uriPrefixes: [String] = [
        "", "http://www.", "https://www.", "http://", "https://", "tel:", "mailto:",
        "ftp://anonymous:anonymous@", "ftp://ftp.", "ftps://", "sftp://", "smb://",
        "nfs://", "ftp://", "dav://", "news:", "telnet://", "imap:", "rtsp://", "urn:",
        "pop:", "sip:", "sips:", "tftp:", "btspp://", "btl2cap://", "btgoep://",
        "tcpobex://", "irdaobex://", "file://", "urn:epc:id:", "urn:epc:tag:",
        "urn:epc:pat:", "urn:epc:raw:", "urn:epc:", "urn:nfc:"
    ]

    static func parse(_ record: StoredRecord) -> ParsedRecord {
        switch record.tnf {
        case tnfEmpty:
            return ParsedRecord(kind: .empty, title: "Leerer Datensatz", value: "Der Tag enthält keine Daten.")

        case tnfWellKnown:
            if record.type == Data("T".utf8), let text = decodeText(record.payload) {
                var parsed = ParsedRecord(kind: .text, title: "Text", value: text.text)
                if !text.language.isEmpty {
                    let name = Locale(identifier: "de").localizedString(forLanguageCode: text.language) ?? text.language
                    parsed.details = [("Sprache", name)]
                }
                return parsed
            }
            if record.type == Data("U".utf8), let uri = decodeURI(record.payload) {
                return parseURI(uri)
            }
            if record.type == Data("Sp".utf8) {
                // Smart Poster: enthält eine eingebettete NDEF-Nachricht, meist mit URI + Titel
                let inner = decodeMessage(record.payload).map(parse)
                let uri = inner.first { $0.actionURL != nil }
                let title = inner.first { $0.kind == .text }?.value
                var parsed = ParsedRecord(kind: .smartPoster, title: "Smart Poster",
                                          value: uri?.value ?? title ?? "Smart Poster")
                parsed.actionURL = uri?.actionURL
                if let title { parsed.details = [("Titel", title)] }
                return parsed
            }

        case tnfMedia:
            let mime = record.typeString.lowercased()
            if mime == "text/vcard" || mime == "text/x-vcard" {
                return parseVCard(record.payload)
            }
            if mime == "application/vnd.wfa.wsc" {
                return parseWiFi(record.payload)
            }
            if mime.hasPrefix("text/"), let text = String(data: record.payload, encoding: .utf8) {
                return ParsedRecord(kind: .mime, title: mime, value: text)
            }
            return ParsedRecord(kind: .mime, title: "Datei (\(mime))",
                                value: "\(record.payload.count) Bytes")

        case tnfAbsoluteURI:
            if let uri = String(data: record.type, encoding: .utf8) { return parseURI(uri) }

        case tnfExternal:
            let type = record.typeString
            if type == "android.com:pkg", let pkg = String(data: record.payload, encoding: .utf8) {
                return ParsedRecord(kind: .unknown, title: "Android-App", value: pkg)
            }
            let text = String(data: record.payload, encoding: .utf8) ?? record.payload.hexString
            return ParsedRecord(kind: .unknown, title: type, value: text)

        default:
            break
        }
        return ParsedRecord(kind: .unknown, title: "Unbekannter Datensatz (\(record.typeString))",
                            value: record.payload.isEmpty ? "–" : record.payload.hexString)
    }

    // MARK: - Text

    static func decodeText(_ payload: Data) -> (text: String, language: String)? {
        guard let status = payload.first else { return nil }
        let isUTF16 = (status & 0x80) != 0
        let langLength = Int(status & 0x3F)
        guard payload.count >= 1 + langLength else { return nil }
        let bytes = [UInt8](payload)
        let language = String(bytes: bytes[1..<(1 + langLength)], encoding: .ascii) ?? ""
        let textData = Data(bytes[(1 + langLength)...])
        guard let text = String(data: textData, encoding: isUTF16 ? .utf16 : .utf8) else { return nil }
        return (text, language)
    }

    // MARK: - URI

    static func decodeURI(_ payload: Data) -> String? {
        guard let code = payload.first else { return nil }
        let prefix = Int(code) < uriPrefixes.count ? uriPrefixes[Int(code)] : ""
        let rest = String(data: payload.dropFirst(), encoding: .utf8) ?? ""
        return prefix + rest
    }

    static func parseURI(_ uri: String) -> ParsedRecord {
        let lower = uri.lowercased()
        var parsed: ParsedRecord
        if lower.hasPrefix("tel:") {
            parsed = ParsedRecord(kind: .phone, title: "Telefonnummer", value: String(uri.dropFirst(4)))
        } else if lower.hasPrefix("mailto:") {
            let comps = URLComponents(string: uri)
            parsed = ParsedRecord(kind: .email, title: "E-Mail", value: comps?.path ?? String(uri.dropFirst(7)))
            let items = comps?.queryItems ?? []
            if let s = items.first(where: { $0.name.lowercased() == "subject" })?.value { parsed.details.append(("Betreff", s)) }
            if let b = items.first(where: { $0.name.lowercased() == "body" })?.value { parsed.details.append(("Nachricht", b)) }
        } else if lower.hasPrefix("sms:") || lower.hasPrefix("smsto:") {
            let comps = URLComponents(string: uri)
            parsed = ParsedRecord(kind: .sms, title: "SMS", value: comps?.path ?? uri)
            if let b = comps?.queryItems?.first(where: { $0.name.lowercased() == "body" })?.value {
                parsed.details.append(("Nachricht", b))
            }
        } else if lower.hasPrefix("geo:") {
            let coords = String(uri.dropFirst(4)).components(separatedBy: "?").first ?? ""
            parsed = ParsedRecord(kind: .location, title: "Standort", value: coords)
            let parts = coords.split(separator: ",")
            if parts.count >= 2 {
                parsed.actionURL = URL(string: "https://maps.apple.com/?ll=\(parts[0]),\(parts[1])&q=Standort")
                return parsed
            }
        } else {
            parsed = ParsedRecord(kind: .url, title: "Link", value: uri)
        }
        parsed.actionURL = URL(string: uri)
        return parsed
    }

    // MARK: - Verschachtelte Nachricht (für Smart Poster)

    static func decodeMessage(_ data: Data) -> [StoredRecord] {
        var records: [StoredRecord] = []
        let bytes = [UInt8](data)
        var i = 0
        while i < bytes.count {
            let header = bytes[i]; i += 1
            let tnf = header & 0x07
            let shortRecord = (header & 0x10) != 0
            let hasID = (header & 0x08) != 0
            guard i < bytes.count else { break }
            let typeLength = Int(bytes[i]); i += 1
            var payloadLength = 0
            if shortRecord {
                guard i < bytes.count else { break }
                payloadLength = Int(bytes[i]); i += 1
            } else {
                guard i + 4 <= bytes.count else { break }
                payloadLength = bytes[i..<(i + 4)].reduce(0) { ($0 << 8) | Int($1) }; i += 4
            }
            var idLength = 0
            if hasID {
                guard i < bytes.count else { break }
                idLength = Int(bytes[i]); i += 1
            }
            guard i + typeLength + idLength + payloadLength <= bytes.count else { break }
            let type = Data(bytes[i..<(i + typeLength)]); i += typeLength
            let id = Data(bytes[i..<(i + idLength)]); i += idLength
            let payload = Data(bytes[i..<(i + payloadLength)]); i += payloadLength
            records.append(StoredRecord(tnf: tnf, type: type, identifier: id, payload: payload))
            if (header & 0x40) != 0 { break } // Message End
        }
        return records
    }

    // MARK: - Kontakt (vCard)

    static func parseVCard(_ payload: Data) -> ParsedRecord {
        let text = String(data: payload, encoding: .utf8) ?? ""
        var name = ""
        var details: [(String, String)] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].uppercased()
            let value = String(line[line.index(after: colon)...])
            guard !value.isEmpty else { continue }
            if key.hasPrefix("FN") { name = value }
            else if key.hasPrefix("TEL") { details.append(("Telefon", value)) }
            else if key.hasPrefix("EMAIL") { details.append(("E-Mail", value)) }
            else if key.hasPrefix("ORG") { details.append(("Firma", value.replacingOccurrences(of: ";", with: " "))) }
            else if key.hasPrefix("URL") { details.append(("Webseite", value)) }
            else if key.hasPrefix("ADR") {
                let adr = value.split(separator: ";", omittingEmptySubsequences: true).joined(separator: ", ")
                details.append(("Adresse", adr))
            }
        }
        var parsed = ParsedRecord(kind: .contact, title: "Kontakt", value: name.isEmpty ? "Visitenkarte" : name)
        parsed.details = details
        return parsed
    }

    // MARK: - WLAN (Wi-Fi Simple Configuration)

    static func parseWiFi(_ payload: Data) -> ParsedRecord {
        var ssid = "", key = "", auth: UInt16 = 0
        func walk(_ data: [UInt8]) {
            var i = 0
            while i + 4 <= data.count {
                let type = UInt16(data[i]) << 8 | UInt16(data[i + 1])
                let length = Int(UInt16(data[i + 2]) << 8 | UInt16(data[i + 3]))
                i += 4
                guard i + length <= data.count else { return }
                let value = Array(data[i..<(i + length)])
                switch type {
                case 0x100E: walk(value) // Credential
                case 0x1045: ssid = String(bytes: value, encoding: .utf8) ?? ""
                case 0x1027: key = String(bytes: value, encoding: .utf8) ?? ""
                case 0x1003: if value.count == 2 { auth = UInt16(value[0]) << 8 | UInt16(value[1]) }
                default: break
                }
                i += length
            }
        }
        walk([UInt8](payload))
        var parsed = ParsedRecord(kind: .wifi, title: "WLAN", value: ssid.isEmpty ? "WLAN-Zugang" : ssid)
        let security: String
        switch auth {
        case 0x0001: security = "Offen"
        case 0x0002: security = "WPA"
        case 0x0020: security = "WPA2"
        case 0x0022: security = "WPA/WPA2"
        default: security = "Unbekannt"
        }
        parsed.details = [("Sicherheit", security)]
        if !key.isEmpty { parsed.details.append(("Passwort", key)) }
        return parsed
    }
}
