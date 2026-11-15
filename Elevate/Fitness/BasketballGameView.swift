import SwiftUI
import HealthKit

/// Partita di basket giocata senza Fitbit: stima le calorie e la salva in Salute come allenamento "Basket".
struct BasketballGameView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.health) private var health

    @AppStorage(AppSettings.basketWarmup) private var warmup: Double
    @AppStorage(AppSettings.basketRealMinutes) private var realMinutes: Double
    @AppStorage(AppSettings.basketEffectiveMinutes) private var effectiveMinutes: Double
    @AppStorage(AppSettings.basketPlayedPercent) private var playedPercent: Double

    @State private var start = Calendar.current.date(byAdding: .hour, value: -2, to: .now) ?? .now
    @State private var weight: Double = BasketballGameView.assumedWeight
    /// Falso finché Salute non dà un peso: allora si usa quello presunto e il testo lo dice.
    @State private var weightFromHealth = false
    @State private var saving = false
    @State private var error: String?

    /// Peso usato se Salute non ne ha uno negli ultimi 30 giorni.
    static let assumedWeight = 80.0

    // MET (Compendium of Physical Activities): riscaldamento 6, basket in partita 8, panchina 1,5
    private let metWarmup = 6.0, metGame = 8.0, metBench = 1.5

    /// Minuti reali passati in campo: la quota dei minuti effettivi giocati, riportata sul tempo reale.
    private var onCourt: Double { realMinutes * playedPercent / 100 }
    private var bench: Double { max(realMinutes - onCourt, 0) }
    private var playedEffective: Double { effectiveMinutes * playedPercent / 100 }

    /// Calorie attive = (MET − 1) × peso × ore (si toglie il metabolismo a riposo).
    private func kcal(_ met: Double, _ minutes: Double) -> Double { (met - 1) * weight * minutes / 60 }
    private var warmupKcal: Double { kcal(metWarmup, warmup) }
    private var gameKcal: Double { kcal(metGame, onCourt) }
    private var benchKcal: Double { kcal(metBench, bench) }
    private var total: Double { warmupKcal + gameKcal + benchKcal }

    private var weightText: String {
        let kg = String(format: "%.1f", weight).replacingOccurrences(of: ".", with: ",")
        return weightFromHealth
            ? "il tuo peso da Salute (\(kg) kg)"
            : "un peso presunto di \(kg) kg, perché Salute non ha il tuo peso degli ultimi 30 giorni: aggiungilo in Salute per una stima giusta"
    }

    private var end: Date { start.addingTimeInterval((warmup + realMinutes) * 60) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Inizio riscaldamento", selection: $start, in: ...Date.now)
                    LabeledContent("Fine", value: end.formatted(date: .omitted, time: .shortened))
                } header: { Text("Quando") }

                Section {
                    Stepper("Riscaldamento: \(Int(warmup)) min", value: $warmup, in: 0...60, step: 5)
                    Stepper("Durata reale partita: \(Int(realMinutes)) min", value: $realMinutes, in: 30...150, step: 5)
                    Stepper("Minuti effettivi: \(Int(effectiveMinutes))", value: $effectiveMinutes, in: 20...48, step: 4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Hai giocato il \(Int(playedPercent))% · circa \(Int(playedEffective.rounded())) min effettivi")
                        Slider(value: $playedPercent, in: 0...100, step: 5)
                    }
                } header: {
                    Text("Partita")
                } footer: {
                    Text("I valori restano salvati per la prossima partita.")
                }

                Section {
                    row("Riscaldamento", "\(Int(warmup)) min", warmupKcal)
                    row("In campo", "\(Int(onCourt.rounded())) min reali", gameKcal)
                    row("In panchina", "\(Int(bench.rounded())) min", benchKcal)
                    HStack {
                        Text("Totale calorie attive").fontWeight(.semibold)
                        Spacer()
                        Text("\(Int(total.rounded())) kcal").fontWeight(.semibold).fontDesign(.monospaced)
                    }
                } header: {
                    Text("Stima")
                } footer: {
                    Text("Calcolo con i MET standard (riscaldamento 6, basket in partita 8, panchina 1,5) e \(weightText). Nello sforzo il riscaldamento conta come zona 2 e i minuti in campo come zona 4.")
                }

                if let error {
                    Text(error).foregroundStyle(Theme.coral).font(.caption)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Partita di basket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Salvo…" : "Salva") { Task { await save() } }
                        .disabled(saving || end > .now)
                }
            }
            .task {
                if let w = try? await health.daily(.bodyMass, days: 30).last?.value { weight = w; weightFromHealth = true }
            }
        }
    }

    private func row(_ title: String, _ detail: String, _ value: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Text("\(Int(value.rounded())) kcal").fontDesign(.monospaced).foregroundStyle(Theme.textSecondary)
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await health.saveManualWorkout(
                .basketball, start: start, end: end, activeKcal: total,
                metadata: [HealthService.warmupMinutesKey: warmup,
                           HealthService.playedMinutesKey: onCourt])
            await ScoreHistory.shared.load()
            dismiss()
        } catch {
            self.error = "Non sono riuscito a salvare in Salute: controlla che Elevate possa scrivere \"Allenamenti\" ed \"Energia attiva\" (Salute → Profilo → App → Elevate)."
        }
    }
}

#if DEBUG
// Con MockHealth il salvataggio non scrive nulla in Salute.
#Preview {
    BasketballGameView()
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}
#endif
