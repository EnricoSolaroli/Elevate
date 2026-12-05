import Foundation
import Testing
import HealthKit
@testable import Elevate

@Suite("Calendario allenamenti")
@MainActor
struct TrainingCalendarTests {
    @Test func sessionsCoveredByAHealthWorkoutAreNotRepeated() throws {
        let store = try FitnessStore()
        let bench = store.exercise("panca", .chest)
        let covered = store.session(at: Fixtures.date(2026, 3, 10, 18), [(bench, FitnessStore.sets(1))])
        let alone = store.session(at: Fixtures.date(2026, 3, 10, 7), minutes: 30, [(bench, FitnessStore.sets(1))])
        let watch = Fixtures.workout(.traditionalStrengthTraining, at: Fixtures.date(2026, 3, 10, 18, 5), minutes: 50)
        let result = TrainingCalendar.sessionsWithoutWorkout([covered, alone], workouts: [watch])
        #expect(result.map(\.id) == [alone.id])
    }

    /// Marzo 2026 comincia di domenica: 6 caselle vuote prima (settimana da lunedì), 31 giorni.
    @Test func monthGrid() {
        let march = Fixtures.date(2026, 3, 1)
        #expect(TrainingCalendar.leadingBlanks(of: march, calendar: Fixtures.calendar) == 6)
        let days = TrainingCalendar.days(of: march, calendar: Fixtures.calendar)
        #expect(days.count == 31)
        #expect(Fixtures.calendar.component(.day, from: days.last!) == 31)
    }
}
