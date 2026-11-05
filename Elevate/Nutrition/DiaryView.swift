import SwiftUI
import SwiftData

/// Tab "Nutrizione": riepilogo calorie e macro + i quattro pasti del giorno.
struct DiaryView: View {
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var showGoals = false

    var body: some View {
        NavigationStack {
            DiaryDayView(day: $day)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink {
                            WeeklyJournalView()
                        } label: {
                            Image(systemName: "calendar")
                        }
                        .accessibilityLabel("Diario settimanale")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showGoals = true
                        } label: {
                            Image(systemName: "target")
                        }
                        .accessibilityLabel("Obiettivi")
                    }
                }
                .sheet(isPresented: $showGoals) {
                    NavigationStack {
                        NutritionGoalsView()
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Fine") { showGoals = false }
                                }
                            }
                    }
                }
        }
    }
}

/// Barra data: frecce, calendario (anche giorni futuri) e "Oggi".
struct NutritionDateBar: View {
    @Binding var day: Date
    private let calendar = Calendar.current

    var body: some View {
        HStack(spacing: 10) {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left").frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.textSecondary)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
            .accessibilityLabel("Giorno precedente")

            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Text(label)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.text)
                DatePicker("Giorno", selection: Binding(
                    get: { day },
                    set: { day = calendar.startOfDay(for: $0) }
                ), displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                if !calendar.isDateInToday(day) {
                    PillButton(title: "Oggi", active: true) { day = calendar.startOfDay(for: .now) }
                }
            }
            Spacer(minLength: 0)

            Button { move(1) } label: {
                Image(systemName: "chevron.right").frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.textSecondary)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
            .accessibilityLabel("Giorno successivo")
        }
    }

    private var label: String {
        if calendar.isDateInToday(day) { return "Oggi" }
        if calendar.isDateInTomorrow(day) { return "Domani" }
        if calendar.isDateInYesterday(day) { return "Ieri" }
        return day.formatted(.dateTime.weekday(.wide)).capitalized
    }

    private func move(_ days: Int) {
        day = calendar.date(byAdding: .day, value: days, to: day) ?? day
    }
}

struct DiaryDayView: View {
    @Environment(\.health) private var health
    @Binding var day: Date
    @Query private var entries: [FoodEntry]
    @Environment(\.modelContext) private var context
    private var goalsReader = GoalsReader()
    private var splitReader = MealSplitReader()
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]
    @Query private var dayLogs: [DayLog]
    @Query private var programs: [Program]

    @State private var addingMeal: Meal?
    /// Alimenti registrati in Salute da altre app in questo giorno.
    @State private var external: [ExternalFood] = []
    @State private var importing = false
    @State private var importMessage: String?
    @Query(filter: #Predicate<Food> { $0.needsGrams == true }) private var foodsNeedingGrams: [Food]

    init(day: Binding<Date>) {
        _day = day
        let d = Calendar.current.startOfDay(for: day.wrappedValue)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day == d }, sort: \FoodEntry.time)
    }

    private var resolved: ResolvedGoals {
        GoalResolver.resolve(date: day, types: dayTypes, logs: dayLogs, programs: programs, fallback: goalsReader.goals)
    }

    private var goals: NutritionGoals { resolved.goals }
    /// Quote dei pasti del tipo di giornata di oggi (o dell'obiettivo fisso).
    private var split: MealSplit { splitReader.split(for: resolved.type) }

    /// Tipo di giornata scelto a mano per questo giorno ("" = automatico).
    private var manualTypeID: Binding<String> {
        Binding(
            get: { dayLogs.first { $0.day == Calendar.current.startOfDay(for: day) }?.dayTypeID ?? "" },
            set: { id in
                let log = DayLogs.log(for: day, context: context)
                log.dayTypeID = id
                try? context.save()
            }
        )
    }

    @ViewBuilder private var dayTypeChip: some View {
        if !dayTypes.isEmpty {
            Menu {
                Picker("Tipo di giornata", selection: manualTypeID) {
                    Text("Automatico (dalla scheda)").tag("")
                    ForEach(dayTypes) { t in
                        Text("\(t.name) · \(Int(t.kcal)) kcal").tag(t.id.uuidString)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("TIPO: \(resolved.type?.name ?? "Obiettivo fisso")")
                        .foregroundStyle(Theme.text)
                    Text("· \(Int(goals.kcal)) kcal · \(resolved.source)")
                        .foregroundStyle(Theme.textSecondary)
                    Text("▾").foregroundStyle(Theme.textSecondary)
                }
                .textCase(.uppercase)
                .font(.numeric(12, weight: .regular))
                .tracking(0.6)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                NutritionDateBar(day: $day)
                dayTypeChip
                if day > Calendar.current.startOfDay(for: .now) {
                    Label("Giorno futuro: gli alimenti andranno in Salute quando arriva il momento del pasto.", systemImage: "calendar.badge.clock")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack {
                    Text("Riepilogo").sectionTitle()
                    NavigationLink {
                        NutrientsView(entries: entries, external: external, goals: goals, split: split, title: dayTitle)
                    } label: {
                        Text("DETTAGLI →").font(.numeric(12, weight: .medium)).foregroundStyle(Theme.blueLight)
                    }
                    .padding(.top, 8)
                }
                NavigationLink {
                    NutrientsView(entries: entries, external: external, goals: goals, split: split, title: dayTitle)
                } label: {
                    CalorieSummary(totals: entries.totals + external.totals, goals: goals)
                }
                .buttonStyle(.plain)
                MacroPanel(totals: entries.totals + external.totals, goals: goals)

                Text("Alimentazione").sectionTitle()
                VStack(spacing: 0) {
                    ForEach(Meal.allCases) { meal in
                        mealRow(meal)
                        if meal != Meal.allCases.last {
                            Rectangle().fill(Theme.border).frame(height: 1)
                        }
                    }
                }
                .background(Theme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))

                externalSection
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle("Nutrizione")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: day) {
            Diary.syncPending(context: context, health: health)
            external = day > .now ? [] : await health.externalFoods(on: day)
        }
        .refreshable {
            external = await health.externalFoods(on: day)
        }
        .task(id: "\(day.timeIntervalSince1970)-\(entries.count)-\(Int(entries.totals.kcal))-\(external.count)") {
            guard Calendar.current.isDateInToday(day) else { return }
            let totals = entries.totals + external.totals
            let r = resolved
            WidgetSnapshot.update { snap in snap.fill(totals: totals, resolved: r) }
        }
        .alert("Importazione completata", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
        .fullScreenCover(item: $addingMeal) { meal in
            AddFoodView(day: day, meal: meal)
        }
    }

    // MARK: Altre app

    @ViewBuilder private var externalSection: some View {
        if !external.isEmpty {
            HStack {
                Text("Da altre app").sectionTitle()
                Text(Set(external.map(\.source)).sorted().joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            VStack(spacing: 0) {
                ForEach(external) { food in
                    HStack(spacing: 12) {
                        Image(systemName: food.meal.icon)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(food.name).font(.subheadline).foregroundStyle(.white)
                            Text("\(food.meal.title) · \(food.time.formatted(date: .omitted, time: .shortened)) · C \(Int(food.nutrients.carbs)) P \(Int(food.nutrients.protein)) G \(Int(food.nutrients.fat))")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text("\(kcalText(food.nutrients.kcal)) kcal")
                            .font(.numeric(13, weight: .regular))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    if food.id != external.last?.id {
                        Rectangle().fill(Theme.border).frame(height: 1)
                    }
                }
            }
            .panel(padding: 0)
            Text("Contano nei totali del giorno. Il pasto è dedotto dall'orario. Per modificarli usa l'app da cui arrivano.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        importButton
        if !foodsNeedingGrams.isEmpty {
            NavigationLink {
                ImportedFoodsView()
            } label: {
                HStack {
                    Image(systemName: "scalemass").foregroundStyle(Theme.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Indica i grammi delle porzioni").font(.subheadline.weight(.semibold))
                        Text("\(foodsNeedingGrams.count) cibi importati da Yazio senza grammi")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                .foregroundStyle(Theme.text)
                .panel(padding: 14, radius: 12)
            }
            .buttonStyle(.plain)
        }
    }

    private var importButton: some View {
        Button {
            importing = true
            Task {
                let result = await ExternalFoodImporter.importFoods(context: context, health: health)
                importing = false
                importMessage = result.created + result.updated == 0
                    ? "Non ho trovato alimenti di altre app negli ultimi 6 mesi."
                    : "\(result.created) nuovi alimenti e \(result.updated) aggiornati. Yazio non passa i grammi a Salute: apri \"Indica i grammi delle porzioni\" e scrivi quanti grammi era la tua porzione di ciascun cibo."
            }
        } label: {
            HStack {
                if importing { ProgressView().tint(.white) } else { Image(systemName: "square.and.arrow.down") }
                Text(importing ? "Importazione…" : "Importa i miei cibi da Yazio")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(importing)
    }

    private var dayTitle: String {
        Calendar.current.isDateInToday(day) ? "Oggi" : day.formatted(.dateTime.weekday(.wide).day().month())
    }

    private func mealRow(_ meal: Meal) -> some View {
        let items = entries.filter { $0.meal == meal }
        let others = external.filter { $0.meal == meal }
        let kcal = items.totals.kcal + others.totals.kcal
        let target = split.target(for: meal, of: goals).kcal
        let preview = (items.map(\.name) + others.map(\.name)).joined(separator: ", ")
        let over = kcal - target
        return HStack(spacing: 8) {
            NavigationLink {
                MealView(day: day, meal: meal, external: others)
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meal.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                        if target > 0, over > target * 0.05 {
                            Text("+\(kcalText(over)) sopra il previsto").font(.system(size: 12)).foregroundStyle(Theme.coral)
                        }
                        Text(preview.isEmpty ? "vuota" : preview)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text("\(kcalText(kcal))\(Text("/\(kcalText(target))").foregroundStyle(Theme.textSecondary))")
                        .font(.numeric(13, weight: .regular))
                        .foregroundStyle(Theme.text)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue("\(kcalText(kcal)) su \(kcalText(target)) kcal")

            Button {
                addingMeal = meal
            } label: {
                Text("+")
                    .font(.numeric(20, weight: .semibold))
                    .foregroundStyle(Theme.blueLight)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Aggiungi a \(meal.title)")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
    }
}

/// Card compatta per la Home (oggi o il giorno scelto in Home).
struct NutritionHomeCard: View {
    @Environment(\.health) private var health
    let day: Date
    @Query private var entries: [FoodEntry]
    private var goalsReader = GoalsReader()
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]
    @Query private var dayLogs: [DayLog]
    @Query private var programs: [Program]

    init(day: Date = .now) {
        let d = Calendar.current.startOfDay(for: day)
        self.day = d
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day == d })
    }

    @State private var external: [ExternalFood] = []

    var body: some View {
        let resolved = GoalResolver.resolve(date: day, types: dayTypes, logs: dayLogs, programs: programs, fallback: goalsReader.goals)
        let goals = resolved.goals
        let totals = entries.totals + external.totals
        let count = entries.count + external.count
        let remaining = goals.kcal - totals.kcal
        VStack(alignment: .leading, spacing: 6) {
            Text("NUTRIZIONE →").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(kcalText(totals.kcal))
                    .font(.numeric(20))
                    .foregroundStyle(remaining >= 0 ? Theme.text : Theme.coral)
                Text("/ \(kcalText(goals.kcal))")
                    .font(.numeric(11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text("kcal mangiate")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
            Text("\(kcalText(abs(remaining))) \(remaining >= 0 ? "disponibili" : "in eccesso")")
                .font(.numeric(11, weight: .regular))
                .foregroundStyle(remaining >= 0 ? Theme.blueLight : Theme.coral)
            Text(resolved.type.map { "\($0.name) · \(count) alimenti" } ?? "\(count) alimenti")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            HStack(spacing: 4) {
                macro("C", totals.carbs, goals.carbsGrams)
                macro("P", totals.protein, goals.proteinGrams)
                macro("G", totals.fat, goals.fatGrams)
            }
        }
        .panel(padding: 12)
        .task(id: "\(day.timeIntervalSince1970)-\(entries.count)-\(Int(entries.totals.kcal))") {
            external = await health.externalFoods(on: day)
            if Calendar.current.isDateInToday(day) { pushWidget() }
        }
    }

    /// Macro compatto: barra e grammi / obiettivo.
    private func macro(_ letter: String, _ value: Double, _ goal: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            LinearBar(fraction: goal > 0 ? value / goal : 0, height: 5, warnOver: true)
            Text("\(letter) \(gramsText(value))/\(Int(goal.rounded()))")
                .font(.numeric(9, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    /// Calorie e macro di oggi per i widget.
    private func pushWidget() {
        let resolved = GoalResolver.resolve(date: .now, types: dayTypes, logs: dayLogs, programs: programs, fallback: goalsReader.goals)
        WidgetSnapshot.update { snap in
            snap.fill(totals: entries.totals + external.totals, resolved: resolved)
        }
    }
}
