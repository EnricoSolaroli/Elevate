import Foundation
import WidgetKit

// ⚠️ File identico in Elevate/WidgetShared.swift e ElevateWidgets/WidgetShared.swift: se lo cambi, cambia entrambi.

/// Ultimi valori calcolati dall'app, condivisi con i widget tramite l'App Group.
struct WidgetSnapshot: Codable {
    static let appGroup = "group.it.solaroli.elevate"
    private static let key = "widgetSnapshot"

    var updated: Date = .distantPast
    /// Giorno a cui si riferiscono punteggi e nutrizione.
    var day: Date = .distantPast

    var strain: Int?
    var recovery: Int?
    var sleep: Int?
    var sleepHours: Double?
    var steps: Double?
    var stepGoal: Double = 8000

    var kcalEaten: Double = 0
    var kcalTarget: Double = 2000
    var carbs: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var carbsGoal: Double = 0
    var proteinGoal: Double = 0
    var fatGoal: Double = 0
    var dayTypeName: String?

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> WidgetSnapshot {
        guard let data = defaults?.data(forKey: key),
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
            defaults?.set(data, forKey: key)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// true se i valori sono di oggi.
    var isToday: Bool { Calendar.current.isDateInToday(day) }
}
