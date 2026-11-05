import SwiftUI
import SwiftData

/// Scheda di un alimento: scegli la quantità, vedi i valori, aggiungi al pasto.
struct FoodDetailView: View {
    let food: Food
    let day: Date
    let onAdded: () -> Void

    @State private var meal: Meal
    @State private var amount: Double
    @State private var useServings: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    init(food: Food, meal: Meal, day: Date, onAdded: @escaping () -> Void = {}) {
        self.food = food
        self.day = day
        self.onAdded = onAdded
        _meal = State(initialValue: meal)
        let grams = food.defaultGrams
        if let serving = food.servingGrams, serving > 0,
           abs(grams / serving - (grams / serving).rounded()) < 0.01 {
            _useServings = State(initialValue: true)
            _amount = State(initialValue: (grams / serving).rounded())
        } else {
            _useServings = State(initialValue: false)
            _amount = State(initialValue: grams)
        }
    }

    private var grams: Double {
        if useServings, let serving = food.servingGrams { return amount * serving }
        return amount
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(food.name).font(.title2.bold())
                        if !food.brand.isEmpty {
                            Text(food.brand).foregroundStyle(Theme.textSecondary)
                        }
                    }

                    QuantityEditor(amount: $amount, useServings: $useServings,
                                   servingGrams: food.servingGrams, servingName: food.servingName)

                    HStack {
                        Text("Pasto").foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Picker("Pasto", selection: $meal) {
                            ForEach(Meal.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    .card(padding: 12)

                    NutritionFacts(nutrients: food.per100.scaled(toGrams: grams), grams: grams)

                    Text("Valori per 100 g: \(kcalText(food.kcal)) kcal · C \(gramsText(food.carbs)) g · P \(gramsText(food.protein)) g · G \(gramsText(food.fat)) g")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)

                    microsList
                }
                .padding()
                .padding(.bottom, 80)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                Button {
                    Diary.add(food, grams: grams, meal: meal, day: day, context: context)
                    onAdded()
                    dismiss()
                } label: {
                    Text("Aggiungi a \(meal.title)")
                        .font(.headline)
                        .foregroundStyle(grams > 0 ? Color.white : Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(grams > 0 ? Theme.brand : Theme.border, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(grams <= 0)
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        food.isFavorite.toggle()
                        try? context.save()
                    } label: {
                        Image(systemName: food.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(food.isFavorite ? Theme.blueLight : Theme.text)
                    }
                    .accessibilityLabel(food.isFavorite ? "Togli dai preferiti" : "Aggiungi ai preferiti")
                }
            }
        }
        .presentationDetents([.large])
    }
}

extension FoodDetailView {
    /// Vitamine e minerali della quantità scelta (solo quelli noti).
    @ViewBuilder var microsList: some View {
        let micros = food.per100.scaled(toGrams: grams).micros
        if micros.isEmpty {
            Text("Vitamine e minerali non disponibili per questo alimento.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        } else {
            DisclosureGroup("Vitamine e minerali") {
                VStack(spacing: 8) {
                    ForEach(Micro.allCases.filter { micros[$0] != nil }) { m in
                        let v = micros[m] ?? 0
                        HStack {
                            Text(m.title).font(.subheadline)
                            Spacer()
                            Text(m.format(v)).font(.subheadline).fontDesign(.monospaced)
                            Text("\(Int((v / m.reference * 100).rounded()))%")
                                .font(.caption)
                                .fontDesign(.monospaced)
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .tint(.white)
            .card(padding: 14)
        }
    }
}

/// Campo quantità con unità (grammi o porzioni) e scorciatoie.
struct QuantityEditor: View {
    @Binding var amount: Double
    @Binding var useServings: Bool
    let servingGrams: Double?
    let servingName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button { change(-1) } label: {
                    Image(systemName: "minus").frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Diminuisci")

                TextField("Quantità", value: $amount, format: .number.precision(.fractionLength(0...1)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)

                Button { change(1) } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Aumenta")
            }

            if let servingGrams, servingGrams > 0 {
                Picker("Unità", selection: Binding(
                    get: { useServings },
                    set: { newValue in
                        guard newValue != useServings else { return }
                        amount = newValue ? max(1, (amount / servingGrams).rounded()) : (amount * servingGrams).rounded()
                        useServings = newValue
                    }
                )) {
                    Text("grammi").tag(false)
                    Text(servingName.map { "porzioni (\($0))" } ?? "porzioni (\(Int(servingGrams)) g)").tag(true)
                }
                .pickerStyle(.segmented)
            } else {
                Text("grammi").font(.caption).foregroundStyle(Theme.textSecondary)
            }

            if !useServings {
                HStack {
                    ForEach([50.0, 100, 150, 200], id: \.self) { g in
                        Button("\(Int(g)) g") { amount = g }
                            .buttonStyle(.bordered)
                            .font(.caption)
                    }
                }
            }
        }
        .card()
    }

    private func change(_ direction: Double) {
        let step: Double = useServings ? 0.5 : 10
        amount = max(0, (amount + direction * step))
    }
}

/// Tabella valori nutrizionali per la quantità scelta.
struct NutritionFacts: View {
    let nutrients: Nutrients
    let grams: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(kcalText(nutrients.kcal))
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .fontDesign(.monospaced)
                Text("kcal").foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("per \(gramsText(grams)) g").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 12) {
                macro("Carboidrati", nutrients.carbs, NutritionColors.carbs)
                macro("Proteine", nutrients.protein, NutritionColors.protein)
                macro("Grassi", nutrients.fat, NutritionColors.fat)
            }
            Divider().overlay(Theme.separator)
            NutrientLine(label: "di cui zuccheri", value: optionalGrams(nutrients.sugars), indent: true)
            NutrientLine(label: "Fibre", value: optionalGrams(nutrients.fiber))
            NutrientLine(label: "Grassi saturi", value: optionalGrams(nutrients.saturatedFat))
            NutrientLine(label: "Sale", value: optionalGrams(nutrients.salt))
        }
        .card()
    }

    private func macro(_ title: String, _ value: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text("\(gramsText(value)) g").font(.headline).fontDesign(.monospaced)
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
