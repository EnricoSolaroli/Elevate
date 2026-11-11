import Foundation
import SwiftUI

// Unico punto in cui sono definite le impostazioni di Elevate: nome della chiave,
// tipo, valore predefinito e archivio. Le stringhe delle chiavi NON vanno mai cambiate:
// sul telefono ci sono già valori salvati con questi nomi.

/// Dove vive un'impostazione.
enum SettingStore {
    /// UserDefaults dell'app: visibile solo all'app.
    case standard
    /// UserDefaults dell'App Group: condiviso tra app e widget.
    case appGroup

    var defaults: UserDefaults {
        switch self {
        case .standard: return .standard
        case .appGroup: return UserDefaults(suiteName: AppSettings.appGroup) ?? .standard
        }
    }
}

/// Un'impostazione tipizzata: chiave, valore predefinito e archivio.
struct Setting<Value> {
    let key: String
    let defaultValue: Value
    var store: SettingStore = .standard

    /// Valore salvato, oppure quello predefinito se non è mai stato scritto.
    /// Da usare fuori dalle viste (nelle viste si usa @AppStorage(AppSettings.…)).
    var value: Value {
        get { (store.defaults.object(forKey: key) as? Value) ?? defaultValue }
        nonmutating set { store.defaults.set(newValue, forKey: key) }
    }
}

// Le impostazioni sono costanti statiche lette anche da task in background (ScoreHistory):
// dichiararle Sendable evita avvisi di concorrenza.
extension Setting: Sendable where Value: Sendable {}

enum AppSettings {
    static let appGroup = "group.it.solaroli.elevate"

    // MARK: Home, sonno e passi (UserDefaults dell'app)
    static let stepGoal = Setting(key: "stepGoal", defaultValue: 8000.0)
    static let sleepNeedHours = Setting(key: "sleepNeedHours", defaultValue: 8.0)
    /// Bundle id della fonte dei passi scelta ("" = tutte, come Salute).
    static let stepSource = Setting(key: "stepSourceBundle", defaultValue: "")
    /// Frequenza cardiaca massima scelta a mano, in bpm (0 = automatica: 220 − età).
    static let maxHeartRate = Setting(key: "maxHeartRate", defaultValue: 0.0)
    /// Sonno recente e VFC notturna letti dalla Google Health API invece che da Salute.
    static let googleHealthEnabled = Setting(key: "googleHealthEnabled", defaultValue: false)

    // MARK: Obiettivi di nutrizione
    // Default generici: 2000 kcal ripartite 50/20/30 (i grammi corrispondono alle percentuali).
    /// "percent" = calorie + percentuali, "grams" = grammi dei macro.
    static let goalMode = Setting(key: "goalMode", defaultValue: "percent")
    static let kcalGoal = Setting(key: "kcalGoal", defaultValue: 2000.0)
    static let carbsPct = Setting(key: "carbsPct", defaultValue: 50.0)
    static let proteinPct = Setting(key: "proteinPct", defaultValue: 20.0)
    static let fatPct = Setting(key: "fatPct", defaultValue: 30.0)
    static let carbsGrams = Setting(key: "carbsGoalG", defaultValue: 250.0)
    static let proteinGrams = Setting(key: "proteinGoalG", defaultValue: 100.0)
    static let fatGrams = Setting(key: "fatGoalG", defaultValue: 67.0)
    /// Quote dei pasti (JSON di MealSplit). Vuoto = quote standard 30/40/25/5.
    static let mealSplit = Setting(key: "mealSplit", defaultValue: "")
    /// Quote dei pasti dei tipi di giornata che ne hanno di proprie (JSON id del tipo → MealSplit).
    static let mealSplitsByType = Setting(key: "mealSplitsByType", defaultValue: "")

    // MARK: Allenamento
    static let keepAwake = Setting(key: "workoutKeepAwake", defaultValue: true)
    static let showRIR = Setting(key: "workoutShowRIR", defaultValue: true)
    static let defaultRest = Setting(key: "workoutDefaultRest", defaultValue: 90)

    // MARK: Partita di basket
    static let basketWarmup = Setting(key: "basketWarmup", defaultValue: 15.0)
    static let basketRealMinutes = Setting(key: "basketRealMinutes", defaultValue: 90.0)
    static let basketEffectiveMinutes = Setting(key: "basketEffectiveMinutes", defaultValue: 40.0)
    static let basketPlayedPercent = Setting(key: "basketPlayedPercent", defaultValue: 50.0)

    // MARK: Altre schermate
    /// Bilancio energetico: true = calorie bruciate totali, false = solo attive.
    static let energyBalanceTotal = Setting(key: "energyBalanceTotal", defaultValue: false)
    /// Fase del diario settimanale (es. "cut") e data di inizio (secondi dal 1970, 0 = nessuna).
    static let phaseName = Setting(key: "phaseName", defaultValue: "")
    static let phaseStart = Setting(key: "phaseStart", defaultValue: 0.0)

    // MARK: Condivise con i widget (App Group)
    /// Fotografia dei dati di oggi (JSON di WidgetSnapshot), scritta dall'app e letta dal widget.
    static let widgetSnapshot = Setting<Data?>(key: "widgetSnapshot", defaultValue: nil, store: .appGroup)
}

// MARK: - @AppStorage(AppSettings.…) senza ripetere chiave, default e archivio

extension AppStorage {
    init(_ setting: Setting<Value>) where Value == Bool {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: setting.store.defaults)
    }
    init(_ setting: Setting<Value>) where Value == Int {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: setting.store.defaults)
    }
    init(_ setting: Setting<Value>) where Value == Double {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: setting.store.defaults)
    }
    init(_ setting: Setting<Value>) where Value == String {
        self.init(wrappedValue: setting.defaultValue, setting.key, store: setting.store.defaults)
    }
}
