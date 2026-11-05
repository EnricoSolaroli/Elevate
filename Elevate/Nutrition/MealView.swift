import SwiftUI
import SwiftData

/// Dettaglio del pasto (design/N-Pasto.html): sintesi sulla quota del pasto, elenco alimenti
/// (tocca per cambiare la quantità, scorri per togliere), + in alto per aggiungere.
/// I cibi di altre app si vedono e contano nel totale, ma si modificano solo nell'app da cui arrivano.
struct MealView: View {
    let day: Date
    let meal: Meal
    /// Cibi di altre app di questo pasto, gli stessi che conta la riga della schermata principale.
    let external: [ExternalFood]

    @Query private var entries: [FoodEntry]
    @Environment(\.modelContext) private var context
    private var goalsReader = GoalsReader()
    private var splitReader = MealSplitReader()
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]
    @Query private var dayLogs: [DayLog]
    @Query private var programs: [Program]

    @State private var editing: FoodEntry?
    @State private var adding = false

    init(day: Date, meal: Meal, external: [ExternalFood]) {
        self.day = day
        self.meal = meal
        self.external = external
        let d = Calendar.current.startOfDay(for: day)
        let m = meal.rawValue
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day == d && $0.mealRaw == m }, sort: \FoodEntry.time)
    }

    var body: some View {
        let resolved = GoalResolver.resolve(date: day, types: dayTypes, logs: dayLogs, programs: programs,
                                            fallback: goalsReader.goals)
        let goals = resolved.goals
        let split = splitReader.split(for: resolved.type)
        let target = split.target(for: meal, of: goals)
        let totals = entries.totals + external.totals
        List {
            Section {
                summary(totals: totals, target: target, quota: split.kcalPercent(meal, of: goals))
            }
            .listRowBackground(Theme.panel)

            Section {
                if entries.isEmpty && external.isEmpty {
                    Text("Ancora niente in questo pasto: tocca + in alto per aggiungere.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(entries) { entry in
                    Button {
                        editing = entry
                    } label: {
                        foodRow(entry)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            Diary.delete(entry, context: context)
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    }
                }
                NavigationLink {
                    NutrientsView(entries: entries, external: external, goals: goals, split: split,
                                  title: meal.title, meal: meal)
                } label: {
                    Text("Tutti i nutrienti del pasto").font(.system(size: 14)).foregroundStyle(Theme.text)
                }
            } footer: {
                if !entries.isEmpty {
                    Text("Tocca un alimento per cambiare la quantità, scorri a sinistra per toglierlo.")
                }
            }
            .listRowBackground(Theme.panel)

            if !external.isEmpty {
                Section {
                    ForEach(external) { food in
                        externalRow(food)
                    }
                } header: {
                    Text("Da altre app · \(Set(external.map(\.source)).sorted().joined(separator: ", "))")
                } footer: {
                    Text("Contano nel totale del pasto. Il pasto è dedotto dall'orario. Per modificarli usa l'app da cui arrivano.")
                }
                .listRowBackground(Theme.panel)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(meal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(meal.title).font(.headline)
                    Text(dateText).font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    adding = true
                } label: {
                    Image(systemName: "plus").foregroundStyle(.white)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .accessibilityLabel("Aggiungi a \(meal.title.lowercased())")
            }
        }
        .sheet(item: $editing) { entry in
            EntryEditView(entry: entry)
        }
        .fullScreenCover(isPresented: $adding) {
            AddFoodView(day: day, meal: meal)
        }
    }

    /// "740 / 805 kcal · QUOTA 35%" e C/P/G sulla quota del pasto.
    private func summary(totals: Nutrients, target: NutritionGoals, quota: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(kcalText(totals.kcal))
                    .font(.numeric(28))
                    .foregroundStyle(target.kcal > 0 && totals.kcal > target.kcal * 1.05 ? Theme.coral : Theme.text)
                Text("/ \(kcalText(target.kcal)) kcal")
                    .font(.numeric(13, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("QUOTA \(Int(quota.rounded()))%")
                    .font(.numeric(11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: 12) {
                macro("C", totals.carbs, target.carbsGrams)
                macro("P", totals.protein, target.proteinGrams)
                macro("G", totals.fat, target.fatGrams)
            }
        }
        .padding(.vertical, 6)
    }

    private func macro(_ letter: String, _ value: Double, _ goal: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 3) {
                Text(letter).foregroundStyle(Theme.textSecondary)
                Text("\(Int(value.rounded()))").foregroundStyle(Theme.text)
                Text("/\(Int(goal.rounded()))").foregroundStyle(Theme.textSecondary)
            }
            .font(.numeric(12, weight: .regular))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            LinearBar(fraction: goal > 0 ? value / goal : 0, height: 5, warnOver: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Nome; sotto marca, quantità e macro; kcal a destra.
    private func foodRow(_ entry: FoodEntry) -> some View {
        let n = entry.nutrients
        let detail = [entry.brand, entry.portion].filter { !$0.isEmpty }.joined(separator: ", ")
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.system(size: 15)).foregroundStyle(Theme.text).lineLimit(2)
                Text("\(detail) · C \(Int(n.carbs.rounded())) P \(Int(n.protein.rounded())) G \(Int(n.fat.rounded()))")
                    .font(.numeric(11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Text(kcalText(n.kcal)).font(.numeric(15, weight: .regular)).foregroundStyle(Theme.text)
        }
    }

    /// Come `foodRow`, con fonte e orario al posto della quantità; non si tocca né si scorre.
    private func externalRow(_ food: ExternalFood) -> some View {
        let n = food.nutrients
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name).font(.system(size: 15)).foregroundStyle(Theme.text).lineLimit(2)
                Text("\(food.source), \(food.time.formatted(date: .omitted, time: .shortened)) · C \(Int(n.carbs.rounded())) P \(Int(n.protein.rounded())) G \(Int(n.fat.rounded()))")
                    .font(.numeric(11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
            Text(kcalText(n.kcal)).font(.numeric(15, weight: .regular)).foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Da \(food.source): si modifica in quell'app")
    }

    /// "GIO 05.11"
    private var dateText: String {
        let cal = Calendar.current
        let weekday = day.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        return String(format: "%@ %02d.%02d", weekday, cal.component(.day, from: day), cal.component(.month, from: day))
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
