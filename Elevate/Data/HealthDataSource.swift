import Foundation
import HealthKit
import SwiftUI

// Il livello dei dati di Salute descritto come protocolli: le viste dipendono da questi,
// non dalla classe concreta HealthService. Così in una Preview (o in un test) si può
// passare un'altra implementazione, per esempio MockHealth.
//
// Nota: i requisiti di un protocol non possono avere valori predefiniti (es. minutes: Int = 10).
// Chi usa il protocol passa sempre tutti gli argomenti in modo esplicito.

/// Sonno.
protocol SleepDataSource {
    func sleepNights(days: Int) async throws -> [SleepNight]
}

/// Valori giornalieri (passi, peso, VFC, VO2max…) e dati del profilo.
protocol BodyMetricsSource {
    func daily(_ metric: Metric, days: Int) async throws -> [DailyValue]
    func dailySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [DailyValue]
    func temperature(days: Int) async throws -> (Metric, [DailyValue])
    func total(_ metric: Metric, on day: Date) async -> Double?
    func age() -> Int?
    /// Pesata inserita a mano (kg), salvata in Salute.
    func saveBodyMass(_ kg: Double, date: Date) async throws
}

/// Battito durante il giorno e VFC grezza.
protocol HeartRateSource {
    func intradayHeartRate(on day: Date, minutes: Int) async throws -> [IntradayPoint]
    func heartRate(from start: Date, to end: Date, minutes: Int) async throws -> [IntradayPoint]
    func hrvSamples(from start: Date, to end: Date) async -> [(date: Date, value: Double)]
}

/// Passi e allenamenti (lettura e scrittura).
protocol ActivityDataSource {
    func stepSources() async -> [StepSource]
    func stepBreakdown(for day: Date) async -> StepBreakdown
    func workouts(days: Int) async throws -> [HealthWorkout]
    func saveManualWorkout(_ type: HKWorkoutActivityType, start: Date, end: Date,
                           activeKcal: Double, metadata: [String: Any]) async throws
    func saveStrengthWorkout(start: Date, end: Date) async
    func removeDuplicateWorkouts(days: Int) async
}

/// Cibi registrati da altre app e scrittura della nutrizione in Salute.
protocol NutritionDataSource {
    func externalFoods(from start: Date, to end: Date) async -> [ExternalFood]
    func externalFoods(on day: Date) async -> [ExternalFood]
    func saveNutrition(_ record: NutritionRecord) async
    func deleteNutrition(id: UUID) async
}

/// Tutto Salute: è il tipo che le viste ricevono dall'Environment.
protocol HealthDataSource: SleepDataSource, BodyMetricsSource, HeartRateSource,
                           ActivityDataSource, NutritionDataSource {
    func requestAuthorization() async throws
}

/// HealthService ha già tutti questi metodi (anche quelli nelle sue extension): basta dichiararlo.
extension HealthService: HealthDataSource {}

// MARK: - Environment

private struct HealthDataSourceKey: EnvironmentKey {
    /// Il default è la fonte vera: se una vista non riceve nulla, si comporta come l'app.
    static let defaultValue: any HealthDataSource = LiveHealth.source
}

extension EnvironmentValues {
    /// Fonte dei dati di Salute. In ElevateApp è LiveHealth.source; nelle Preview MockHealth.
    var health: any HealthDataSource {
        get { self[HealthDataSourceKey.self] }
        set { self[HealthDataSourceKey.self] = newValue }
    }
}
