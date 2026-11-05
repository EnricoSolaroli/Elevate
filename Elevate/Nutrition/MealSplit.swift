import Foundation

/// Una colonna delle quote: calorie o uno dei tre macro.
enum SplitColumn: String, CaseIterable, Codable, CodingKeyRepresentable {
    case kcal, carbs, protein, fat

    static let macros: [SplitColumn] = [.carbs, .protein, .fat]

    var letter: String {
        switch self {
        case .kcal: return "kcal"
        case .carbs: return "C"
        case .protein: return "P"
        case .fat: return "G"
        }
    }

    /// Unità quando l'editor mostra le quantità invece delle percentuali.
    var unit: String { self == .kcal ? "kcal" : "g" }

    /// Quantità del giorno per questa colonna.
    func amount(in day: NutritionGoals) -> Double {
        switch self {
        case .kcal: return day.kcal
        case .carbs: return day.carbsGrams
        case .protein: return day.proteinGrams
        case .fat: return day.fatGrams
        }
    }
}

extension Meal: CodingKeyRepresentable {}

/// Quote dei pasti: quanta parte dell'obiettivo del giorno spetta a ogni pasto.
/// Si salvano sempre percentuali; i grammi dell'editor sono solo un modo di scriverle.
struct MealSplit: Equatable, Codable {
    /// Percentuale delle calorie del giorno per pasto (0–100). Con i macro in proporzione,
    /// anche carboidrati, proteine e grassi del pasto sono la stessa percentuale di quelli del giorno.
    var kcal: [Meal: Double]
    /// false = ogni pasto ha le sue percentuali di carboidrati, proteine e grassi (`macros`)
    /// e le sue calorie si ricavano da quelle (4/4/9 kcal per grammo).
    var proportional = true
    var macros: [Meal: [SplitColumn: Double]] = [:]
    /// L'editor mostra grammi e kcal invece delle percentuali.
    var showsAmounts = false

    /// Quote di sempre: colazione 30%, pranzo 40%, cena 25%, spuntini 5%.
    static let standard = MealSplit(kcal: [.breakfast: 30, .lunch: 40, .dinner: 25, .snacks: 5])

    /// Percentuale delle calorie del giorno per questo pasto (0 se manca), con i macro in proporzione.
    func percent(_ meal: Meal) -> Double { kcal[meal] ?? 0 }

    /// Obiettivo del pasto ricavato dall'obiettivo del giorno.
    func target(for meal: Meal, of day: NutritionGoals) -> NutritionGoals {
        if proportional {
            let share = percent(meal) / 100
            return NutritionGoals(kcal: day.kcal * share,
                                  carbsGrams: day.carbsGrams * share,
                                  proteinGrams: day.proteinGrams * share,
                                  fatGrams: day.fatGrams * share)
        }
        let carbs = day.carbsGrams * value(meal, .carbs) / 100
        let protein = day.proteinGrams * value(meal, .protein) / 100
        let fat = day.fatGrams * value(meal, .fat) / 100
        return NutritionGoals(kcal: carbs * 4 + protein * 4 + fat * 9,
                              carbsGrams: carbs, proteinGrams: protein, fatGrams: fat)
    }

    /// Quota delle calorie del giorno per il pasto (ricavata dai macro se sono personalizzati).
    func kcalPercent(_ meal: Meal, of day: NutritionGoals) -> Double {
        if proportional { return percent(meal) }
        return day.kcal > 0 ? target(for: meal, of: day).kcal / day.kcal * 100 : 0
    }

    // MARK: Modifica (editor)

    /// Colonne che si scrivono e devono tornare: in proporzione solo le calorie, altrimenti i tre macro.
    var columns: [SplitColumn] { proportional ? [.kcal] : SplitColumn.macros }

    /// Percentuale salvata per pasto e colonna.
    func value(_ meal: Meal, _ column: SplitColumn) -> Double {
        column == .kcal ? percent(meal) : macros[meal]?[column] ?? 0
    }

    mutating func setValue(_ value: Double, _ meal: Meal, _ column: SplitColumn) {
        if column == .kcal { kcal[meal] = value } else { macros[meal, default: [:]][column] = value }
    }

    /// Valore come lo vede l'utente: percentuale, oppure grammi o kcal arrotondati.
    func shown(_ meal: Meal, _ column: SplitColumn, of day: NutritionGoals) -> Double {
        let pct = value(meal, column)
        return showsAmounts ? (pct * column.amount(in: day) / 100).rounded() : pct.rounded()
    }

    /// Scrive il valore visto dall'utente: in grammi o kcal diventa la percentuale corrispondente.
    mutating func setShown(_ shown: Double, _ meal: Meal, _ column: SplitColumn, of day: NutritionGoals) {
        let value = max(0, shown)
        if showsAmounts {
            let amount = column.amount(in: day)
            setValue(amount > 0 ? value / amount * 100 : 0, meal, column)
        } else {
            setValue(value, meal, column)
        }
    }

    /// Totale da raggiungere nella colonna, nell'unità mostrata: 100%, oppure i grammi o le kcal del giorno.
    func shownTarget(_ column: SplitColumn, of day: NutritionGoals) -> Double {
        showsAmounts ? column.amount(in: day).rounded() : 100
    }

    func shownTotal(_ column: SplitColumn, of day: NutritionGoals) -> Double {
        Meal.allCases.map { shown($0, column, of: day) }.reduce(0, +)
    }

    /// Quanto manca (positivo) o avanza (negativo) nella colonna, nell'unità mostrata.
    func missing(_ column: SplitColumn, of day: NutritionGoals) -> Double {
        shownTarget(column, of: day) - shownTotal(column, of: day)
    }

    /// La colonna torna se i valori mostrati fanno il totale, oppure se le percentuali salvate fanno 100
    /// (passando da percentuali a grammi l'arrotondamento può spostare di 1 la somma mostrata).
    func isComplete(_ column: SplitColumn, of day: NutritionGoals) -> Bool {
        let stored = Meal.allCases.map { value($0, column) }.reduce(0, +)
        return abs(missing(column, of: day)) < 0.5 || abs(stored - 100) < 0.01
    }

    func isComplete(of day: NutritionGoals) -> Bool {
        columns.allSatisfy { isComplete($0, of: day) }
    }

    /// "Porta a 100": riscala i valori mostrati della colonna in proporzione, interi, fino al totale.
    mutating func balance(_ column: SplitColumn, of day: NutritionGoals) {
        let values = Meal.allCases.map { shown($0, column, of: day) }
        let balanced = Self.balanced(values, to: shownTarget(column, of: day))
        for (meal, v) in zip(Meal.allCases, balanced) { setShown(v, meal, column, of: day) }
    }

    /// Valori interi proporzionali a `values` che sommano `total`; il resto dell'arrotondamento
    /// va ai valori più grandi. Se sono tutti 0 non cambia nulla.
    static func balanced(_ values: [Double], to total: Double) -> [Double] {
        let sum = values.reduce(0, +)
        guard sum > 0 else { return values }
        var result = values.map { ($0 / sum * total).rounded(.down) }
        var rest = Int((total - result.reduce(0, +)).rounded())
        let order = values.indices.sorted { values[$0] > values[$1] }
        var i = 0
        while rest > 0 && !order.isEmpty {
            result[order[i % order.count]] += 1
            rest -= 1
            i += 1
        }
        return result
    }

    /// Passa dai macro in proporzione a quelli personalizzati e viceversa, senza cambiare gli obiettivi
    /// dei pasti quando si può: i macro partono dalla quota delle calorie; al ritorno la quota delle
    /// calorie è quella ricavata dai macro, arrotondata a interi che fanno 100.
    mutating func setProportional(_ on: Bool, of day: NutritionGoals) {
        guard on != proportional else { return }
        if on {
            let shares = Meal.allCases.map { kcalPercent($0, of: day) }
            for (meal, v) in zip(Meal.allCases, Self.balanced(shares, to: 100)) { kcal[meal] = v }
            proportional = true
        } else {
            for meal in Meal.allCases {
                macros[meal] = Dictionary(uniqueKeysWithValues: SplitColumn.macros.map { ($0, percent(meal)) })
            }
            proportional = false
        }
    }
}

extension MealSplit {
    /// Quote valide per un tipo di giornata: le sue se ne ha, altrimenti quelle dell'obiettivo fisso.
    /// Le quote di un tipo che non esiste più restano nel dizionario ma non vengono mai scelte.
    static func resolve(typeID: String?, byType: [String: MealSplit], general: MealSplit) -> MealSplit {
        typeID.flatMap { byType[$0] } ?? general
    }
}

// MARK: - Salvataggio (JSON in AppSettings)

enum MealSplitStore {
    /// nil se il testo è vuoto (mai salvato) o non si legge.
    static func decode(_ json: String) -> MealSplit? {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(MealSplit.self, from: data)
    }

    static func encode(_ split: MealSplit) -> String {
        guard let data = try? JSONEncoder().encode(split) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// Quote per tipo di giornata (chiave: id del tipo). Vuoto o illeggibile = nessun tipo con quote proprie.
    static func decodeByType(_ json: String) -> [String: MealSplit] {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return [:] }
        return (try? JSONDecoder().decode([String: MealSplit].self, from: data)) ?? [:]
    }

    static func encodeByType(_ splits: [String: MealSplit]) -> String {
        guard !splits.isEmpty, let data = try? JSONEncoder().encode(splits) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
