import Foundation
import Testing
@testable import Elevate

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
        // comportamento attuale, vedi TODO: con tutti i fattori a 100 weighted dà 100.00000000000001
        #expect(value >= -1e-9 && value <= 100 + 1e-9)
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
