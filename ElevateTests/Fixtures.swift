import Foundation
import HealthKit
@testable import Elevate

/// Dati finti per i test: istante fisso e calendario gregoriano con fuso Europe/Rome,
/// così i risultati non dipendono da quando o dove girano i test.
enum Fixtures {
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Rome")!
        return cal
    }()

    /// Data e ora nel fuso di Roma.
    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// "Adesso" per tutti i test: martedì 10 marzo 2026, 12:00.
    static let now = date(2026, 3, 10, 12)

    // MARK: Sonno

    /// Notte fatta di segmenti consecutivi (fase, minuti) a partire da `bedtime`.
    /// La data della notte è il giorno del risveglio, come in `SleepNight`.
    static func night(bedtime: Date, _ segments: [(SleepStage, Int)]) -> SleepNight {
        var start = bedtime
        let parts = segments.map { stage, minutes in
            let end = start.addingTimeInterval(TimeInterval(minutes * 60))
            defer { start = end }
            return SleepSegment(start: start, end: end, stage: stage)
        }
        return SleepNight(date: calendar.startOfDay(for: start), segments: parts, source: "Test")
    }

    /// Notte tipo con fasi, a letto alle 23:00 della sera prima di `wakeDay`.
    static func typicalNight(wakeDay: Date, asleepMinutes: Int = 450) -> SleepNight {
        let bedtime = calendar.date(byAdding: .hour, value: -1, to: calendar.startOfDay(for: wakeDay))!
        let deep = asleepMinutes * 15 / 100, rem = asleepMinutes * 20 / 100
        return night(bedtime: bedtime, [(.core, 20), (.deep, deep), (.awake, 10), (.rem, rem),
                                        (.core, asleepMinutes - 20 - deep - rem)])
    }

    /// Storia di `count` notti tipo che finiscono il giorno prima di `before`.
    static func nightHistory(count: Int, before: Date, asleepMinutes: Int = 450) -> [SleepNight] {
        stride(from: count, to: 0, by: -1).map { back in
            typicalNight(wakeDay: calendar.date(byAdding: .day, value: -back, to: before)!, asleepMinutes: asleepMinutes)
        }
    }

    // MARK: Battiti

    /// Battiti costanti: `count` punti ogni `step` minuti da `start`.
    static func constantHR(_ bpm: Double, count: Int, step: Int = 1, from start: Date = date(2026, 3, 10, 8)) -> [IntradayPoint] {
        steppedHR([(bpm, count)], step: step, from: start)
    }

    /// Battiti a gradini: per ogni (bpm, punti) un tratto costante, uno dopo l'altro.
    static func steppedHR(_ levels: [(Double, Int)], step: Int = 1, from start: Date = date(2026, 3, 10, 8)) -> [IntradayPoint] {
        let values = levels.flatMap { bpm, count in Array(repeating: bpm, count: count) }
        return values.enumerated().map { i, bpm in
            IntradayPoint(date: start.addingTimeInterval(TimeInterval(i * step * 60)), avg: bpm, low: bpm, high: bpm)
        }
    }

    // MARK: Storie di valori

    /// `count` valori che oscillano attorno a `mean` (±`spread`), senza casualità.
    static func history(_ count: Int, mean: Double, spread: Double = 5) -> [Double] {
        (0..<count).map { i in mean + spread * [-1, 0.5, 1, -0.5, 0][i % 5] }
    }

    // MARK: Allenamenti di Salute

    /// Allenamento di Salute di `minutes` minuti senza pause, da un'app qualsiasi (non Elevate).
    static func workout(_ type: HKWorkoutActivityType = .running, at start: Date, minutes: Double,
                        averageBPM: Double? = nil, warmup: Double? = nil, played: Double? = nil,
                        source: String = "com.apple.health") -> HealthWorkout {
        HealthWorkout(id: UUID(), activityType: type, startDate: start, endDate: start.addingTimeInterval(minutes * 60),
                      duration: minutes * 60, activeKcal: nil, averageBPM: averageBPM, maxBPM: nil, distanceKm: nil,
                      sourceName: "Test", sourceBundleID: source, warmupMinutes: warmup, playedMinutes: played)
    }
}
