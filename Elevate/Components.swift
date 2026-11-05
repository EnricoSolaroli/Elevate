import SwiftUI
import Charts

/// Periodo da analizzare: ultimi N giorni, tutto lo storico o date scelte da te.
struct RangeOption: Hashable {
    enum Kind: Hashable { case last(Int), all, custom }

    var kind: Kind
    /// Primo e ultimo giorno inclusi (inizio giornata).
    var start: Date
    var end: Date

    private static var cal: Calendar { Calendar.current }
    private static var today: Date { cal.startOfDay(for: .now) }
    /// Inizio dei dati di Salute (iPhone/Watch prima di questa data non ne registrano).
    static let historyStart = Calendar.current.date(from: DateComponents(year: 2014, month: 9, day: 1))!

    static func last(_ days: Int) -> RangeOption {
        let n = max(days, 1)
        return RangeOption(kind: .last(n), start: cal.date(byAdding: .day, value: -(n - 1), to: today)!, end: today)
    }

    static var week: RangeOption { last(7) }
    static var month: RangeOption { last(30) }
    static var quarter: RangeOption { last(90) }
    static var all: RangeOption { RangeOption(kind: .all, start: historyStart, end: today) }

    static func custom(from: Date, to: Date) -> RangeOption {
        let a = cal.startOfDay(for: min(from, to)), b = cal.startOfDay(for: max(from, to))
        return RangeOption(kind: .custom, start: a, end: min(b, today))
    }

    /// Giorni da chiedere a Salute, contando all'indietro da oggi (poi si filtra con `contains`).
    var rawValue: Int {
        (Self.cal.dateComponents([.day], from: start, to: Self.today).day ?? 0) + 1
    }

    /// Numero di giorni del periodo.
    var length: Int {
        (Self.cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1
    }

    func contains(_ date: Date) -> Bool {
        let next = Self.cal.date(byAdding: .day, value: 1, to: end)!
        return date >= start && date < next
    }

    var label: String {
        switch kind {
        case .last(let n): return n == 1 ? "Oggi" : "Ultimi \(n) giorni"
        case .all: return "Tutto lo storico"
        case .custom:
            let sameYear = Self.cal.component(.year, from: start) == Self.cal.component(.year, from: end)
            let a = start.formatted(sameYear ? .dateTime.day().month(.abbreviated) : .dateTime.day().month(.abbreviated).year())
            let b = end.formatted(.dateTime.day().month(.abbreviated).year())
            return "\(a) – \(b)"
        }
    }
}

/// Bottone del periodo: apre la scelta (rapida, rotella dei giorni o date personalizzate).
struct RangePicker: View {
    @Binding var selection: RangeOption
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                Text(selection.label).fontWeight(.semibold)
                Spacer()
                Text("Cambia").font(.subheadline).foregroundStyle(Theme.textSecondary)
                Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(Theme.textSecondary)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .panelBackground(radius: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Periodo: \(selection.label). Tocca per cambiarlo")
        .sheet(isPresented: $open) {
            RangeSheet(selection: $selection)
                .presentationDetents([.medium, .large])
        }
    }
}

struct RangeSheet: View {
    @Binding var selection: RangeOption
    @Environment(\.dismiss) private var dismiss

    @State private var days = 30
    @State private var from = Calendar.current.date(byAdding: .day, value: -29, to: .now)!
    @State private var to = Date.now

    private let quick: [(String, RangeOption)] = [
        ("7 giorni", .last(7)), ("30 giorni", .last(30)), ("90 giorni", .last(90)),
        ("6 mesi", .last(182)), ("1 anno", .last(365)), ("Tutto", .all)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Rapido") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                        ForEach(quick.indices, id: \.self) { i in
                            let item = quick[i]
                            Button {
                                selection = item.1
                                dismiss()
                            } label: {
                                Text(item.0)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(selection.kind == item.1.kind ? Theme.accent : Theme.cardRaised,
                                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Picker("Giorni", selection: $days) {
                        ForEach(1...730, id: \.self) { n in
                            Text(n == 1 ? "1 giorno" : "\(n) giorni").tag(n)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 120)
                    Button("Usa gli ultimi \(days) giorni") {
                        selection = .last(days)
                        dismiss()
                    }
                } header: {
                    Text("Ultimi giorni")
                }

                Section {
                    DatePicker("Dal", selection: $from, in: RangeOption.historyStart...Date.now, displayedComponents: .date)
                    DatePicker("Al", selection: $to, in: from...Date.now, displayedComponents: .date)
                    Button("Applica questo periodo") {
                        selection = .custom(from: from, to: to)
                        dismiss()
                    }
                } header: {
                    Text("Periodo personalizzato")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Periodo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            .onAppear {
                if case .last(let n) = selection.kind { days = min(n, 730) }
                from = selection.start
                to = selection.end
            }
        }
    }
}

/// Riquadro con titolo: il mattone di tutte le schermate.
struct Panel<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .textCase(.uppercase)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(Theme.textSecondary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            content
        }
        .panel()
    }
}

struct EmptyState: View {
    var text = "Nessun dato nel periodo"

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 80)
    }
}

struct DeltaLabel: View {
    let metric: Metric
    let baseline: Baseline

    var body: some View {
        let d = baseline.delta
        let flat = abs(d) < metric.negligible
        HStack(spacing: 3) {
            Image(systemName: flat ? "arrow.right" : (d > 0 ? "arrow.up.right" : "arrow.down.right"))
            Text(flat ? "in linea con la media" : "\(metric.formatDelta(d)) vs media")
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(color(for: d, flat: flat))
    }

    private func color(for d: Double, flat: Bool) -> Color {
        guard let better = metric.higherIsBetter, !flat else { return .secondary }
        return (d > 0) == better ? Theme.good : Theme.warning
    }
}

struct Sparkline: View {
    let values: [DailyValue]
    var color: Color = Theme.blueLight

    var body: some View {
        Chart(values) { v in
            LineMark(x: .value("Giorno", v.date), y: .value("Valore", v.value))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: false))
        .frame(minHeight: 16, idealHeight: 34, maxHeight: 34)
    }
}

/// Riquadro compatto per la schermata Oggi.
struct MetricCard: View {
    let metric: Metric
    let values: [DailyValue]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(metric.title, systemImage: metric.icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(metric.color)

            if let last = values.last {
                let baseline = Baseline(values)
                if metric.showsDeviation {
                    Text(baseline.map { metric.formatDelta($0.delta) } ?? metric.format(last.value))
                        .font(.title3.weight(.semibold))
                        .fontDesign(.monospaced)
                    Text("rispetto alla tua media")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text(metric.format(last.value))
                        .font(.title3.weight(.semibold))
                        .fontDesign(.monospaced)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let baseline {
                        DeltaLabel(metric: metric, baseline: baseline)
                    }
                }
                if !Calendar.current.isDateInToday(last.date) {
                    Text("ultimo dato: \(last.date.formatted(.dateTime.day().month()))")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
                Sparkline(values: Array(values.suffix(14)), color: metric.color)
            } else {
                Text("—").font(.title3.weight(.semibold))
                Text("Nessun dato").font(.caption2).foregroundStyle(Theme.textSecondary)
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .panel(padding: 0, radius: 12)
    }
}

/// Grafico dell'andamento: barre per i totali, linea per le medie. Linea tratteggiata = media del periodo.
struct TrendChart: View {
    let metric: Metric
    let values: [DailyValue]
    var goal: Double? = nil
    var height: CGFloat = 200

    @State private var selected: Date?

    private var picked: DailyValue? {
        guard let selected else { return nil }
        return values.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        let rawMean = values.map(\.value).mean
        let dense = values.count > 40
        Chart {
            if let picked {
                RuleMark(x: .value("Giorno", picked.date, unit: .day))
                    .foregroundStyle(.white.opacity(0.35))
                    .annotation(position: .top, spacing: 4,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text(metric.format(picked.value)).font(.caption.weight(.bold)).fontDesign(.monospaced)
                            Text(picked.date.formatted(.dateTime.weekday(.abbreviated).day().month()))
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
            ForEach(values) { v in
                if metric.isCumulative {
                    BarMark(
                        x: .value("Giorno", v.date, unit: .day),
                        y: .value(metric.title, metric.plotted(v.value))
                    )
                    .foregroundStyle(metric.color.gradient)
                } else {
                    LineMark(
                        x: .value("Giorno", v.date, unit: .day),
                        y: .value(metric.title, metric.plotted(v.value))
                    )
                    .foregroundStyle(metric.color)
                    PointMark(
                        x: .value("Giorno", v.date, unit: .day),
                        y: .value(metric.title, metric.plotted(v.value))
                    )
                    .foregroundStyle(metric.color)
                    .symbolSize(dense ? 10 : 28)
                }
            }
            if let rawMean {
                RuleMark(y: .value("Media", metric.plotted(rawMean)))
                    .foregroundStyle(Theme.textSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("media \(metric.format(rawMean))")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
            }
            if let goal {
                RuleMark(y: .value("Obiettivo", goal))
                    .foregroundStyle(Theme.brand)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("obiettivo")
                            .font(.caption2)
                            .foregroundStyle(Theme.brand)
                    }
            }
        }
        .chartYScale(domain: .automatic(includesZero: metric.isCumulative))
        .chartXSelection(value: $selected)
        .frame(height: height)
    }
}

/// Riga di numeri sotto i grafici: media, minimo, massimo, variabilità.
struct StatsRow: View {
    let metric: Metric
    let values: [DailyValue]

    var body: some View {
        let numbers = values.map(\.value)
        HStack {
            stat("Media", numbers.mean)
            stat("Min", numbers.min())
            stat("Max", numbers.max())
            stat("Variabilità", numbers.stdDev, prefix: "±")
        }
    }

    private func stat(_ label: String, _ value: Double?, prefix: String = "") -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text(value.map { prefix + metric.format($0) } ?? "—")
                .font(.footnote.weight(.semibold))
                .fontDesign(.monospaced)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Frecce per spostarsi tra i giorni.
struct DayStepper: View {
    @Binding var day: Date

    var body: some View {
        let calendar = Calendar.current
        HStack {
            Button {
                day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(calendar.isDateInToday(day) ? "Oggi" : day.formatted(.dateTime.weekday(.wide).day().month()))
                .font(.subheadline.weight(.medium))
            Spacer()
            Button {
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(calendar.isDateInToday(day))
        }
        .buttonStyle(.bordered)
    }
}
