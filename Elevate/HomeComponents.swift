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
            ZStack {
                Circle()
                    .stroke(color.opacity(0.18), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: CGFloat((score?.value ?? 0) / 100))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(score.map { "\($0.percent)%" } ?? "—")
                    .font(.system(size: size * 0.22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: size, height: size)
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
    private let color = Color(hex: 0x3EE6A8)

    private var fraction: Double { min((steps ?? 0) / max(goal, 1), 1) }

    private var text: String {
        guard let steps else { return "—" }
        return steps >= 10_000 ? String(format: "%.1fk", steps / 1000).replacingOccurrences(of: ".", with: ",")
                               : Int(steps).formatted()
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.18), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: CGFloat(fraction))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(text)
                    .font(.system(size: size * 0.2, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.horizontal, lineWidth + 2)
            }
            .frame(width: size, height: size)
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

    /// Giudizio rispetto alla tua media: entro una deviazione standard = normale.
    static func from(metric: Metric, baseline: Baseline?) -> VitalStatus? {
        guard let baseline else { return nil }
        let z = baseline.zScore ?? 0
        if abs(z) < 1 { return VitalStatus(text: "Normale", color: Theme.good) }
        let higher = z > 0
        let color: Color
        if let better = metric.higherIsBetter {
            color = better == higher ? Theme.good : Theme.warning
        } else {
            color = Theme.neutral
        }
        return VitalStatus(text: higher ? "Più elevato" : "Più ridotto", color: color)
    }
}

struct VitalTile: View {
    let title: String
    let icon: String
    let value: String?
    let unit: String
    let status: VitalStatus?
    /// 0…1: dove sta il valore di oggi nel tuo range del periodo.
    let position: Double?

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(value)
                            .font(.system(size: 26, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(unit)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if let status {
                        HStack(spacing: 4) {
                            Circle().fill(status.color).frame(width: 7, height: 7)
                            Text(status.text)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(status.color)
                        }
                    } else {
                        Text("pochi dati")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    Text("Nessun dato")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary.opacity(0.6))
                }
            }
            Spacer(minLength: 0)
            RangeBar(position: position, color: status?.color ?? Theme.textSecondary)
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

/// Barretta verticale con il pallino del valore di oggi.
struct RangeBar: View {
    let position: Double?
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.08))
                if let position {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                        .offset(y: -CGFloat(position) * (geo.size.height - 8))
                }
            }
            .frame(width: 8)
        }
        .frame(width: 8, height: 64)
        .accessibilityHidden(true)
    }
}

// MARK: - Sequenza temporale

struct TimelineEvent: Identifiable {
    let id = UUID()
    let time: Date
    let icon: String
    let color: Color
    let title: String
    let detail: String
}

struct TimelineRow: View {
    let event: TimelineEvent

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: event.icon)
                .font(.title3)
                .foregroundStyle(event.color)
                .frame(width: 40, height: 40)
                .background(event.color.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(event.time.formatted(date: .omitted, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text(event.title).font(.subheadline.weight(.semibold))
                Text(event.detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }
}

// MARK: - Biomarcatori

struct BiomarkerRow: View {
    let metric: Metric
    let values: [DailyValue]

    private var trend: (text: String, color: Color)? {
        guard values.count >= 4 else { return nil }
        let recent = values.suffix(7).map(\.value)
        let before = values.dropLast(7).map(\.value)
        guard let r = recent.mean, let b = before.mean ?? values.first.map(\.value) else { return nil }
        let diff = r - b
        if abs(diff) < metric.negligible { return ("Stabile", Theme.textSecondary) }
        let up = diff > 0
        let color: Color = metric.higherIsBetter.map { $0 == up ? Theme.good : Theme.warning } ?? Theme.neutral
        return (up ? "In aumento" : "In calo", color)
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(metric.title).font(.subheadline.weight(.semibold))
                if let last = values.last {
                    HStack(spacing: 4) {
                        if let trend {
                            Text(trend.text).foregroundStyle(trend.color)
                            Text("·").foregroundStyle(Theme.textSecondary)
                        }
                        Text(metric.format(last.value)).foregroundStyle(Theme.textSecondary)
                    }
                    .font(.caption.weight(.medium))
                } else {
                    Text("Nessun dato").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if values.count > 1 {
                Sparkline(values: values.map { DailyValue(date: $0.date, value: metric.plotted($0.value)) },
                          color: trend?.color == Theme.textSecondary ? Theme.neutral : (trend?.color ?? Theme.neutral))
                    .frame(width: 90)
            }
        }
        .card(padding: 14)
    }
}
