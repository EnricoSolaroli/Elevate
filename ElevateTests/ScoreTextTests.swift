import Foundation
import Testing
@testable import Elevate

/// Testi mostrati accanto ai punteggi: un dato mancante non deve diventare 0.
@Suite("Testi dei punteggi")
struct ScoreTextTests {
    @Test(arguments: ScoreKind.allCases)
    func missingScoreIsWaitingForData(kind: ScoreKind) {
        #expect(kind.ringSubtitle(value: nil, stressLevel: "Basso") == "In attesa dei dati")
    }

    @Test(arguments: [(0.0, "Affaticato"), (33.99, "Affaticato"), (34, "Nella norma"), (66.99, "Nella norma"),
                      (67, "Recuperato"), (100, "Recuperato")])
    func recoveryBands(value: Double, expected: String) {
        #expect(ScoreKind.recovery.ringSubtitle(value: value, stressLevel: nil) == expected)
    }

    @Test func otherKindsWithAValue() {
        #expect(ScoreKind.strain.ringSubtitle(value: 0, stressLevel: nil) == "Sforzo")
        #expect(ScoreKind.sleep.ringSubtitle(value: 80, stressLevel: nil) == "Qualità")
        #expect(ScoreKind.stress.ringSubtitle(value: 30, stressLevel: "Medio") == "Medio")
        #expect(ScoreKind.stress.ringSubtitle(value: 30, stressLevel: nil) == "Stress")
    }
}

/// Data accanto al valore delle schede trend e niente giudizio con un dato vecchio.
@Suite("Schede trend: giorno del valore")
struct TrendCardDayTests {
    private let reference = Fixtures.calendar.startOfDay(for: Fixtures.now)

    private func daysAgo(_ n: Int, hour: Int = 9) -> Date {
        Fixtures.daysAgo(n, hour: hour)
    }

    @Test func sameDayOrLaterHasNoLabel() {
        #expect(TrendCard.dayLabel(of: Fixtures.now, reference: reference, calendar: Fixtures.calendar) == nil)
        #expect(TrendCard.dayLabel(of: daysAgo(0, hour: 23), reference: reference, calendar: Fixtures.calendar) == nil)
        #expect(TrendCard.dayLabel(of: daysAgo(-1), reference: reference, calendar: Fixtures.calendar) == nil)
    }

    @Test func yesterdayAndOlder() {
        #expect(TrendCard.dayLabel(of: daysAgo(1), reference: reference, calendar: Fixtures.calendar) == "ieri")
        let older = TrendCard.dayLabel(of: daysAgo(3), reference: reference, calendar: Fixtures.calendar)
        #expect(older != nil && older != "ieri")
    }

    @Test(arguments: [(0, false), (7, false), (8, true), (40, true)])
    func staleAfterSevenDays(days: Int, stale: Bool) {
        #expect(TrendCard.isStale(daysAgo(days), reference: reference, calendar: Fixtures.calendar) == stale)
    }

    private func card(lastDaysAgo: Int) -> TrendCard {
        // 30 giorni stabili a 50, poi l'ultimo valore molto più basso
        let values = (0..<30).map { DailyValue(date: daysAgo(lastDaysAgo + 30 - $0), value: 50 + Double($0 % 3)) }
            + [DailyValue(date: daysAgo(lastDaysAgo), value: 20)]
        return TrendCard(title: "Test", icon: "heart", values: values, format: { "\($0)" }, higherIsBetter: true,
                         referenceDay: reference)
    }

    @Test func recentValueIsJudged() {
        #expect(card(lastDaysAgo: 1).status.0 == "Inferiore alla norma")
        #expect(card(lastDaysAgo: 7).status.0 == "Inferiore alla norma")
    }

    @Test func oldValueIsNotJudged() {
        #expect(card(lastDaysAgo: 8).status.0 == "Nessun dato recente")
        #expect(card(lastDaysAgo: 8).latestDayLabel != nil)
    }
}
