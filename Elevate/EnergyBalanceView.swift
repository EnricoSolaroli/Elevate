import SwiftUI
import HealthKit
import Charts

/// Calorie assunte (da Salute: Elevate e le altre app di nutrizione) contro calorie bruciate (attive, oppure attive + a riposo).
struct EnergyBalanceView: View {
    @Environment(\.health) private var health
    @State private var range: RangeOption = .month
    @AppStorage(AppSettings.energyBalanceTotal) private var useTotal: Bool
    @State private var eaten: [DailyValue] = []
    @State private var active: [DailyValue] = []
    @State private var basal: [DailyValue] = []
    @State private var selected: Date?
    @State private var loaded = false

    struct Day: Identifiable {
        let date: Date
        let eaten: Double
        let burned: Double
        var balance: Double { eaten - burned }
        var id: Date { date }
    }

    /// Solo i giorni in cui hai registrato del cibo (gli altri falserebbero il bilancio).
    private var days: [Day] {
        let cal = Calendar.current
        func map(_ v: [DailyValue]) -> [Date: Double] {
            Dictionary(v.map { (cal.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: +)
        }
        let a = map(active), b = map(basal)
        return eaten.filter { $0.value > 0 }.map { e in
            let d = cal.startOfDay(for: e.date)
            let burned = (a[d] ?? 0) + (useTotal ? (b[d] ?? 0) : 0)
            return Day(date: d, eaten: e.value, burned: burned)
        }
    }

    private var picked: Day? {
        guard let selected else { return nil }
        return days.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    private let eatenColor = Color(hex: 0x4D7BFF)
    private let burnedColor = Color(hex: 0xFF9F43)

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                RangePicker(selection: $range)
                Picker("Calorie bruciate", selection: $useTotal) {
                    Text("Solo attive").tag(false)
                    Text("Totali (attive + a riposo)").tag(true)
                }
                .pickerStyle(.segmented)

                let list = days
                if list.isEmpty {
                    Panel(title: "Assunte e bruciate") {
                        EmptyState(text: loaded ? "Nessun pasto registrato nel periodo" : "Caricamento…")
                    }
                } else {
                    summary(list)
                    Panel(title: "Assunte e bruciate", subtitle: "Tocca il grafico per i valori del giorno") {
                        comparisonChart(list)
                        legend
                    }
                    Panel(title: "Bilancio giornaliero",
                          subtitle: "Assunte − bruciate. Verde = deficit, rosso = surplus") {
                        balanceChart(list)
                    }
                }
                Text(useTotal
                     ? "Totali = calorie attive + calorie a riposo (metabolismo basale) stimate dai tuoi dispositivi. È il confronto giusto per capire se sei in deficit."
                     : "Solo attive = le calorie del movimento e degli allenamenti, senza il metabolismo basale: per questo le assunte sono quasi sempre più alte.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Bilancio energetico")
        .refreshable { await load() }
        .task(id: range) { await load() }
    }

    // MARK: Riepilogo

    private func summary(_ list: [Day]) -> some View {
        let avgEaten = list.map(\.eaten).mean ?? 0
        let avgBurned = list.map(\.burned).mean ?? 0
        let total = list.reduce(0) { $0 + $1.balance }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                stat("\(Int(avgEaten).formatted())", "assunte / giorno", eatenColor)
                stat("\(Int(avgBurned).formatted())", useTotal ? "bruciate / giorno" : "attive / giorno", burnedColor)
                stat(signed(avgEaten - avgBurned), "bilancio / giorno", (avgEaten - avgBurned) <= 0 ? Theme.good : Color(hex: 0xFF6B6B))
            }
            Divider().overlay(Theme.separator)
            HStack {
                Text("Su \(list.count) giorni con pasti registrati: \(signed(total)) kcal")
                    .font(.subheadline)
                Spacer()
            }
            if useTotal {
                Text("≈ \(String(format: "%+.1f", total / 7700).replacingOccurrences(of: ".", with: ",")) kg di grasso (stima: 7.700 kcal ≈ 1 kg)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .card()
    }

    private func stat(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).monospacedDigit().foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func signed(_ v: Double) -> String {
        let n = Int(v.rounded())
        return (n > 0 ? "+" : "") + n.formatted()
    }

    // MARK: Grafici

    private func comparisonChart(_ list: [Day]) -> some View {
        let dense = list.count > 45
        return Chart {
            ForEach(list) { d in
                if dense {
                    LineMark(x: .value("Giorno", d.date, unit: .day), y: .value("kcal", d.eaten), series: .value("Tipo", "Assunte"))
                        .foregroundStyle(eatenColor)
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Giorno", d.date, unit: .day), y: .value("kcal", d.burned), series: .value("Tipo", "Bruciate"))
                        .foregroundStyle(burnedColor)
                        .interpolationMethod(.monotone)
                } else {
                    BarMark(x: .value("Giorno", d.date, unit: .day), y: .value("kcal", d.eaten))
                        .foregroundStyle(eatenColor)
                        .position(by: .value("Tipo", "Assunte"))
                    BarMark(x: .value("Giorno", d.date, unit: .day), y: .value("kcal", d.burned))
                        .foregroundStyle(burnedColor)
                        .position(by: .value("Tipo", "Bruciate"))
                }
            }
            if let p = picked {
                RuleMark(x: .value("Giorno", p.date, unit: .day))
                    .foregroundStyle(.white.opacity(0.35))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.date.formatted(.dateTime.weekday(.abbreviated).day().month())).font(.caption2.weight(.bold))
                            Text("Assunte \(Int(p.eaten)) · Bruciate \(Int(p.burned))").font(.caption2).monospacedDigit()
                            Text("Bilancio \(signed(p.balance)) kcal").font(.caption2.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(p.balance <= 0 ? Theme.good : Color(hex: 0xFF6B6B))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $selected)
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 220)
    }

    private var legend: some View {
        HStack(spacing: 16) {
            Label { Text("Assunte").font(.caption) } icon: { Circle().fill(eatenColor).frame(width: 8, height: 8) }
            Label { Text(useTotal ? "Bruciate totali" : "Attive").font(.caption) } icon: { Circle().fill(burnedColor).frame(width: 8, height: 8) }
            Spacer()
        }
        .foregroundStyle(Theme.textSecondary)
    }

    private func balanceChart(_ list: [Day]) -> some View {
        Chart {
            RuleMark(y: .value("Zero", 0)).foregroundStyle(.white.opacity(0.25))
            ForEach(list) { d in
                BarMark(x: .value("Giorno", d.date, unit: .day), y: .value("kcal", d.balance))
                    .foregroundStyle(d.balance <= 0 ? Theme.good : Color(hex: 0xFF6B6B))
            }
        }
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 180)
    }

    // MARK: Dati

    private func load() async {
        let s = health
        let n = range.rawValue
        async let e = s.dailySum(.dietaryEnergyConsumed, unit: .kilocalorie(), days: n)
        async let a = s.daily(.activeEnergy, days: n)
        async let b = s.dailySum(.basalEnergyBurned, unit: .kilocalorie(), days: n)
        eaten = (await e).filter { range.contains($0.date) }
        active = ((try? await a) ?? []).filter { range.contains($0.date) }
        basal = (await b).filter { range.contains($0.date) }
        loaded = true
    }
}

#if DEBUG
#Preview("Con dati") {
    NavigationStack { EnergyBalanceView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { EnergyBalanceView() }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
