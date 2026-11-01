import SwiftUI
import SwiftData

/// Aggiunta alimenti a un pasto: ricerca, codice a barre, recenti, preferiti, frequenti.
struct AddFoodView: View {
    let day: Date
    @State private var meal: Meal

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var foods: [Food]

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
    @FocusState private var searchFocused: Bool

    init(day: Date, meal: Meal) {
        self.day = day
        _meal = State(initialValue: meal)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 16) {
                        actions
                        searchField
                        if trimmedQuery.isEmpty {
                            filterPicker
                            localList
                        } else {
                            searchResults
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 100)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) {
                Button {
                    dismiss()
                } label: {
                    Text("Fine")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("\(addedCount)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(NutritionColors.calories)
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(NutritionColors.calories, lineWidth: 2))
                        .accessibilityLabel("\(addedCount) alimenti aggiunti")
                }
                ToolbarItem(placement: .principal) {
                    Menu {
                        Picker("Pasto", selection: $meal) {
                            ForEach(Meal.allCases) { Text($0.title).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(meal.title).font(.headline)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                    }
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

    private var actions: some View {
        HStack(spacing: 12) {
            actionTile("Ricerca", "magnifyingglass", selected: true) { searchFocused = true }
            actionTile("Codice a barre", "barcode.viewfinder", selected: false) { showScanner = true }
            actionTile("Crea", "square.and.pencil", selected: false) {
                customBarcode = nil
                showCustom = true
            }
        }
        .padding(.top, 8)
    }

    private func actionTile(_ title: String, _ icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(selected ? NutritionColors.calories : .clear, lineWidth: 2)
                    )
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField(meal.prompt, text: $query)
                .focused($searchFocused)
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
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(NutritionColors.calories, lineWidth: 1.5))
    }

    private var filterPicker: some View {
        Picker("Filtro", selection: $filter) {
            ForEach(LocalFilter.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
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
            VStack(spacing: 4) {
                ForEach(list) { food in
                    localRow(food)
                    Divider().overlay(Theme.separator)
                }
            }
        }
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
            kcal: food.per100.scaled(toGrams: grams).kcal,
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
            VStack(spacing: 4) {
                ForEach(mine) { food in
                    localRow(food)
                    Divider().overlay(Theme.separator)
                }
            }
        }
        if !base.isEmpty {
            sectionHeader("Alimenti base")
            VStack(spacing: 4) {
                ForEach(Array(base)) { item in
                    baseRow(item)
                    Divider().overlay(Theme.separator)
                }
            }
        }

        sectionHeader("Prodotti confezionati · Open Food Facts")
        if submittedQuery != trimmedQuery {
            Button {
                Task { await runSearch() }
            } label: {
                Label("Cerca \"\(trimmedQuery)\" tra i prodotti", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        } else {
            VStack(spacing: 4) {
                ForEach(results) { product in
                    offRow(product)
                    Divider().overlay(Theme.separator)
                }
            }
        }
    }

    /// Sfoglia gli alimenti base per categoria.
    private var baseBrowser: some View {
        VStack(spacing: 10) {
            ForEach(BaseFoodDatabase.categories, id: \.self) { category in
                DisclosureGroup {
                    VStack(spacing: 4) {
                        ForEach(BaseFoodDatabase.foods(in: category)) { item in
                            baseRow(item)
                            Divider().overlay(Theme.separator)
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
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
            kcal: item.per100.scaled(toGrams: grams).kcal,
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
            kcal: product.per100.scaled(toGrams: grams).kcal,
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
