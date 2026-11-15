import Foundation
import HealthKit
import OSLog

/// Fonte dei dati dell'app: Salute, e con l'interruttore "Usa Google Health" acceso anche Google per
/// - il sonno delle ultime notti (le stesse notti di Salute, ma disponibili ore prima);
/// - la VFC, che diventa solo quella notturna del dispositivo (in Salute il Fitbit non la scrive: ci
///   arriva solo quella diurna dell'Apple Watch, che così resta fuori).
/// Tutto il resto passa a Salute senza modifiche. Con l'interruttore spento è Salute e basta.
struct CombinedHealth: HealthDataSource {
    let base: any HealthDataSource
    var isEnabled: () -> Bool = { AppSettings.googleHealthEnabled.value }
    var googleNights: (Int) async throws -> [SleepNight] = { try await GoogleHealthClient.sleepNights(days: $0) }
    var googleHRV: (Int) async throws -> [DailyValue] = { try await GoogleHealthClient.dailyHRV(days: $0) }

    /// Notti chieste a Google: quelle più vecchie in Salute ci sono già, identiche.
    static let recentNights = 7
    private static let log = Logger(subsystem: "it.solaroli.elevate", category: "CombinedHealth")

    /// Una notte per giorno: quella di Google dove c'è, altrimenti quella di Salute.
    static func mergeNights(health: [SleepNight], google: [SleepNight]) -> [SleepNight] {
        var byDate = Dictionary(health.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        for night in google { byDate[night.date] = night }
        return byDate.values.sorted { $0.date < $1.date }
    }

    // MARK: Sonno e VFC

    func sleepNights(days: Int) async throws -> [SleepNight] {
        guard isEnabled() else { return try await base.sleepNights(days: days) }
        async let fromHealth = base.sleepNights(days: days)
        let fromGoogle: [SleepNight]
        do {
            fromGoogle = try await googleNights(min(days, Self.recentNights))
        } catch {
            // senza rete o con l'accesso scaduto resta il sonno di Salute, come prima
            Self.log.error("sonno da Google: \(error.localizedDescription, privacy: .public)")
            fromGoogle = []
        }
        return Self.mergeNights(health: try await fromHealth, google: fromGoogle)
    }

    func daily(_ metric: Metric, days: Int) async throws -> [DailyValue] {
        guard metric == .hrv, isEnabled() else { return try await base.daily(metric, days: days) }
        // nessun ripiego sulla VFC di Salute: mescolerebbe misure diurne e notturne. Se Google non risponde
        // l'errore sale, e chi tiene uno storico (ScoreHistory) conserva i valori del caricamento precedente.
        return try await googleHRV(days)
    }

    func hrvSamples(from start: Date, to end: Date) async -> [(date: Date, value: Double)] {
        // i campioni grezzi di Salute sono quelli dell'Apple Watch: con Google acceso non si usano
        isEnabled() ? [] : await base.hrvSamples(from: start, to: end)
    }

    // MARK: Il resto passa a Salute

    func requestAuthorization() async throws { try await base.requestAuthorization() }
    func dailySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [DailyValue] {
        await base.dailySum(identifier, unit: unit, days: days)
    }
    func temperature(days: Int) async throws -> (Metric, [DailyValue]) { try await base.temperature(days: days) }
    func total(_ metric: Metric, on day: Date) async -> Double? { await base.total(metric, on: day) }
    func age() -> Int? { base.age() }
    func saveBodyMass(_ kg: Double, date: Date) async throws { try await base.saveBodyMass(kg, date: date) }
    func intradayHeartRate(on day: Date, minutes: Int) async throws -> [IntradayPoint] {
        try await base.intradayHeartRate(on: day, minutes: minutes)
    }
    func heartRate(from start: Date, to end: Date, minutes: Int) async throws -> [IntradayPoint] {
        try await base.heartRate(from: start, to: end, minutes: minutes)
    }
    func stepSources() async -> [StepSource] { await base.stepSources() }
    func stepBreakdown(for day: Date) async -> StepBreakdown { await base.stepBreakdown(for: day) }
    func workouts(days: Int) async throws -> [HealthWorkout] { try await base.workouts(days: days) }
    func saveManualWorkout(_ type: HKWorkoutActivityType, start: Date, end: Date,
                           activeKcal: Double, metadata: [String: Any]) async throws {
        try await base.saveManualWorkout(type, start: start, end: end, activeKcal: activeKcal, metadata: metadata)
    }
    func saveStrengthWorkout(start: Date, end: Date) async { await base.saveStrengthWorkout(start: start, end: end) }
    func removeDuplicateWorkouts(days: Int) async { await base.removeDuplicateWorkouts(days: days) }
    func externalFoods(from start: Date, to end: Date) async -> [ExternalFood] { await base.externalFoods(from: start, to: end) }
    func externalFoods(on day: Date) async -> [ExternalFood] { await base.externalFoods(on: day) }
    func saveNutrition(_ record: NutritionRecord) async { await base.saveNutrition(record) }
    func deleteNutrition(id: UUID) async { await base.deleteNutrition(id: id) }
}

/// La fonte vera dell'app, creata una volta sola: la usano la composition root e i default.
enum LiveHealth {
    static let source: any HealthDataSource = CombinedHealth(base: HealthService.shared)
}
