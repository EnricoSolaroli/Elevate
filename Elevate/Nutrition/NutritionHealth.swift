import Foundation
import HealthKit

/// Scrittura degli alimenti in Salute: ogni voce del diario diventa campioni
/// (calorie, carboidrati, proteine, grassi, …) marcati con l'id della voce,
/// così si possono modificare o cancellare.
extension HealthService {
    static let entryMetadataKey = "ElevateEntryID"

    static let nutritionIdentifiers: [HKQuantityTypeIdentifier] = [
        .dietaryEnergyConsumed, .dietaryCarbohydrates, .dietaryProtein, .dietaryFatTotal,
        .dietaryFiber, .dietarySugar, .dietaryFatSaturated, .dietarySodium
    ] + Micro.allCases.map(\.hkIdentifier)

    static var nutritionShareTypes: Set<HKSampleType> {
        Set(nutritionIdentifiers.map { HKQuantityType($0) as HKSampleType })
    }

    func saveNutrition(_ record: NutritionRecord) async {
        let metadata: [String: Any] = [
            HKMetadataKeyFoodType: record.name,
            Self.entryMetadataKey: record.id.uuidString
        ]
        var samples: [HKQuantitySample] = []

        func add(_ identifier: HKQuantityTypeIdentifier, _ value: Double?, _ unit: HKUnit) {
            guard let value, value > 0 else { return }
            samples.append(HKQuantitySample(
                type: HKQuantityType(identifier),
                quantity: HKQuantity(unit: unit, doubleValue: value),
                start: record.time,
                end: record.time,
                metadata: metadata
            ))
        }

        let n = record.nutrients
        add(.dietaryEnergyConsumed, n.kcal, .kilocalorie())
        add(.dietaryCarbohydrates, n.carbs, .gram())
        add(.dietaryProtein, n.protein, .gram())
        add(.dietaryFatTotal, n.fat, .gram())
        add(.dietaryFiber, n.fiber, .gram())
        add(.dietarySugar, n.sugars, .gram())
        add(.dietaryFatSaturated, n.saturatedFat, .gram())
        // sale → sodio: il sodio è circa il 40% del sale
        add(.dietarySodium, n.salt.map { $0 * 0.4 * 1000 }, .gramUnit(with: .milli))
        for (m, value) in n.micros { add(m.hkIdentifier, value, m.hkUnit) }

        guard !samples.isEmpty else { return }
        try? await store.save(samples)
    }

    func deleteNutrition(id: UUID) async {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: Self.entryMetadataKey,
                                                    allowedValues: [id.uuidString])
        for identifier in Self.nutritionIdentifiers {
            _ = try? await store.deleteObjects(of: HKQuantityType(identifier), predicate: predicate)
        }
    }

    /// Totale di una metrica cumulativa in un giorno (es. calorie attive bruciate).
    func total(_ metric: Metric, on day: Date) async -> Double? {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: metric.type, predicate: predicate),
            options: .cumulativeSum
        )
        do {
            let stats = try await query.result(for: store)
            return stats?.sumQuantity()?.doubleValue(for: metric.unit)
        } catch {
            return nil
        }
    }
}
