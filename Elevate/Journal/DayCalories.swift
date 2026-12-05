import Foundation

/// Calorie di un giorno nel diario: una sola regola per il Diario settimanale e la card della Home.
enum DayCalories {
    /// Le calorie scritte a mano, se ci sono, sono il totale del giorno: sostituiscono (non si sommano a)
    /// quelle degli alimenti registrati. Senza valore a mano valgono gli alimenti; nil = niente da mostrare.
    static func total(eaten: Double?, manual: Double?) -> Double? {
        if let manual, manual > 0 { return manual }
        if let eaten, eaten > 0 { return eaten }
        return nil
    }

    /// Calorie per giorno con i valori a mano al posto degli alimenti, anche nei giorni senza alimenti.
    static func byDay(eaten: [Date: Double], manual: [Date: Double]) -> [Date: Double] {
        var result: [Date: Double] = [:]
        for day in Set(eaten.keys).union(manual.keys) {
            if let kcal = total(eaten: eaten[day], manual: manual[day]) { result[day] = kcal }
        }
        return result
    }

    /// Media delle calorie: i giorni esclusi (sgarri e giorni non tracciati) non contano mai, nemmeno con le
    /// calorie a mano.
    static func average(_ byDay: [Date: Double], cheatDays: Set<Date>) -> Double? {
        let values = byDay.filter { !cheatDays.contains($0.key) }.map(\.value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
