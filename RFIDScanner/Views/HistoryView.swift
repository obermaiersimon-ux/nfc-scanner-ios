import SwiftUI
import UIKit

struct HistoryView: View {
    @EnvironmentObject private var history: HistoryStore
    @State private var search = ""
    @State private var showDeleteAll = false

    private var filtered: [HistoryEntry] {
        guard !search.isEmpty else { return history.entries }
        return history.entries.filter {
            $0.tag.summary.localizedCaseInsensitiveContains(search)
                || $0.tag.uid.localizedCaseInsensitiveContains(search)
                || $0.tag.displayName.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if history.entries.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 48)).foregroundStyle(.secondary)
                        Text("Noch kein Verlauf").font(.title3.bold())
                        Text("Gelesene und beschriebene Tags erscheinen hier.")
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.center)
                    .padding()
                } else {
                    List {
                        ForEach(filtered) { entry in
                            NavigationLink(value: entry) {
                                HistoryRow(entry: entry)
                            }
                        }
                        .onDelete { history.delete(at: $0, in: filtered) }
                    }
                    .searchable(text: $search, prompt: "Verlauf durchsuchen")
                }
            }
            .navigationTitle("Verlauf")
            .navigationDestination(for: HistoryEntry.self) { TagDetailView(entry: $0) }
            .toolbar {
                if !history.entries.isEmpty {
                    Button("Alles löschen", role: .destructive) { showDeleteAll = true }
                }
            }
            .confirmationDialog("Gesamten Verlauf löschen?", isPresented: $showDeleteAll, titleVisibility: .visible) {
                Button("Verlauf löschen", role: .destructive) { history.deleteAll() }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.action.systemImage)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(color, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.tag.summary).lineLimit(1)
                Text("\(entry.action.label) · \(entry.tag.displayName)")
                    .font(.caption).foregroundStyle(.secondary)
                Text(entry.date.formatted(.relative(presentation: .named)))
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }

    private var color: Color {
        switch entry.action {
        case .read: return .accentColor
        case .write: return .green
        case .erase: return .orange
        }
    }
}
