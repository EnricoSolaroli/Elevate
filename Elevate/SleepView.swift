import SwiftUI
import Charts

struct SleepView: View {
    @Environment(\.health) private var health
    @State private var range: RangeOption = .month
    @State private var nights: [SleepNight] = []
    @State private var selectedIndex: Int?
    @State private var chartDate: Date?

    private var selected: SleepNight? {
        guard !nights.isEmpty else { return nil }
        let i = selectedIndex ?? nights.count - 1
        return nights.indices.contains(i) ? nights[i] : nights.last
    }

    var body: some View {
            ScrollView {
                VStack(spacing: 12) {
                    nightPanel
                    RangePicker(selection: $range)
                    durationPanel
                    schedulePanel
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Sonno")
            .refreshable { await load() }
            .task(id: range) { await load() }
    }

    private func load() async {
        nights = ((try? await health.sleepNights(days: range.rawValue)) ?? []).filter { range.contains($0.date) }
        selectedIndex = nil
    }

    // MARK: Notte singola

    @ViewBuilder private var nightPanel: some View {
        if let night = selected {
            Panel(title: "Notte del \(night.date.formatted(.dateTime.weekday(.wide).day().month()))",
                  subtitle: "Fonte: \(night.source)") {
                HStack {
                    Button { step(-1) } label: { Image(systemName: "chevron.left") }
                        .disabled((selectedIndex ?? nights.count - 1) == 0)
                    Spacer()
                    VStack(spacing: 2) {
                        Text(night.asleep.hoursMinutes)
                            .font(.title.weight(.semibold))
                            .fontDesign(.monospaced)
                        Text("\(night.start.formatted(date: .omitted, time: .shortened)) → \(night.end.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Button { step(1) } label: { Image(systemName: "chevron.right") }
                        .disabled(selectedIndex == nil || selectedIndex == nights.count - 1)
                }
                .buttonStyle(.bordered)

                Hypnogram(night: night)
                StageLegend(night: night)
            }
        } else {
            Panel(title: "Ultima notte") { EmptyState(text: "Nessun dato sul sonno") }
        }
    }

    private func step(_ delta: Int) {
        let current = selectedIndex ?? nights.count - 1
        selectedIndex = min(max(current + delta, 0), nights.count - 1)
    }

    // MARK: Durata

    private var durationPanel: some View {
        let mean = nights.map { $0.asleep }.mean
        return Panel(title: "Durata per notte",
                     subtitle: mean.map { "Media \($0.hoursMinutes)" }) {
            if nights.isEmpty {
                EmptyState()
            } else {
                Chart {
                    ForEach(nights) { night in
                        ForEach(night.stageTotals.filter { $0.stage.isAsleep }) { item in
                            BarMark(
                                x: .value("Notte", night.date, unit: .day),
                                y: .value("Ore", item.duration / 3600)
                            )
                            .foregroundStyle(by: .value("Fase", item.stage.label))
                        }
                    }
                    if let mean {
                        RuleMark(y: .value("Media", mean / 3600))
                            .foregroundStyle(Theme.textSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartForegroundStyleScale(
                    domain: SleepStage.allCases.filter(\.isAsleep).map(\.label),
                    range: SleepStage.allCases.filter(\.isAsleep).map(\.color)
                )
                .chartYAxisLabel("ore")
                .chartXSelection(value: $chartDate)
                .onChange(of: chartDate) { _, date in
                    guard let date,
                          let i = nights.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) else { return }
                    selectedIndex = i
                }
                .frame(height: 220)
                Text("Tocca una barra per vedere le fasi di quella notte qui sopra.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)

                HStack {
                    averageStat("Profondo", .deep)
                    averageStat("REM", .rem)
                    averageStat("Leggero", .core)
                    averageStat("Sveglio", .awake)
                }
            }
        }
    }

    private func averageStat(_ label: String, _ stage: SleepStage) -> some View {
        let values = nights.filter(\.hasStages).map { $0.total(stage) }
        return VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text(values.mean.map { $0.hoursMinutes } ?? "—")
                .font(.footnote.weight(.semibold))
                .fontDesign(.monospaced)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Regolarità

    private var schedulePanel: some View {
        let beds = nights.map { $0.minutesFromEvening($0.start) }
        let wakes = nights.map { $0.minutesFromEvening($0.end) }
        return Panel(title: "Orari",
                     subtitle: "Ogni barra va da quando ti addormenti a quando ti svegli") {
            if nights.isEmpty {
                EmptyState()
            } else {
                Chart(nights) { night in
                    BarMark(
                        x: .value("Notte", night.date, unit: .day),
                        yStart: .value("Inizio", night.minutesFromEvening(night.start)),
                        yEnd: .value("Fine", night.minutesFromEvening(night.end))
                    )
                    .foregroundStyle(Theme.sleep.gradient)
                    .cornerRadius(4)
                }
                .chartYScale(domain: .automatic(includesZero: false, reversed: true))
                .chartYAxis {
                    AxisMarks(values: .stride(by: 120)) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let m = value.as(Double.self) {
                                Text(clockLabel(fromEveningMinutes: m))
                            }
                        }
                    }
                }
                .frame(height: 220)

                HStack {
                    scheduleStat("A letto (media)", beds.mean.map { clockLabel(fromEveningMinutes: $0) })
                    scheduleStat("Sveglia (media)", wakes.mean.map { clockLabel(fromEveningMinutes: $0) })
                    scheduleStat("Regolarità", beds.stdDev.map { "±\(Int($0.rounded())) min" })
                }
            }
        }
    }

    private func scheduleStat(_ label: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text(value ?? "—").font(.footnote.weight(.semibold)).fontDesign(.monospaced)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Le fasi del sonno nel corso della notte.
struct Hypnogram: View {
    let night: SleepNight

    var body: some View {
        Chart(night.segments) { segment in
            RectangleMark(
                xStart: .value("Inizio", segment.start),
                xEnd: .value("Fine", segment.end),
                y: .value("Fase", segment.stage.label)
            )
            .foregroundStyle(segment.stage.color)
        }
        .chartYScale(domain: night.stagesPresent.map(\.label))
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 2)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .frame(height: CGFloat(40 + 30 * night.stagesPresent.count))
    }
}

/// Barra proporzionale + durata di ogni fase.
struct StageLegend: View {
    let night: SleepNight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(night.stageTotals) { item in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(item.stage.color)
                            .frame(width: max(2, geo.size.width * item.fraction - 2))
                    }
                }
            }
            .frame(height: 10)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                ForEach(night.stageTotals) { item in
                    HStack(spacing: 6) {
                        Circle().fill(item.stage.color).frame(width: 8, height: 8)
                        Text(item.stage.label).font(.caption)
                        Spacer()
                        Text("\(item.duration.hoursMinutes) · \(Int((item.fraction * 100).rounded()))%")
                            .font(.caption.monospaced())
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }
}

// Le Preview usano MockHealth, che esiste solo in Debug: anche loro restano fuori dalla build Release.
#if DEBUG
#Preview("Con dati") {
    NavigationStack { SleepView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { SleepView() }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
