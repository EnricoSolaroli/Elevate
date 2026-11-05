import SwiftUI

/// Legge gli obiettivi salvati (in percentuale o in grammi).
struct GoalsReader: DynamicProperty {
    @AppStorage(AppSettings.goalMode) var mode: String
    @AppStorage(AppSettings.kcalGoal) var kcal: Double
    @AppStorage(AppSettings.carbsPct) var carbsPct: Double
    @AppStorage(AppSettings.proteinPct) var proteinPct: Double
    @AppStorage(AppSettings.fatPct) var fatPct: Double
    @AppStorage(AppSettings.carbsGrams) var carbsG: Double
    @AppStorage(AppSettings.proteinGrams) var proteinG: Double
    @AppStorage(AppSettings.fatGrams) var fatG: Double

    var goals: NutritionGoals {
        mode == "grams"
            ? .fromGrams(carbs: carbsG, protein: proteinG, fat: fatG)
            : .fromPercent(kcal: kcal, carbs: carbsPct, protein: proteinPct, fat: fatPct)
    }
}

/// Quote dei pasti salvate. Se mancano o non si leggono valgono quelle standard.
struct MealSplitReader: DynamicProperty {
    @AppStorage(AppSettings.mealSplit) var json: String
    @AppStorage(AppSettings.mealSplitsByType) var byTypeJSON: String

    /// Quote dell'obiettivo fisso.
    var general: MealSplit { MealSplitStore.decode(json) ?? .standard }
    var byType: [String: MealSplit] { MealSplitStore.decodeByType(byTypeJSON) }

    /// Quote valide nel giorno con questo tipo (nil = nessun tipo, obiettivo fisso).
    func split(for type: CalorieDayType?) -> MealSplit {
        MealSplit.resolve(typeID: type?.id.uuidString, byType: byType, general: general)
    }

    func save(general: MealSplit, byType: [String: MealSplit]) {
        json = MealSplitStore.encode(general)
        byTypeJSON = MealSplitStore.encodeByType(byType)
    }
}

enum NutritionColors {
    static let calories = Theme.recovery
    // macro nella famiglia del blu, distinti per luminosità
    static let carbs = Theme.blueLight
    static let protein = Theme.azure
    static let fat = Theme.text
}

func kcalText(_ v: Double) -> String { "\(Int(v.rounded()))" }
func gramsText(_ v: Double) -> String { v < 10 ? String(format: "%.1f", v) : "\(Int(v.rounded()))" }

// MARK: - Riepilogo calorie (Disponibili · Obiettivo · Mangiate)

struct CalorieSummary: View {
    let totals: Nutrients
    let goals: NutritionGoals

    var body: some View {
        let remaining = goals.kcal - totals.kcal
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MANGIATE").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    Text(kcalText(totals.kcal))
                        .font(.numeric(46))
                        .foregroundStyle(remaining >= 0 ? Theme.text : Theme.coral)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("OBIETTIVO \(kcalText(goals.kcal))")
                        .foregroundStyle(Theme.textSecondary)
                    Text("\(remaining >= 0 ? "DISPONIBILI" : "IN ECCESSO") \(kcalText(abs(remaining)))")
                        .foregroundStyle(remaining >= 0 ? Theme.blueLight : Theme.coral)
                }
                .font(.numeric(12, weight: .regular))
            }
            LinearBar(fraction: goals.kcal > 0 ? totals.kcal / goals.kcal : 0, color: Theme.brand, height: 8, warnOver: true)
        }
        .panel()
    }
}

/// Barre dei macro: "CARB ▬▬▬ 182/260g".
struct MacroPanel: View {
    let totals: Nutrients
    let goals: NutritionGoals

    var body: some View {
        VStack(spacing: 10) {
            row("CARB", totals.carbs, goals.carbsGrams)
            row("PROT", totals.protein, goals.proteinGrams)
            row("GRAS", totals.fat, goals.fatGrams)
        }
        .panel()
    }

    private func row(_ label: String, _ value: Double, _ goal: Double) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.numeric(12, weight: .regular)).foregroundStyle(Theme.textSecondary).frame(width: 40, alignment: .leading)
            LinearBar(fraction: goal > 0 ? value / goal : 0, warnOver: true)
            Text("\(gramsText(value))/\(Int(goal.rounded()))g")
                .font(.numeric(13, weight: .regular))
                .foregroundStyle(Theme.text)
                .frame(width: 92, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

struct MacroBar: View {
    let title: String
    let value: Double
    let goal: Double
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            ProgressBar(fraction: goal > 0 ? value / goal : 0, color: color)
            Text("\(gramsText(value)) / \(Int(goal.rounded())) g")
                .font(.caption2.weight(.semibold))
                .fontDesign(.monospaced)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        LinearBar(fraction: fraction, color: color, height: height, warnOver: true)
    }
}

/// Riga di un alimento nelle liste (ricerca, recenti, preferiti).
struct FoodRow: View {
    let name: String
    /// Marca e quantità.
    let subtitle: String
    /// Valori della quantità mostrata.
    let nutrients: Nutrients
    let added: Bool
    let onTap: () -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onTap) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.text)
                            .lineLimit(2)
                        Text([subtitle, "C \(Int(nutrients.carbs.rounded())) P \(Int(nutrients.protein.rounded())) G \(Int(nutrients.fat.rounded()))"]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.numeric(11, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 8)
                    Text(kcalText(nutrients.kcal))
                        .font(.numeric(15, weight: .regular))
                        .foregroundStyle(Theme.text)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onAdd) {
                Group {
                    if added {
                        Image(systemName: "checkmark").foregroundStyle(Theme.blueLight)
                    } else {
                        Image(systemName: "plus").foregroundStyle(Theme.blueLight)
                            .frame(width: 32, height: 32)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(added ? "Aggiunto" : "Aggiungi \(name)")
        }
        .padding(.vertical, 2)
    }
}

/// Riga etichetta-valore per le tabelle dei nutrienti.
struct NutrientLine: View {
    let label: String
    let value: String
    var bold = false
    var indent = false

    var body: some View {
        HStack {
            Text(label)
                .font(bold ? .subheadline.weight(.semibold) : .subheadline)
                .foregroundStyle(bold ? .white : Theme.textSecondary)
                .padding(.leading, indent ? 16 : 0)
            Spacer()
            Text(value)
                .font(bold ? .subheadline.weight(.semibold) : .subheadline)
                .fontDesign(.monospaced)
        }
    }
}

func optionalGrams(_ v: Double?) -> String {
    guard let v else { return "–" }
    return v < 0.1 && v > 0 ? "<0,1 g" : String(format: "%.1f g", v)
}
