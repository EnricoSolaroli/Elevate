import Foundation
import WidgetKit

// Unico file condiviso tra app e widget: la cartella Shared/ è sincronizzata con entrambi i target.

/// Ultimi valori calcolati dall'app, condivisi con i widget tramite l'App Group.
struct WidgetSnapshot: Codable {
    var updated: Date = .distantPast
    /// Giorno a cui si riferiscono punteggi e nutrizione.
    var day: Date = .distantPast

    var strain: Int?
    var recovery: Int?
    var sleep: Int?
    var sleepHours: Double?
    var steps: Double?
    // Valori di riserva finché l'app non scrive lo snapshot: gli stessi default dell'app.
    var stepGoal: Double = AppSettings.stepGoal.defaultValue

    var kcalEaten: Double = 0
    var kcalTarget: Double = AppSettings.kcalGoal.defaultValue
    var carbs: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var carbsGoal: Double = 0
    var proteinGoal: Double = 0
    var fatGoal: Double = 0
    var dayTypeName: String?

    static func load() -> WidgetSnapshot {
        guard let data = AppSettings.widgetSnapshot.value,
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return WidgetSnapshot() }
        return snap
    }

    /// Aggiorna alcuni campi e ricarica i widget.
    static func update(_ change: (inout WidgetSnapshot) -> Void) {
        var snap = load()
        let today = Calendar.current.startOfDay(for: .now)
        if snap.day != today {
            // nuovo giorno: azzera i valori di ieri
            snap = WidgetSnapshot(stepGoal: snap.stepGoal, kcalTarget: snap.kcalTarget,
                                  carbsGoal: snap.carbsGoal, proteinGoal: snap.proteinGoal, fatGoal: snap.fatGoal)
            snap.day = today
        }
        change(&snap)
        snap.updated = .now
        if let data = try? JSONEncoder().encode(snap) {
            AppSettings.widgetSnapshot.value = data
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// true se i valori sono di oggi.
    var isToday: Bool { Calendar.current.isDateInToday(day) }
}
