import Foundation
import Testing
@testable import Elevate

/// Quote dei pasti. I valori esatti sono stati ricavati eseguendo il codice di prima
/// (`goals.kcal(for:)` e `goals.xxxGrams * meal.share`) con gli stessi obiettivi.
@Suite("Quote dei pasti")
struct MealSplitTests {
    private let percentGoals = NutritionGoals.fromPercent(kcal: 2000, carbs: 50, protein: 20, fat: 30)
    private let gramGoals = NutritionGoals.fromGrams(carbs: 230, protein: 160, fat: 70)

    @Test func standardSplitKeepsTheValuesOfBefore() {
        let expected: [(Meal, Double, Double, Double, Double)] = [
            (.breakfast, 600, 75, 30, 20),
            (.lunch, 800, 100, 40, 26.66666666666667),
            (.dinner, 500, 62.5, 25, 16.666666666666668),
            (.snacks, 100, 12.5, 5, 3.333333333333334),
        ]
        for (meal, kcal, carbs, protein, fat) in expected {
            let t = MealSplit.standard.target(for: meal, of: percentGoals)
            #expect(abs(t.kcal - kcal) < 1e-9)
            #expect(abs(t.carbsGrams - carbs) < 1e-9)
            #expect(abs(t.proteinGrams - protein) < 1e-9)
            #expect(abs(t.fatGrams - fat) < 1e-9)
        }
        let lunch = MealSplit.standard.target(for: .lunch, of: gramGoals)
        #expect(abs(lunch.kcal - 876) < 1e-9)
        #expect(abs(lunch.carbsGrams - 92) < 1e-9)
        #expect(abs(lunch.proteinGrams - 64) < 1e-9)
        #expect(abs(lunch.fatGrams - 28) < 1e-9)
    }

    @Test(arguments: [0, 1])
    func mealsAddUpToTheDay(index: Int) {
        let day = [percentGoals, gramGoals][index]
        let targets = Meal.allCases.map { MealSplit.standard.target(for: $0, of: day) }
        #expect(abs(targets.map(\.kcal).reduce(0, +) - day.kcal) < 1e-6)
        #expect(abs(targets.map(\.carbsGrams).reduce(0, +) - day.carbsGrams) < 1e-6)
        #expect(abs(targets.map(\.proteinGrams).reduce(0, +) - day.proteinGrams) < 1e-6)
        #expect(abs(targets.map(\.fatGrams).reduce(0, +) - day.fatGrams) < 1e-6)
    }
}
