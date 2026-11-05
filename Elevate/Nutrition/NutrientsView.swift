import SwiftUI

/// Dettaglio della giornata: calorie e macro per pasto + tabella nutrienti completa.
struct NutrientsView: View {
    let entries: [FoodEntry]
    /// Alimenti di altre app dello stesso giorno.
    var external: [ExternalFood] = []
    let goals: NutritionGoals
    /// Quote dei pasti valide quel giorno.
    let split: MealSplit
    let title: String
    /// Solo questo pasto: obiettivi sulla sua quota e niente scelta del pasto.
    var meal: Meal? = nil

    /// Per ogni micronutriente, quanti alimenti del giorno non hanno il dato.
    private var microMissing: [Micro: Int] {
        let all = entries.map { $0.per100.micros } + external.map { $0.nutrients.micros }
        var out: [Micro: Int] = [:]
        for m in Micro.allCases { out[m] = all.filter { $0[m] == nil }.count }
        return out
    }

    @State private var selectedMeal: Meal?

    var body: some View {
        let totals = entries.totals + external.totals
        let goals = meal.map { split.target(for: $0, of: self.goals) } ?? self.goals
        let mealEntries = selectedMeal.map { m in entries.filter { $0.meal == m } } ?? []
        let mealExternal = selectedMeal.map { m in external.filter { $0.meal == m } } ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Assunzione di nutrienti").sectionTitle()
                VStack(spacing: 14) {
                    goalLine("Calorie", totals.kcal, goals.kcal, "kcal", NutritionColors.calories)
                    goalLine("Carboidrati", totals.carbs, goals.carbsGrams, "g", NutritionColors.carbs)
                    goalLine("Proteine", totals.protein, goals.proteinGrams, "g", NutritionColors.protein)
                    goalLine("Grassi", totals.fat, goals.fatGrams, "g", NutritionColors.fat)
                }
                .card()

                if meal == nil {
                    Text("Pasti").sectionTitle()
                    VStack(alignment: .leading, spacing: 14) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Meal.allCases) { meal in
                                    Button {
                                        selectedMeal = meal
                                    } label: {
                                        Label(meal.title, systemImage: meal.icon)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 12)
                                            .frame(minHeight: 36)
                                            .background(selectedMeal == meal ? Theme.brand : Theme.panel,
                                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(Capsule().stroke(selectedMeal == meal ? NutritionColors.calories : .clear, lineWidth: 1.5))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if let meal = selectedMeal {
                            let t = mealEntries.totals + mealExternal.totals
                            let target = split.target(for: meal, of: goals)
                            goalLine("Calorie", t.kcal, target.kcal, "kcal", NutritionColors.calories)
                            goalLine("Carboidrati", t.carbs, target.carbsGrams, "g", NutritionColors.carbs)
                            goalLine("Proteine", t.protein, target.proteinGrams, "g", NutritionColors.protein)
                            goalLine("Grassi", t.fat, target.fatGrams, "g", NutritionColors.fat)
                        }
                    }
                    .card()
                }

                VStack(alignment: .leading, spacing: 10) {
                    NutrientLine(label: "Calorie", value: "\(kcalText(totals.kcal)) kcal", bold: true)
                    Divider().overlay(Theme.separator)
                    NutrientLine(label: "Proteine", value: optionalGrams(totals.protein), bold: true)
                    Divider().overlay(Theme.separator)
                    NutrientLine(label: "Carboidrati", value: optionalGrams(totals.carbs), bold: true)
                    NutrientLine(label: "Fibre", value: optionalGrams(totals.fiber), indent: true)
                    NutrientLine(label: "Zuccheri", value: optionalGrams(totals.sugars), indent: true)
                    Divider().overlay(Theme.separator)
                    NutrientLine(label: "Grassi", value: optionalGrams(totals.fat), bold: true)
                    NutrientLine(label: "Grassi saturi", value: optionalGrams(totals.saturatedFat), indent: true)
                    Divider().overlay(Theme.separator)
                    NutrientLine(label: "Sale", value: optionalGrams(totals.salt), bold: true)
                    Text("\"–\" = valore non indicato dai prodotti inseriti.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                .card()

                Text("Micronutrienti").sectionTitle()
                MicronutrientsPanel(totals: totals, missing: microMissing,
                                    foodCount: entries.count + external.count)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if selectedMeal == nil { selectedMeal = .breakfast } }
    }

    private func goalLine(_ label: String, _ value: Double, _ goal: Double, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(goal.rounded())) \(unit)")
                    .font(.subheadline)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Theme.textSecondary)
            }
            ProgressBar(fraction: goal > 0 ? value / goal : 0, color: color)
        }
    }
}
