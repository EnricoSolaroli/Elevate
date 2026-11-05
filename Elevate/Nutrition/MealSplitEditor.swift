import SwiftUI

/// "Quote dei pasti" (design/N-Distribuzione.html): quota di ogni pasto in percentuale o in grammi,
/// con kcal e C/P/G calcolati. Salva resta disattivato finché i totali non tornano.
struct MealSplitEditor: View {
    /// Obiettivo del giorno a cui si riferiscono le quote (per grammi e kcal).
    let day: NutritionGoals
    /// Es. "Obiettivo fisso · 2000 kcal".
    let goalName: String
    @State var split: MealSplit
    let onSave: (MealSplit) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Obiettivo").font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text(goalName.uppercased()).font(.numeric(13, weight: .semibold))
                    }
                    .panel(padding: 12, radius: 12)

                    Picker("Unità", selection: $split.showsAmounts) {
                        Text("Percentuali").tag(false)
                        Text("Grammi").tag(true)
                    }
                    .pickerStyle(.segmented)

                    MealSplitTable(split: $split, day: day)

                    MealSplitTotals(split: $split, day: day, columns: split.proportional ? [.kcal] : SplitColumn.macros)

                    VStack(spacing: 0) {
                        Toggle(isOn: Binding(get: { split.proportional },
                                             set: { split.setProportional($0, of: day) })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Macro in proporzione").font(.system(size: 14))
                                Text("ogni pasto ha la stessa ripartizione della giornata")
                                    .font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .tint(Theme.brand)
                        .padding(14)
                        Divider().overlay(Theme.border)
                        NavigationLink {
                            MealMacroGrid(split: $split, day: day)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Personalizza i macro per pasto").font(.system(size: 14))
                                        .foregroundStyle(split.proportional ? Theme.textSecondary : Theme.text)
                                    Text(split.proportional
                                         ? "spegni \"Macro in proporzione\" per scegliere C/P/G di ogni pasto"
                                         : "es. più proteine a cena, più carboidrati prima dell'allenamento")
                                        .font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                            }
                            .padding(14)
                        }
                        .disabled(split.proportional)
                    }
                    .panelBackground()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationTitle("Quote dei pasti")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        onSave(split)
                        dismiss()
                    }
                    .disabled(!split.isComplete(of: day))
                }
            }
        }
    }
}

/// Tabella PASTO · QUOTA · KCAL C/P/G. Con i macro personalizzati la quota è ricavata e non si modifica qui.
private struct MealSplitTable: View {
    @Binding var split: MealSplit
    let day: NutritionGoals

    var body: some View {
        VStack(spacing: 0) {
            row {
                Text("PASTO")
            } quota: {
                Text("QUOTA").frame(maxWidth: .infinity)
            } result: {
                Text("KCAL · C/P/G")
            }
            .font(.numeric(10, weight: .regular))
            .foregroundStyle(Theme.textSecondary)
            ForEach(Meal.allCases) { meal in
                Divider().overlay(Theme.border)
                let t = split.target(for: meal, of: day)
                row {
                    Text(meal.title).font(.system(size: 14))
                } quota: {
                    if split.proportional {
                        QuotaField(split: $split, meal: meal, column: .kcal, day: day)
                    } else {
                        Text(split.showsAmounts ? "\(Int(t.kcal.rounded())) kcal"
                                                : "\(Int(split.kcalPercent(meal, of: day).rounded()))%")
                            .font(.numeric(13, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                } result: {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(Int(t.kcal.rounded()))").font(.numeric(13, weight: .regular))
                        Text("\(Int(t.carbsGrams.rounded()))/\(Int(t.proteinGrams.rounded()))/\(Int(t.fatGrams.rounded()))")
                            .font(.numeric(10, weight: .regular))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .panelBackground()
    }

    private func row<A: View, B: View, C: View>(@ViewBuilder name: () -> A, @ViewBuilder quota: () -> B,
                                                @ViewBuilder result: () -> C) -> some View {
        HStack(spacing: 8) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            quota().frame(width: 104)
            result().frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// − valore + con il valore modificabile da tastiera (percentuale, grammi o kcal).
struct QuotaField: View {
    @Binding var split: MealSplit
    let meal: Meal
    let column: SplitColumn
    let day: NutritionGoals

    private var step: Double { split.showsAmounts && column == .kcal ? 25 : 5 }
    private var suffix: String { split.showsAmounts ? (column == .kcal ? "" : "g") : "%" }

    var body: some View {
        let value = split.shown(meal, column, of: day)
        HStack(spacing: 0) {
            Button { split.setShown(value - step, meal, column, of: day) } label: {
                Text("−").frame(width: 28, height: 32)
            }
            .accessibilityLabel("Diminuisci \(meal.title.lowercased())")
            HStack(spacing: 0) {
                TextField("0", value: Binding(get: { Int(value) },
                                              set: { split.setShown(Double($0), meal, column, of: day) }),
                          format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .fixedSize()
                Text(suffix)
            }
            .font(.numeric(13, weight: .regular))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity)
            Button { split.setShown(value + step, meal, column, of: day) } label: {
                Text("+").frame(width: 28, height: 32)
            }
            .accessibilityLabel("Aumenta \(meal.title.lowercased())")
        }
        .font(.system(size: 16))
        .foregroundStyle(Theme.blueLight)
        .buttonStyle(.plain)
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }
}

/// Barra delle quote e riga "TOTALE" per ogni colonna da far tornare, con "Porta a 100" se non torna.
struct MealSplitTotals: View {
    @Binding var split: MealSplit
    let day: NutritionGoals
    let columns: [SplitColumn]

    private static let colors: [Color] = [Theme.text, Theme.azure, Theme.blueLight, Theme.brand]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let shares = Meal.allCases.map { max(0, split.kcalPercent($0, of: day)) }
                let sum = max(shares.reduce(0, +), 100)
                HStack(spacing: 2) {
                    ForEach(Array(shares.enumerated()), id: \.offset) { i, share in
                        Self.colors[i].frame(width: max(0, (geo.size.width - 6) * share / sum))
                    }
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .frame(height: 10)
            ForEach(columns, id: \.self) { column in
                totalRow(column)
            }
            Text("Se un totale non torna, Salva si disattiva e qui compare quanto manca o avanza.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func totalRow(_ column: SplitColumn) -> some View {
        let complete = split.isComplete(column, of: day)
        let missing = split.missing(column, of: day)
        let unit = split.showsAmounts ? " \(column.unit)" : "%"
        let total = Int(split.shownTotal(column, of: day))
        let target = Int(split.shownTarget(column, of: day))
        let label = column == .kcal ? "TOTALE" : "TOTALE \(column.letter)"
        return HStack(spacing: 8) {
            Text(label).foregroundStyle(Theme.textSecondary)
            Spacer()
            if complete {
                Text("\(target)\(unit) ✓").foregroundStyle(Theme.blueLight)
            } else {
                Text("\(total)\(unit) · \(missing > 0 ? "mancano" : "in più") \(Int(abs(missing)))\(unit)")
                    .foregroundStyle(Theme.coral)
                Button(split.showsAmounts ? "Porta a \(target)" : "Porta a 100") {
                    split.balance(column, of: day)
                }
                .font(.numeric(12, weight: .semibold))
                .foregroundStyle(Theme.blueLight)
                .buttonStyle(.plain)
                .disabled(split.shownTotal(column, of: day) == 0)
            }
        }
        .font(.numeric(12, weight: .regular))
    }
}

/// "Personalizza i macro per pasto": carboidrati, proteine e grassi di ogni pasto.
private struct MealMacroGrid: View {
    @Binding var split: MealSplit
    let day: NutritionGoals

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Meal.allCases) { meal in
                    let t = split.target(for: meal, of: day)
                    VStack(spacing: 8) {
                        HStack {
                            Text(meal.title).font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text("\(Int(t.kcal.rounded())) kcal").font(.numeric(13, weight: .regular))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(SplitColumn.macros, id: \.self) { column in
                            HStack {
                                Text(name(column)).font(.system(size: 14))
                                Spacer()
                                Text(split.showsAmounts ? "\(Int((split.value(meal, column)).rounded()))%"
                                                        : "\(Int(column.amount(in: t).rounded())) g")
                                    .font(.numeric(11, weight: .regular))
                                    .foregroundStyle(Theme.textSecondary)
                                QuotaField(split: $split, meal: meal, column: column, day: day).frame(width: 104)
                            }
                        }
                    }
                    .panel(padding: 14)
                }
                MealSplitTotals(split: $split, day: day, columns: SplitColumn.macros)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("Macro per pasto")
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
    }

    private func name(_ column: SplitColumn) -> String {
        switch column {
        case .carbs: return "Carboidrati"
        case .protein: return "Proteine"
        default: return "Grassi"
        }
    }
}
