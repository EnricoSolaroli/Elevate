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

    // MARK: Macro personalizzati

    private var custom: MealSplit {
        var s = MealSplit.standard
        s.setProportional(false, of: percentGoals)
        // più proteine a cena, più carboidrati a colazione
        s.setValue(40, .breakfast, .carbs); s.setValue(35, .lunch, .carbs); s.setValue(20, .dinner, .carbs); s.setValue(5, .snacks, .carbs)
        s.setValue(20, .breakfast, .protein); s.setValue(30, .lunch, .protein); s.setValue(45, .dinner, .protein); s.setValue(5, .snacks, .protein)
        return s
    }

    @Test func customMealKcalComesFromItsMacros() {
        for meal in Meal.allCases {
            let t = custom.target(for: meal, of: percentGoals)
            #expect(abs(t.kcal - (t.carbsGrams * 4 + t.proteinGrams * 4 + t.fatGrams * 9)) < 1e-9)
        }
        let dinner = custom.target(for: .dinner, of: percentGoals)
        #expect(abs(dinner.proteinGrams - 100 * 0.45) < 1e-9)
        #expect(abs(dinner.carbsGrams - 250 * 0.20) < 1e-9)
    }

    @Test(arguments: [0, 1])
    func customMealsAddUpToTheDay(index: Int) {
        let day = [percentGoals, gramGoals][index]
        let targets = Meal.allCases.map { custom.target(for: $0, of: day) }
        #expect(custom.isComplete(of: day))
        #expect(abs(targets.map(\.carbsGrams).reduce(0, +) - day.carbsGrams) < 1e-6)
        #expect(abs(targets.map(\.proteinGrams).reduce(0, +) - day.proteinGrams) < 1e-6)
        #expect(abs(targets.map(\.fatGrams).reduce(0, +) - day.fatGrams) < 1e-6)
        #expect(abs(targets.map(\.kcal).reduce(0, +) - day.kcal) < 1e-6)
    }

    @Test func switchingToCustomKeepsTheMealTargets() {
        var s = MealSplit.standard
        s.setProportional(false, of: percentGoals)
        for meal in Meal.allCases {
            let before = MealSplit.standard.target(for: meal, of: percentGoals)
            let after = s.target(for: meal, of: percentGoals)
            #expect(abs(before.kcal - after.kcal) < 1e-9)
            #expect(abs(before.proteinGrams - after.proteinGrams) < 1e-9)
        }
        s.setProportional(true, of: percentGoals)
        #expect(s.proportional)
        #expect(s.kcal == MealSplit.standard.kcal)
    }

    @Test func backToProportionalUsesWholePercentagesThatMake100() {
        var s = custom
        s.setProportional(true, of: percentGoals)
        let values = Meal.allCases.map { s.percent($0) }
        #expect(values.reduce(0, +) == 100)
        #expect(values.allSatisfy { $0 == $0.rounded() })
    }

    // MARK: Totale e "Porta a 100" (niente normalizzazione nascosta)

    @Test func incompleteSplitIsNotSavableAndKeepsWhatWasTyped() {
        var s = MealSplit.standard
        s.setValue(25, .lunch, .kcal)
        #expect(!s.isComplete(of: percentGoals))
        #expect(s.missing(.kcal, of: percentGoals) == 15)
        // l'obiettivo del pasto è quello scritto, non riscalato
        #expect(abs(s.target(for: .lunch, of: percentGoals).kcal - 500) < 1e-9)
        s.setValue(45, .lunch, .kcal)
        #expect(s.missing(.kcal, of: percentGoals) == -5)
        #expect(!s.isComplete(of: percentGoals))
    }

    @Test(arguments: [[30.0, 25, 25, 5], [10, 10, 10, 10], [33, 33, 33, 0], [1, 0, 0, 0]])
    func balancedMakesWholeValuesThatAddUp(values: [Double]) {
        let out = MealSplit.balanced(values, to: 100)
        #expect(out.reduce(0, +) == 100)
        #expect(out.allSatisfy { $0 == $0.rounded() && $0 >= 0 })
        // l'ordine dei valori resta lo stesso
        for i in values.indices { for j in values.indices where values[i] > values[j] { #expect(out[i] >= out[j]) } }
    }

    @Test func balancedLeavesAllZerosAlone() {
        #expect(MealSplit.balanced([0, 0, 0, 0], to: 100) == [0, 0, 0, 0])
    }

    @Test func balanceMakesTheColumnComplete() {
        var s = MealSplit.standard
        s.setValue(20, .lunch, .kcal)
        s.balance(.kcal, of: percentGoals)
        #expect(s.isComplete(of: percentGoals))
    }

    // MARK: Grammi e kcal

    @Test func amountsAreConvertedToPercentagesOfTheDay() {
        var s = MealSplit.standard
        s.showsAmounts = true
        #expect(s.shown(.lunch, .kcal, of: percentGoals) == 800)
        s.setShown(700, .lunch, .kcal, of: percentGoals)
        #expect(abs(s.percent(.lunch) - 35) < 1e-9)
        #expect(s.missing(.kcal, of: percentGoals) == 100)
        s.setShown(700, .breakfast, .kcal, of: percentGoals)
        #expect(s.isComplete(of: percentGoals))
    }

    @Test func gramsThatMatchTheRoundedDayAreComplete() {
        // 248,75 g di carboidrati al giorno: i grammi interi tornano se fanno 249
        let day = NutritionGoals(kcal: 2000, carbsGrams: 248.75, proteinGrams: 100, fatGrams: 67)
        var s = MealSplit.standard
        s.setProportional(false, of: day)
        s.showsAmounts = true
        for (meal, g) in zip(Meal.allCases, [75.0, 100, 62, 12]) { s.setShown(g, meal, .carbs, of: day) }
        #expect(s.shownTotal(.carbs, of: day) == 249)
        #expect(s.isComplete(.carbs, of: day))
        // quello che si applica è quello scritto
        #expect(abs(s.target(for: .lunch, of: day).carbsGrams - 100) < 1e-9)
    }

    // MARK: Salvataggio

    @Test func savedSplitReadsBackTheSame() {
        let json = MealSplitStore.encode(custom)
        #expect(!json.isEmpty)
        #expect(MealSplitStore.decode(json) == custom)
    }

    @Test(arguments: ["", "{", "{\"kcal\": 3}", "null"])
    func missingOrCorruptSplitIsNil(json: String) {
        #expect(MealSplitStore.decode(json) == nil)
    }

    // MARK: Quote per tipo di giornata

    @Test func typeWithOwnSplitUsesIt() {
        let byType = ["A": custom]
        #expect(MealSplit.resolve(typeID: "A", byType: byType, general: .standard) == custom)
    }

    @Test func typeWithoutOwnSplitUsesTheGeneralOne() {
        var general = MealSplit.standard
        general.setValue(35, .lunch, .kcal); general.setValue(30, .dinner, .kcal)
        let byType = ["A": custom]
        #expect(MealSplit.resolve(typeID: "B", byType: byType, general: general) == general)
        #expect(MealSplit.resolve(typeID: nil, byType: byType, general: general) == general)
    }

    @Test func splitOfADeletedTypeIsNeverChosen() {
        // "Vecchio" non esiste più fra i tipi: nessun giorno lo risolve, quindi vale l'obiettivo fisso
        let byType = ["Vecchio": custom]
        #expect(MealSplit.resolve(typeID: nil, byType: byType, general: .standard) == .standard)
    }

    @Test func splitsByTypeReadBackTheSame() {
        let byType = ["A": custom, "B": MealSplit.standard]
        #expect(MealSplitStore.decodeByType(MealSplitStore.encodeByType(byType)) == byType)
        #expect(MealSplitStore.encodeByType([:]) == "")
    }

    @Test(arguments: ["", "[", "{\"A\": 3}"])
    func missingOrCorruptSplitsByTypeAreEmpty(json: String) {
        #expect(MealSplitStore.decodeByType(json).isEmpty)
    }
}
