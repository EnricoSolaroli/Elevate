import SwiftUI
import SwiftData

/// Obiettivi alimentari: calorie + percentuali, oppure grammi dei macro (calorie calcolate).
struct NutritionGoalsView: View {
    @AppStorage(AppSettings.goalMode) private var mode: String
    @AppStorage(AppSettings.kcalGoal) private var kcal: Double
    @AppStorage(AppSettings.carbsPct) private var carbsPct: Double
    @AppStorage(AppSettings.proteinPct) private var proteinPct: Double
    @AppStorage(AppSettings.fatPct) private var fatPct: Double
    @AppStorage(AppSettings.carbsGrams) private var carbsG: Double
    @AppStorage(AppSettings.proteinGrams) private var proteinG: Double
    @AppStorage(AppSettings.fatGrams) private var fatG: Double
    private var splitReader = MealSplitReader()
    @State private var editingSplit = false
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]

    private var goals: NutritionGoals {
        mode == "grams"
            ? .fromGrams(carbs: carbsG, protein: proteinG, fat: fatG)
            : .fromPercent(kcal: kcal, carbs: carbsPct, protein: proteinPct, fat: fatPct)
    }

    var body: some View {
        Form {
            Section {
                Picker("Imposta", selection: Binding(get: { mode }, set: switchMode)) {
                    Text("Percentuali").tag("percent")
                    Text("Grammi").tag("grams")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
            }

            if mode == "grams" {
                Section {
                    gramsRow("Carboidrati", $carbsG, color: NutritionColors.carbs, kcalPerGram: 4)
                    gramsRow("Proteine", $proteinG, color: NutritionColors.protein, kcalPerGram: 4)
                    gramsRow("Grassi", $fatG, color: NutritionColors.fat, kcalPerGram: 9)
                } header: {
                    Text("Grammi al giorno")
                } footer: {
                    Text("Le calorie si calcolano da sole: carboidrati e proteine 4 kcal/g, grassi 9 kcal/g.")
                }
                Section {
                    LabeledContent("Calorie totali") {
                        Text("\(Int(goals.kcal.rounded())) kcal")
                            .font(.title3.weight(.bold))
                            .fontDesign(.monospaced)
                            .foregroundStyle(.white)
                    }
                    split
                }
            } else {
                Section {
                    numberRow("Calorie", $kcal, unit: "kcal", step: 50, range: 1000...6000)
                } header: {
                    Text("Calorie al giorno")
                }
                Section {
                    numberRow("Carboidrati", $carbsPct, unit: "%", step: 5, range: 0...100)
                    numberRow("Proteine", $proteinPct, unit: "%", step: 5, range: 0...100)
                    numberRow("Grassi", $fatPct, unit: "%", step: 5, range: 0...100)
                } header: {
                    Text("Ripartizione")
                } footer: {
                    let sum = Int((carbsPct + proteinPct + fatPct).rounded())
                    if sum != 100 {
                        Text("Le percentuali sommano \(sum)%: devono fare 100%.")
                            .foregroundStyle(Theme.warning)
                    } else {
                        Text("Carboidrati \(Int(goals.carbsGrams.rounded())) g · proteine \(Int(goals.proteinGrams.rounded())) g · grassi \(Int(goals.fatGrams.rounded())) g")
                    }
                }
            }

            Section {
                NavigationLink {
                    DayTypesView()
                } label: {
                    Label("Obiettivi diversi per tipo di giornata", systemImage: "calendar.badge.clock")
                }
            } footer: {
                Text("Es. Allenamento 2300, Cardio 2000, Refeed 2800. Se crei dei tipi, l'obiettivo qui sopra resta solo come riserva.")
            }

            Section {
                let split = splitReader.general
                ForEach(Meal.allCases) { meal in
                    LabeledContent(meal.title, value: "\(Int(split.kcalPercent(meal, of: goals).rounded()))% · \(Int(split.target(for: meal, of: goals).kcal.rounded())) kcal")
                }
                Button("Modifica le quote dei pasti") { editingSplit = true }
            } header: {
                Text("Quote dei pasti")
            } footer: {
                let own = dayTypes.filter { splitReader.byType[$0.id.uuidString] != nil }.map(\.name)
                Text((splitReader.general.proportional ? "Ogni pasto ha la stessa ripartizione dei macro della giornata."
                                                       : "Carboidrati, proteine e grassi scelti pasto per pasto.")
                     + (own.isEmpty ? "" : " Con quote proprie: \(own.joined(separator: ", "))."))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Obiettivi")
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
        .sheet(isPresented: $editingSplit) {
            MealSplitEditor(targets: MealSplitTarget.all(fixed: goals, types: dayTypes), selection: "",
                            general: splitReader.general, byType: splitReader.byType) { general, byType in
                splitReader.save(general: general, byType: byType)
            }
        }
    }

    /// Passando da una modalità all'altra si parte dai valori attuali.
    private func switchMode(_ newMode: String) {
        guard newMode != mode else { return }
        let current = goals
        if newMode == "grams" {
            carbsG = current.carbsGrams.rounded()
            proteinG = current.proteinGrams.rounded()
            fatG = current.fatGrams.rounded()
        } else if current.kcal > 0 {
            kcal = (current.kcal / 50).rounded() * 50
            carbsPct = (current.carbsGrams * 4 / current.kcal * 100).rounded()
            proteinPct = (current.proteinGrams * 4 / current.kcal * 100).rounded()
            fatPct = 100 - carbsPct - proteinPct
        }
        mode = newMode
    }

    private var split: some View {
        let total = max(goals.kcal, 1)
        return HStack(spacing: 12) {
            share("Carb.", goals.carbsGrams * 4 / total, NutritionColors.carbs)
            share("Prot.", goals.proteinGrams * 4 / total, NutritionColors.protein)
            share("Grassi", goals.fatGrams * 9 / total, NutritionColors.fat)
        }
    }

    private func share(_ label: String, _ fraction: Double, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(Int((fraction * 100).rounded()))%")
                .font(.headline)
                .fontDesign(.monospaced)
            ProgressBar(fraction: fraction, color: color)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func gramsRow(_ label: String, _ value: Binding<Double>, color: Color, kcalPerGram: Double) -> some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text("\(Int((value.wrappedValue * kcalPerGram).rounded())) kcal")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            TextField("0", value: value, format: .number.precision(.fractionLength(0)))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 60)
                .fontDesign(.monospaced)
            Text("g").foregroundStyle(Theme.textSecondary)
            Stepper(label, value: value, in: 0...1000, step: 5)
                .labelsHidden()
        }
    }

    private func numberRow(_ label: String, _ value: Binding<Double>, unit: String, step: Double,
                           range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number.precision(.fractionLength(0)))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
                .fontDesign(.monospaced)
            Text(unit).foregroundStyle(Theme.textSecondary)
            Stepper(label, value: value, in: range, step: step)
                .labelsHidden()
        }
    }
}
