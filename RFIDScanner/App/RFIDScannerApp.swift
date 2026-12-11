import SwiftUI
import UIKit

@main
struct RFIDScannerApp: App {
    @StateObject private var history = HistoryStore()
    @StateObject private var nfc = NFCManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(history)
                .environmentObject(nfc)
        }
    }
}

struct ContentView: View {
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            ReadView()
                .tabItem { Label("Lesen", systemImage: "wave.3.right") }
                .tag(0)
            WriteView()
                .tabItem { Label("Schreiben", systemImage: "square.and.pencil") }
                .tag(1)
            HistoryView()
                .tabItem { Label("Verlauf", systemImage: "clock.arrow.circlepath") }
                .tag(2)
            InfoView()
                .tabItem { Label("Hilfe", systemImage: "questionmark.circle") }
                .tag(3)
        }
    }
}

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}
