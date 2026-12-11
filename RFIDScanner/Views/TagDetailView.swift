import SwiftUI
import UIKit

/// Detailseite für einen Tag aus dem Verlauf.
struct TagDetailView: View {
    let entry: HistoryEntry

    var body: some View {
        List {
            Section {
                LabeledContent("Aktion", value: entry.action.label)
                LabeledContent("Zeitpunkt", value: entry.date.formatted(date: .abbreviated, time: .shortened))
            }
            TagDetailSections(tag: entry.tag)
        }
        .navigationTitle(entry.tag.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Die Abschnitte "Inhalt", "Tag-Informationen" und "Aktionen".
struct TagDetailSections: View {
    let tag: TagInfo
    @EnvironmentObject private var nfc: NFCManager
    @EnvironmentObject private var history: HistoryStore
    @State private var copied = false
    @State private var resultMessage: String?

    var body: some View {
        Section("Inhalt") {
            if !tag.isNDEFFormatted {
                Label("Dieser Tag enthält keine NDEF-Daten. Er lässt sich lesen (UID), aber nicht mit Inhalten beschreiben.",
                      systemImage: "info.circle")
                    .font(.subheadline)
            } else if tag.records.isEmpty {
                Label("Der Tag ist leer. Du kannst ihn im Tab „Schreiben“ beschreiben.", systemImage: "circle.dashed")
                    .font(.subheadline)
            } else {
                ForEach(tag.parsedRecords) { record in
                    RecordRow(record: record)
                }
            }
        }

        Section("Tag-Informationen") {
            LabeledContent("Typ", value: tag.technology)
            if let chip = tag.chip { LabeledContent("Chip", value: chip) }
            HStack {
                Text("Seriennummer (UID)")
                Spacer()
                Text(tag.uid).font(.callout.monospaced()).foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .contextMenu { Button { UIPasteboard.general.string = tag.uid } label: { Label("UID kopieren", systemImage: "doc.on.doc") } }
            if tag.isNDEFFormatted && tag.capacity > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Speicher")
                        Spacer()
                        Text("\(tag.usedBytes) / \(tag.capacity) Bytes").foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(min(tag.usedBytes, tag.capacity)), total: Double(tag.capacity))
                }
            }
            LabeledContent("Beschreibbar") {
                Label(tag.isWritable ? "Ja" : "Nein",
                      systemImage: tag.isWritable ? "lock.open.fill" : "lock.fill")
                    .foregroundStyle(tag.isWritable ? .green : .orange)
            }
        }

        Section("Aktionen") {
            Button {
                UIPasteboard.general.string = tag.shareText
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: {
                Label(copied ? "Kopiert ✓" : "Alles kopieren", systemImage: "doc.on.doc")
            }
            ShareLink(item: tag.shareText) {
                Label("Teilen", systemImage: "square.and.arrow.up")
            }
            if !tag.records.isEmpty {
                Button {
                    nfc.start(.write(tag.records, lock: false)) { outcome in
                        switch outcome {
                        case let .success(entry):
                            Haptics.success()
                            history.add(entry)
                            resultMessage = "Inhalt wurde auf den neuen Tag kopiert."
                        case let .failure(message):
                            Haptics.error()
                            resultMessage = message
                        case .cancelled: break
                        }
                    }
                } label: {
                    Label("Auf anderen Tag kopieren", systemImage: "doc.on.doc.fill")
                }
                .disabled(nfc.isScanning)
            }
        }
        .alert(resultMessage ?? "", isPresented: Binding(
            get: { resultMessage != nil }, set: { if !$0 { resultMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        }
    }
}

/// Eine Zeile für einen Datensatz mit passender Aktion.
struct RecordRow: View {
    let record: ParsedRecord
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.title).font(.caption).foregroundStyle(.secondary)
                    Text(record.value).font(.body).textSelection(.enabled)
                }
            } icon: {
                Image(systemName: record.systemImage).foregroundStyle(Color.accentColor)
            }
            ForEach(Array(record.details.enumerated()), id: \.offset) { item in
                HStack(alignment: .top) {
                    Text(item.element.0).foregroundStyle(.secondary)
                    Spacer()
                    Text(item.element.1).multilineTextAlignment(.trailing).textSelection(.enabled)
                }
                .font(.subheadline)
            }
            HStack(spacing: 12) {
                if let url = record.actionURL {
                    Button(actionTitle) { openURL(url) }
                        .buttonStyle(.borderedProminent)
                }
                Button("Kopieren") { UIPasteboard.general.string = copyValue }
                    .buttonStyle(.bordered)
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private var copyValue: String {
        if record.kind == .wifi, let pw = record.details.first(where: { $0.0 == "Passwort" })?.1 { return pw }
        return record.value
    }

    private var actionTitle: String {
        switch record.kind {
        case .phone: return "Anrufen"
        case .email: return "E-Mail schreiben"
        case .sms: return "SMS schreiben"
        case .location: return "In Karten öffnen"
        default: return "Öffnen"
        }
    }
}
