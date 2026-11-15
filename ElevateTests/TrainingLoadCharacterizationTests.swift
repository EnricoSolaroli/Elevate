import Foundation
import Testing
@testable import Elevate

/// Valori esatti di TrainingLoad.swift su situazioni fisse, ricavati ESEGUENDO i test sul codice attuale.
/// Se uno fallisce, il comportamento è cambiato: capire se è voluto prima di aggiornare il numero.

private func close(_ a: Double?, _ b: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) < 1e-9
}

@Suite("Valori esatti del fitness")
@MainActor
struct TrainingLoadCharacterizationTests {
    /// Push/pull/legs da `startDaysAgo` giorni (6 settimane), un giorno di riposo ogni 4, alle 18:00; oggi niente.
    private func pushPullLegs(_ store: FitnessStore, startDaysAgo: Int = 42) -> (sessions: [WorkoutSession], library: [Exercise]) {
        let bench = store.exercise("bench", .chest, secondary: [.triceps, .frontDelt])
        let press = store.exercise("press", .frontDelt, secondary: [.triceps])
        let pulldown = store.exercise("pulldown", .lats, secondary: [.biceps])
        let row = store.exercise("row", .lats, secondary: [.biceps, .rearDelt])
        let squat = store.exercise("squat", .quads, secondary: [.glutes])
        let rdl = store.exercise("rdl", .hamstrings, secondary: [.glutes, .lowerBack])
        let days: [[(Exercise, [FitnessStore.SetSpec])]] = [
            [(bench, FitnessStore.sets(4, .init(rir: 2))), (press, FitnessStore.sets(3, .init(rir: 1)))],
            [(pulldown, FitnessStore.sets(4, .init(rir: 2))), (row, FitnessStore.sets(3, .init(failure: true)))],
            [(squat, FitnessStore.sets(4, .init(rir: 3))), (rdl, FitnessStore.sets(3, .init(rir: 2)))],
        ]
        var sessions: [WorkoutSession] = []
        var next = 0
        for back in stride(from: startDaysAgo, through: 1, by: -1) where back % 4 != 0 {
            sessions.append(store.session(at: Fixtures.daysAgo(back), days[next % 3]))
            next += 1
        }
        return (sessions, [bench, press, pulldown, row, squat, rdl])
    }

    @Test func pushPullLegsMuscleRecovery() throws {
        let store = try FitnessStore()
        let (sessions, library) = pushPullLegs(store)
        let list = MuscleRecoveryEngine.compute(sessions: sessions, library: library, at: Fixtures.now, calendar: Fixtures.calendar)
        let r = Dictionary(uniqueKeysWithValues: list.map { ($0.part, $0) })
        let parts: [BodyPart] = [.chest, .shoulders, .triceps, .lats, .biceps, .quads, .hamstrings, .glutes, .lowerBack]
        let recovered = [75.35076654157282, 78.88806416087655, 82.22993459087024, 63.22766474879279, 69.70906004649387,
                         81.97629847184852, 84.0967339457487, 83.03651620879862, 92.04836697287435]
        #expect(zip(parts.map { r[$0]!.recovered }, recovered).allSatisfy { close($0, $1) })
        #expect(parts.map { r[$0]!.state } == [.fatigued, .fatigued, .recovered, .fatigued, .fatigued,
                                                .recovered, .recovered, .recovered, .recovered])
        let weekly = [8.0, 14.05, 7.15, 15.5, 7.75, 6.799999999999999, 6.0, 6.3999999999999995, 3.0]
        #expect(zip(parts.map { r[$0]!.weeklySets }, weekly).allSatisfy { close($0, $1) })
        let capacity = [10.266666666666666, 18.03083333333332, 9.175833333333328, 19.891666666666666, 9.945833333333333, 8, 8, 8, 8]
        #expect(zip(parts.map { r[$0]!.capacity }, capacity).allSatisfy { close($0, $1) })
    }

    @Test func pushPullLegsMuscularLoad() throws {
        let store = try FitnessStore()
        let (sessions, _) = pushPullLegs(store)
        let l = TrainingLoadEngine.muscularLoad(sessions: sessions, days: 60, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.sessions42 == 32)
        #expect(l.sessions28 == 21)
        #expect(close(l.acute, 20.685714285714283))
        #expect(close(l.chronic, 21.023809523809533))
        #expect(l.optimal() == 17...27)
        #expect(l.state() == .maintenance)
        // ordine di LoadState.allCases: i 14 giorni con meno di 4 settimane di dati sono "Calibrazione"
        // (prima della regola sui giorni mancanti erano [0, 0, 1, 2, 8, 4, 15], con 15 giorni "eccessivi")
        #expect(l.distribution(days: 30).map(\.1) == [14, 0, 4, 8, 4, 0, 0])
    }

    /// Storia lunga (120 giorni): la regola sui giorni mancanti non cambia niente.
    /// Valori ricavati eseguendo il codice prima della regola.
    @Test func longPushPullLegsMuscularLoad() throws {
        let store = try FitnessStore()
        let (sessions, _) = pushPullLegs(store, startDaysAgo: 120)
        let l = TrainingLoadEngine.muscularLoad(sessions: sessions, days: 121, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.state() == .maintenance)
        #expect(l.optimal() == 17...27)
        #expect(l.distribution(days: 30).map(\.1) == [0, 0, 7, 15, 8, 0, 0])
    }

    /// Sforzo che sale per 3 settimane (20 → 60) e poi una settimana dura (80). I 4 giorni senza sforzo mancano
    /// (fase 5): non abbassano il carico cronico.
    @Test func risingStrainCardioLoad() {
        let today = Fixtures.calendar.startOfDay(for: Fixtures.now)
        let strains: [Double?] = (0..<60).map { i in
            switch i {
            case ..<32: return i % 7 == 6 ? nil : 20
            case ..<53: return 20 + Double(i - 32) * 2
            default: return 80
            }
        }
        let days = strains.enumerated().map { i, s in
            Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: i - 59, to: today)!, strain: s)
        }
        let l = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(close(l.acute, 67.05991301808753))
        #expect(close(l.chronic, 26.16199540546082))
        #expect(l.optimal() == 21...34)
        // senza allenamenti in Salute le sessioni sono 0: lo stato è sempre "Calibrazione"
        #expect(l.state() == .calibration)
        // con un allenamento di 40 minuti un giorno sì e uno no, lo stato vero
        let withWorkouts = days.enumerated().map { i, d in
            var d = d
            if i % 2 == 1 { d.workouts = [Fixtures.workout(at: d.date.addingTimeInterval(8 * 3600), minutes: 40)] }
            return d
        }
        let withSessions = TrainingLoadEngine.cardioLoad(from: withWorkouts, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(withSessions.sessions42 >= 10 && withSessions.sessions28 > 0)
        #expect(withSessions.state() == .excessive)
        #expect(withSessions.distribution(days: 30).map(\.1) == [1, 0, 0, 4, 4, 2, 19])
    }
}
