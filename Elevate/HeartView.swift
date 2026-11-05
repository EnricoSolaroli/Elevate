import SwiftUI
import Charts

struct HeartView: View {
    @Environment(\.health) private var health
    @State private var range: RangeOption = .month
    @State private var day = Date.now
    @State private var intraday: [IntradayPoint] = []
    @State private var resting: [DailyValue] = []
    @State private var hrv: [DailyValue] = []

    var body: some View {
            ScrollView {
                VStack(spacing: 12) {
                    Panel(title: "Frequenza nel giorno", subtitle: "Linea = media ogni 10 minuti, fascia = minimo e massimo") {
                        DayStepper(day: $day)
                        if intraday.isEmpty {
                            EmptyState()
                        } else {
                            IntradayChart(points: intraday)
                            HStack {
                                dayStat("Minima", intraday.map(\.low).min())
                                dayStat("Media", intraday.map(\.avg).mean)
                                dayStat("Massima", intraday.map(\.high).max())
                            }
                        }
                    }

                    RangePicker(selection: $range)

                    Panel(title: "FC a riposo", subtitle: "Di solito più bassa = più recuperato") {
                        if resting.isEmpty { EmptyState() } else {
                            TrendChart(metric: .restingHR, values: resting)
                            StatsRow(metric: .restingHR, values: resting)
                        }
                    }

                    Panel(title: "Variabilità cardiaca (HRV)", subtitle: "Di solito più alta = più recuperato. Conta il tuo andamento, non il numero assoluto") {
                        if hrv.isEmpty { EmptyState() } else {
                            TrendChart(metric: .hrv, values: hrv)
                            StatsRow(metric: .hrv, values: hrv)
                        }
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Cuore")
            .refreshable { await loadDay(); await loadTrends() }
            .task(id: day) { await loadDay() }
            .task(id: range) { await loadTrends() }
    }

    private func loadDay() async {
        intraday = (try? await health.intradayHeartRate(on: day, minutes: 10)) ?? []
    }

    private func loadTrends() async {
        let s = health
        async let r = s.daily(.restingHR, days: range.rawValue)
        async let h = s.daily(.hrv, days: range.rawValue)
        resting = ((try? await r) ?? []).filter { range.contains($0.date) }
        hrv = ((try? await h) ?? []).filter { range.contains($0.date) }
    }

    private func dayStat(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text(value.map { Metric.heartRate.format($0) } ?? "—")
                .font(.footnote.weight(.semibold))
                .fontDesign(.monospaced)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct IntradayChart: View {
    let points: [IntradayPoint]
    @State private var selected: Date?

    private var picked: IntradayPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        Chart {
            if let picked {
                RuleMark(x: .value("Ora", picked.date))
                    .foregroundStyle(.white.opacity(0.35))
                    .annotation(position: .top, spacing: 4,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text("\(Int(picked.avg.rounded())) bpm").font(.caption.weight(.bold)).fontDesign(.monospaced)
                            Text("\(picked.date.formatted(date: .omitted, time: .shortened)) · \(Int(picked.low))–\(Int(picked.high))")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
            ForEach(points) { p in
            AreaMark(
                x: .value("Ora", p.date),
                yStart: .value("Min", p.low),
                yEnd: .value("Max", p.high)
            )
            .foregroundStyle(Theme.blueLight.opacity(0.18))
            .interpolationMethod(.monotone)

            LineMark(x: .value("Ora", p.date), y: .value("bpm", p.avg))
                .foregroundStyle(Theme.blueLight)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
            }
        }
        .chartXSelection(value: $selected)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .chartYAxisLabel("bpm")
        .frame(height: 200)
    }
}

#if DEBUG
#Preview("Con dati") {
    NavigationStack { HeartView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { HeartView() }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
