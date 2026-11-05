import SwiftUI

/// Schede dell'app, per poter saltare da una all'altra (es. dalla Home alla Nutrizione).
enum AppTab: Hashable {
    case home, nutrition, fitness, biology
}

private struct SelectTabKey: EnvironmentKey {
    static let defaultValue: (AppTab) -> Void = { _ in }
}

extension EnvironmentValues {
    var selectTab: (AppTab) -> Void {
        get { self[SelectTabKey.self] }
        set { self[SelectTabKey.self] = newValue }
    }
}

/// Dettaglio di una metrica: grafico interattivo, statistiche e valori giorno per giorno.
struct MetricDetailView: View {
    @Environment(\.health) private var health
    let metric: Metric
    var initialRange: RangeOption = .month

    @State private var range: RangeOption = .month
    @State private var values: [DailyValue] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                RangePicker(selection: $range)
                Panel(title: metric.title, subtitle: explanation) {
                    if values.isEmpty {
                        EmptyState(text: loaded ? "Nessun dato nel periodo" : "Caricamento…")
                    } else {
                        if metric.showsDeviation {
                            DeviationChart(metric: metric, values: values)
                        } else {
                            TrendChart(metric: metric, values: values, height: 240)
                        }
                        StatsRow(metric: metric, values: values)
                        Text("Tocca il grafico per leggere i singoli giorni.")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                if let b = Baseline(values) {
                    Panel(title: "Oggi rispetto al tuo normale") {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ultimo valore").font(.caption).foregroundStyle(Theme.textSecondary)
                                Text(metric.format(b.latest.value)).font(.title3.weight(.semibold)).fontDesign(.monospaced)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Media del periodo").font(.caption).foregroundStyle(Theme.textSecondary)
                                Text(metric.format(b.mean)).font(.title3.weight(.semibold)).fontDesign(.monospaced)
                            }
                        }
                        DeltaLabel(metric: metric, baseline: b)
                    }
                }
                if !values.isEmpty {
                    Panel(title: "Giorno per giorno") {
                        ForEach(values.reversed()) { v in
                            HStack {
                                Text(v.date.formatted(.dateTime.weekday(.abbreviated).day().month()))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text(metric.format(v.value)).fontDesign(.monospaced)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if !loaded { range = initialRange } }
        .task(id: range) {
            values = ((try? await health.daily(metric, days: range.rawValue)) ?? []).filter { range.contains($0.date) }
            loaded = true
        }
    }

    private var explanation: String {
        switch metric {
        case .restingHR: return "Frequenza cardiaca a riposo. Più bassa del solito di solito indica buon recupero."
        case .hrv: return "Variabilità della frequenza cardiaca. Conta l'andamento rispetto a te stesso."
        case .respiratoryRate: return "Respiri al minuto durante il sonno. Aumenti improvvisi possono indicare stress o malanni."
        case .oxygen: return "Saturazione dell'ossigeno nel sangue."
        case .wristTemp, .bodyTemp: return "Scostamento dalla tua temperatura media, notte per notte."
        case .steps: return "Passi totali al giorno."
        case .activeEnergy: return "Calorie bruciate con il movimento."
        case .bodyMass: return "Peso registrato in Salute."
        case .bodyFat: return "Percentuale di grasso corporeo."
        case .leanMass: return "Massa magra."
        case .vo2Max: return "Stima della capacità aerobica (ml/kg/min)."
        default: return ""
        }
    }
}

#if DEBUG
#Preview("Con dati") {
    NavigationStack { MetricDetailView(metric: .hrv) }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { MetricDetailView(metric: .hrv) }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
