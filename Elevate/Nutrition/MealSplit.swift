import Foundation

/// Quote dei pasti: quanta parte dell'obiettivo del giorno spetta a ogni pasto.
struct MealSplit: Equatable {
    /// Percentuale delle calorie del giorno per pasto (0–100). Con i macro in proporzione,
    /// anche carboidrati, proteine e grassi del pasto sono la stessa percentuale di quelli del giorno.
    var kcal: [Meal: Double]

    /// Quote di sempre: colazione 30%, pranzo 40%, cena 25%, spuntini 5%.
    static let standard = MealSplit(kcal: [.breakfast: 30, .lunch: 40, .dinner: 25, .snacks: 5])

    /// Percentuale delle calorie del giorno per questo pasto (0 se manca).
    func percent(_ meal: Meal) -> Double { kcal[meal] ?? 0 }

    /// Obiettivo del pasto ricavato dall'obiettivo del giorno.
    func target(for meal: Meal, of day: NutritionGoals) -> NutritionGoals {
        let share = percent(meal) / 100
        return NutritionGoals(kcal: day.kcal * share,
                              carbsGrams: day.carbsGrams * share,
                              proteinGrams: day.proteinGrams * share,
                              fatGrams: day.fatGrams * share)
    }
}
