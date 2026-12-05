import Foundation
import Testing
@testable import Elevate

/// Calorie del giorno nel diario: quelle a mano sostituiscono gli alimenti e fanno media, gli sgarri no.
@Suite("Calorie del giorno")
struct DayCaloriesTests {
    private func day(_ d: Int) -> Date { Fixtures.date(2026, 11, d, 0) }

    @Test func manualReplacesLoggedFoods() {
        #expect(DayCalories.total(eaten: 600, manual: 3200) == 3200)
        #expect(DayCalories.total(eaten: nil, manual: 3200) == 3200)
    }

    @Test func withoutManualTheLoggedFoodsCount() {
        #expect(DayCalories.total(eaten: 1850, manual: nil) == 1850)
        // un valore a mano vuoto o a zero non cancella gli alimenti
        #expect(DayCalories.total(eaten: 1850, manual: 0) == 1850)
    }

    @Test func nothingToShow() {
        #expect(DayCalories.total(eaten: nil, manual: nil) == nil)
        #expect(DayCalories.total(eaten: 0, manual: nil) == nil)
    }

    @Test func manualDaysEnterTheAverage() {
        // lunedì alimenti, martedì alimenti + stima a mano, mercoledì solo stima
        let byDay = DayCalories.byDay(eaten: [day(9): 2000, day(10): 600], manual: [day(10): 3200, day(11): 2600])
        #expect(byDay == [day(9): 2000, day(10): 3200, day(11): 2600])
        #expect(DayCalories.average(byDay, cheatDays: []) == 2600)
    }

    @Test func cheatDaysNeverEnterTheAverage() {
        let byDay = DayCalories.byDay(eaten: [day(9): 2000, day(10): 4000], manual: [day(11): 3200])
        // sgarro con alimenti registrati e sgarro con calorie a mano: fuori tutti e due
        #expect(DayCalories.average(byDay, cheatDays: [day(10), day(11)]) == 2000)
        #expect(DayCalories.average(byDay, cheatDays: [day(9), day(10), day(11)]) == nil)
    }

    @Test func journalWeekUsesTheSameRule() {
        func journalDay(_ d: Int, eaten: Double?, manual: Double?, cheat: Bool = false) -> JournalDay {
            JournalDay(date: Fixtures.date(2026, 3, d, 0), eaten: eaten, manualKcal: manual, target: 2000,
                       cheat: cheat, note: "", workouts: [], otherWorkouts: [])
        }
        let week = JournalWeek(start: Fixtures.date(2026, 3, 2, 0), days: [
            journalDay(2, eaten: 2000, manual: nil),
            journalDay(3, eaten: 600, manual: 3000),
            journalDay(4, eaten: nil, manual: 3500, cheat: true),
        ])
        #expect(week.days[1].kcal == 3000)
        #expect(week.avgKcal == 2500)
        #expect(week.cheats == 1)
    }

    /// Giorno non tracciato: fuori dalla media come uno sgarro, ma non conta tra gli sgarri e non toglie la ✅.
    @Test func untrackedDayLeavesTheAverageButIsNotACheat() {
        let week = JournalWeek(start: Fixtures.date(2026, 3, 2, 0), days: [
            JournalDay(date: Fixtures.date(2026, 3, 2, 0), eaten: 2000, target: 2000, cheat: false,
                       note: "", workouts: [], otherWorkouts: []),
            JournalDay(date: Fixtures.date(2026, 3, 3, 0), steps: 12_000, eaten: 900, target: 2000, cheat: false,
                       untracked: true, note: "", workouts: [], otherWorkouts: []),
        ])
        #expect(week.avgKcal == 2000)
        #expect(week.cheats == 0)
        #expect(week.days[1].perfect)
    }
}
