import AuthenticationServices
import SwiftUI

/// Impostazioni → Google Health: collegamento, interruttore della fonte e letture di prova.
struct GoogleHealthSettingsSection: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @AppStorage(AppSettings.googleHealthEnabled) private var enabled: Bool
    @State private var connected = GoogleHealthKeychain.load() != nil
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        Section {
            Button(connected ? "Ricollega Google Health" : "Collega Google Health") {
                Task { await connect() }
            }
            .disabled(busy)
            if connected {
                Toggle("Usa Google Health per sonno e VFC", isOn: $enabled)
                Button("Verifica il collegamento") { Task { await verify() } }
                    .disabled(busy)
                Button("Leggi gli ultimi 14 giorni") { Task { await readSample() } }
                    .disabled(busy)
                Button("Scollega", role: .destructive) {
                    GoogleHealthKeychain.delete()
                    connected = false
                    enabled = false
                    message = "Scollegato."
                }
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        } header: {
            Text("Google Health")
        } footer: {
            Text("Con l'interruttore acceso il sonno delle ultime notti arriva da Google senza aspettare Salute, e la VFC è solo quella notturna del tuo dispositivo: quella diurna dell'Apple Watch non viene più usata. Senza rete o con l'accesso scaduto il sonno torna quello di Salute e la VFC resta ferma all'ultimo valore letto. Finché il progetto Google è in prova, l'accesso scade dopo 7 giorni.")
        }
    }

    private func connect() async {
        busy = true
        defer { busy = false }
        let state = GoogleHealthAuth.randomToken(), verifier = GoogleHealthAuth.randomToken()
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: GoogleHealthAuth.authorizationURL(state: state, verifier: verifier),
                callbackURLScheme: GoogleHealthAuth.redirectScheme)
            let code = try GoogleHealthAuth.code(from: callback, state: state)
            GoogleHealthKeychain.save(try await GoogleHealthAuth.exchange(code: code, verifier: verifier))
            connected = true
            await verify()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            message = "Accesso annullato."
        } catch {
            message = error.localizedDescription
        }
    }

    /// Legge sonno, VFC e FC a riposo da Google e ne mostra un riassunto: i dati dell'app non cambiano.
    private func readSample() async {
        busy = true
        defer { busy = false }
        do {
            async let nightsTask = GoogleHealthClient.sleepNights(days: 14)
            async let hrvTask = GoogleHealthClient.dailyHRV(days: 14)
            async let restingTask = GoogleHealthClient.dailyRestingHR(days: 14)
            let (nights, hrv, resting) = try await (nightsTask, hrvTask, restingTask)
            var lines = ["Sonno: \(nights.count) notti" + (nights.last.map {
                ", l'ultima fino alle \($0.end.formatted(date: .omitted, time: .shortened)) (\($0.asleep.hoursMinutes) di sonno)" } ?? "")]
            lines.append("VFC notturna: \(hrv.count) giorni" + (hrv.last.map { ", ultima \(Int($0.value.rounded())) ms" } ?? ""))
            lines.append("FC a riposo: \(resting.count) giorni" + (resting.last.map { ", ultima \(Int($0.value.rounded())) bpm" } ?? ""))
            message = lines.joined(separator: "\n")
        } catch GoogleHealthAuth.Failure.notConnected {
            connected = false
            message = GoogleHealthAuth.Failure.notConnected.localizedDescription
        } catch {
            message = error.localizedDescription
        }
    }

    private func verify() async {
        busy = true
        defer { busy = false }
        do {
            try await GoogleHealthAuth.checkIdentity()
            message = "Collegato: Google risponde e l'account è collegato a Google Health."
        } catch GoogleHealthAuth.Failure.notConnected {
            connected = false
            message = GoogleHealthAuth.Failure.notConnected.localizedDescription
        } catch {
            message = error.localizedDescription
        }
    }
}
