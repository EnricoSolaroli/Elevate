import Foundation
import SwiftData
@testable import Elevate

/// Modelli SwiftData del fitness in un contenitore solo in memoria, uno per test:
/// nessun file su disco, nessun dato vero toccato, nessuno stato condiviso tra test in parallelo.
@MainActor
final class FitnessStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(for: Exercise.self, WorkoutSession.self, LoggedExercise.self, LoggedSet.self, Station.self,
                                       Program.self, ProgramDay.self, PlannedExercise.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    /// Una serie: di default fatta, 10 × 50 kg a RIR 2.
    struct SetSpec {
        var rir: Int? = 2
        var failure = false
        var weight: Double = 50
        var reps = 10
        var done = true
        var completedAt: Date? = nil
    }

    func exercise(_ key: String, _ muscle: Muscle, secondary: [Muscle] = [], unilateral: Bool = false) -> Exercise {
        let e = Exercise(key: key, name: key, variant: "", muscle: muscle, secondary: secondary,
                         equipment: .barbell, unilateral: unilateral, isCustom: true)
        context.insert(e)
        return e
    }

    /// Sessione iniziata a `start` e durata `minutes`, con gli esercizi e le serie indicati.
    @discardableResult
    func session(at start: Date, minutes: Int = 60, _ items: [(Exercise, [SetSpec])]) -> WorkoutSession {
        let s = WorkoutSession(title: "Test")
        s.startedAt = start
        s.endedAt = start.addingTimeInterval(TimeInterval(minutes * 60))
        context.insert(s)
        for (order, (exercise, specs)) in items.enumerated() {
            let logged = LoggedExercise(exercise: exercise, order: order, plan: nil)
            context.insert(logged)
            s.exercises.append(logged)
            for (i, spec) in specs.enumerated() {
                logged.sets.append(loggedSet(i, spec))
            }
        }
        return s
    }

    /// Serie singola (anche fuori da una sessione, per testare `fatigueWeight`).
    func loggedSet(_ index: Int = 0, _ spec: SetSpec = SetSpec()) -> LoggedSet {
        let set = LoggedSet(index: index)
        context.insert(set)
        set.rir = spec.rir
        set.failure = spec.failure
        set.weight = spec.weight
        set.reps = spec.reps
        set.done = spec.done
        set.completedAt = spec.completedAt
        return set
    }

    static func sets(_ count: Int, _ spec: SetSpec = SetSpec()) -> [SetSpec] {
        Array(repeating: spec, count: count)
    }
}

extension Fixtures {
    /// Giornata di `DayScores` con il solo punteggio di sforzo (nil = nessuno sforzo calcolato).
    /// `heartRate`: con uno sforzo, il giorno ha un punto di battito (sforzo misurato, conta nel carico cardio);
    /// false = sforzo dalle sole calorie (orologio non indossato).
    static func day(_ date: Date, strain: Double?, heartRate: Bool = true) -> DayScores {
        var d = DayScores(date: date, strain: strain.map { Score(value: $0, factors: []) }, sleepNeed: 0, sleepDebt: 0)
        if strain != nil, heartRate {
            d.heartRate = [IntradayPoint(date: date.addingTimeInterval(12 * 3600), avg: 70, low: 70, high: 70)]
        }
        return d
    }

    /// Carico giornaliero: un valore per giorno, l'ultimo è il giorno di `now`.
    static func dailyLoad(_ values: [Double], endingAt now: Date = Fixtures.now) -> [DailyValue] {
        let today = calendar.startOfDay(for: now)
        return values.reversed().enumerated().map { back, value in
            DailyValue(date: calendar.date(byAdding: .day, value: -back, to: today)!, value: value)
        }.reversed()
    }

    static func daysAgo(_ n: Int, hour: Int = 18, from now: Date = Fixtures.now) -> Date {
        let day = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: now))!
        return calendar.date(byAdding: .hour, value: hour, to: day)!
    }
}
