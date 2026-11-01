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

enum NutritionColors {
    static let calories = Theme.recovery
    static let carbs = Color(hex: 0x4DA3FF)
    static let protein = Color(hex: 0xFF8A65)
    static let fat = Color(hex: 0xFFC94D)
}

func kcalText(_ v: Double) -> String { "\(Int(v.rounded()))" }
func gramsText(_ v: Double) -> String { v < 10 ? String(format: "%.1f", v) : "\(Int(v.rounded()))" }

// MARK: - Anello calorie (Mangiate · Rimanenti · Bruciate)

struct CalorieSummary: View {
    let totals: Nutrients
    let goals: NutritionGoals
    let burned: Double?

    var body: some View {
        let remaining = goals.kcal - totals.kcal
        let progress = goals.kcal > 0 ? min(totals.kcal / goals.kcal, 1) : 0
        VStack(spacing: 18) {
            HStack {
                side(kcalText(totals.kcal), "Mangiate")
                Spacer()
                ZStack {
                    Circle()
                        .trim(from: 0.1, to: 0.9)
                        .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    Circle()
                        .trim(from: 0.1, to: 0.1 + 0.8 * progress)
                        .stroke(remaining >= 0 ? NutritionColors.calories : Theme.warning,
                                style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(90))
                    VStack(spacing: 0) {
                        Text(kcalText(abs(remaining)))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(remaining >= 0 ? "Rimanenti" : "In eccesso")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(width: 130, height: 130)
                Spacer()
                side(burned.map { kcalText($0) } ?? "—", "Bruciate")
            }
            HStack(spacing: 14) {
                MacroBar(title: "Carboidrati", value: totals.carbs, goal: goals.carbsGrams, color: NutritionColors.carbs)
                MacroBar(title: "Proteine", value: totals.protein, goal: goals.proteinGrams, color: NutritionColors.protein)
                MacroBar(title: "Grassi", value: totals.fat, goal: goals.fatGrams, color: NutritionColors.fat)
            }
        }
        .card(padding: 18)
    }

    private func side(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(width: 80)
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
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(fraction > 1.05 ? Theme.warning : color)
                    .frame(width: max(height, geo.size.width * min(max(fraction, 0), 1)))
                    .opacity(fraction > 0 ? 1 : 0)
            }
        }
        .frame(height: height)
    }
}

/// Piccolo anello di avanzamento per la riga del pasto.
struct MiniRing: View {
    let fraction: Double
    let icon: String
    var color: Color = NutritionColors.calories

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(fraction > 1.05 ? Theme.warning : color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(.white)
        }
        .frame(width: 48, height: 48)
    }
}

/// Riga di un alimento nelle liste (ricerca, recenti, preferiti).
struct FoodRow: View {
    let name: String
    let subtitle: String
    let kcal: Double
    let added: Bool
    let onTap: () -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text("\(kcalText(kcal)) kcal")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onAdd) {
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title2)
                    .foregroundStyle(NutritionColors.calories)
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
                .monospacedDigit()
        }
    }
}

func optionalGrams(_ v: Double?) -> String {
    guard let v else { return "–" }
    return v < 0.1 && v > 0 ? "<0,1 g" : String(format: "%.1f g", v)
}
