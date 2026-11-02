import Foundation
import HealthKit

// Tipi nostri per i dati che arrivano da Salute. Gli oggetti di HealthKit (HKSource, HKWorkout) non si
// possono creare a mano, quindi non si usano nei test né nelle Preview: HealthService li traduce in
// questi tipi e il resto dell'app vede solo questi (livello anti-corruzione).

/// App o dispositivo che scrive passi in Salute.
struct StepSource: Hashable, Sendable {
    let name: String
    let bundleIdentifier: String
}

/// Allenamento letto da Salute (da Elevate, dall'Apple Watch o da altre app). Le sessioni registrate
/// in Elevate sono un'altra cosa: `WorkoutSession`.
struct HealthWorkout: Identifiable, Sendable {
    let id: UUID
    /// Concessione consapevole al livello anti-corruzione: qui resta un tipo di HealthKit. È un semplice
    /// enum di valori (si crea anche nei test, es. `.running`), lo usa comunque `saveManualWorkout`, e un
    /// enum nostro vorrebbe dire tradurre più di 80 casi per usarne una decina (`italianName`, `symbol`).
    let activityType: HKWorkoutActivityType
    let startDate: Date
    let endDate: Date
    /// Come la dà Salute: con le pause è minore di `endDate - startDate`.
    let duration: TimeInterval
    let activeKcal: Double?
    let averageBPM: Double?
    let maxBPM: Double?
    let distanceKm: Double?
    let sourceName: String
    let sourceBundleID: String
    /// Partita inserita a mano (`BasketballGameView`): minuti di riscaldamento e in campo.
    let warmupMinutes: Double?
    let playedMinutes: Double?

    /// Registrato da Elevate, dall'app sull'iPhone o dal Watch (il bundle del Watch inizia con quello dell'app).
    var isFromElevate: Bool { sourceBundleID.hasPrefix("it.solaroli.elevate") }

    /// Salvato da questa app sull'iPhone: gli unici allenamenti che l'app può cancellare.
    var isSavedByThisApp: Bool { sourceBundleID == (Bundle.main.bundleIdentifier ?? "") }
}
