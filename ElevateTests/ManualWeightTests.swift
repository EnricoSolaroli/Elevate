import Foundation
import Testing
@testable import Elevate

/// Ora della pesata scritta a mano nel diario.
@Suite("Peso a mano")
struct ManualWeightTests {
    let calendar = Fixtures.calendar
    var today: Date { calendar.startOfDay(for: Fixtures.now) }

    @Test func todayUsesNow() {
        #expect(ManualWeight.date(for: today, now: Fixtures.now, calendar: calendar) == Fixtures.now)
    }

    @Test func pastDayAtEight() throws {
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let when = try #require(ManualWeight.date(for: yesterday, now: Fixtures.now, calendar: calendar))
        #expect(calendar.component(.hour, from: when) == 8)
        #expect(calendar.isDate(when, inSameDayAs: yesterday))
    }

    @Test func futureDayIsNil() throws {
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        #expect(ManualWeight.date(for: tomorrow, now: Fixtures.now, calendar: calendar) == nil)
    }
}
