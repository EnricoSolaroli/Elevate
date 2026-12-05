#if DEBUG
import Foundation
import HealthKit

/// Dati di Salute finti per le Preview di Xcode (e, in futuro, per i test).
/// Esiste solo nelle build Debug: nella build Release questo file è vuoto.
///
/// I valori sono deterministici: dipendono solo dalla data, non da numeri casuali,
/// così una Preview mostra sempre la stessa cosa.
struct MockHealth: HealthDataSource {
    enum Scenario {
        /// Un utente con orologio: sonno, battito, passi, peso, cibi.
        case normal
        /// Nessun dato in Salute: per vedere come appaiono le schermate vuote.
        case empty
    }

    var scenario: Scenario = .normal

    init(_ scenario: Scenario = .normal) {
        self.scenario = scenario
    }

    private var calendar: Calendar { Calendar.current }
    private var isEmpty: Bool { scenario == .empty }

    // MARK: Aiuti per i valori

    /// Numero del giorno, stabile per una data (non dipende da quanti giorni si chiedono).
    private func dayNumber(_ date: Date) -> Double {
        (calendar.startOfDay(for: date).timeIntervalSinceReferenceDate / 86_400).rounded()
    }

    /// Oscillazione tra -1 e 1 con il periodo dato (in giorni).
    private func wave(_ date: Date, period: Double, phase: Double = 0) -> Double {
        sin(dayNumber(date) * 2 * .pi / period + phase)
    }

    /// Gli ultimi `days` giorni (inizio del giorno), dal più vecchio a oggi.
    private func lastDays(_ days: Int) -> [Date] {
        let today = calendar.startOfDay(for: .now)
        return (0..<max(days, 0)).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
    }

    /// Valore tipico di una metrica in un giorno.
    private func value(_ metric: Metric, on day: Date) -> Double {
        let w = wave(day, period: 7), w2 = wave(day, period: 19, phase: 1)
        switch metric {
        case .steps: return 8_500 + 2_500 * w
        case .activeEnergy: return 550 + 150 * w
        case .distance: return 6 + 2 * w
        case .restingHR: return 58 + 3 * w2
        case .hrv: return 55 + 8 * w2
        case .heartRate: return 72 + 4 * w
        case .respiratoryRate: return 14.5 + 0.5 * w2
        case .oxygen: return 0.97 + 0.01 * w
        case .wristTemp: return 35.8 + 0.2 * w2
        case .bodyTemp: return 36.6 + 0.2 * w2
        case .bodyMass: return 75 + 0.5 * w2
        case .bodyFat: return 0.18 + 0.005 * w2
        case .leanMass: return 61.5 + 0.3 * w2
        case .vo2Max: return 42 + 1 * w2
        }
    }

    // MARK: HealthDataSource

    func requestAuthorization() async throws {}

    func age() -> Int? { isEmpty ? nil : 30 }

    // MARK: Sonno

    func sleepNights(days: Int) async throws -> [SleepNight] {
        guard !isEmpty else { return [] }
        return lastDays(days).compactMap { day in
            // si addormenta tra le 22:50 e le 23:40 del giorno prima
            let bedMinutes = 23 * 60 + 15 + 25 * wave(day, period: 5)
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
            var t = previous.addingTimeInterval(bedMinutes * 60)
            // quattro cicli: core, profondo, core, REM, breve risveglio
            let longer = 10 * wave(day, period: 9)
            let pattern: [(SleepStage, Double)] = [
                (.awake, 10), (.core, 40), (.deep, 45 + longer), (.core, 30), (.rem, 20),
                (.core, 45), (.deep, 30), (.rem, 30), (.awake, 5),
                (.core, 50), (.deep, 15), (.rem, 35 + longer),
                (.core, 45), (.rem, 30), (.awake, 10)
            ]
            var segments: [SleepSegment] = []
            for (stage, minutes) in pattern {
                let end = t.addingTimeInterval(minutes * 60)
                segments.append(SleepSegment(start: t, end: end, stage: stage))
                t = end
            }
            return SleepNight(date: day, segments: segments, source: "Dati di esempio")
        }
    }

    // MARK: Valori giornalieri

    func daily(_ metric: Metric, days: Int) async throws -> [DailyValue] {
        guard !isEmpty else { return [] }
        return lastDays(days).map { DailyValue(date: $0, value: value(metric, on: $0)) }
    }

    func dailySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [DailyValue] {
        guard !isEmpty else { return [] }
        let base: Double
        switch identifier {
        case .dietaryEnergyConsumed: base = 2_100
        case .basalEnergyBurned: base = 1_700
        default: return []
        }
        return lastDays(days).map { DailyValue(date: $0, value: base + 150 * wave($0, period: 6)) }
    }

    func temperature(days: Int) async throws -> (Metric, [DailyValue]) {
        (.wristTemp, try await daily(.wristTemp, days: days))
    }

    func total(_ metric: Metric, on day: Date) async -> Double? {
        isEmpty ? nil : value(metric, on: day)
    }

    // MARK: Battito

    func intradayHeartRate(on day: Date, minutes: Int) async throws -> [IntradayPoint] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return try await heartRate(from: start, to: end, minutes: minutes)
    }

    func heartRate(from start: Date, to end: Date, minutes: Int) async throws -> [IntradayPoint] {
        guard !isEmpty else { return [] }
        let step = TimeInterval(max(minutes, 1) * 60)
        let last = min(end, .now)
        var points: [IntradayPoint] = []
        var t = start
        while t < last {
            let hour = Double(calendar.component(.hour, from: t)) + Double(calendar.component(.minute, from: t)) / 60
            // notte bassa, giorno più alto, picco verso le 18 (allenamento)
            let awake = (7...23).contains(Int(hour))
            let peak = 30 * exp(-pow(hour - 18, 2) / 0.5)
            let base: Double = awake ? 72 : 56
            let avg = base + peak + 3 * sin(hour * 3)
            points.append(IntradayPoint(date: t, avg: avg, low: avg - 6, high: avg + 10))
            t = t.addingTimeInterval(step)
        }
        return points
    }

    func hrvSamples(from start: Date, to end: Date) async -> [(date: Date, value: Double)] {
        guard !isEmpty else { return [] }
        // un campione ogni notte alle 3:00
        var out: [(date: Date, value: Double)] = []
        var day = calendar.startOfDay(for: start)
        while day < end {
            let sample = day.addingTimeInterval(3 * 3600)
            if sample >= start && sample <= end { out.append((sample, value(.hrv, on: day))) }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }

    // MARK: Attività

    /// Le stesse due fonti di `stepBreakdown`, in ordine di nome come in HealthService.
    func stepSources() async -> [StepSource] {
        guard !isEmpty else { return [] }
        return [StepSource(name: "Apple Watch", bundleIdentifier: "com.apple.health.mock-watch"),
                StepSource(name: "iPhone", bundleIdentifier: "com.apple.health.mock-iphone")]
    }

    func stepBreakdown(for day: Date) async -> StepBreakdown {
        guard !isEmpty else { return StepBreakdown() }
        let steps = value(.steps, on: day)
        return StepBreakdown(merged: steps,
                             bySource: [("Apple Watch", steps * 0.9), ("iPhone", steps * 0.6)])
    }

    /// Settimana tipo, uguale per una data: corsa, forza da Elevate, camminata, partita di basket inserita
    /// a mano (senza battito). Verso le 18, dove `heartRate` ha il picco. Dal più recente, come HealthService.
    func workouts(days: Int) async throws -> [HealthWorkout] {
        guard !isEmpty else { return [] }
        return lastDays(days).reversed().compactMap { day in
            let n = Int(dayNumber(day))
            let start = day.addingTimeInterval(17.5 * 3600)
            guard start <= .now else { return nil }
            func workout(_ type: HKWorkoutActivityType, minutes: Double, kcal: Double, bpm: (Double, Double)?, km: Double?,
                         source: (String, String), game: (Double, Double)? = nil) -> HealthWorkout {
                HealthWorkout(id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n)) ?? UUID(),
                              activityType: type, startDate: start, endDate: start.addingTimeInterval(minutes * 60),
                              duration: minutes * 60, activeKcal: kcal, averageBPM: bpm?.0, maxBPM: bpm?.1, distanceKm: km,
                              sourceName: source.0, sourceBundleID: source.1, warmupMinutes: game?.0, playedMinutes: game?.1)
            }
            let watch = ("Apple Watch", "com.apple.health.mock-watch"), elevate = ("Elevate", "it.solaroli.elevate")
            let fitbit = ("Fitbit", "com.fitbit.mock")
            switch n % 7 {
            case 0: return workout(.running, minutes: 45, kcal: 480, bpm: (152, 178), km: 7.2, source: watch)
            case 2: return workout(.traditionalStrengthTraining, minutes: 60, kcal: 320, bpm: (118, 150), km: nil, source: elevate)
            case 4: return workout(.walking, minutes: 35, kcal: 150, bpm: (102, 115), km: 3.1, source: watch)
            case 5: return workout(.basketball, minutes: 90, kcal: 650, bpm: nil, km: nil, source: elevate, game: (15, 32))
            // pesi registrati solo dal braccialetto: da completare in Elevate (allenamento a posteriori)
            case 6: return workout(.traditionalStrengthTraining, minutes: 55, kcal: 280, bpm: (112, 145), km: nil, source: fitbit)
            default: return nil
            }
        }
    }

    func saveManualWorkout(_ type: HKWorkoutActivityType, start: Date, end: Date,
                           activeKcal: Double, metadata: [String: Any]) async throws {}
    func saveStrengthWorkout(start: Date, end: Date) async {}
    func saveBodyMass(_ kg: Double, date: Date) async throws {}
    func removeDuplicateWorkouts(days: Int) async {}

    // MARK: Nutrizione

    func externalFoods(from start: Date, to end: Date) async -> [ExternalFood] {
        guard !isEmpty else { return [] }
        var out: [ExternalFood] = []
        var day = calendar.startOfDay(for: start)
        while day < end {
            out += foods(on: day).filter { $0.time >= start && $0.time <= end }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return out
    }

    func externalFoods(on day: Date) async -> [ExternalFood] {
        guard !isEmpty else { return [] }
        return foods(on: calendar.startOfDay(for: day)).filter { $0.time <= .now }
    }

    private func foods(on day: Date) -> [ExternalFood] {
        func food(_ name: String, hour: Double, _ kcal: Double, _ c: Double, _ p: Double, _ f: Double) -> ExternalFood {
            let time = day.addingTimeInterval(hour * 3600)
            return ExternalFood(id: "\(name)-\(time.timeIntervalSinceReferenceDate)", name: name, time: time,
                                source: "App di esempio",
                                nutrients: Nutrients(kcal: kcal, carbs: c, protein: p, fat: f))
        }
        return [
            food("Yogurt greco e frutta", hour: 8, 280, 32, 20, 6),
            food("Pasta al pomodoro", hour: 13, 620, 105, 20, 12),
            food("Mela", hour: 17, 80, 20, 0.4, 0.3)
        ]
    }

    func saveNutrition(_ record: NutritionRecord) async {}
    func deleteNutrition(id: UUID) async {}
}
#endif
