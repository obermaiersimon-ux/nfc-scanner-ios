# NFC Scanner fürs iPhone

Einfache iPhone-App (SwiftUI + Core NFC) zum **Lesen und Beschreiben von NFC-Tags**.

## Funktionen
- **Lesen:** Tag-Typ, Chip (z. B. NTAG215), Seriennummer (UID), Speicherbelegung, Schreibschutz und alle Inhalte (Text, Links, Telefon, E-Mail, SMS, Kontakte, WLAN, Standort, Smart Poster)
- **Schreiben:** Text, Link, Telefon, E-Mail, SMS, Kontakt (vCard), WLAN-Zugang, Standort, mit Größenanzeige und optionalem dauerhaftem Sperren
- **Werkzeuge:** Tag löschen, Inhalt auf einen anderen Tag kopieren, Ergebnis teilen/kopieren
- **Verlauf** mit Suche, lokal auf dem Gerät gespeichert
- **Hilfe-Seite** mit Erklärung, welche Tags gehen und welche nicht

## Was das iPhone kann und was nicht
- Nur **13,56 MHz (NFC)**: NTAG, MIFARE Ultralight, ISO 15693, FeliCa, ISO 7816
- **Kein 125-kHz-RFID** (viele Türchips, Tierchips). Dafür fehlt dem iPhone die Antenne.
- MIFARE Classic und Bankkarten: nur Typ und UID, keine Inhalte
- Eine **Web-App (PWA) kann auf dem iPhone kein NFC**, weil Safari Web NFC nicht unterstützt. Deshalb ist das eine echte App.

## App ohne eigenen Mac aufs iPhone bringen (GitHub + TestFlight)

Voraussetzungen: **Apple Developer Program** (99 €/Jahr, nötig für NFC) und ein kostenloses **GitHub-Konto**.

1. **Bundle-ID anlegen:** developer.apple.com > Certificates, Identifiers & Profiles > Identifiers > „+“ > App IDs > App.
   Bundle ID z. B. `de.deinname.nfcscanner`, unter Capabilities **NFC Tag Reading** anhaken.
2. **App in App Store Connect anlegen:** appstoreconnect.apple.com > Apps > „+“ > Neue App, diese Bundle-ID wählen.
3. **API-Schlüssel erstellen:** App Store Connect > Benutzer und Zugriff > Integrationen > App Store Connect API > Schlüssel erstellen, Rolle **Admin**.
   `.p8`-Datei herunterladen (geht nur einmal), Key-ID und Issuer-ID notieren.
4. **Code auf GitHub hochladen:** Neues privates Repository anlegen und diesen Ordner hochladen.
5. **Secrets eintragen:** Repository > Settings > Secrets and variables > Actions > New repository secret:
   - `APPLE_TEAM_ID` (developer.apple.com > Account > Membership)
   - `BUNDLE_ID`
   - `ASC_KEY_ID`, `ASC_ISSUER_ID`
   - `ASC_KEY_P8_BASE64`: Inhalt der .p8-Datei Base64-kodiert (z. B. auf base64encode.org die Datei hochladen)
6. **Bauen:** Repository > Actions > „Build & TestFlight“ > Run workflow. Dauert ca. 10 Minuten.
7. **Installieren:** App „TestFlight“ aus dem App Store aufs iPhone laden. In App Store Connect > TestFlight dich selbst als internen Tester eintragen. Die App erscheint dann in TestFlight.

Der Workflow „Build-Check“ prüft bei jeder Änderung kostenlos, ob alles kompiliert.

## Mit Mac und Xcode (alternativ)
`RFIDScanner.xcodeproj` öffnen, unter Signing & Capabilities dein Team und eine eigene Bundle-ID eintragen, iPhone anschließen, Run.
