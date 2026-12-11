import Foundation
import CoreNFC

/// Was beim nächsten Scan passieren soll.
enum NFCJob {
    case read
    case write([StoredRecord], lock: Bool)
    case erase
}

enum NFCOutcome {
    case success(HistoryEntry)
    case failure(String)
    case cancelled
}

enum NFCAppError: LocalizedError {
    case unsupportedTag
    case notFormatted
    case readOnly
    case tooLarge(needed: Int, available: Int)

    var errorDescription: String? {
        switch self {
        case .unsupportedTag:
            return "Dieser Tag-Typ wird nicht unterstützt."
        case .notFormatted:
            return "Der Tag ist nicht NDEF-formatiert und kann nicht beschrieben werden."
        case .readOnly:
            return "Der Tag ist schreibgeschützt."
        case let .tooLarge(needed, available):
            return "Zu wenig Speicher: \(needed) Bytes nötig, der Tag hat nur \(available) Bytes."
        }
    }
}

/// Steuert alle NFC-Vorgänge (Lesen, Schreiben, Löschen) über Core NFC.
final class NFCManager: NSObject, ObservableObject, NFCTagReaderSessionDelegate {

    @Published private(set) var isScanning = false

    static var isAvailable: Bool { NFCTagReaderSession.readingAvailable }

    private var session: NFCTagReaderSession?
    private var job: NFCJob = .read
    private var completion: ((NFCOutcome) -> Void)?
    private var finished = false

    // MARK: - Start

    func start(_ job: NFCJob, completion: @escaping (NFCOutcome) -> Void) {
        guard Self.isAvailable else {
            completion(.failure("Dieses Gerät unterstützt kein NFC. Du brauchst ein iPhone 7 oder neuer."))
            return
        }
        guard session == nil else { return }

        self.job = job
        self.completion = completion
        finished = false

        let newSession: NFCTagReaderSession? = NFCTagReaderSession(
            pollingOption: [.iso14443, .iso15693, .iso18092],
            delegate: self,
            queue: .main
        )
        guard let newSession else {
            completion(.failure("NFC konnte nicht gestartet werden."))
            return
        }
        switch job {
        case .read: newSession.alertMessage = "Halte die Oberkante deines iPhones an den Tag."
        case .write: newSession.alertMessage = "Halte dein iPhone an den Tag, um ihn zu beschreiben."
        case .erase: newSession.alertMessage = "Halte dein iPhone an den Tag, um ihn zu löschen."
        }
        session = newSession
        isScanning = true
        newSession.begin()
    }

    // MARK: - NFCTagReaderSessionDelegate

    func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async {
            self.session = nil
            self.isScanning = false
            if !self.finished {
                self.finished = true
                let code = (error as? NFCReaderError)?.code
                if code == .readerSessionInvalidationErrorUserCanceled
                    || code == .readerSessionInvalidationErrorFirstNDEFTagRead {
                    self.completion?(.cancelled)
                } else {
                    self.completion?(.failure(Self.message(for: error)))
                }
            }
            self.completion = nil
        }
    }

    func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        if tags.count > 1 {
            session.alertMessage = "Mehrere Tags erkannt. Bitte nur einen Tag an das iPhone halten."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { session.restartPolling() }
            return
        }
        guard let tag = tags.first else { return }
        Task { await self.handle(tag, in: session) }
    }

    // MARK: - Ablauf

    private func handle(_ tag: NFCTag, in session: NFCTagReaderSession) async {
        do {
            try await session.connect(to: tag)
            guard let ndef = Self.ndefTag(from: tag) else { throw NFCAppError.unsupportedTag }

            var info = try await readInfo(tag, ndef: ndef)
            let action: HistoryEntry.Action

            switch job {
            case .read:
                action = .read

            case let .write(records, lock):
                try await write(records, to: ndef, info: &info)
                if lock {
                    try await ndef.writeLock()
                    info.isWritable = false
                }
                action = .write

            case .erase:
                let empty = StoredRecord(tnf: NDEFParser.tnfEmpty, type: Data(), payload: Data())
                try await write([empty], to: ndef, info: &info)
                action = .erase
            }

            // Chip-Typ ganz am Ende abfragen: manche alten Tags reagieren nicht darauf.
            if case let .miFare(mifare) = tag, mifare.mifareFamily == .ultralight {
                info.chip = await Self.ultralightChip(mifare)
            }

            let entry = HistoryEntry(action: action, tag: info)
            await MainActor.run {
                self.finished = true
                self.completion?(.success(entry))
            }
            switch action {
            case .read: session.alertMessage = "Tag gelesen ✓"
            case .write: session.alertMessage = "Erfolgreich geschrieben ✓"
            case .erase: session.alertMessage = "Tag gelöscht ✓"
            }
            session.invalidate()
        } catch {
            let message = Self.message(for: error)
            await MainActor.run {
                self.finished = true
                self.completion?(.failure(message))
            }
            session.invalidate(errorMessage: message)
        }
    }

    private func write(_ records: [StoredRecord], to ndef: NFCNDEFTag, info: inout TagInfo) async throws {
        let message = records.ndefMessage
        guard info.isNDEFFormatted else { throw NFCAppError.notFormatted }
        guard info.isWritable else { throw NFCAppError.readOnly }
        guard message.length <= info.capacity else {
            throw NFCAppError.tooLarge(needed: message.length, available: info.capacity)
        }
        try await ndef.writeNDEF(message)
        info.records = records
        info.usedBytes = message.length
    }

    private func readInfo(_ tag: NFCTag, ndef: NFCNDEFTag) async throws -> TagInfo {
        var technology = "NFC-Tag"
        var uid = Data()

        switch tag {
        case let .miFare(t):
            uid = t.identifier
            switch t.mifareFamily {
            case .ultralight: technology = "MIFARE Ultralight / NTAG"
            case .plus: technology = "MIFARE Plus"
            case .desfire: technology = "MIFARE DESFire"
            default: technology = "ISO 14443-A"
            }
        case let .iso7816(t):
            uid = t.identifier
            technology = "ISO 7816 (Smartcard)"
        case let .iso15693(t):
            uid = Data(t.identifier.reversed())
            technology = "ISO 15693 (NFC-V)"
        case let .feliCa(t):
            uid = t.currentIDm
            technology = "FeliCa"
        @unknown default:
            break
        }

        let (status, capacity) = try await ndef.queryNDEFStatus()
        var records: [StoredRecord] = []
        var used = 0

        if status != .notSupported {
            do {
                let message = try await ndef.readNDEF()
                records = message.records.map { StoredRecord($0) }
                used = message.length
            } catch let error as NFCReaderError where error.code == .ndefReaderSessionErrorZeroLengthMessage {
                // Tag ist formatiert, aber leer
            }
        }

        return TagInfo(
            technology: technology,
            chip: nil,
            uid: uid.compactHex,
            capacity: capacity,
            usedBytes: used,
            isWritable: status == .readWrite,
            isNDEFFormatted: status != .notSupported,
            records: records
        )
    }

    // MARK: - Hilfsfunktionen

    private static func ndefTag(from tag: NFCTag) -> NFCNDEFTag? {
        switch tag {
        case let .miFare(t): return t
        case let .iso7816(t): return t
        case let .iso15693(t): return t
        case let .feliCa(t): return t
        @unknown default: return nil
        }
    }

    /// Ermittelt per GET_VERSION, ob es ein NTAG213/215/216 o. Ä. ist.
    private static func ultralightChip(_ tag: NFCMiFareTag) async -> String? {
        guard let response = try? await tag.sendMiFareCommand(commandPacket: Data([0x60])),
              response.count >= 8 else { return nil }
        let b = [UInt8](response)
        switch (b[2], b[6]) {
        case (0x04, 0x0B): return "NTAG210"
        case (0x04, 0x0E): return "NTAG212"
        case (0x04, 0x0F): return "NTAG213"
        case (0x04, 0x11): return "NTAG215"
        case (0x04, 0x13): return "NTAG216"
        case (0x04, _): return "NTAG"
        case (0x03, 0x0B): return "MIFARE Ultralight EV1 (48 Byte)"
        case (0x03, 0x0E): return "MIFARE Ultralight EV1 (128 Byte)"
        case (0x03, _): return "MIFARE Ultralight"
        default: return nil
        }
    }

    static func message(for error: Error) -> String {
        if let appError = error as? NFCAppError { return appError.errorDescription ?? "Fehler" }
        guard let nfcError = error as? NFCReaderError else { return error.localizedDescription }
        switch nfcError.code {
        case .readerSessionInvalidationErrorSessionTimeout:
            return "Zeit abgelaufen. Bitte versuche es noch einmal."
        case .readerTransceiveErrorTagConnectionLost:
            return "Verbindung zum Tag verloren. Halte das iPhone ruhig an den Tag."
        case .ndefReaderSessionErrorTagNotWritable:
            return "Der Tag ist schreibgeschützt."
        case .ndefReaderSessionErrorTagSizeTooSmall:
            return "Der Tag hat zu wenig Speicher für diesen Inhalt."
        case .ndefReaderSessionErrorTagUpdateFailure:
            return "Schreiben fehlgeschlagen. Bitte versuche es erneut."
        case .readerErrorSecurityViolation:
            return "Fehlende NFC-Berechtigung. Prüfe die App-Signatur (NFC Tag Reading)."
        case .readerSessionInvalidationErrorSystemIsBusy:
            return "NFC ist gerade beschäftigt. Bitte kurz warten."
        default:
            return nfcError.localizedDescription
        }
    }
}
