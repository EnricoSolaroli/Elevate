import Foundation

// Tipi nostri per i dati che arrivano da Salute. Gli oggetti di HealthKit (HKSource, HKWorkout) non si
// possono creare a mano, quindi non si usano nei test né nelle Preview: HealthService li traduce in
// questi tipi e il resto dell'app vede solo questi (livello anti-corruzione).

/// App o dispositivo che scrive passi in Salute.
struct StepSource: Hashable, Sendable {
    let name: String
    let bundleIdentifier: String
}
