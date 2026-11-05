import Foundation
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
            n: n, today: today, base: 8 * 3600, age: 30, nights: [],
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
