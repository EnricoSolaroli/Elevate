import Foundation
import Testing
@testable import Elevate

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

/// Test di proprietà di `ScoreEngine`: range, monotonia, casi limite.
/// I valori esatti (caratterizzazione) stanno in un file a parte.

private func factor(_ score: Double, weight: Double) -> ScoreFactor {
    ScoreFactor(name: "f", detail: "", score: score, weight: weight)
}

@Suite("Funzioni di base")
struct BaseFunctionTests {
    @Test(arguments: [-1e9, -500, -0.1, 0, 37.5, 100, 100.1, 1e9])
    func clampStaysInRange(x: Double) {
        #expect((0...100).contains(ScoreEngine.clamp(x)))
    }

    @Test func fromZOfZeroIsFifty() {
        #expect(ScoreEngine.fromZ(0) == 50)
    }

    @Test func fromZIsInRangeAndMonotonic() {
        let zs = stride(from: -10.0, through: 10, by: 0.25).map { $0 }
        let values = zs.map(ScoreEngine.fromZ)
        #expect(values.allSatisfy { (0...100).contains($0) })
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test(arguments: [0, 1, 2])
    func rankIsFiftyWithShortHistory(count: Int) {
        let history = Array(repeating: 60.0, count: count)
        #expect(ScoreEngine.rank(90, in: history, higherIsBetter: true) == 50)
        #expect(ScoreEngine.rank(10, in: history, higherIsBetter: false) == 50)
    }

    @Test(arguments: [[60.0, 60, 60], Fixtures.history(30, mean: 60)])
    func rankIsInRangeAndMonotonic(history: [Double]) {
        let values = stride(from: 0.0, through: 150, by: 0.5).map {
            ScoreEngine.rank($0, in: history, higherIsBetter: true)
        }
        #expect(values.allSatisfy { (0...100).contains($0) })
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test(arguments: [20.0, 55, 60, 62.5, 64, 120])
    func rankDirectionsAreComplementary(value: Double) {
        let history = Fixtures.history(30, mean: 60)
        let up = ScoreEngine.rank(value, in: history, higherIsBetter: true)
        let down = ScoreEngine.rank(value, in: history, higherIsBetter: false)
        #expect(abs(up + down - 100) < 1e-9)
    }

    @Test func weightedIsNilWithoutWeight() {
        #expect(ScoreEngine.weighted([]) == nil)
        #expect(ScoreEngine.weighted([factor(80, weight: 0), factor(20, weight: 0)]) == nil)
    }

    @Test func weightedIsBetweenMinAndMaxFactor() throws {
        let factors = [factor(80, weight: 0.5), factor(20, weight: 0.3), factor(55, weight: 0.2), factor(100, weight: 0)]
        let value = try #require(ScoreEngine.weighted(factors)).value
        #expect(value >= 20 && value <= 100)
    }

    @Test(arguments: [0.0, 42, 100])
    func weightedOfEqualFactorsIsThatValue(score: Double) throws {
        let factors = [factor(score, weight: 0.6), factor(score, weight: 0.1), factor(score, weight: 0.3)]
        let value = try #require(ScoreEngine.weighted(factors)).value
        #expect(abs(value - score) < 1e-9)
    }

    @Test func optimalStrainIsNilWithoutRecovery() {
        #expect(ScoreEngine.optimalStrain(recovery: nil) == nil)
    }

    @Test(arguments: stride(from: 0.0, through: 100, by: 5).map { $0 })
    func optimalStrainIsOrderedAndInRange(recovery: Double) throws {
        let range = try #require(ScoreEngine.optimalStrain(recovery: recovery))
        #expect(range.lowerBound <= range.upperBound)
        #expect((0...100).contains(range.lowerBound) && (0...100).contains(range.upperBound))
    }
}

@Suite("Sonno")
struct SleepTests {
    let base: TimeInterval = 450 * 60          // fabbisogno di base 7 h 30'
    let today = Fixtures.calendar.startOfDay(for: Fixtures.now)

    private func daysAgo(_ n: Int) -> Date {
        Fixtures.calendar.date(byAdding: .day, value: -n, to: today)!
    }

    // MARK: sleepDebt

    @Test func debtIsZeroWithoutNights() {
        #expect(ScoreEngine.sleepDebt(base: base, history: [], before: today, calendar: Fixtures.calendar) == 0)
    }

    @Test func debtIsZeroWhenSleepingExactlyTheBase() {
        let history = Fixtures.nightHistory(count: 7, before: today, asleepMinutes: 450)
        #expect(ScoreEngine.sleepDebt(base: base, history: history, before: today, calendar: Fixtures.calendar) == 0)
    }

    @Test func debtIgnoresNightsOlderThanSevenDaysAndFromTheDayOn() {
        let short = [8, 9, 30].map { Fixtures.typicalNight(wakeDay: daysAgo($0), asleepMinutes: 240) }
                  + [0, -1].map { Fixtures.typicalNight(wakeDay: daysAgo($0), asleepMinutes: 240) }
        let inWindow = Fixtures.nightHistory(count: 7, before: today, asleepMinutes: 450)
        #expect(ScoreEngine.sleepDebt(base: base, history: short + inWindow, before: today, calendar: Fixtures.calendar) == 0)
    }

    @Test(arguments: [300, 360, 420, 450, 480, 540])
    func sleepingLessNeverLowersTheDebt(minutes: Int) {
        let debt = { (m: Int) in
            ScoreEngine.sleepDebt(base: self.base, history: Fixtures.nightHistory(count: 7, before: self.today, asleepMinutes: m),
                                  before: self.today, calendar: Fixtures.calendar)
        }
        #expect(debt(minutes - 30) >= debt(minutes))
    }

    // MARK: sleepNeed

    private func need(nightsOf minutes: Int, strain: Double?) -> TimeInterval {
        ScoreEngine.sleepNeed(base: base, history: Fixtures.nightHistory(count: 7, before: today, asleepMinutes: minutes),
                              before: today, strainYesterday: strain, calendar: Fixtures.calendar)
    }

    @Test(arguments: [450, 480, 600])
    func needIsTheBaseWithoutDebt(minutes: Int) {
        #expect(need(nightsOf: minutes, strain: nil) == base)
    }

    @Test(arguments: [120, 300, 450, 600], [nil, 0, 60, 80, 100] as [Double?])
    func needStaysBetweenBaseAndBasePlusNinetyMinutes(minutes: Int, strain: Double?) {
        let n = need(nightsOf: minutes, strain: strain)
        #expect(n >= base && n <= base + 90 * 60)
    }

    @Test(arguments: [0.0, 30, 60])
    func lowStrainYesterdayChangesNothing(strain: Double) {
        #expect(need(nightsOf: 400, strain: strain) == need(nightsOf: 400, strain: nil))
    }

    @Test func higherStrainYesterdayNeverLowersTheNeed() {
        let needs = stride(from: 0.0, through: 100, by: 5).map { need(nightsOf: 400, strain: $0) }
        #expect(zip(needs, needs.dropFirst()).allSatisfy { $0 <= $1 })
    }

    // MARK: sleep

    private func score(_ night: SleepNight?, history: [SleepNight] = [], requireRecent: Bool = true,
                       now: Date = Fixtures.now) -> Score? {
        ScoreEngine.sleep(night: night, history: history, need: base, requireRecent: requireRecent,
                          now: now, calendar: Fixtures.calendar)
    }

    @Test func noNightNoScore() {
        #expect(score(nil) == nil)
    }

    @Test func noSleepNoScore() {
        let awakeOnly = Fixtures.night(bedtime: Fixtures.date(2026, 3, 9, 23), [(.awake, 480)])
        #expect(score(awakeOnly) == nil)
    }

    @Test(arguments: [0, 1])
    func recentNightHasAScore(daysAgo n: Int) {
        #expect(score(Fixtures.typicalNight(wakeDay: daysAgo(n))) != nil)
    }

    @Test(arguments: [2, 5, 30])
    func oldNightHasAScoreOnlyWithoutRequireRecent(daysAgo n: Int) {
        let night = Fixtures.typicalNight(wakeDay: daysAgo(n))
        #expect(score(night) == nil)
        #expect(score(night, requireRecent: false) != nil)
    }

    /// 25 ottobre 2026 a Roma si torna all'ora solare (giorno di 25 ore): "ieri" deve restare ieri.
    @Test func yesterdayAcrossDaylightSavingChange() {
        let night = Fixtures.typicalNight(wakeDay: Fixtures.date(2026, 10, 25))
        #expect(score(night, now: Fixtures.date(2026, 10, 26, 0, 30)) != nil)
        #expect(score(night, now: Fixtures.date(2026, 10, 27, 0, 30)) == nil)
    }

    @Test(arguments: [30, 240, 420, 450, 600, 900])
    func scoreIsInRange(minutes: Int) throws {
        let history = Fixtures.nightHistory(count: 14, before: today)
        let value = try #require(score(Fixtures.typicalNight(wakeDay: today, asleepMinutes: minutes), history: history)).value
        #expect((0...100).contains(value))
    }

    @Test(arguments: [0, 14])
    func moreSleepAtTheEndNeverLowersTheScore(historyCount: Int) throws {
        let history = Fixtures.nightHistory(count: historyCount, before: today)
        let bedtime = Fixtures.date(2026, 3, 9, 23)
        let segments: [(SleepStage, Int)] = [(.core, 20), (.deep, 50), (.awake, 25), (.rem, 70), (.core, 160)]
        let values = try [0, 15, 30, 60, 90, 120].map { extra in
            try #require(score(Fixtures.night(bedtime: bedtime, segments + [(.core, extra)]), history: history)).value
        }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }
}

/// Qui senza allenamenti: quelli sono in WorkoutEffectTests.
@Suite("Recupero, sforzo, stress, energia")
struct RecoveryStrainStressEnergyTests {
    let hrvHistory = Fixtures.history(30, mean: 55, spread: 8)
    let rhrHistory = Fixtures.history(30, mean: 52, spread: 3)

    private func isMonotonic(_ values: [Double], increasing: Bool) -> Bool {
        zip(values, values.dropFirst()).allSatisfy { increasing ? $0 <= $1 : $0 >= $1 }
    }

    // MARK: recovery

    @Test func recoveryIsNilWithShortHistories() {
        let short = Fixtures.history(2, mean: 55)
        #expect(ScoreEngine.recovery(hrv: 60, hrvHistory: short, restingHR: 50, rhrHistory: short, sleep: nil) == nil)
        #expect(ScoreEngine.recovery(hrv: nil, hrvHistory: hrvHistory, restingHR: 50, rhrHistory: short, sleep: nil) == nil)
        #expect(ScoreEngine.recovery(hrv: nil, hrvHistory: hrvHistory, restingHR: nil, rhrHistory: rhrHistory, sleep: nil) == nil)
    }

    @Test(arguments: [(20.0, 70.0), (55, 52), (120, 40), (55, 90)])
    func recoveryIsInRange(hrv: Double, rhr: Double) throws {
        let sleep = Score(value: 100, factors: [])
        let value = try #require(ScoreEngine.recovery(hrv: hrv, hrvHistory: hrvHistory, restingHR: rhr, rhrHistory: rhrHistory,
                                                      respiratory: 14, respHistory: Fixtures.history(30, mean: 15, spread: 1),
                                                      temperature: 36.9, tempHistory: Fixtures.history(30, mean: 36.4, spread: 0.2),
                                                      sleep: sleep)).value
        #expect((0...100).contains(value))
    }

    @Test func moreHRVNeverLowersRecovery() throws {
        let values = try stride(from: 10.0, through: 150, by: 2).map {
            try #require(ScoreEngine.recovery(hrv: $0, hrvHistory: hrvHistory, restingHR: 52, rhrHistory: rhrHistory, sleep: nil)).value
        }
        #expect(isMonotonic(values, increasing: true))
    }

    @Test func higherRestingHRNeverRaisesRecovery() throws {
        let values = try stride(from: 35.0, through: 90, by: 1).map {
            try #require(ScoreEngine.recovery(hrv: 55, hrvHistory: hrvHistory, restingHR: $0, rhrHistory: rhrHistory, sleep: nil)).value
        }
        #expect(isMonotonic(values, increasing: false))
    }

    @Test func recoveryWithoutHRVIsMarkedPartial() throws {
        let partial = try #require(ScoreEngine.recovery(hrv: nil, hrvHistory: hrvHistory, restingHR: 52, rhrHistory: rhrHistory, sleep: nil))
        #expect(partial.isPartial)
        #expect(partial.note?.hasPrefix("Parziale") == true)
        // con la VFC ma senza abbastanza storia per confrontarla vale lo stesso
        #expect(try #require(ScoreEngine.recovery(hrv: 55, hrvHistory: [50, 60], restingHR: 52, rhrHistory: rhrHistory, sleep: nil)).isPartial)
        let full = try #require(ScoreEngine.recovery(hrv: 55, hrvHistory: hrvHistory, restingHR: 52, rhrHistory: rhrHistory, sleep: nil))
        #expect(!full.isPartial)
        #expect(full.note == nil)
    }

    // MARK: sforzo (FC massima 190: il 54% è 102,6 bpm)

    private func load(_ hr: [IntradayPoint], _ workouts: [HealthWorkout] = [], energy: Double? = nil) -> ScoreEngine.StrainLoad {
        ScoreEngine.strainLoad(heartRate: hr, maxHR: 190, activeEnergy: energy, workouts: workouts)
    }
    private let eight = Fixtures.date(2026, 3, 10, 8)

    @Test func strainIsNilWithoutData() {
        #expect(ScoreEngine.strain(heartRate: [], maxHR: 190, activeEnergy: nil) == nil)
    }

    @Test func calmDayWithoutWorkoutsIsZeroStrain() throws {
        let calm = Fixtures.constantHR(70, count: 600)
        #expect(try #require(ScoreEngine.strain(heartRate: calm, maxHR: 190, activeEnergy: 0)).value == 0)
        #expect(try #require(ScoreEngine.strain(heartRate: [], maxHR: 190, activeEnergy: 0)).value == 0)
    }

    @Test func outsideWorkoutsOnlyMinutesAboveTheThresholdCount() {
        // 30 minuti a 100 bpm (sotto il 54%) e 30 a 110 (sopra): contano solo i secondi, 3 punti al minuto
        let l = load(Fixtures.steppedHR([(100, 30), (110, 30)]))
        #expect(l.activeMinutes == 30)
        #expect(l.active == 90)
        #expect(l.workout == 0 && l.estimated == 0 && l.energy == 0)
    }

    @Test func workoutMinutesCountEvenBelowHalfTheMax() {
        // camminata a 80 bpm registrata come allenamento: pesa poco, ma non zero
        let l = load(Fixtures.constantHR(80, count: 40), [Fixtures.workout(at: eight, minutes: 40)])
        #expect(l.workoutMinutes == 40)
        #expect(l.workout > 0 && l.workout < 40)
        #expect(l.active == 0)
    }

    @Test func weightIsOneAtHalfTheMaxAndGrows() {
        #expect(ScoreEngine.strainWeight(0.5) == 1)
        let weights = stride(from: 0.3, through: 1.0, by: 0.05).map(ScoreEngine.strainWeight)
        #expect(isMonotonic(weights, increasing: true))
    }

    @Test func higherHeartRateInAWorkoutNeverLowersStrain() {
        let w = Fixtures.workout(at: eight, minutes: 40)
        let values = stride(from: 60.0, through: 200, by: 10).map { load(Fixtures.constantHR($0, count: 40), [w]).total }
        #expect(isMonotonic(values, increasing: true))
    }

    @Test(arguments: [1, 2, 5, 10])
    func sameDayGivesTheSameLoadAtAnyResolution(step: Int) {
        // oggi il battito arriva a 1 minuto, i giorni passati a 10: il carico non deve dipendere da questo
        let w = Fixtures.workout(at: eight, minutes: 60)
        let fine = load(Fixtures.steppedHR([(150, 60), (115, 60)], step: 1), [w])
        let coarse = load(Fixtures.steppedHR([(150, 60 / step), (115, 60 / step)], step: step), [w])
        #expect(close(fine.total, coarse.total))
        #expect(close(fine.workoutMinutes, 60) && close(fine.activeMinutes, 60))
    }

    @Test func caloriesCountOnlyWithoutAnyHeartRate() {
        #expect(load([], energy: 480).energy == 10)
        #expect(load(Fixtures.constantHR(70, count: 30), energy: 480).energy == 0)
    }

    @Test func maxHeartRateFromSettingOrAge() {
        #expect(ScoreEngine.maxHeartRate(age: 21, custom: 0) == 199)
        // senza età in Salute si assume 30 anni
        #expect(ScoreEngine.maxHeartRate(age: nil, custom: 0) == 190)
        // il valore scelto a mano vince sull'età
        #expect(ScoreEngine.maxHeartRate(age: 21, custom: 194) == 194)
    }

    @Test func aLowerMaxHeartRateRaisesStrain() throws {
        let hr = Fixtures.constantHR(140, count: 40)
        let w = Fixtures.workout(at: eight, minutes: 40)
        let low = try #require(ScoreEngine.strain(heartRate: hr, maxHR: 180, activeEnergy: nil, workouts: [w])).value
        let high = try #require(ScoreEngine.strain(heartRate: hr, maxHR: 200, activeEnergy: nil, workouts: [w])).value
        #expect(low > high)
    }

    @Test func strainValueIsMonotonicAndBelowHundred() {
        // oltre ~9.000 punti (36 volte la scala) il valore arrotonda a 100 esatto: nessuna giornata ci arriva
        let values = stride(from: 0.0, through: 8_000, by: 10).map(ScoreEngine.strainValue)
        #expect(values.first == 0)
        #expect(values.allSatisfy { $0 >= 0 && $0 < 100 })
        #expect(isMonotonic(values, increasing: true))
    }

    @Test func strainLoadIsTheInverseOfStrainValue() {
        for load in [0.0, 10, 100, 250, 600] {
            #expect(close(ScoreEngine.strainLoad(value: ScoreEngine.strainValue(load: load)), load))
        }
    }

    // MARK: stress

    @Test func stressIsNilWithoutBeatsOrRestingHR() {
        let hr = Fixtures.constantHR(70, count: 10)
        #expect(ScoreEngine.stress(heartRate: [], restingHR: 50, hrvToday: nil, hrvHistory: [], workouts: [], night: nil) == nil)
        #expect(ScoreEngine.stress(heartRate: hr, restingHR: nil, hrvToday: nil, hrvHistory: [], workouts: [], night: nil) == nil)
    }

    @Test(arguments: [nil, 20, 55, 150] as [Double?])
    func stressValuesAreInRange(hrvToday: Double?) throws {
        let hr = Fixtures.steppedHR([(30, 5), (45, 5), (70, 5), (110, 5), (220, 5)])
        let result = try #require(ScoreEngine.stress(heartRate: hr, restingHR: 50, hrvToday: hrvToday, hrvHistory: hrvHistory,
                                                     workouts: [], night: nil))
        #expect(result.points.allSatisfy { (0...100).contains($0.value) })
        for v in [result.latest, result.min, result.max, result.mean, result.awake] {
            #expect((0...100).contains(try #require(v)))
        }
    }

    @Test func higherHeartRateNeverLowersStress() throws {
        let means = try stride(from: 40.0, through: 200, by: 5).map { bpm in
            try #require(ScoreEngine.stress(heartRate: Fixtures.constantHR(bpm, count: 10), restingHR: 50, hrvToday: 45,
                                            hrvHistory: hrvHistory, workouts: [], night: nil)?.mean)
        }
        #expect(isMonotonic(means, increasing: true))
    }

    @Test(arguments: [1, 5])
    func stressMinutesAddUpToPointsTimesStep(step: Int) throws {
        let hr = Fixtures.steppedHR([(50, 7), (70, 5), (95, 9)], step: step)
        let m = try #require(ScoreEngine.stress(heartRate: hr, restingHR: 50, hrvToday: nil, hrvHistory: [],
                                                workouts: [], night: nil)).minutes
        #expect(m.low + m.moderate + m.high == hr.count * step)
    }

    // MARK: energy

    private func energy(recovery: Double? = 70, sleep: Double? = 80, strain: Double? = 20, awakeHours: Double?) -> Double? {
        ScoreEngine.energy(recovery: recovery, sleep: sleep, strain: strain,
                           wakeTime: awakeHours.map { Fixtures.now.addingTimeInterval(-$0 * 3600) }, now: Fixtures.now)
    }

    @Test func energyIsNilWithoutRecoveryAndSleep() {
        #expect(energy(recovery: nil, sleep: nil, awakeHours: 2) == nil)
    }

    @Test(arguments: [(nil, 100.0), (100, nil), (0, 0), (100, 100)] as [(Double?, Double?)])
    func energyIsInRange(recovery: Double?, sleep: Double?) throws {
        for hours in [nil, -3, 0, 4, 16, 30] as [Double?] {
            for strain in [nil, 0, 50, 100] as [Double?] {
                let value = try #require(energy(recovery: recovery, sleep: sleep, strain: strain, awakeHours: hours))
                #expect((0...100).contains(value))
            }
        }
    }

    @Test func moreHoursAwakeNeverRaiseEnergy() throws {
        let values = try stride(from: 0.0, through: 24, by: 0.5).map { try #require(energy(awakeHours: $0)) }
        #expect(isMonotonic(values, increasing: false))
    }

    @Test func moreStrainNeverRaisesEnergy() throws {
        let values = try stride(from: 0.0, through: 100, by: 5).map { try #require(energy(strain: $0, awakeHours: 3)) }
        #expect(isMonotonic(values, increasing: false))
    }
}
