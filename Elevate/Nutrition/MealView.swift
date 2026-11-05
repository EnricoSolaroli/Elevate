import SwiftUI
import SwiftData

/// Un pasto: elenco alimenti, modifica quantità, elimina.
struct MealView: View {
    let day: Date
    let meal: Meal

    @Query private var entries: [FoodEntry]
    @Environment(\.modelContext) private var context
    private var goalsReader = GoalsReader()
    private var splitReader = MealSplitReader()
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]
    @Query private var dayLogs: [DayLog]
    @Query private var programs: [Program]

    @State private var editing: FoodEntry?
    @State private var adding = false

    init(day: Date, meal: Meal) {
        self.day = day
        self.meal = meal
        let d = Calendar.current.startOfDay(for: day)
        let m = meal.rawValue
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day == d && $0.mealRaw == m }, sort: \FoodEntry.time)
    }

    var body: some View {
        let resolved = GoalResolver.resolve(date: day, types: dayTypes, logs: dayLogs, programs: programs,
                                            fallback: goalsReader.goals)
        let goals = resolved.goals
        let target = splitReader.split(for: resolved.type).target(for: meal, of: goals)
        let totals = entries.totals
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(kcalText(totals.kcal))
                            .font(.system(size: 30, weight: .bold, design: .monospaced))
                            .fontDesign(.monospaced)
                        Text("/ \(kcalText(target.kcal)) kcal")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    HStack(spacing: 14) {
                        MacroBar(title: "Carboidrati", value: totals.carbs, goal: target.carbsGrams, color: NutritionColors.carbs)
                        MacroBar(title: "Proteine", value: totals.protein, goal: target.proteinGrams, color: NutritionColors.protein)
                        MacroBar(title: "Grassi", value: totals.fat, goal: target.fatGrams, color: NutritionColors.fat)
                    }
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Theme.card)

            Section("Alimenti") {
                if entries.isEmpty {
                    Text("Ancora niente in questo pasto.")
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(entries) { entry in
                    Button {
                        editing = entry
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.name).foregroundStyle(.white)
                                Text([entry.brand, entry.portion].filter { !$0.isEmpty }.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Text("\(kcalText(entry.nutrients.kcal)) kcal")
                                .fontDesign(.monospaced)
                                .foregroundStyle(.white)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Diary.delete(entry, context: context)
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    }
                }
                Button {
                    adding = true
                } label: {
                    Label("Aggiungi alimento", systemImage: "plus")
                }
            }
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(meal.title)
        .sheet(item: $editing) { entry in
            EntryEditView(entry: entry)
        }
        .fullScreenCover(isPresented: $adding) {
            AddFoodView(day: day, meal: meal)
        }
    }
}

/// Modifica di una voce già nel diario.
struct EntryEditView: View {
    let entry: FoodEntry
    @State private var amount: Double
    @State private var useServings: Bool
    @State private var meal: Meal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    init(entry: FoodEntry) {
        self.entry = entry
        _meal = State(initialValue: entry.meal)
        if let serving = entry.servingGrams, serving > 0,
           abs(entry.grams / serving - (entry.grams / serving).rounded()) < 0.01 {
            _useServings = State(initialValue: true)
            _amount = State(initialValue: (entry.grams / serving).rounded())
        } else {
            _useServings = State(initialValue: false)
            _amount = State(initialValue: entry.grams)
        }
    }

    private var grams: Double {
        if useServings, let serving = entry.servingGrams { return amount * serving }
        return amount
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.name).font(.title2.bold())
                        if !entry.brand.isEmpty {
                            Text(entry.brand).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    QuantityEditor(amount: $amount, useServings: $useServings,
                                   servingGrams: entry.servingGrams, servingName: entry.servingName)
                    HStack {
                        Text("Pasto").foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Picker("Pasto", selection: $meal) {
                            ForEach(Meal.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    .card(padding: 12)
                    NutritionFacts(nutrients: entry.per100.scaled(toGrams: grams), grams: grams)

                    Button(role: .destructive) {
                        Diary.delete(entry, context: context)
                        dismiss()
                    } label: {
                        Label("Elimina", systemImage: "trash")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Theme.coral)
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Modifica")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        Diary.update(entry, grams: grams, meal: meal, context: context)
                        dismiss()
                    }
                    .disabled(grams <= 0)
                }
            }
        }
    }
}
