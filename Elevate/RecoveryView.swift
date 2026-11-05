import SwiftUI
import Charts

/// Niente punteggio misterioso: per ogni segnale vedi il valore di oggi rispetto al tuo normale.
struct RecoveryView: View {
    @Environment(\.health) private var health
    @State private var range: RangeOption = .month
    @State private var resting: [DailyValue] = []
    @State private var hrv: [DailyValue] = []
    @State private var respiration: [DailyValue] = []
    @State private var oxygen: [DailyValue] = []
    @State private var temperature: (Metric, [DailyValue]) = (.wristTemp, [])

    var body: some View {
            ScrollView {
                VStack(spacing: 12) {
                    Panel(title: "Segnali di oggi", subtitle: "Rispetto alla tua media del periodo. \"Fuori dal solito\" = oltre una deviazione standard") {
                        SignalRow(metric: .restingHR, values: resting)
                        Divider()
                        SignalRow(metric: .hrv, values: hrv)
                        Divider()
                        SignalRow(metric: .respiratoryRate, values: respiration)
                        Divider()
                        SignalRow(metric: temperature.0, values: temperature.1)
                        Divider()
                        SignalRow(metric: .oxygen, values: oxygen)
                    }

                    RangePicker(selection: $range)

                    Panel(title: temperature.0.title, subtitle: "Scostamento dalla tua media, notte per notte") {
                        if temperature.1.isEmpty { EmptyState() } else {
                            DeviationChart(metric: temperature.0, values: temperature.1)
                        }
                    }

                    Panel(title: "Frequenza respiratoria") {
                        if respiration.isEmpty { EmptyState() } else {
                            TrendChart(metric: .respiratoryRate, values: respiration, height: 160)
                            StatsRow(metric: .respiratoryRate, values: respiration)
                        }
                    }

                    Panel(title: "Ossigeno nel sangue (SpO₂)") {
                        if oxygen.isEmpty { EmptyState() } else {
                            TrendChart(metric: .oxygen, values: oxygen, height: 160)
                            StatsRow(metric: .oxygen, values: oxygen)
                        }
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Recupero")
            .refreshable { await load() }
            .task(id: range) { await load() }
    }

    private func load() async {
        let s = health
        let days = range.rawValue
        async let r = s.daily(.restingHR, days: days)
        async let h = s.daily(.hrv, days: days)
        async let resp = s.daily(.respiratoryRate, days: days)
        async let o = s.daily(.oxygen, days: days)
        async let t = s.temperature(days: days)
        resting = ((try? await r) ?? []).filter { range.contains($0.date) }
        hrv = ((try? await h) ?? []).filter { range.contains($0.date) }
        respiration = ((try? await resp) ?? []).filter { range.contains($0.date) }
        oxygen = ((try? await o) ?? []).filter { range.contains($0.date) }
        let temp = (try? await t) ?? (.wristTemp, [])
        temperature = (temp.0, temp.1.filter { range.contains($0.date) })
    }
}

struct SignalRow: View {
    let metric: Metric
    let values: [DailyValue]

    var body: some View {
        let baseline = Baseline(values)
        HStack(spacing: 10) {
            Image(systemName: metric.icon)
                .foregroundStyle(metric.color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(metric.title).font(.subheadline)
                if let baseline {
                    Text("media \(metric.format(baseline.mean))")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if let baseline {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(metric.showsDeviation ? metric.formatDelta(baseline.delta) : metric.format(baseline.latest.value))
                        .font(.subheadline.weight(.semibold).monospaced())
                    status(baseline)
                }
            } else {
                Text("pochi dati")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    @ViewBuilder private func status(_ b: Baseline) -> some View {
        let z = b.zScore ?? 0
        if abs(z) < 1 {
            Text("nella norma").font(.caption2).foregroundStyle(Theme.textSecondary)
        } else {
            let good: Bool? = metric.higherIsBetter.map { $0 == (z > 0) }
            Text(z > 0 ? "sopra il solito" : "sotto il solito")
                .font(.caption2.weight(.semibold))
                .foregroundStyle((good ?? false) ? Theme.good : Theme.warning)
        }
    }
}

/// Barre sopra/sotto lo zero rispetto alla media del periodo.
struct DeviationChart: View {
    let metric: Metric
    let values: [DailyValue]

    var body: some View {
        let mean = values.map(\.value).mean ?? 0
        Chart {
            ForEach(values) { v in
                let d = v.value - mean
                BarMark(x: .value("Giorno", v.date, unit: .day), y: .value("Scostamento", d))
                    .foregroundStyle(d >= 0 ? Theme.azure : Theme.blueLight)
            }
            RuleMark(y: .value("Media", 0.0))
                .foregroundStyle(Theme.textSecondary)
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let d = value.as(Double.self) {
                        Text(String(format: "%+.1f°", d))
                    }
                }
            }
        }
        .frame(height: 180)
    }
}

#if DEBUG
#Preview("Con dati") {
    NavigationStack { RecoveryView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { RecoveryView() }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
