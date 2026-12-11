import SwiftUI
import UIKit

struct ReadView: View {
    @EnvironmentObject private var nfc: NFCManager
    @EnvironmentObject private var history: HistoryStore
    @State private var lastTag: TagInfo?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScanHeader(
                        systemImage: "wave.3.right.circle.fill",
                        title: lastTag == nil ? "Bereit zum Scannen" : "Nächsten Tag scannen",
                        subtitle: "Tippe auf den Knopf und halte die Oberkante deines iPhones an einen NFC-Tag oder eine Karte."
                    )
                    Button(action: scan) {
                        Label(nfc.isScanning ? "Scanne …" : "Tag scannen", systemImage: "wave.3.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(nfc.isScanning)
                    .listRowSeparator(.hidden)

                    if !NFCManager.isAvailable {
                        Label("Auf diesem Gerät ist NFC nicht verfügbar (z. B. Simulator oder iPad).",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                if let lastTag {
                    TagDetailSections(tag: lastTag)
                }
            }
            .navigationTitle("Lesen")
            .alert("Das hat nicht geklappt", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
                Button("Erneut versuchen") { scan() }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func scan() {
        nfc.start(.read) { outcome in
            switch outcome {
            case let .success(entry):
                Haptics.success()
                withAnimation { lastTag = entry.tag }
                history.add(entry)
            case let .failure(message):
                Haptics.error()
                errorMessage = message
            case .cancelled:
                break
            }
        }
    }
}

/// Großer Kopfbereich mit Symbol und Erklärung.
struct ScanHeader: View {
    let systemImage: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)
                .padding(.top, 8)
            Text(title).font(.title3.bold())
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .listRowSeparator(.hidden)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    var color: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.vertical, 14)
            .background(color.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
