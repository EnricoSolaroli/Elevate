import SwiftUI
import Charts

// MARK: - Grafico stress della giornata

struct StressDayChart: View {
    let result: ScoreEngine.StressResult
    let night: SleepNight?
    let date: Date

    var body: some View {
        let total = max(result.minutes.low + result.minutes.moderate + result.minutes.high, 1)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.day().month(.wide).year())).font(.headline)
                Text("STRESS DEL GIORNO").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            Chart {
                if let n = night {
                    RectangleMark(xStart: .value("Inizio", max(n.start, Calendar.current.startOfDay(for: date))),
                                  xEnd: .value("Fine", n.end), yStart: .value("a", 0), yEnd: .value("b", 100))
                        .foregroundStyle(Theme.sleep.opacity(0.15))
                        .annotation(position: .top) { Image(systemName: "moon.stars.fill").font(.caption).foregroundStyle(Theme.sleep) }
                }
                ForEach(result.points) { p in
                    if p.isWorkout {
                        BarMark(x: .value("Ora", p.date), y: .value("Allenamento", 100), width: 2)
                            .foregroundStyle(Theme.good.opacity(0.12))
                    } else {
                        LineMark(x: .value("Ora", p.date), y: .value("Stress", p.value))
                            .foregroundStyle(.linearGradient(colors: [Theme.good, Theme.warning, Color(hex: 0xFF6B6B)], startPoint: .bottom, endPoint: .top))
                            .interpolationMethod(.monotone)
                    }
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis { AxisMarks(position: .trailing, values: [0, 25, 50, 75, 100]) }
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour().minute()) } }
            .chartXScale(domain: Calendar.current.startOfDay(for: date)...(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date)) ?? date))
            .frame(height: 170)
            HStack {
                Spacer()
                Text("Durata: \(TimeInterval(total * 60).hoursMinutes)").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            bar("Elevato", result.minutes.high, total, Color(hex: 0xFF6B6B))
            bar("Mod.", result.minutes.moderate, total, Theme.warning)
            bar("Ridotto", result.minutes.low, total, Color(hex: 0x5BD6C2))
            Text("La fascia viola è il sonno; le barre verdi chiare sono gli allenamenti, esclusi dal calcolo.")
                .font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private func bar(_ title: String, _ minutes: Int, _ total: Int, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.subheadline).frame(width: 64, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color).frame(width: geo.size.width * CGFloat(minutes) / CGFloat(total))
                }
            }
            .frame(height: 8)
            Text("\(Int((Double(minutes) / Double(total) * 100).rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 44, alignment: .trailing)
            Text(TimeInterval(minutes * 60).hoursMinutes).font(.caption).monospacedDigit().foregroundStyle(Theme.textSecondary).frame(width: 58, alignment: .trailing)
        }
    }
}

// MARK: - Card stress ed energia per la Home

struct StressHomeCard: View {
    let stress: ScoreEngine.StressResult?
    let updated: Date?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(stress.map { ScoreKind.stress.levelColor($0.latest ?? 0) } ?? Theme.textSecondary).frame(width: 8, height: 8)
                    Text("Stress di oggi").font(.headline)
                }
                Text(updated.map { "Ultimo aggiornamento alle \($0.formatted(date: .omitted, time: .shortened))" } ?? "Nessun battito oggi")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                HStack(spacing: 0) {
                    stat("Più el.", stress?.max, Theme.warning)
                    Divider().overlay(Theme.separator).frame(height: 32)
                    stat("Minimo", stress?.min, Color(hex: 0x5BD6C2))
                    Divider().overlay(Theme.separator).frame(height: 32)
                    stat("Media", stress?.mean, Theme.good)
                }
                .padding(.top, 6)
            }
            Spacer()
            StressGauge(value: stress?.latest, size: 92)
            Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.map { "\(Int($0.rounded()))" } ?? "—").font(.title3.bold()).monospacedDigit().foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Barra dell'energia stimata (parte da sonno e recupero, scende con le ore sveglio e lo sforzo).
struct EnergyBar: View {
    let energy: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bolt.fill").foregroundStyle(Theme.good)
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(0..<40, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Double(i) / 40 < energy / 100 ? Theme.good : Color.white.opacity(0.12))
                    }
                }
                .frame(width: geo.size.width)
            }
            .frame(height: 16)
            Text("\(Int(energy.rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .card(padding: 14)
        .accessibilityLabel("Energia stimata \(Int(energy.rounded())) per cento")
    }
}

/// Quadrante a tacche 0–100 (verde → giallo → rosso) con il valore al centro.
struct StressGauge: View {
    let value: Double?
    var size: CGFloat = 120

    var body: some View {
        ZStack {
            ForEach(0..<40, id: \.self) { i in
                let frac = Double(i) / 39
                let angle = Angle(degrees: -135 + frac * 270)
                let lit = value.map { frac <= $0 / 100 } ?? false
                Capsule()
                    .fill(lit ? tickColor(frac) : Color.white.opacity(0.12))
                    .frame(width: size * 0.03, height: size * 0.11)
                    .offset(y: -size * 0.42)
                    .rotationEffect(angle)
            }
            VStack(spacing: 0) {
                Text(value.map { "\(Int($0.rounded()))" } ?? "—")
                    .font(.system(size: size * 0.3, weight: .bold, design: .rounded)).monospacedDigit()
                Text(level).font(.system(size: size * 0.11, weight: .semibold)).foregroundStyle(levelColor)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Stress \(value.map { "\(Int($0))" } ?? "non disponibile"), \(level)")
    }

    private var level: String {
        guard let v = value else { return "—" }
        return v < 25 ? "Ridotto" : (v < 50 ? "Mod." : "Elevato")
    }
    private var levelColor: Color { value.map { ScoreKind.stress.levelColor($0) } ?? Theme.textSecondary }

    private func tickColor(_ f: Double) -> Color {
        f < 0.3 ? Theme.good : (f < 0.55 ? Color(hex: 0xC9E85A) : (f < 0.75 ? Theme.warning : Color(hex: 0xFF6B6B)))
    }
}
