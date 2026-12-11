import SwiftUI
import UIKit

struct WriteView: View {
    @EnvironmentObject private var nfc: NFCManager
    @EnvironmentObject private var history: HistoryStore
    @State private var showEraseConfirm = false
    @State private var message: String?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Was möchtest du auf den Tag schreiben?")
                        .font(.headline)
                        .padding(.horizontal, 4)

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(WriteKind.allCases) { kind in
                            NavigationLink(value: kind) {
                                KindCard(kind: kind)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Werkzeuge").font(.headline).padding(.horizontal, 4).padding(.top, 8)
                    Button {
                        showEraseConfirm = true
                    } label: {
                        HStack {
                            Image(systemName: "trash").font(.title3)
                            VStack(alignment: .leading) {
                                Text("Tag löschen").font(.headline)
                                Text("Entfernt alle Inhalte vom Tag").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding()
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .disabled(nfc.isScanning)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Schreiben")
            .navigationDestination(for: WriteKind.self) { kind in
                WriteFormView(kind: kind)
            }
            .confirmationDialog("Alle Inhalte vom Tag löschen?", isPresented: $showEraseConfirm, titleVisibility: .visible) {
                Button("Tag löschen", role: .destructive) { erase() }
                Button("Abbrechen", role: .cancel) {}
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func erase() {
        nfc.start(.erase) { outcome in
            switch outcome {
            case let .success(entry):
                Haptics.success()
                history.add(entry)
                message = "Der Tag wurde gelöscht."
            case let .failure(text):
                Haptics.error()
                message = text
            case .cancelled: break
            }
        }
    }
}

struct KindCard: View {
    let kind: WriteKind

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: kind.systemImage)
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
            Text(kind.title).font(.headline)
            Text(kind.subtitle).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct WriteFormView: View {
    let kind: WriteKind
    @EnvironmentObject private var nfc: NFCManager
    @EnvironmentObject private var history: HistoryStore
    @State private var form = WriteForm()
    @State private var lockAfterWrite = false
    @State private var showLockConfirm = false
    @State private var errorMessage: String?
    @State private var showSuccess = false

    var body: some View {
        Form {
            fields

            Section {
                Toggle(isOn: $lockAfterWrite) {
                    VStack(alignment: .leading) {
                        Text("Tag danach sperren")
                        Text("Unwiderruflich: Der Tag kann danach nie wieder geändert werden.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(.red)
            } footer: {
                Text("Größe: ca. \(form.records(for: kind).estimatedSize) Bytes. Zum Vergleich: NTAG213 = 144, NTAG215 = 504, NTAG216 = 888 Bytes.")
            }

            Section {
                Button {
                    if let error = form.validationError(for: kind) {
                        errorMessage = error
                    } else if lockAfterWrite {
                        showLockConfirm = true
                    } else {
                        write()
                    }
                } label: {
                    Label(nfc.isScanning ? "Warte auf Tag …" : "Auf Tag schreiben", systemImage: "wave.3.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(nfc.isScanning)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Tag wirklich dauerhaft sperren?", isPresented: $showLockConfirm, titleVisibility: .visible) {
            Button("Schreiben und sperren", role: .destructive) { write() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das kann nicht rückgängig gemacht werden.")
        }
        .alert("Das hat nicht geklappt", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("Erfolgreich geschrieben ✓", isPresented: $showSuccess) {
            Button("Weiteren Tag beschreiben") { write() }
            Button("Fertig", role: .cancel) {}
        } message: {
            Text("Du kannst denselben Inhalt direkt auf einen weiteren Tag schreiben.")
        }
    }

    @ViewBuilder
    private var fields: some View {
        switch kind {
        case .text:
            Section("Text") {
                TextField("Dein Text", text: $form.text, axis: .vertical)
                    .lineLimit(3...8)
            }
        case .url:
            Section {
                TextField("z. B. www.beispiel.de", text: $form.url)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: { Text("Webadresse") } footer: {
                Text("iPhones öffnen den Link auch ohne App, sobald man sie an den Tag hält.")
            }
        case .phone:
            Section("Telefonnummer") {
                TextField("+49 170 1234567", text: $form.phone).keyboardType(.phonePad)
            }
        case .email:
            Section("E-Mail") {
                TextField("name@beispiel.de", text: $form.email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Betreff (optional)", text: $form.emailSubject)
                TextField("Nachricht (optional)", text: $form.emailBody, axis: .vertical)
            }
        case .sms:
            Section("SMS") {
                TextField("Telefonnummer", text: $form.smsNumber).keyboardType(.phonePad)
                TextField("Nachricht (optional)", text: $form.smsBody, axis: .vertical)
            }
        case .contact:
            Section("Name") {
                TextField("Vorname", text: $form.firstName).textContentType(.givenName)
                TextField("Nachname", text: $form.lastName).textContentType(.familyName)
                TextField("Firma (optional)", text: $form.company).textContentType(.organizationName)
            }
            Section("Kontakt") {
                TextField("Telefon", text: $form.contactPhone).keyboardType(.phonePad)
                TextField("E-Mail", text: $form.contactEmail)
                    .keyboardType(.emailAddress).textInputAutocapitalization(.never)
                TextField("Webseite", text: $form.website)
                    .keyboardType(.URL).textInputAutocapitalization(.never)
            }
        case .wifi:
            Section {
                TextField("WLAN-Name (SSID)", text: $form.ssid)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Picker("Sicherheit", selection: $form.wifiSecurity) {
                    ForEach(WiFiSecurity.allCases) { Text($0.rawValue).tag($0) }
                }
                if form.wifiSecurity != .open {
                    SecureField("Passwort", text: $form.wifiPassword)
                }
            } header: { Text("WLAN") } footer: {
                Text("Android-Geräte verbinden sich direkt. iPhones zeigen WLAN-Tags nur in einer NFC-App wie dieser an.")
            }
        case .location:
            Section {
                TextField("Breitengrad, z. B. 48.1371", text: $form.latitude).keyboardType(.numbersAndPunctuation)
                TextField("Längengrad, z. B. 11.5754", text: $form.longitude).keyboardType(.numbersAndPunctuation)
            } header: { Text("Koordinaten") } footer: {
                Text("Koordinaten findest du in Apple Karten: Ort lange drücken und nach unten scrollen.")
            }
        }
    }

    private func write() {
        let records = form.records(for: kind)
        nfc.start(.write(records, lock: lockAfterWrite)) { outcome in
            switch outcome {
            case let .success(entry):
                Haptics.success()
                history.add(entry)
                showSuccess = true
            case let .failure(text):
                Haptics.error()
                errorMessage = text
            case .cancelled: break
            }
        }
    }
}
