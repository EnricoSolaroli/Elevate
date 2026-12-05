import Foundation
import SwiftData
import HealthKit

// MARK: - Tipo di giornata (obiettivo calorico diverso per giorno)

/// Es. "Allenamento" 2300 kcal, "Cardio" 2000, "Refeed" 2800.
/// Proteine e grassi fissi, i carboidrati riempiono le calorie che restano.
@Model
final class CalorieDayType {
    @Attribute(.unique) var id: UUID
    var name: String
    var kcal: Double
    var proteinG: Double
    var fatG: Double
    var order: Int
    /// Usato quando né la scheda né tu indicate un tipo.
    var isDefault: Bool = false

    init(name: String, kcal: Double, proteinG: Double, fatG: Double, order: Int) {
        self.id = UUID()
        self.name = name
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
        self.order = order
    }

    /// Tipo nuovo che parte dall'obiettivo fisso: calorie × `kcalFactor` arrotondate a 50, proteine e grassi
    /// dell'obiettivo arrotondati a 5 (gli stessi passi dell'editor). I carboidrati riempiono il resto.
    static func starting(from goals: NutritionGoals, kcalFactor: Double = 1, name: String, order: Int) -> CalorieDayType {
        func rounded(_ x: Double, to step: Double) -> Double { (max(0, x) / step).rounded() * step }
        return CalorieDayType(name: name, kcal: rounded(goals.kcal * kcalFactor, to: 50),
                              proteinG: rounded(goals.proteinGrams, to: 5), fatG: rounded(goals.fatGrams, to: 5),
                              order: order)
    }

    var carbsG: Double { max(0, (kcal - proteinG * 4 - fatG * 9) / 4) }

    var goals: NutritionGoals {
        NutritionGoals(kcal: kcal, carbsGrams: carbsG, proteinGrams: proteinG, fatGrams: fatG)
    }
}

// MARK: - Annotazioni del giorno (diario)

@Model
final class DayLog {
    /// Inizio del giorno.
    @Attribute(.unique) var day: Date
    var isCheat: Bool = false
    /// Giorno mangiato senza registrare tutto: escluso dalla media delle calorie ma non è uno sgarro.
    var isUntracked: Bool = false
    /// Giornata "perfetta" spuntata da te (✅ nel diario).
    var isPerfect: Bool = false
    var note: String = ""
    /// Tipo di giornata scelto a mano ("" = automatico dalla scheda).
    var dayTypeID: String = ""
    /// Calorie scritte a mano per i giorni senza alimenti registrati (es. fuori casa).
    var manualKcal: Double?

    init(day: Date) {
        self.day = Calendar.current.startOfDay(for: day)
    }
}

// MARK: - Quale obiettivo vale in un certo giorno

struct ResolvedGoals {
    let goals: NutritionGoals
    let type: CalorieDayType?
    /// Da dove arriva: "Scelto da te", "Da Push", "Giorno di riposo", "Predefinito", "Obiettivo fisso".
    let source: String
}

enum GoalResolver {
    static func resolve(date: Date, types: [CalorieDayType], logs: [DayLog], programs: [Program],
                        fallback: NutritionGoals) -> ResolvedGoals {
        guard !types.isEmpty else { return ResolvedGoals(goals: fallback, type: nil, source: "Obiettivo fisso") }
        let day = Calendar.current.startOfDay(for: date)
        func type(_ id: String) -> CalorieDayType? {
            id.isEmpty ? nil : types.first { $0.id.uuidString == id }
        }
        // 1) scelto a mano per quel giorno
        if let log = logs.first(where: { $0.day == day }), let t = type(log.dayTypeID) {
            return ResolvedGoals(goals: t.goals, type: t, source: "Scelto da te")
        }
        // 2) dalla scheda attiva
        if let program = programs.first(where: \.isActive), program.isRunning(on: day) {
            if let planned = program.plannedDay(on: day) {
                if let t = type(planned.dayTypeID) {
                    return ResolvedGoals(goals: t.goals, type: t, source: "Da \(planned.name)")
                }
            } else if let t = type(program.restDayTypeID) {
                return ResolvedGoals(goals: t.goals, type: t, source: "Giorno di riposo")
            }
        }
        // 3) predefinito
        if let t = types.first(where: \.isDefault) {
            return ResolvedGoals(goals: t.goals, type: t, source: "Predefinito")
        }
        return ResolvedGoals(goals: fallback, type: nil, source: "Obiettivo fisso")
    }
}

@MainActor
enum DayLogs {
    /// Annotazione del giorno, creata se non c'è.
    static func log(for date: Date, context: ModelContext) -> DayLog {
        let day = Calendar.current.startOfDay(for: date)
        let descriptor = FetchDescriptor<DayLog>(predicate: #Predicate { $0.day == day })
        if let existing = try? context.fetch(descriptor).first { return existing }
        let log = DayLog(day: day)
        context.insert(log)
        return log
    }
}
