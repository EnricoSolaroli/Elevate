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
