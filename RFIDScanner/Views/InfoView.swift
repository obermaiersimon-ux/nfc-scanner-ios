import SwiftUI

struct InfoView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("So funktioniert's") {
                    Step(number: 1, text: "Tippe auf „Tag scannen“ oder wähle einen Inhalt zum Schreiben.")
                    Step(number: 2, text: "Halte die Oberkante des iPhones (bei der Kamera) direkt an den Tag.")
                    Step(number: 3, text: "Warte auf das Häkchen und halte dabei still. Das dauert meist unter einer Sekunde.")
                }

                Section("Unterstützte Tags (13,56 MHz)") {
                    InfoRow(icon: "checkmark.circle.fill", color: .green, title: "NTAG213 / 215 / 216",
                            text: "Die gängigsten NFC-Sticker. Lesen und Schreiben.")
                    InfoRow(icon: "checkmark.circle.fill", color: .green, title: "MIFARE Ultralight",
                            text: "Lesen und Schreiben.")
                    InfoRow(icon: "checkmark.circle.fill", color: .green, title: "ISO 15693 (NFC-V), FeliCa",
                            text: "Lesen und Schreiben, wenn der Tag NDEF unterstützt.")
                    InfoRow(icon: "exclamationmark.circle.fill", color: .orange, title: "MIFARE Classic, DESFire, Bankkarten",
                            text: "Nur Seriennummer und Typ. Inhalte sind verschlüsselt oder werden vom iPhone nicht unterstützt.")
                }

                Section("Nicht möglich") {
                    InfoRow(icon: "xmark.circle.fill", color: .red, title: "125-kHz-RFID",
                            text: "Viele Türschlüssel-Chips und Tierchips funken auf 125 kHz. Das iPhone hat dafür keine Antenne, dafür braucht man ein externes Lesegerät.")
                    InfoRow(icon: "xmark.circle.fill", color: .red, title: "Karten klonen",
                            text: "Seriennummern (UID) lassen sich mit dem iPhone nicht verändern.")
                }

                Section("Tipps") {
                    InfoRow(icon: "lightbulb.fill", color: .yellow, title: "Links ohne App",
                            text: "Tags mit Links, Telefonnummern oder E-Mails öffnet jedes iPhone automatisch, wenn das Display entsperrt ist.")
                    InfoRow(icon: "lightbulb.fill", color: .yellow, title: "Metall stört",
                            text: "Auf Metall funktionieren normale Sticker schlecht. Nimm dafür spezielle „On-Metal“-Tags.")
                    InfoRow(icon: "lock.fill", color: .gray, title: "Sperren ist endgültig",
                            text: "Ein gesperrter Tag kann nie wieder beschrieben werden.")
                }
            }
            .navigationTitle("Hilfe")
        }
    }
}

private struct Step: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.headline).foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor, in: Circle())
            Text(text)
        }
        .padding(.vertical, 2)
    }
}

private struct InfoRow: View {
    let icon: String
    let color: Color
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(color).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
