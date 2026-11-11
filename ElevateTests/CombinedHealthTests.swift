import Foundation
import Testing
@testable import Elevate

/// Fonte combinata: Salute, più Google per il sonno recente e la VFC quando l'interruttore è acceso.
@Suite("Fonte combinata Salute + Google")
struct CombinedHealthTests {
    private struct Offline: Error {}
    private let base = MockHealth()

    private func night(_ day: Int, hours: Int, source: String) -> SleepNight {
        let date = Fixtures.date(2026, 3, day)
        let start = date.addingTimeInterval(-3600)
        return SleepNight(date: date, segments: [SleepSegment(start: start, end: start.addingTimeInterval(TimeInterval(hours * 3600)), stage: .core)],
                          source: source)
    }

    private func combined(enabled: Bool, nights: @escaping (Int) async throws -> [SleepNight] = { _ in [] },
                          hrv: @escaping (Int) async throws -> [DailyValue] = { _ in [] }) -> CombinedHealth {
        CombinedHealth(base: base, isEnabled: { enabled }, googleNights: nights, googleHRV: hrv)
    }

    // MARK: unione delle notti

    @Test func googleNightReplacesTheHealthNightOfTheSameDay() {
        let merged = CombinedHealth.mergeNights(health: [night(9, hours: 7, source: "Salute"), night(10, hours: 6, source: "Salute")],
                                                google: [night(10, hours: 8, source: "Google Health"), night(11, hours: 7, source: "Google Health")])
        #expect(merged.map(\.date) == [Fixtures.date(2026, 3, 9), Fixtures.date(2026, 3, 10), Fixtures.date(2026, 3, 11)])
        #expect(merged.map(\.source) == ["Salute", "Google Health", "Google Health"])
        // le notti non si sommano: per il 10 vale solo quella di Google
        #expect(merged[1].asleep == 8 * 3600)
    }

    @Test func withoutGoogleNightsHealthIsUnchanged() {
        let health = [night(9, hours: 7, source: "Salute"), night(10, hours: 6, source: "Salute")]
        #expect(CombinedHealth.mergeNights(health: health, google: []).map(\.asleep) == health.map(\.asleep))
    }

    // MARK: interruttore spento

    @Test func disabledIsJustHealth() async throws {
        let source = combined(enabled: false, nights: { _ in Issue.record("Google non va chiamato"); return [] },
                              hrv: { _ in Issue.record("Google non va chiamato"); return [] })
        #expect(try await source.sleepNights(days: 30).map(\.date) == base.sleepNights(days: 30).map(\.date))
        #expect(try await source.daily(.hrv, days: 30) == base.daily(.hrv, days: 30))
        let a = Fixtures.date(2026, 3, 1), b = Fixtures.date(2026, 3, 10)
        #expect(await source.hrvSamples(from: a, to: b).count == base.hrvSamples(from: a, to: b).count)
    }

    // MARK: interruttore acceso

    @Test func enabledAsksGoogleOnlyForRecentNights() async throws {
        var asked: [Int] = []
        let extra = night(11, hours: 7, source: "Google Health")
        let source = combined(enabled: true, nights: { days in asked.append(days); return [extra] })
        let nights = try await source.sleepNights(days: 400)
        #expect(asked == [CombinedHealth.recentNights])
        #expect(nights.contains { $0.date == extra.date && $0.source == "Google Health" })
        #expect(nights.count >= (try await base.sleepNights(days: 400)).count)
    }

    @Test func enabledUsesOnlyGoogleHRV() async throws {
        let google = [DailyValue(date: Fixtures.date(2026, 3, 9), value: 61), DailyValue(date: Fixtures.date(2026, 3, 10), value: 58)]
        let source = combined(enabled: true, hrv: { _ in google })
        #expect(try await source.daily(.hrv, days: 30) == google)
        // i campioni grezzi di Salute (Apple Watch) non si usano più
        #expect(await source.hrvSamples(from: Fixtures.date(2026, 3, 1), to: Fixtures.date(2026, 3, 10)).isEmpty)
        // le altre metriche restano di Salute
        #expect(try await source.daily(.restingHR, days: 30) == base.daily(.restingHR, days: 30))
    }

    @Test func sleepFallsBackToHealthWhenGoogleFails() async throws {
        let source = combined(enabled: true, nights: { _ in throw Offline() })
        #expect(try await source.sleepNights(days: 30).map(\.date) == base.sleepNights(days: 30).map(\.date))
    }

    @Test func hrvFailureIsNotHiddenBehindHealthValues() async {
        let source = combined(enabled: true, hrv: { _ in throw Offline() })
        await #expect(throws: Offline.self) { _ = try await source.daily(.hrv, days: 30) }
    }
}
