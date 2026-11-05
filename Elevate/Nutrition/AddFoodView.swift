import SwiftUI
import SwiftData

/// Aggiunta alimenti a un pasto (design/N-Aggiungi.html): ricerca con il codice a barre nel campo,
/// filtri Recenti/Preferiti/Frequenti/Base e "+ Crea", un + per risultato che diventa ✓.
struct AddFoodView: View {
    let day: Date
    @State private var meal: Meal

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var foods: [Food]
    /// Voci del giorno: quelle nate mentre la schermata è aperta fanno il riepilogo nel titolo.
    @Query private var dayEntries: [FoodEntry]
    @State private var entriesAtOpen: Set<PersistentIdentifier>?

    enum LocalFilter: String, CaseIterable, Identifiable {
        case recent = "Recenti", favorites = "Preferiti", frequent = "Frequenti", base = "Base"
        var id: String { rawValue }
    }

    @State private var query = ""
    @State private var submittedQuery = ""
    @State private var filter: LocalFilter = .recent
    @State private var results: [OFFProduct] = []
    @State private var searching = false
    @State private var message: String?
    @State private var addedKeys: Set<String> = []
    @State private var addedCount = 0

    @State private var detailFood: Food?
    @State private var showScanner = false
    @State private var lookingUp = false
    @State private var notFoundCode: String?
    @State private var customBarcode: String?
    @State private var showCustom = false

    init(day: Date, meal: Meal) {
        self.day = day
        _meal = State(initialValue: meal)
        let d = Calendar.current.startOfDay(for: day)
        _dayEntries = Query(filter: #Predicate<FoodEntry> { $0.day == d })
    }

    /// Voci aggiunte da quando la schermata è aperta (in qualsiasi pasto).
    private var addedEntries: [FoodEntry] {
        guard let entriesAtOpen else { return [] }
        return dayEntries.filter { !entriesAtOpen.contains($0.persistentModelID) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 12) {
                        searchField
                        filterChips
                        if trimmedQuery.isEmpty {
                            localList
                        } else {
                            searchResults
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Theme.background)
            .onAppear {
                if entriesAtOpen == nil { entriesAtOpen = Set(dayEntries.map(\.persistentModelID)) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Menu {
                        Picker("Pasto", selection: $meal) {
                            ForEach(Meal.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(meal.title) ▾").font(.headline).foregroundStyle(Theme.text)
                            Text(addedSummary).font(.numeric(11, weight: .regular))
                                .foregroundStyle(addedEntries.isEmpty ? Theme.textSecondary : Theme.blueLight)
                        }
                    }
                    .accessibilityLabel("Pasto: \(meal.title). \(addedSummary)")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .sensoryFeedback(.success, trigger: addedCount)
            .sheet(item: $detailFood) { food in
                FoodDetailView(food: food, meal: meal, day: day) {
                    registerAdded(food.key)
                }
            }
            .fullScreenCover(isPresented: $showScanner) {
                BarcodeScannerSheet { code in
                    Task { await lookup(barcode: code) }
                }
            }
            .sheet(isPresented: $showCustom) {
                CustomFoodView(barcode: customBarcode) { food in
                    Task {
                        // aspetta che il foglio "Crea alimento" si chiuda
                        try? await Task.sleep(for: .milliseconds(600))
                        detailFood = food
                    }
                }
            }
            .alert("Prodotto non trovato",
                   isPresented: Binding(get: { notFoundCode != nil }, set: { if !$0 { notFoundCode = nil } })) {
                Button("Crea alimento") {
                    customBarcode = notFoundCode
                    notFoundCode = nil
                    showCustom = true
                }
                Button("Annulla", role: .cancel) { notFoundCode = nil }
            } message: {
                Text("Il codice \(notFoundCode ?? "") non è su Open Food Facts. Puoi crearlo tu con i valori dell'etichetta.")
            }
            .overlay {
                if lookingUp {
                    ProgressView("Cerco il prodotto…")
                        .padding(24)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
    }

    // MARK: Parti della schermata

    /// "+ 2 aggiunti · 340 kcal", oppure il giorno se non hai ancora aggiunto niente.
    private var addedSummary: String {
        let added = addedEntries
        guard !added.isEmpty else {
            let cal = Calendar.current
            let weekday = day.formatted(.dateTime.weekday(.abbreviated)).uppercased()
            return String(format: "%@ %02d.%02d", weekday, cal.component(.day, from: day), cal.component(.month, from: day))
        }
        let kcal = added.map(\.nutrients.kcal).reduce(0, +)
        return "+ \(added.count) \(added.count == 1 ? "aggiunto" : "aggiunti") · \(kcalText(kcal)) kcal"
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField("Cerca un alimento o una marca", text: $query)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { Task { await runSearch() } }
            if !query.isEmpty {
                Button {
                    query = ""
                    submittedQuery = ""
                    results = []
                    message = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary)
                }
                .accessibilityLabel("Cancella ricerca")
            }
            Button { showScanner = true } label: {
                Image(systemName: "barcode.viewfinder").font(.system(size: 18)).foregroundStyle(Theme.blueLight)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Scansiona il codice a barre")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .frame(minHeight: 48)
        .panelBackground(radius: 12)
    }

    /// Recenti · Preferiti · Frequenti · Base · + Crea. Mentre cerchi i filtri non contano e restano spenti.
    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(LocalFilter.allCases) { f in
                    PillButton(title: f.rawValue, active: trimmedQuery.isEmpty && filter == f, compact: true) {
                        filter = f
                        query = ""
                    }
                    .accessibilityLabel(f == .base ? "Alimenti base" : f.rawValue)
                }
                PillButton(title: "+ Crea", compact: true) {
                    customBarcode = nil
                    showCustom = true
                }
                .accessibilityLabel("Crea alimento")
            }
        }
    }

    private var localFoods: [Food] {
        switch filter {
        case .recent:
            return foods.filter { $0.lastUsed != nil }
                .sorted { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        case .favorites:
            return foods.filter(\.isFavorite).sorted { $0.name < $1.name }
        case .frequent:
            return foods.filter { $0.useCount > 0 }.sorted { $0.useCount > $1.useCount }
        case .base:
            return []
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder private var localList: some View {
        let list = localFoods
        if filter == .base {
            baseBrowser
        } else if list.isEmpty {
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            foodList(list) { localRow($0) }
        }
    }

    /// Elenco in un pannello, con i separatori tra le righe.
    private func foodList<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                if i > 0 { Divider().overlay(Theme.separator) }
                row(item).padding(.horizontal, 12).padding(.vertical, 4)
            }
        }
        .panelBackground()
    }

    private var emptyText: String {
        switch filter {
        case .recent: return "Qui compariranno gli alimenti che aggiungi.\nCerca un prodotto o scansiona un codice a barre."
        case .favorites: return "Nessun preferito. Tocca la stella nella scheda di un alimento."
        case .frequent: return "Gli alimenti che usi più spesso compariranno qui."
        case .base: return ""
        }
    }

    private func localRow(_ food: Food) -> some View {
        let grams = food.defaultGrams
        let subtitle = [food.brand, portionLabel(grams: grams, servingGrams: food.servingGrams, servingName: food.servingName)]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        return FoodRow(
            name: food.name,
            subtitle: subtitle,
            nutrients: food.per100.scaled(toGrams: grams),
            added: addedKeys.contains(food.key),
            onTap: { detailFood = food },
            onAdd: { quickAdd(food) }
        )
    }

    @ViewBuilder private var searchResults: some View {
        let needle = BaseFoodDatabase.normalize(trimmedQuery)
        let mine = foods.filter {
            BaseFoodDatabase.normalize($0.name).contains(needle) || BaseFoodDatabase.normalize($0.brand).contains(needle)
        }
        let mineKeys = Set(mine.map(\.key))
        let base = BaseFoodDatabase.search(trimmedQuery).filter { !mineKeys.contains($0.id) }.prefix(40)

        if !mine.isEmpty {
            sectionHeader("I tuoi alimenti")
            foodList(mine) { localRow($0) }
        }
        if !base.isEmpty {
            sectionHeader("Alimenti base")
            foodList(Array(base)) { baseRow($0) }
        }

        sectionHeader("Prodotti confezionati · Open Food Facts")
        if submittedQuery != trimmedQuery {
            Button {
                Task { await runSearch() }
            } label: {
                Label("Cerca \"\(trimmedQuery)\" tra i prodotti", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .panelBackground(radius: 14)
            }
            .buttonStyle(.plain)
            .foregroundStyle(NutritionColors.calories)
        } else if searching {
            ProgressView().frame(maxWidth: .infinity, minHeight: 80)
        } else if let message {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 80)
        } else if !results.isEmpty {
            foodList(results) { offRow($0) }
        }
    }

    /// Sfoglia gli alimenti base per categoria.
    private var baseBrowser: some View {
        VStack(spacing: 10) {
            ForEach(BaseFoodDatabase.categories, id: \.self) { category in
                DisclosureGroup {
                    VStack(spacing: 0) {
                        ForEach(Array(BaseFoodDatabase.foods(in: category).enumerated()), id: \.element.id) { i, item in
                            if i > 0 { Divider().overlay(Theme.separator) }
                            baseRow(item).padding(.vertical, 4)
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text(category)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                .tint(Theme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .panelBackground(radius: 14)
            }
            Text("Valori nutrizionali: tabella Ciqual 2025 (ANSES).")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func baseRow(_ item: BaseFood) -> some View {
        let grams = item.servingGrams ?? 100
        return FoodRow(
            name: item.name,
            subtitle: portionLabel(grams: grams, servingGrams: item.servingGrams, servingName: item.servingName),
            nutrients: item.per100.scaled(toGrams: grams),
            added: addedKeys.contains(item.id),
            onTap: { detailFood = Diary.upsert(item, context: context) },
            onAdd: { quickAdd(Diary.upsert(item, context: context)) }
        )
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func offRow(_ product: OFFProduct) -> some View {
        let grams = product.servingGrams ?? 100
        let subtitle = [product.brand, portionLabel(grams: grams, servingGrams: product.servingGrams, servingName: product.servingName)]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        return FoodRow(
            name: product.name,
            subtitle: subtitle,
            nutrients: product.per100.scaled(toGrams: grams),
            added: addedKeys.contains("off:\(product.code)"),
            onTap: { detailFood = Diary.upsert(product, context: context) },
            onAdd: { quickAdd(Diary.upsert(product, context: context)) }
        )
    }

    // MARK: Azioni

    private func quickAdd(_ food: Food) {
        Diary.add(food, grams: food.defaultGrams, meal: meal, day: day, context: context)
        registerAdded(food.key)
    }

    private func registerAdded(_ key: String) {
        addedKeys.insert(key)
        addedCount += 1
    }

    private func runSearch() async {
        let text = trimmedQuery
        guard !text.isEmpty else { return }
        submittedQuery = text
        searching = true
        message = nil
        defer { searching = false }
        do {
            results = try await OpenFoodFacts.search(text)
            if results.isEmpty { message = "Nessun prodotto trovato. Prova con un nome più semplice o crea l'alimento." }
        } catch {
            results = []
            message = error.localizedDescription
        }
    }

    private func lookup(barcode: String) async {
        // lascia chiudere lo scanner prima di aprire la scheda del prodotto
        try? await Task.sleep(for: .milliseconds(600))
        if let food = Diary.food(barcode: barcode, context: context) {
            detailFood = food
            return
        }
        lookingUp = true
        defer { lookingUp = false }
        do {
            if let product = try await OpenFoodFacts.product(barcode: barcode) {
                detailFood = Diary.upsert(product, context: context)
            } else {
                notFoundCode = barcode
            }
        } catch {
            message = error.localizedDescription
            notFoundCode = barcode
        }
    }
}
