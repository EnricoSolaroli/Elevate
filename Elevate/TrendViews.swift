import SwiftUI
import Charts

// MARK: - Scheda trend (valore + "rispetto alla norma" + mini grafico con fascia)

struct TrendCard: View {
    let title: String
    let icon: String
    /// Serie storica (ultimi 30–60 giorni), ultimo = valore mostrato.
    let values: [DailyValue]
    let format: (Double) -> String
    /// nil = non giudicare (es. orari), true = più alto è meglio, false = più basso è meglio.
    var higherIsBetter: Bool? = nil
    var color: Color = Theme.accent
    /// Colore del punto in base al valore (es. semaforo).
    var pointColor: ((Double) -> Color)? = nil
    /// Giorno a cui si riferisce la schermata (il giorno del cerchio): se l'ultimo valore è di un altro
    /// giorno, accanto al valore si vede la sua data.
    var referenceDay: Date = Calendar.current.startOfDay(for: .now)

    var latest: DailyValue? { values.last }
    var band: NormBand? { NormBand(values.dropLast().suffix(30).map(\.value)) }
    /// "ieri" o la data dell'ultimo valore; nil se è del giorno di riferimento.
    var latestDayLabel: String? { latest.flatMap { Self.dayLabel(of: $0.date, reference: referenceDay) } }

    /// Giorni oltre i quali un valore non dice più niente sullo stato del giorno di riferimento.
    static let recentDays = 7

    /// Giorno di un valore rispetto al giorno di riferimento: nil se è lo stesso giorno (o dopo), "ieri", o la data.
    static func dayLabel(of date: Date, reference: Date, calendar: Calendar = .current) -> String? {
        switch daysBefore(date, reference: reference, calendar: calendar) {
        case ...0: return nil
        case 1: return "ieri"
        default: return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    /// Il valore è più vecchio di `recentDays` giorni rispetto al giorno di riferimento.
    static func isStale(_ date: Date, reference: Date, calendar: Calendar = .current) -> Bool {
        daysBefore(date, reference: reference, calendar: calendar) > recentDays
    }

    private static func daysBefore(_ date: Date, reference: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: reference)).day ?? 0
    }

    var status: (String, Color) {
        guard let latest else { return ("Nessun dato", Theme.textSecondary) }
        // niente giudizio sullo stato di oggi basato su un dato vecchio
        if Self.isStale(latest.date, reference: referenceDay) { return ("Nessun dato recente", Theme.textSecondary) }
        guard let band else { return ("Serve più storico", Theme.textSecondary) }
        switch band.position(of: latest.value) {
        case .inside: return ("Intervallo normale", Theme.good)
        case .above:
            guard let h = higherIsBetter else { return ("Superiore alla norma", Theme.neutral) }
            return ("Superiore alla norma", h ? Theme.neutral : Theme.warning)
        case .below:
            guard let h = higherIsBetter else { return ("Inferiore alla norma", Theme.neutral) }
            return ("Inferiore alla norma", h ? Theme.warning : Theme.neutral)
        }
    }

    var body: some View {
        NavigationLink {
            TrendDetailView(card: self)
        } label: {
            content
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(latest.map { format($0.value) } ?? "Nessun dato")
                        .font(.title2.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let day = latestDayLabel {
                        Text(day).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                }
                HStack(spacing: 4) {
                    Image(systemName: statusIcon).font(.caption2)
                    Text(status.0).font(.caption)
                }
                .foregroundStyle(status.1)
            }
            Spacer(minLength: 4)
            sparkline
                .frame(width: 120, height: 56)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .card(padding: 14)
    }

    private var statusIcon: String {
        guard let latest else { return "xmark.circle" }
        if Self.isStale(latest.date, reference: referenceDay) { return "clock" }
        guard let band else { return "xmark.circle" }
        switch band.position(of: latest.value) {
        case .inside: return "checkmark.circle.fill"
        case .above: return "arrow.up.circle.fill"
        case .below: return "arrow.down.circle.fill"
        }
    }

    @ViewBuilder private var sparkline: some View {
        let pts = Array(values.suffix(30))
        if pts.count < 2 {
            Rectangle().fill(.clear)
        } else {
            // fascia "normale" calcolata su una finestra mobile di 14 giorni
            Chart {
                ForEach(pts.indices, id: \.self) { i in
                    let window = pts[max(0, i - 14)..<i].map(\.value)
                    if let b = NormBand(Array(window)) {
                        AreaMark(x: .value("g", pts[i].date), yStart: .value("min", b.low), yEnd: .value("max", b.high))
                            .foregroundStyle(color.opacity(0.18))
                            .interpolationMethod(.monotone)
                    }
                }
                ForEach(pts) { p in
                    LineMark(x: .value("g", p.date), y: .value("v", p.value))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.monotone)
                }
                if let last = pts.last {
                    PointMark(x: .value("g", last.date), y: .value("v", last.value))
                        .foregroundStyle(pointColor?(last.value) ?? color)
                        .symbolSize(50)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
    }
}

// MARK: - Dettaglio di un trend

/// Grafico completo di una scheda trend, con periodo, fascia normale, valori toccabili e statistiche.
struct TrendDetailView: View {
    let card: TrendCard
    @State private var range: RangeOption = .month
    @State private var selected: Date?

    private var values: [DailyValue] { card.values.filter { range.contains($0.date) } }

    private var picked: DailyValue? {
        guard let selected else { return nil }
        return values.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(card.latest.map { card.format($0.value) } ?? "Nessun dato")
                            .font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                        if let day = card.latestDayLabel {
                            Text(day).font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Text(card.status.0).font(.subheadline).foregroundStyle(card.status.1)
                    if let b = card.band {
                        Text("Il tuo intervallo normale (ultimi 30 giorni): \(card.format(max(b.low, 0))) – \(card.format(b.high))")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                RangePicker(selection: $range)
                chart.card()
                stats
                Text("Elevate calcola i punteggi dell'ultimo anno: periodi più lunghi mostrano quello che c'è.")
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var chart: some View {
        let pts = values
        return Chart {
            ForEach(pts.indices, id: \.self) { i in
                let window = Array(card.values.filter { $0.date < pts[i].date }.suffix(14)).map(\.value)
                if let b = NormBand(window) {
                    AreaMark(x: .value("Giorno", pts[i].date, unit: .day), yStart: .value("min", b.low), yEnd: .value("max", b.high))
                        .foregroundStyle(card.color.opacity(0.15))
                        .interpolationMethod(.monotone)
                }
            }
            ForEach(pts) { p in
                LineMark(x: .value("Giorno", p.date, unit: .day), y: .value("Valore", p.value))
                    .foregroundStyle(card.color)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Giorno", p.date, unit: .day), y: .value("Valore", p.value))
                    .foregroundStyle(card.pointColor?(p.value) ?? card.color)
                    .symbolSize(pts.count > 45 ? 8 : 24)
            }
            if let p = picked {
                RuleMark(x: .value("Giorno", p.date, unit: .day))
                    .foregroundStyle(.white.opacity(0.35))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text(card.format(p.value)).font(.caption.weight(.bold)).monospacedDigit()
                            Text(p.date.formatted(.dateTime.weekday(.abbreviated).day().month())).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $selected)
        .chartYAxis { AxisMarks(position: .trailing) }
        .frame(height: 260)
    }

    private var stats: some View {
        let v = values.map(\.value)
        return HStack {
            stat("Media", v.mean)
            stat("Minimo", v.min())
            stat("Massimo", v.max())
            stat("Giorni", v.isEmpty ? nil : Double(v.count), plain: true)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Double?, plain: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.map { plain ? "\(Int($0))" : card.format($0) } ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
