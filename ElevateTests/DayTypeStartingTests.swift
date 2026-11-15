import Foundation
import Testing
@testable import Elevate

/// Fase 5, passo 6: un tipo di giornata nuovo parte dall'obiettivo fisso, non da numeri scritti a mano.
@Suite("Tipo di giornata iniziale")
struct DayTypeStartingTests {
    /// Obiettivo predefinito (2000 kcal, 50/20/30). Valori ricavati eseguendo il codice.
    @Test func fromDefaultGoals() {
        let goals = NutritionGoals.fromPercent(kcal: 2000, carbs: 50, protein: 20, fat: 30)
        let t = CalorieDayType.starting(from: goals, name: "Nuovo tipo", order: 0)
        #expect(t.kcal == 2000)
        #expect(t.proteinG == 100)
        #expect(t.fatG == 65)
        #expect(t.carbsG == 253.75)
    }

    /// Gli esempi scalano le calorie; proteine e grassi restano quelli dell'obiettivo.
    @Test func kcalFactorScalesOnlyCalories() {
        let goals = NutritionGoals.fromPercent(kcal: 2000, carbs: 50, protein: 20, fat: 30)
        let base = CalorieDayType.starting(from: goals, name: "A", order: 0)
        let refeed = CalorieDayType.starting(from: goals, kcalFactor: 1.2, name: "B", order: 1)
        #expect(refeed.kcal == 2400)
        #expect(refeed.proteinG == base.proteinG)
        #expect(refeed.fatG == base.fatG)
    }

    /// Proprietà: calorie multiple di 50, proteine e grassi multipli di 5, niente negativi, anche con obiettivi a 0.
    @Test(arguments: [(0.0, 0.0, 0.0), (180, 50, 60), (1530, 30, 120), (4000, 300, 90), (2475, 7, 33)])
    func roundedAndNonNegative(carbs: Double, protein: Double, fat: Double) {
        for factor in [0.9, 1.0, 1.2] {
            let t = CalorieDayType.starting(from: .fromGrams(carbs: carbs, protein: protein, fat: fat),
                                            kcalFactor: factor, name: "X", order: 0)
            #expect(t.kcal >= 0 && t.kcal.truncatingRemainder(dividingBy: 50) == 0)
            #expect(t.proteinG >= 0 && t.proteinG.truncatingRemainder(dividingBy: 5) == 0)
            #expect(t.fatG >= 0 && t.fatG.truncatingRemainder(dividingBy: 5) == 0)
            #expect(t.carbsG >= 0)
        }
    }
}
