import SwiftUI
import Charts

// MARK: - Anello punteggio

struct ScoreRing: View {
    let kind: ScoreKind
    let score: Score?
    let color: Color
    var size: CGFloat = 96
    var lineWidth: CGFloat = 9

    var body: some View {
        VStack(spacing: 10) {
            ValueRing(fraction: score.map { $0.value / 100 }, text: score.map { "\($0.percent)" },
                      color: color, size: size, lineWidth: lineWidth)
            Text(kind.title)
                .font(.subheadline.weight(.medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind.title) \(score.map { "\($0.percent) per cento" } ?? "nessun dato")")
    }
}

// MARK: - Anello passi

struct StepsRing: View {
    let steps: Double?
    let goal: Double
    var size: CGFloat = 96
    var lineWidth: CGFloat = 9
    private let color = Theme.brand

    private var fraction: Double { min((steps ?? 0) / max(goal, 1), 1) }

    private var text: String {
        guard let steps else { return "—" }
        return steps >= 10_000 ? String(format: "%.1fk", steps / 1000).replacingOccurrences(of: ".", with: ",")
                               : Int(steps).formatted()
    }

    var body: some View {
        VStack(spacing: 10) {
            ValueRing(fraction: steps == nil ? nil : fraction, text: steps == nil ? nil : text,
                      color: color, size: size, lineWidth: lineWidth)
            Text("Passi")
                .font(.subheadline.weight(.medium))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Passi \(steps.map { Int($0).formatted() } ?? "nessun dato") su \(Int(goal).formatted())")
    }
}

// MARK: - Link ai dati

func dataLink<Destination: View>(_ title: String, _ icon: String,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
    NavigationLink {
        destination()
    } label: {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(.white)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
}

struct FactorRow: View {
    let factor: ScoreFactor
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(factor.name).font(.subheadline.weight(.medium))
                Spacer()
                if factor.weight > 0 {
                    Text("\(Int(factor.score.rounded()))")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    Text("· peso \(Int((factor.weight * 100).rounded()))%")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(color)
                        .frame(width: max(4, geo.size.width * factor.score / 100))
                }
            }
            .frame(height: 6)
            Text(factor.detail)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Tessera parametro vitale (griglia "Monitor della salute")

struct VitalStatus {
    let text: String
    let color: Color
    var mark: Judgement.Mark = .normal

    /// Giudizio rispetto alla tua media: entro una deviazione standard = normale.
    static func from(metric: Metric, baseline: Baseline?) -> VitalStatus? {
        guard let baseline else { return nil }
        let z = baseline.zScore ?? 0
        if abs(z) < 1 { return VitalStatus(text: "Normale", color: Theme.textSecondary) }
        let higher = z > 0
        let color: Color
        if let better = metric.higherIsBetter {
            color = better == higher ? Theme.good : Theme.warning
        } else {
            color = Theme.neutral
        }
        return VitalStatus(text: higher ? "Più elevato" : "Più ridotto", color: color, mark: higher ? .up : .down)
    }

    var judgement: Judgement { Judgement(mark: mark, text: text, color: color) }
}

/// Tessera del monitor della salute: valore, giudizio e posizione del valore nel tuo range del periodo.
struct VitalTile: View {
    let title: String
    let value: String?
    let unit: String
    let status: VitalStatus?
    /// 0…1: dove sta il valore di oggi nel tuo range del periodo.
    let position: Double?

    var body: some View {
        ValueTile(label: title, value: value, unit: unit.isEmpty ? nil : unit,
                  judgement: value == nil ? nil : (status?.judgement ?? Judgement(mark: .normal, text: "pochi dati"))) {
            RangeBar(position: value == nil ? nil : position, color: status?.color ?? Theme.textSecondary)
        }
    }
}

/// Barretta orizzontale del range del periodo, con il segno del valore di oggi.
struct RangeBar: View {
    let position: Double?
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.border).frame(height: 2)
                if let position {
                    Rectangle()
                        .fill(color == Theme.textSecondary ? Theme.text : color)
                        .frame(width: 2, height: 8)
                        .offset(x: CGFloat(min(max(position, 0), 1)) * (geo.size.width - 2))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

// MARK: - Sequenza temporale

struct TimelineEvent: Identifiable {
    let id = UUID()
    let time: Date
    /// Fine dell'evento (sonno, allenamento) per la barra delle 24 ore.
    var end: Date? = nil
    let icon: String
    let color: Color
    let title: String
    let detail: String
}

/// Barra delle 24 ore del giorno con gli eventi (il sonno iniziato la sera prima parte da mezzanotte).
struct DayTimelineBar: View {
    let day: Date
    let events: [TimelineEvent]

    var body: some View {
        let start = Calendar.current.startOfDay(for: day)
        let length: TimeInterval = 86_400
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.border).frame(height: 4)
                    ForEach(events) { e in
                        let a = min(max(e.time.timeIntervalSince(start) / length, 0), 1)
                        let b = min(max((e.end ?? e.time.addingTimeInterval(600)).timeIntervalSince(start) / length, 0), 1)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(e.color)
                            .frame(width: max(4, CGFloat(b - a) * geo.size.width), height: 12)
                            .offset(x: CGFloat(a) * geo.size.width)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 22)
            HStack {
                ForEach(["00", "06", "12", "18", "24"], id: \.self) { h in
                    Text(h)
                    if h != "24" { Spacer() }
                }
            }
            .font(.numeric(10, weight: .regular))
            .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityHidden(true)
    }
}

struct TimelineRow: View {
    let event: TimelineEvent

    private var timeText: String {
        let a = event.time.formatted(date: .omitted, time: .shortened)
        guard let end = event.end, end.timeIntervalSince(event.time) > 3600 else { return a }
        return "\(a)–\(end.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("■").foregroundStyle(event.color)
            Text("\(event.title) \(timeText)").foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            Text(event.detail).foregroundStyle(Theme.text).lineLimit(1)
        }
        .font(.numeric(12, weight: .regular))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Biomarcatori

/// Tessera di un biomarcatore: valore, tendenza delle ultime settimane e mini-grafico del periodo.
struct BiomarkerTile: View {
    let metric: Metric
    let values: [DailyValue]

    private var trend: (text: String, symbol: String, color: Color)? {
        guard values.count >= 4 else { return nil }
        let recent = values.suffix(7).map(\.value)
        let before = values.dropLast(7).map(\.value)
        guard let r = recent.mean, let b = before.mean ?? values.first.map(\.value) else { return nil }
        let diff = r - b
        if abs(diff) < metric.negligible { return ("Stabile", "●", Theme.textSecondary) }
        let up = diff > 0
        let color: Color = metric.higherIsBetter.map { $0 == up ? Theme.good : Theme.warning } ?? Theme.neutral
        return (up ? "In aumento" : "In calo", up ? "▲" : "▼", color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric.title)
                .textCase(.uppercase)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let last = values.last {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(metric.format(last.value)).font(.numeric(15)).foregroundStyle(Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if let trend { Text(trend.symbol).font(.system(size: 10)).foregroundStyle(trend.color) }
                }
            } else {
                Text("Nessun dato").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            }
            if values.count > 1 {
                Sparkline(values: values.map { DailyValue(date: $0.date, value: metric.plotted($0.value)) }, color: Theme.blueLight)
                    .frame(height: 16)
            } else {
                Color.clear.frame(height: 16)
            }
        }
        .panel(padding: 10, radius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityValue(trend?.text ?? "")
    }
}
