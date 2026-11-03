import Foundation
import HealthKit
import SwiftData
import SwiftUI

/// Alimento registrato in Salute da un'altra app, letto per mostrarlo in Elevate.
struct ExternalFood: Identifiable {
    let id: String
    let name: String
    let time: Date
    let source: String
    var nutrients: Nutrients

    /// Pasto dedotto dall'orario (le altre app possono non scriverlo in Salute).
    var meal: Meal {
        let h = Calendar.current.component(.hour, from: time)
        switch h {
        case ..<11: return .breakfast
        case ..<15: return .lunch
        case ..<18: return .snacks
        default: return .dinner
        }
    }
}

extension Array where Element == ExternalFood {
    var totals: Nutrients { reduce(Nutrients.zero) { $0 + $1.nutrients } }

    var kcalByDay: [Date: Double] {
        var map: [Date: Double] = [:]
        for f in self { map[Calendar.current.startOfDay(for: f.time), default: 0] += f.nutrients.kcal }
        return map
    }
}

extension HealthService {
    /// Alimenti scritti in Salute da altre app (non da Elevate) tra due date.
    /// Un alimento di un'altra app può arrivare come più campioni (calorie, carboidrati…) con lo stesso nome e orario: qui vengono riuniti.
    func externalFoods(from start: Date, to end: Date) async -> [ExternalFood] {
        let mine = Bundle.main.bundleIdentifier ?? ""
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        var map: [String: ExternalFood] = [:]
        for identifier in Self.nutritionIdentifiers {
            let query = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: predicate)],
                sortDescriptors: [])
            guard let samples = try? await query.result(for: store) else { continue }
            for s in samples {
                let source = s.sourceRevision.source
                if source.bundleIdentifier == mine || s.metadata?[Self.entryMetadataKey] != nil { continue }
                let name = (s.metadata?[HKMetadataKeyFoodType] as? String) ?? "Alimento da \(source.name)"
                let key = "\(source.bundleIdentifier)|\(name)|\(Int(s.startDate.timeIntervalSince1970))"
                var food = map[key] ?? ExternalFood(id: key, name: name, time: s.startDate, source: source.name, nutrients: .zero)
                let q = s.quantity
                if let micro = Micro.from(hk: identifier) {
                    food.nutrients.micros[micro, default: 0] += q.doubleValue(for: micro.hkUnit)
                    map[key] = food
                    continue
                }
                switch identifier {
                case .dietaryEnergyConsumed: food.nutrients.kcal += q.doubleValue(for: .kilocalorie())
                case .dietaryCarbohydrates: food.nutrients.carbs += q.doubleValue(for: .gram())
                case .dietaryProtein: food.nutrients.protein += q.doubleValue(for: .gram())
                case .dietaryFatTotal: food.nutrients.fat += q.doubleValue(for: .gram())
                case .dietaryFiber: food.nutrients.fiber = (food.nutrients.fiber ?? 0) + q.doubleValue(for: .gram())
                case .dietarySugar: food.nutrients.sugars = (food.nutrients.sugars ?? 0) + q.doubleValue(for: .gram())
                case .dietaryFatSaturated: food.nutrients.saturatedFat = (food.nutrients.saturatedFat ?? 0) + q.doubleValue(for: .gram())
                case .dietarySodium:
                    // sodio → sale (il sodio è circa il 40% del sale)
                    food.nutrients.salt = (food.nutrients.salt ?? 0) + q.doubleValue(for: .gram()) / 0.4
                default: break
                }
                map[key] = food
            }
        }
        return map.values.sorted { $0.time < $1.time }
    }

    func externalFoods(on day: Date) async -> [ExternalFood] {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        return await externalFoods(from: start, to: end)
    }
}

/// Porta in Elevate i cibi che registri in altre app, così li ritrovi tra Recenti e Frequenti.
@MainActor
enum ExternalFoodImporter {
    struct Result {
        let created: Int
        let updated: Int
    }

    static func key(for name: String) -> String {
        "ext:" + BaseFoodDatabase.normalize(name)
    }

    /// Legge gli ultimi `days` giorni e crea un alimento per ogni nome diverso.
    /// Le altre app possono non scrivere i grammi in Salute: la porzione importata vale quanto la quantità che registri di solito.
    static func importFoods(days: Int = 180, context: ModelContext,
                            health: any HealthDataSource = HealthService.shared) async -> Result {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        let foods = await health.externalFoods(from: start, to: .now)
        let byName = Dictionary(grouping: foods.filter { $0.nutrients.kcal > 0 }) { BaseFoodDatabase.normalize($0.name) }

        var created = 0, updated = 0
        for (_, items) in byName {
            guard let latest = items.max(by: { $0.time < $1.time }) else { continue }
            // porzione più frequente (stesse calorie arrotondate), a parità la più recente
            let groups = Dictionary(grouping: items) { Int($0.nutrients.kcal.rounded()) }
            let usual = groups.max { a, b in
                a.value.count != b.value.count ? a.value.count < b.value.count
                    : (a.value.map(\.time).max() ?? .distantPast) < (b.value.map(\.time).max() ?? .distantPast)
            }?.value.first ?? latest

            let k = key(for: latest.name)
            let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.key == k })
            let food: Food
            if let existing = try? context.fetch(descriptor).first {
                food = existing
                if existing.servingName == "porzione" {
                    // importato con la versione precedente (porzione trattata come 100 g)
                    existing.servingName = "porzione Yazio"
                    existing.needsGrams = true
                }
                if existing.needsGrams {
                    food.update(from: usual.nutrients)
                } else if let g = existing.servingGrams, g > 0 {
                    // grammi già indicati da te: ricalcola i valori per 100 g
                    food.update(from: usual.nutrients.scaled(toGrams: 100 * 100 / g))
                }
                updated += 1
            } else {
                // finché non indichi i grammi: valori "per 100" = una porzione importata
                food = Food(key: k, name: latest.name, brand: latest.source, barcode: nil,
                            per100: usual.nutrients, servingGrams: 100, servingName: "porzione Yazio")
                food.needsGrams = true
                context.insert(food)
                created += 1
            }
            food.useCount = max(food.useCount, items.count)
            if (food.lastUsed ?? .distantPast) < latest.time { food.lastUsed = latest.time }
            food.lastGrams = food.lastGrams ?? 100
        }
        try? context.save()
        return Result(created: created, updated: updated)
    }
}

// MARK: - Grammi delle porzioni importate


/// Le altre app possono non scrivere i grammi in Salute: qui indichi una volta quanti grammi è la tua porzione abituale.
struct ImportedFoodsView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Food> { $0.key.starts(with: "ext:") }, sort: \Food.useCount, order: .reverse)
    private var foods: [Food]
    @State private var showDone = false

    private var visible: [Food] { showDone ? foods : foods.filter(\.needsGrams) }

    var body: some View {
        List {
            Section {
                Toggle("Mostra anche quelli già completati", isOn: $showDone)
            } footer: {
                Text("Per ogni cibo scrivi quanti grammi era la porzione che registravi in Yazio (la trovi aprendo il cibo in Yazio). Elevate ricalcola i valori per 100 g e da lì in poi puoi segnare i grammi veri.")
            }
            if visible.isEmpty {
                Text(foods.isEmpty ? "Nessun cibo importato. Usa \"Importa i miei cibi da Yazio\" nella scheda Nutrizione." : "Tutti i cibi hanno i grammi. 👍")
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(visible) { food in
                ImportedFoodRow(food: food)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Grammi delle porzioni")
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct ImportedFoodRow: View {
    @Bindable var food: Food
    @Environment(\.modelContext) private var context
    @State private var grams: Double?

    /// Valori di 1 porzione importata.
    private var portion: Nutrients {
        food.needsGrams ? food.per100 : food.per100.scaled(toGrams: food.servingGrams ?? 100)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(food.name).font(.subheadline.weight(.semibold))
                Spacer()
                if !food.needsGrams {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
                }
            }
            Text("1 porzione: \(Int(portion.kcal)) kcal · C \(Int(portion.carbs)) P \(Int(portion.protein)) G \(Int(portion.fat)) · usato \(food.useCount) volte")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            HStack {
                TextField(food.needsGrams ? "grammi della porzione" : "\(Int(food.servingGrams ?? 0))", value: $grams, format: .number)
                    .keyboardType(.decimalPad)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                Text("g").foregroundStyle(Theme.textSecondary)
                Button(food.needsGrams ? "Salva" : "Aggiorna") { save() }
                    .buttonStyle(.borderedProminent)
                    .disabled((grams ?? 0) <= 0)
            }
        }
        .padding(.vertical, 4)
    }

    private func save() {
        guard let g = grams, g > 0 else { return }
        let p = portion
        food.update(from: p.scaled(toGrams: 100 * 100 / g))   // valori per 100 g
        food.servingGrams = g
        food.servingName = "porzione Yazio"
        food.lastGrams = g
        food.needsGrams = false
        try? context.save()
        grams = nil
    }
}

// MARK: - Widget

extension WidgetSnapshot {
    /// Copia nel widget i totali di oggi e gli obiettivi del tipo di giornata.
    mutating func fill(totals: Nutrients, resolved: ResolvedGoals) {
        kcalEaten = totals.kcal
        carbs = totals.carbs
        protein = totals.protein
        fat = totals.fat
        kcalTarget = resolved.goals.kcal
        carbsGoal = resolved.goals.carbsGrams
        proteinGoal = resolved.goals.proteinGrams
        fatGoal = resolved.goals.fatGrams
        dayTypeName = resolved.type?.name
    }
}
