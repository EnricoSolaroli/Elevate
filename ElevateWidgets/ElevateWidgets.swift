import WidgetKit
import SwiftUI
import HealthKit

// MARK: - Dati

struct ElevateEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
    /// Valori letti direttamente da Salute al momento dell'aggiornamento (se possibile).
    var steps: Double?
    var kcalEaten: Double?
    var carbs: Double?
    var protein: Double?
    var fat: Double?

    var stepsValue: Double? { steps ?? (snap.isToday ? snap.steps : nil) }
    var kcalValue: Double { kcalEaten ?? (snap.isToday ? snap.kcalEaten : 0) }
    var carbsValue: Double { carbs ?? (snap.isToday ? snap.carbs : 0) }
    var proteinValue: Double { protein ?? (snap.isToday ? snap.protein : 0) }
    var fatValue: Double { fat ?? (snap.isToday ? snap.fat : 0) }

    static var preview: ElevateEntry {
        var s = WidgetSnapshot()
        s.day = Calendar.current.startOfDay(for: .now)
        s.strain = 34; s.recovery = 72; s.sleep = 88; s.sleepHours = 7.4
        s.steps = 8450; s.stepGoal = 10000
        s.kcalEaten = 1650; s.kcalTarget = 2300
        s.carbs = 180; s.protein = 120; s.fat = 55
        s.carbsGoal = 260; s.proteinGoal = 170; s.fatGoal = 70
        s.dayTypeName = "Allenamento"
        return ElevateEntry(date: .now, snap: s)
    }
}

/// Legge i totali di oggi da Salute (passi e cibo, anche quello segnato in altre app). Se Salute non è
/// leggibile (es. iPhone bloccato) usa l'ultimo valore salvato dall'app.
struct ElevateProvider: TimelineProvider {
    func placeholder(in context: Context) -> ElevateEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (ElevateEntry) -> Void) {
        if context.isPreview { completion(.preview); return }
        Task { completion(await makeEntry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ElevateEntry>) -> Void) {
        Task {
            let entry = await makeEntry()
            let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    private func makeEntry() async -> ElevateEntry {
        let snap = WidgetSnapshot.load()
        let store = HKHealthStore()
        async let steps = sum(store, .stepCount, .count())
        async let kcal = sum(store, .dietaryEnergyConsumed, .kilocalorie())
        async let c = sum(store, .dietaryCarbohydrates, .gram())
        async let p = sum(store, .dietaryProtein, .gram())
        async let f = sum(store, .dietaryFatTotal, .gram())
        return ElevateEntry(date: .now, snap: snap,
                            steps: await steps, kcalEaten: await kcal,
                            carbs: await c, protein: await p, fat: await f)
    }

    private func sum(_ store: HKHealthStore, _ id: HKQuantityTypeIdentifier, _ unit: HKUnit) async -> Double? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let start = Calendar.current.startOfDay(for: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now, options: [])
        let query = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(id), predicate: predicate),
                                                options: .cumulativeSum)
        guard let stats = try? await query.result(for: store) else { return nil }
        return stats.sumQuantity()?.doubleValue(for: unit) ?? 0
    }
}

// MARK: - Colori

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Palette "Strumento blu" (design/DESIGN.md): gli stessi valori di Theme nell'app, che i widget non compilano.
private enum WColors {
    static let background = Color(hex: 0x0A0C10)
    static let secondary = Color(hex: 0x8D95A3)
    static let strain = Color(hex: 0xFFFFFF)
    static let recovery = Color(hex: 0x6E8FFF)
    static let sleep = Color(hex: 0xA9BCFF)
    static let steps = Color(hex: 0x2B59FF)
    static let calories = Color(hex: 0x2B59FF)
    static let carbs = Color(hex: 0x6E8FFF)
    static let protein = Color(hex: 0xA9BCFF)
    static let fat = Color(hex: 0xEEF1F6)
    static let coral = Color(hex: 0xFF7A59)
}

private struct Ring: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 7
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

private func percentText(_ v: Int?) -> String { v.map { "\($0)%" } ?? "—" }

private func compact(_ v: Double) -> String {
    v >= 10_000 ? String(format: "%.1fk", v / 1000).replacingOccurrences(of: ".", with: ",") : Int(v).formatted()
}

// MARK: - Widget punteggi

struct ScoresWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ElevateEntry

    private var snap: WidgetSnapshot { entry.snap }
    private var today: Bool { snap.isToday }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(today ? snap.recovery ?? 0 : 0), in: 0...100) {
                Text("REC")
            } currentValueLabel: {
                Text(today ? snap.recovery.map(String.init) ?? "—" : "—")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Elevate").font(.caption2.weight(.bold))
                Text("Recupero \(percentText(today ? snap.recovery : nil))")
                Text("Sonno \(percentText(today ? snap.sleep : nil)) · Sforzo \(percentText(today ? snap.strain : nil))")
                    .font(.caption2)
            }
        case .accessoryInline:
            Text("Recupero \(percentText(today ? snap.recovery : nil)) · Sonno \(percentText(today ? snap.sleep : nil))")
        case .systemSmall:
            small
        default:
            medium
        }
    }

    private var small: some View {
        VStack(spacing: 8) {
            ZStack {
                Ring(fraction: Double(today ? snap.recovery ?? 0 : 0) / 100, color: WColors.recovery, lineWidth: 10)
                VStack(spacing: 0) {
                    Text(percentText(today ? snap.recovery : nil)).font(.system(size: 26, weight: .bold, design: .monospaced))
                    Text("Recupero").font(.caption2).foregroundStyle(WColors.secondary)
                }
            }
            HStack(spacing: 10) {
                Label(percentText(today ? snap.sleep : nil), systemImage: "bed.double.fill").foregroundStyle(WColors.sleep)
                Label(percentText(today ? snap.strain : nil), systemImage: "flame.fill").foregroundStyle(WColors.strain)
            }
            .font(.caption2.weight(.semibold))
            .labelStyle(.titleAndIcon)
        }
    }

    private var medium: some View {
        HStack(spacing: 8) {
            ring("Sforzo", today ? snap.strain : nil, WColors.strain)
            ring("Recupero", today ? snap.recovery : nil, WColors.recovery)
            ring("Sonno", today ? snap.sleep : nil, WColors.sleep)
            VStack(spacing: 6) {
                ZStack {
                    Ring(fraction: (entry.stepsValue ?? 0) / max(snap.stepGoal, 1), color: WColors.steps)
                    Text(entry.stepsValue.map(compact) ?? "—")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 8)
                }
                .frame(width: 62, height: 62)
                Text("Passi").font(.caption2)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func ring(_ title: String, _ value: Int?, _ color: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                Ring(fraction: Double(value ?? 0) / 100, color: color)
                Text(percentText(value)).font(.system(size: 15, weight: .bold, design: .monospaced))
            }
            .frame(width: 62, height: 62)
            Text(title).font(.caption2)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ScoresWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ElevateScores", provider: ElevateProvider()) { entry in
            ScoresWidgetView(entry: entry)
                .containerBackground(WColors.background, for: .widget)
                .widgetURL(URL(string: "elevate://home"))
        }
        .configurationDisplayName("Punteggi")
        .description("Recupero, sonno, sforzo e passi di oggi.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Widget nutrizione

struct NutritionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ElevateEntry

    private var snap: WidgetSnapshot { entry.snap }
    private var eaten: Double { entry.kcalValue }
    private var target: Double { max(snap.kcalTarget, 1) }
    private var remaining: Double { snap.kcalTarget - eaten }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(eaten, target), in: 0...target) {
                Text("kcal")
            } currentValueLabel: {
                Text("\(Int(eaten))")
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("\(Int(eaten)) / \(Int(snap.kcalTarget)) kcal").font(.headline)
                Text("C \(Int(entry.carbsValue)) · P \(Int(entry.proteinValue)) · G \(Int(entry.fatValue))").font(.caption)
                Text(remaining >= 0 ? "Restano \(Int(remaining)) kcal" : "Oltre di \(Int(-remaining)) kcal").font(.caption2)
            }
        case .accessoryInline:
            Text("\(Int(eaten)) / \(Int(snap.kcalTarget)) kcal")
        case .systemSmall:
            small
        default:
            medium
        }
    }

    private var kcalRing: some View {
        ZStack {
            Ring(fraction: eaten / target, color: remaining >= 0 ? WColors.calories : WColors.protein, lineWidth: 10)
            VStack(spacing: 0) {
                Text("\(Int(eaten))").font(.system(size: 24, weight: .bold, design: .monospaced)).minimumScaleFactor(0.6)
                Text("/ \(Int(snap.kcalTarget))").font(.caption2).foregroundStyle(WColors.secondary)
            }
            .padding(.horizontal, 12)
        }
    }

    private var small: some View {
        VStack(spacing: 6) {
            kcalRing
            Text(remaining >= 0 ? "Restano \(Int(remaining)) kcal" : "Oltre di \(Int(-remaining)) kcal")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(remaining >= 0 ? .white : WColors.coral)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            VStack(spacing: 4) {
                kcalRing.frame(width: 96, height: 96)
                Text(snap.dayTypeName ?? "kcal di oggi").font(.caption2).foregroundStyle(WColors.secondary).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 9) {
                macro("Carboidrati", entry.carbsValue, snap.carbsGoal, WColors.carbs)
                macro("Proteine", entry.proteinValue, snap.proteinGoal, WColors.protein)
                macro("Grassi", entry.fatValue, snap.fatGoal, WColors.fat)
            }
        }
    }

    private func macro(_ title: String, _ value: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.caption2)
                Spacer()
                Text(goal > 0 ? "\(Int(value))/\(Int(goal)) g" : "\(Int(value)) g")
                    .font(.caption2.weight(.semibold).monospaced())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.2))
                    Capsule().fill(color).frame(width: geo.size.width * min(goal > 0 ? value / goal : 0, 1))
                }
            }
            .frame(height: 6)
        }
    }
}

struct NutritionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ElevateNutrition", provider: ElevateProvider()) { entry in
            NutritionWidgetView(entry: entry)
                .containerBackground(WColors.background, for: .widget)
                .widgetURL(URL(string: "elevate://nutrition"))
        }
        .configurationDisplayName("Nutrizione")
        .description("Calorie e macro di oggi, anche quelli segnati in Yazio.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
