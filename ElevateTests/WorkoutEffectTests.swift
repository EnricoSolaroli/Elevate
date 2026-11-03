import Foundation
import HealthKit
import Testing
@testable import Elevate

/// Gli allenamenti di Salute nei punteggi: sforzo, stress, focus cardio e carico cardio.
/// Possibili da quando il protocollo dati usa `HealthWorkout` al posto di `HKWorkout`.

/// Minuti per zona letti dai fattori dello sforzo ("15 min · ×2").
private func zoneMinutes(_ score: Score) -> [Int] {
    score.factors.prefix(5).map { Int($0.detail.split(separator: " ").first ?? "") ?? -1 }
}

@Suite("Sforzo e stress con allenamenti")
struct WorkoutStrainStressTests {
    private let morning = Fixtures.date(2026, 3, 10, 8)
    private let evening = Fixtures.date(2026, 3, 10, 18)

    private func strain(_ workouts: [HealthWorkout], heartRate: [IntradayPoint] = []) throws -> Score {
        try #require(ScoreEngine.strain(heartRate: heartRate, restingHR: 60, age: 30, activeEnergy: nil, workouts: workouts))
    }

    // MARK: sforzo

    @Test func workoutsAloneGiveAStrain() {
        let w = Fixtures.workout(at: evening, minutes: 40)
        #expect(ScoreEngine.strain(heartRate: [], restingHR: 60, age: 30, activeEnergy: nil, workouts: [w]) != nil)
    }

    @Test func manualGameCountsWarmupInZoneTwoAndPlayedInZoneFour() throws {
        let game = Fixtures.workout(.basketball, at: evening, minutes: 90, averageBPM: 170, warmup: 15, played: 30)
        #expect(zoneMinutes(try strain([game])) == [0, 15, 0, 30, 0])
    }

    @Test func manualGameNeedsBothKeys() throws {
        // solo il riscaldamento: non è una partita, vale la stima dalla durata (senza battito: zona 1)
        let w = Fixtures.workout(.basketball, at: evening, minutes: 40, warmup: 15)
        #expect(zoneMinutes(try strain([w])) == [40, 0, 0, 0, 0])
    }

    @Test func workoutWithoutAverageCountsInZoneOne() throws {
        #expect(zoneMinutes(try strain([Fixtures.workout(at: evening, minutes: 40)])) == [40, 0, 0, 0, 0])
    }

    @Test func workoutBelowHalfTheReserveCountsNothing() throws {
        // riposo 60, massima 190: 80 bpm è il 15% della riserva
        let w = Fixtures.workout(at: evening, minutes: 40, averageBPM: 80)
        let s = try strain([w])
        #expect(zoneMinutes(s) == [0, 0, 0, 0, 0])
        #expect(s.value == 0)
    }

    @Test func higherAverageNeverLowersStrain() throws {
        let values = try stride(from: 60.0, through: 200, by: 5).map {
            try strain([Fixtures.workout(at: evening, minutes: 40, averageBPM: $0)]).value
        }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(values.last! > values.first!)
    }

    @Test func zoneFromAverageStaysInOneToFive() throws {
        for bpm in stride(from: 125.0, through: 260, by: 5) {
            let m = zoneMinutes(try strain([Fixtures.workout(at: evening, minutes: 40, averageBPM: bpm)]))
            #expect(m.reduce(0, +) == 40)
        }
    }

    @Test func workoutWithRecordedBeatsIsNotEstimated() throws {
        // battito calmo registrato durante l'allenamento: niente stima dalla durata
        let hr = Fixtures.constantHR(70, count: 60, from: morning)
        let during = Fixtures.workout(at: morning, minutes: 40)
        let later = Fixtures.workout(at: evening, minutes: 40)
        #expect(try strain([during], heartRate: hr).value == 0)
        #expect(try strain([later], heartRate: hr).value > 0)
    }

    @Test func fewerThanThreeBeatsStillEstimates() throws {
        let hr = Fixtures.constantHR(70, count: 2, from: morning)
        #expect(zoneMinutes(try strain([Fixtures.workout(at: morning, minutes: 40)], heartRate: hr)) == [40, 0, 0, 0, 0])
    }

    // MARK: stress

    @Test func stressExcludesFiveMinutesBeforeAndFifteenAfterAWorkout() throws {
        let hr = Fixtures.constantHR(90, count: 120, from: morning)
        let w = Fixtures.workout(at: Fixtures.date(2026, 3, 10, 9), minutes: 30)
        let result = try #require(ScoreEngine.stress(heartRate: hr, restingHR: 50, hrvToday: nil, hrvHistory: [],
                                                     workouts: [w], night: nil))
        let excluded = result.points.filter(\.isWorkout).map(\.date)
        #expect(excluded.first == Fixtures.date(2026, 3, 10, 8, 55))
        #expect(excluded.last == Fixtures.date(2026, 3, 10, 9, 45))
        #expect(excluded.count == 51)
        let m = result.minutes
        #expect(m.low + m.moderate + m.high == 120 - 51)
    }

    @Test func excludedPointsDoNotChangeTheMean() throws {
        // battito alto solo durante l'allenamento: la media resta quella del battito calmo
        let hr = Fixtures.steppedHR([(60, 30), (170, 30), (60, 60)], from: morning)
        let w = Fixtures.workout(at: Fixtures.date(2026, 3, 10, 8, 30), minutes: 29)
        let with = try #require(ScoreEngine.stress(heartRate: hr, restingHR: 50, hrvToday: nil, hrvHistory: [],
                                                   workouts: [w], night: nil))
        let calm = try #require(ScoreEngine.stress(heartRate: Fixtures.constantHR(60, count: 10), restingHR: 50,
                                                   hrvToday: nil, hrvHistory: [], workouts: [], night: nil))
        #expect(with.max == calm.max)
        #expect(abs(try #require(with.mean) - (try #require(calm.mean))) < 1e-9)
    }
}

@Suite("Allenamenti nel carico cardio e nel focus cardio")
struct WorkoutCardioTests {
    private let today = Fixtures.calendar.startOfDay(for: Fixtures.now)

    private func day(_ back: Int, strain: Double? = 50, workouts: [HealthWorkout] = []) -> DayScores {
        var d = Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: -back, to: today)!, strain: strain)
        d.workouts = workouts
        return d
    }

    // MARK: sessioni cardio

    @Test func cardioSessionsNeedTenMinutesAndCountInTheirWindow() {
        let days = (0..<60).reversed().map { back -> DayScores in
            switch back {
            case 3: return day(back, workouts: [Fixtures.workout(at: Fixtures.daysAgo(3), minutes: 9.99)])
            case 10, 30, 41, 43: return day(back, workouts: [Fixtures.workout(at: Fixtures.daysAgo(back), minutes: 10)])
            default: return day(back)
            }
        }
        let l = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.sessions42 == 3)
        #expect(l.sessions28 == 1)
    }

    @Test func enoughWorkoutsEndTheCalibration() {
        let days = (0..<60).reversed().map { back in
            day(back, workouts: back % 3 == 1 ? [Fixtures.workout(at: Fixtures.daysAgo(back, hour: 8), minutes: 40)] : [])
        }
        let l = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.sessions42 >= 10 && l.sessions28 > 0)
        #expect(l.state() == .maintenance)
    }

    @Test func exerciseMinutesSumsTheDurations() {
        let d = day(0, workouts: [Fixtures.workout(at: Fixtures.now, minutes: 30), Fixtures.workout(at: Fixtures.now, minutes: 45.5)])
        #expect(d.exerciseMinutes == 75)
    }

    // MARK: CardioFocus

    private var range: RangeOption {
        RangeOption(kind: .custom, start: Fixtures.calendar.date(byAdding: .day, value: -6, to: today)!, end: today)
    }

    private func focus(_ days: [DayScores], age: Int? = 30) -> [Int] {
        CardioFocus.compute(days: days, range: range, age: age).zoneMinutes
    }

    @Test func focusCountsOnlyBeatsDuringWorkouts() {
        var d = day(1, workouts: [Fixtures.workout(at: Fixtures.daysAgo(1, hour: 9), minutes: 59)])
        d.restingHR = 60
        // 3 ore di battito alto dalle 8: conta solo l'ora dell'allenamento (60 punti da un minuto)
        d.heartRate = Fixtures.constantHR(150, count: 180, from: Fixtures.daysAgo(1, hour: 8))
        let m = focus([d])
        #expect(m.reduce(0, +) == 60)
        #expect(m[0] == 0)
    }

    @Test func focusManualGameWithoutBeats() {
        let game = Fixtures.workout(.basketball, at: Fixtures.daysAgo(1), minutes: 90, warmup: 15, played: 30)
        #expect(focus([day(1, workouts: [game])]) == [0, 0, 15, 0, 30, 0])
    }

    @Test func focusWorkoutWithoutBeatsGoesToZoneOne() {
        #expect(focus([day(1, workouts: [Fixtures.workout(at: Fixtures.daysAgo(1), minutes: 40)])]) == [0, 40, 0, 0, 0, 0])
    }

    @Test func focusIgnoresDaysOutsideTheRange() {
        #expect(focus([day(10, workouts: [Fixtures.workout(at: Fixtures.daysAgo(10), minutes: 40)])]) == [0, 0, 0, 0, 0, 0])
    }

    @Test func focusWithoutAgeUsesThirty() {
        var d = day(1, workouts: [Fixtures.workout(at: Fixtures.daysAgo(1, hour: 9), minutes: 59)])
        d.heartRate = Fixtures.steppedHR([(120, 20), (150, 20), (175, 20)], from: Fixtures.daysAgo(1, hour: 9))
        #expect(focus([d], age: nil) == focus([d], age: 30))
        #expect(focus([d], age: nil) != focus([d], age: 60))
    }
}
