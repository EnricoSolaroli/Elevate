import Foundation
import SwiftData

// MARK: - Pasti

enum Meal: Int, CaseIterable, Identifiable, Codable {
    case breakfast, lunch, dinner, snacks

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "Colazione"
        case .lunch: return "Pranzo"
        case .dinner: return "Cena"
        case .snacks: return "Spuntini"
        }
    }

    var icon: String {
        switch self {
        case .breakfast: return "cup.and.saucer.fill"
        case .lunch: return "fork.knife"
        case .dinner: return "moon.stars.fill"
        case .snacks: return "carrot.fill"
        }
    }

    var prompt: String {
        switch self {
        case .breakfast: return "Cosa hai mangiato a colazione?"
        case .lunch: return "Cosa hai mangiato a pranzo?"
        case .dinner: return "Cosa hai mangiato a cena?"
        case .snacks: return "Cosa hai mangiato come spuntino?"
        }
    }

    /// Quota delle calorie giornaliere per questo pasto.
    var share: Double {
        switch self {
        case .breakfast: return 0.30
        case .lunch: return 0.40
        case .dinner: return 0.25
        case .snacks: return 0.05
        }
    }

    /// Ora usata per registrare in Salute gli alimenti di giorni passati.
    var typicalHour: Int {
        switch self {
        case .breakfast: return 8
        case .lunch: return 13
        case .dinner: return 20
        case .snacks: return 16
        }
    }

    static func current(at date: Date = .now) -> Meal {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case ..<11: return .breakfast
        case ..<15: return .lunch
        case ..<18: return .snacks
        default: return .dinner
        }
    }
}

// MARK: - Valori nutrizionali

struct Nutrients: Sendable {
    var kcal: Double
    var carbs: Double
    var protein: Double
    var fat: Double
    var fiber: Double?
    var sugars: Double?
    var saturatedFat: Double?
    var salt: Double?
    /// Vitamine e minerali (assenti = dato non disponibile).
    var micros: [Micro: Double] = [:]

    static let zero = Nutrients(kcal: 0, carbs: 0, protein: 0, fat: 0)

    /// Valori per `grams` grammi partendo da valori per 100 g.
    func scaled(toGrams grams: Double) -> Nutrients {
        let f = grams / 100
        return Nutrients(
            kcal: kcal * f, carbs: carbs * f, protein: protein * f, fat: fat * f,
            fiber: fiber.map { $0 * f }, sugars: sugars.map { $0 * f },
            saturatedFat: saturatedFat.map { $0 * f }, salt: salt.map { $0 * f },
            micros: micros.mapValues { $0 * f }
        )
    }

    static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        func sum(_ x: Double?, _ y: Double?) -> Double? {
            if x == nil && y == nil { return nil }
            return (x ?? 0) + (y ?? 0)
        }
        return Nutrients(
            kcal: a.kcal + b.kcal, carbs: a.carbs + b.carbs, protein: a.protein + b.protein, fat: a.fat + b.fat,
            fiber: sum(a.fiber, b.fiber), sugars: sum(a.sugars, b.sugars),
            saturatedFat: sum(a.saturatedFat, b.saturatedFat), salt: sum(a.salt, b.salt),
            micros: a.micros.merging(b.micros, uniquingKeysWith: +)
        )
    }
}

extension Array where Element == FoodEntry {
    var totals: Nutrients { reduce(Nutrients.zero) { $0 + $1.nutrients } }
}

// MARK: - Obiettivi

struct NutritionGoals {
    var kcal: Double
    var carbsGrams: Double
    var proteinGrams: Double
    var fatGrams: Double

    static func fromPercent(kcal: Double, carbs: Double, protein: Double, fat: Double) -> NutritionGoals {
        NutritionGoals(kcal: kcal,
                       carbsGrams: kcal * carbs / 100 / 4,
                       proteinGrams: kcal * protein / 100 / 4,
                       fatGrams: kcal * fat / 100 / 9)
    }

    /// Calorie dai grammi: carboidrati e proteine 4 kcal/g, grassi 9 kcal/g.
    static func fromGrams(carbs: Double, protein: Double, fat: Double) -> NutritionGoals {
        NutritionGoals(kcal: carbs * 4 + protein * 4 + fat * 9,
                       carbsGrams: carbs, proteinGrams: protein, fatGrams: fat)
    }

    func kcal(for meal: Meal) -> Double { kcal * meal.share }
}

// MARK: - Alimento (catalogo personale)

@Model
final class Food {
    /// "off:<codice a barre>" per Open Food Facts, "custom:<uuid>" per quelli creati da te.
    @Attribute(.unique) var key: String
    var name: String
    var brand: String
    var barcode: String?

    // Valori per 100 g (o 100 ml)
    var kcal: Double
    var carbs: Double
    var protein: Double
    var fat: Double
    var fiber: Double?
    var sugars: Double?
    var saturatedFat: Double?
    var salt: Double?

    var servingGrams: Double?
    var servingName: String?

    var isFavorite: Bool = false
    var useCount: Int = 0
    var lastUsed: Date?
    var lastGrams: Double?
    /// Micronutrienti per 100 g (JSON, vedi MicroCodec).
    var microsJSON: String = ""
    /// Importato da un'altra app senza grammi: i valori sono per 1 porzione finché non indichi quanti grammi è.
    var needsGrams: Bool = false

    init(key: String, name: String, brand: String, barcode: String?, per100: Nutrients,
         servingGrams: Double?, servingName: String?) {
        self.key = key
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.kcal = per100.kcal
        self.carbs = per100.carbs
        self.protein = per100.protein
        self.fat = per100.fat
        self.fiber = per100.fiber
        self.sugars = per100.sugars
        self.saturatedFat = per100.saturatedFat
        self.salt = per100.salt
        self.servingGrams = servingGrams
        self.servingName = servingName
        self.microsJSON = MicroCodec.encode(per100.micros)
    }

    var per100: Nutrients {
        Nutrients(kcal: kcal, carbs: carbs, protein: protein, fat: fat,
                  fiber: fiber, sugars: sugars, saturatedFat: saturatedFat, salt: salt,
                  micros: MicroCodec.decode(microsJSON))
    }

    /// Quantità proposta: l'ultima usata, altrimenti una porzione, altrimenti 100 g.
    var defaultGrams: Double { lastGrams ?? servingGrams ?? 100 }

    func update(from per100: Nutrients) {
        kcal = per100.kcal
        carbs = per100.carbs
        protein = per100.protein
        fat = per100.fat
        fiber = per100.fiber
        sugars = per100.sugars
        saturatedFat = per100.saturatedFat
        salt = per100.salt
        microsJSON = MicroCodec.encode(per100.micros)
    }
}

func portionLabel(grams: Double, servingGrams: Double?, servingName: String?) -> String {
    let g = grams.rounded() == grams ? "\(Int(grams)) g" : String(format: "%.1f g", grams)
    if let servingGrams, servingGrams > 0 {
        let count = grams / servingGrams
        if abs(count - count.rounded()) < 0.01, count >= 1 {
            let n = Int(count.rounded())
            let name = servingName ?? "porzione"
            return n == 1 ? "1 \(name) (\(g))" : "\(n) × \(name) (\(g))"
        }
    }
    return g
}

// MARK: - Voce del diario

@Model
final class FoodEntry {
    @Attribute(.unique) var id: UUID
    /// Inizio del giorno a cui appartiene.
    var day: Date
    var time: Date
    var mealRaw: Int
    var grams: Double

    // Copia dei dati dell'alimento al momento dell'inserimento
    var foodKey: String
    var name: String
    var brand: String
    var kcal100: Double
    var carbs100: Double
    var protein100: Double
    var fat100: Double
    var fiber100: Double?
    var sugars100: Double?
    var saturatedFat100: Double?
    var salt100: Double?
    var servingGrams: Double?
    var servingName: String?
    /// true = alimento di un giorno futuro, da scrivere in Salute quando arriva quel momento.
    var pendingHealthSync: Bool = false
    /// Micronutrienti per 100 g (JSON).
    var micros100JSON: String = ""

    init(food: Food, grams: Double, meal: Meal, day: Date) {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: day)
        self.id = UUID()
        self.day = startOfDay
        self.time = calendar.isDateInToday(startOfDay)
            ? .now
            : (calendar.date(bySettingHour: meal.typicalHour, minute: 0, second: 0, of: startOfDay) ?? startOfDay)
        self.mealRaw = meal.rawValue
        self.grams = grams
        self.foodKey = food.key
        self.name = food.name
        self.brand = food.brand
        self.kcal100 = food.kcal
        self.carbs100 = food.carbs
        self.protein100 = food.protein
        self.fat100 = food.fat
        self.fiber100 = food.fiber
        self.sugars100 = food.sugars
        self.saturatedFat100 = food.saturatedFat
        self.salt100 = food.salt
        self.servingGrams = food.servingGrams
        self.servingName = food.servingName
        self.micros100JSON = food.microsJSON
    }

    var meal: Meal {
        get { Meal(rawValue: mealRaw) ?? .snacks }
        set { mealRaw = newValue.rawValue }
    }

    var per100: Nutrients {
        Nutrients(kcal: kcal100, carbs: carbs100, protein: protein100, fat: fat100,
                  fiber: fiber100, sugars: sugars100, saturatedFat: saturatedFat100, salt: salt100,
                  micros: MicroCodec.decode(micros100JSON))
    }

    var nutrients: Nutrients { per100.scaled(toGrams: grams) }

    var portion: String { portionLabel(grams: grams, servingGrams: servingGrams, servingName: servingName) }

    var healthRecord: NutritionRecord {
        NutritionRecord(id: id, time: time, name: name, nutrients: nutrients)
    }
}

/// Copia "trasportabile" di una voce, per scriverla in Salute in background.
struct NutritionRecord: Sendable {
    let id: UUID
    let time: Date
    let name: String
    let nutrients: Nutrients
}

// MARK: - Operazioni sul diario

@MainActor
/// Operazioni sul diario alimentare. Le funzioni che scrivono in Salute ricevono `health`
/// come parametro (default: il servizio vero), così chi le chiama può passarne un altro.
enum Diary {
    static func add(_ food: Food, grams: Double, meal: Meal, day: Date, context: ModelContext,
                    health: any HealthDataSource = HealthService.shared) {
        let entry = FoodEntry(food: food, grams: grams, meal: meal, day: day)
        context.insert(entry)
        food.useCount += 1
        food.lastUsed = .now
        food.lastGrams = grams
        writeToHealth(entry, health: health)
        try? context.save()
    }

    static func update(_ entry: FoodEntry, grams: Double, meal: Meal, context: ModelContext,
                       health: any HealthDataSource = HealthService.shared) {
        entry.grams = grams
        entry.meal = meal
        let calendar = Calendar.current
        if !calendar.isDateInToday(entry.day) {
            entry.time = calendar.date(bySettingHour: meal.typicalHour, minute: 0, second: 0, of: entry.day) ?? entry.day
        }
        let id = entry.id
        let wasPending = entry.pendingHealthSync
        if !wasPending {
            Task { await health.deleteNutrition(id: id) }
        }
        writeToHealth(entry, health: health)
        try? context.save()
    }

    static func delete(_ entry: FoodEntry, context: ModelContext, health: any HealthDataSource = HealthService.shared) {
        let id = entry.id
        let wasPending = entry.pendingHealthSync
        context.delete(entry)
        try? context.save()
        if !wasPending {
            Task { await health.deleteNutrition(id: id) }
        }
    }

    /// Scrive in Salute solo se il momento è già passato; altrimenti la mette in attesa.
    private static func writeToHealth(_ entry: FoodEntry, health: any HealthDataSource) {
        if entry.time > .now {
            entry.pendingHealthSync = true
            return
        }
        entry.pendingHealthSync = false
        let record = entry.healthRecord
        Task {
            // in caso di modifica, aspetta che la cancellazione precedente sia partita
            try? await Task.sleep(for: .milliseconds(300))
            await health.saveNutrition(record)
        }
    }

    /// Scrive in Salute gli alimenti pianificati il cui momento è arrivato.
    static func syncPending(context: ModelContext, health: any HealthDataSource = HealthService.shared) {
        let now = Date.now
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.pendingHealthSync == true && $0.time <= now })
        guard let due = try? context.fetch(descriptor), !due.isEmpty else { return }
        for entry in due {
            entry.pendingHealthSync = false
            let record = entry.healthRecord
            Task { await health.saveNutrition(record) }
        }
        try? context.save()
    }

    /// Trova l'alimento salvato con questa chiave o lo crea.
    static func upsert(_ product: OFFProduct, context: ModelContext) -> Food {
        let key = "off:\(product.code)"
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.key == key })
        if let existing = try? context.fetch(descriptor).first {
            existing.update(from: product.per100)
            return existing
        }
        let food = Food(key: key, name: product.name, brand: product.brand, barcode: product.code,
                        per100: product.per100, servingGrams: product.servingGrams, servingName: product.servingName)
        context.insert(food)
        try? context.save()
        return food
    }

    static func food(barcode: String, context: ModelContext) -> Food? {
        let code: String? = barcode
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == code })
        return try? context.fetch(descriptor).first
    }
}
