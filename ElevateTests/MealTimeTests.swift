import Foundation
import Testing
@testable import Elevate

/// Pasto dedotto dall'orario (pasto proposto e cibi di altre app).
@Suite("Pasto dall'orario")
struct MealTimeTests {
    private func meal(_ hour: Int, _ minute: Int) -> Meal {
        Meal.current(at: Fixtures.date(2026, 3, 10, hour, minute), calendar: Fixtures.calendar)
    }

    @Test func boundaries() {
        #expect(meal(0, 0) == .breakfast)
        #expect(meal(10, 59) == .breakfast)
        #expect(meal(11, 0) == .lunch)
        #expect(meal(14, 59) == .lunch)
        #expect(meal(15, 0) == .snacks)
        #expect(meal(17, 59) == .snacks)
        #expect(meal(18, 0) == .dinner)
        #expect(meal(23, 59) == .dinner)
    }

    @Test func externalFoodUsesTheSameRule() {
        for hour in 0..<24 {
            let time = Fixtures.date(2026, 3, 10, hour, 30)
            let food = ExternalFood(id: "\(hour)", name: "x", time: time, source: "Yazio", nutrients: .zero)
            #expect(food.meal == Meal.current(at: time))
        }
    }
}
