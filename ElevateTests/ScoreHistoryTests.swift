import Foundation
import HealthKit
import Testing
@testable import Elevate

/// `ScoreHistory.compute` usa `Calendar.current`: qui le date si costruiscono con lo stesso calendario.
@Suite("Storico dei punteggi")
struct ScoreHistoryTests {
    private let cal = Calendar.current
    private var today: Date { cal.startOfDay(for: Fixtures.now) }
    private let n = 5

    private func days(_ back: ClosedRange<Int>) -> [Date] {
        back.reversed().map { cal.date(byAdding: .day, value: -$0, to: today)! }
    }

    /// Battito ogni 10 minuti dalle 8 alle 20 di ogni giorno (come la query dello storico).
    private func beats(on day: Date) -> [IntradayPoint] {
        (0..<72).map { i in
            let t = day.addingTimeInterval(8 * 3600 + Double(i) * 600)
            return IntradayPoint(date: t, avg: 75, low: 70, high: 80)
        }
    }

    private func input(hr: [IntradayPoint], hrToday: [IntradayPoint]) -> ScoreHistory.ScoreInput {
        ScoreHistory.ScoreInput(
            n: n, today: today, base: 8 * 3600, maxHR: 190, nights: [],
            hrv: [], rhr: days(0...40).map { DailyValue(date: $0, value: 55) }, resp: [], temp: [],
            energy: [], steps: [], workouts: [], hr: hr, hrToday: hrToday, hrvRaw: [])
    }

    @Test func pastDaysHaveStressWhenTheHistoryHasBeats() {
        let result = ScoreHistory.compute(input(hr: days(0...(n - 1)).flatMap(beats), hrToday: []))
        #expect(result.count == n)
        #expect(result.allSatisfy { $0.stress != nil && $0.strain != nil })
    }

    /// Il sintomo del bug 3: se la query del battito dello storico restituisce [] (anche per un errore
    /// trasformato in [] da `try?`), lo stress resta solo per oggi, che ha la sua query.
    @Test func withoutHistoryBeatsOnlyTodayHasStress() {
        let result = ScoreHistory.compute(input(hr: [], hrToday: beats(on: today)))
        #expect(result.map { $0.stress != nil } == [false, false, false, false, true])
    }
}

/// Fonte finta: i dati di `MockHealth`, ma la lettura del battito fallisce per gli intervalli che toccano `failing`
/// (come l'HKError 3 dell'iPhone sulla query lunga). `failAll` fa fallire ogni query che può fallire.
final class FlakyHealth: HealthDataSource, @unchecked Sendable {
    private let base = MockHealth()
    var failing: DateInterval?
    var failAll = false
    struct Failure: Error {}

    private func check() throws { if failAll { throw Failure() } }

    func requestAuthorization() async throws {}
    func sleepNights(days: Int) async throws -> [SleepNight] { try check(); return try await base.sleepNights(days: days) }
    func daily(_ metric: Metric, days: Int) async throws -> [DailyValue] { try check(); return try await base.daily(metric, days: days) }
    func dailySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [DailyValue] {
        await base.dailySum(identifier, unit: unit, days: days)
    }
    func temperature(days: Int) async throws -> (Metric, [DailyValue]) { try check(); return try await base.temperature(days: days) }
    func total(_ metric: Metric, on day: Date) async -> Double? { await base.total(metric, on: day) }
    func age() -> Int? { base.age() }
    func intradayHeartRate(on day: Date, minutes: Int) async throws -> [IntradayPoint] {
        try check(); return try await base.intradayHeartRate(on: day, minutes: minutes)
    }
    func heartRate(from start: Date, to end: Date, minutes: Int) async throws -> [IntradayPoint] {
        try check()
        if let failing, failing.intersects(DateInterval(start: start, end: end)) { throw Failure() }
        return try await base.heartRate(from: start, to: end, minutes: minutes)
    }
    func hrvSamples(from start: Date, to end: Date) async -> [(date: Date, value: Double)] { await base.hrvSamples(from: start, to: end) }
    func stepSources() async -> [StepSource] { await base.stepSources() }
    func stepBreakdown(for day: Date) async -> StepBreakdown { await base.stepBreakdown(for: day) }
    func workouts(days: Int) async throws -> [HealthWorkout] { try check(); return try await base.workouts(days: days) }
    func saveManualWorkout(_ type: HKWorkoutActivityType, start: Date, end: Date, activeKcal: Double, metadata: [String: Any]) async throws {}
    func saveStrengthWorkout(start: Date, end: Date) async {}
    func saveBodyMass(_ kg: Double, date: Date) async throws {}
    func removeDuplicateWorkouts(days: Int) async {}
    func externalFoods(from start: Date, to end: Date) async -> [ExternalFood] { [] }
    func externalFoods(on day: Date) async -> [ExternalFood] { [] }
    func saveNutrition(_ record: NutritionRecord) async {}
    func deleteNutrition(id: UUID) async {}
}

/// Bug 3: la lettura del battito dello storico a blocchi, con gli errori che non svuotano tutto.
@MainActor
@Suite("Battito dello storico a blocchi")
struct HeartRateBlocksTests {
    private let cal = Calendar.current
    private var today: Date { cal.startOfDay(for: .now) }
    private func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: today)! }

    @Test func blocksCoverTheWholeRangeWithoutDuplicates() async {
        let start = daysAgo(95), end = Date.now
        let whole = try! await MockHealth().heartRate(from: start, to: end, minutes: 10)
        let blocks = await ScoreHistory.heartRateInBlocks(from: start, to: end) { a, b in
            try await MockHealth().heartRate(from: a, to: b, minutes: 10)
        }
        #expect(blocks.failures.isEmpty)
        #expect(blocks.points.map(\.date) == whole.map(\.date))
    }

    @Test func aFailingBlockDoesNotEmptyTheOthers() async {
        let start = daysAgo(95)
        let blocks = await ScoreHistory.heartRateInBlocks(from: start, to: .now) { a, b in
            if a == start { throw FlakyHealth.Failure() }
            return try await MockHealth().heartRate(from: a, to: b, minutes: 10)
        }
        #expect(blocks.failures.count == 1)
        #expect(blocks.failures.first?.interval.start == start)
        #expect(blocks.points.first.map { $0.date >= start.addingTimeInterval(30 * 86_400) } == true)
    }

    @Test func otherDaysKeepStressAndStrainWhenABlockFails() async {
        // fallisce il battito tra 50 e 45 giorni fa: cade in un blocco solo, gli altri giorni hanno i punteggi
        let source = FlakyHealth()
        source.failing = DateInterval(start: daysAgo(50), end: daysAgo(45))
        let history = ScoreHistory(health: source)
        await history.load(days: 90)
        let days = history.days
        #expect(days.count == 90)
        let missing = days.filter(\.heartRateUnavailable)
        #expect(!missing.isEmpty && missing.count <= ScoreHistory.heartRateBlockDays + 1)
        #expect(missing.allSatisfy { $0.stress == nil && $0.heartRate.isEmpty })
        let others = days.filter { !$0.heartRateUnavailable }
        #expect(others.count >= 90 - ScoreHistory.heartRateBlockDays - 1)
        #expect(others.allSatisfy { $0.stress != nil && $0.strain != nil })
    }

    @Test func aFailedLoadKeepsThePreviousData() async {
        let source = FlakyHealth()
        let history = ScoreHistory(health: source)
        await history.load(days: 30)
        let before = history.days.map { $0.stress?.mean }
        #expect(before.allSatisfy { $0 != nil })
        source.failAll = true
        await history.load(days: 30)
        #expect(history.days.map { $0.stress?.mean } == before)
        #expect(history.days.allSatisfy { !$0.heartRateUnavailable })
    }

    @Test func mergeMarksOnlyFailedDaysWithoutBeats() {
        let failed = DateInterval(start: daysAgo(10), end: daysAgo(5))
        let previous = [IntradayPoint(date: daysAgo(8).addingTimeInterval(3600 * 9), avg: 70, low: 65, high: 75),
                        IntradayPoint(date: daysAgo(2).addingTimeInterval(3600 * 9), avg: 70, low: 65, high: 75)]
        let fresh = [IntradayPoint(date: daysAgo(3).addingTimeInterval(3600 * 9), avg: 72, low: 66, high: 78)]
        let merged = ScoreHistory.mergeHeartRate(fresh, failed: [failed], previous: previous)
        // del precedente si tiene solo il punto dentro il blocco fallito
        #expect(merged.points.map(\.date) == [previous[0].date, fresh[0].date])
        #expect(merged.missingDays == Set([10, 9, 7, 6].map(daysAgo)))
        #expect(ScoreHistory.mergeHeartRate(fresh, failed: [], previous: previous).missingDays.isEmpty)
    }
}
