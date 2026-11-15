import Foundation
import HealthKit

enum HealthError: LocalizedError {
    case unavailable
    var errorDescription: String? { "I dati di Salute non sono disponibili su questo dispositivo." }
}

/// Unico punto di accesso a HealthKit. Solo lettura.
final class HealthService {
    static let shared = HealthService()

    let store = HKHealthStore()
    private var calendar: Calendar { Calendar.current }

    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>(Metric.allCases.map { $0.type as HKObjectType })
        types.insert(HKCategoryType(.sleepAnalysis))
        types.insert(HKObjectType.workoutType())
        for id in Self.nutritionIdentifiers { types.insert(HKQuantityType(id)) }
        types.insert(HKQuantityType(.basalEnergyBurned))
        if let dob = HKObjectType.characteristicType(forIdentifier: .dateOfBirth) {
            types.insert(dob)
        }
        return types
    }

    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthError.unavailable }
        try await store.requestAuthorization(toShare: Self.nutritionShareTypes.union([HKObjectType.workoutType() as HKSampleType,
                                                                                      HKQuantityType(.activeEnergyBurned) as HKSampleType,
                                                                                      HKQuantityType(.bodyMass) as HKSampleType]),
                                             read: readTypes)
    }

    /// Età dalla data di nascita in Salute (serve per la frequenza massima).
    func age() -> Int? {
        guard let components = try? store.dateOfBirthComponents(),
              let birth = calendar.date(from: components) else { return nil }
        return calendar.dateComponents([.year], from: birth, to: .now).year
    }

    // MARK: - Fonte dei passi

    /// App e dispositivi che scrivono passi in Salute.
    func stepSources() async -> [StepSource] {
        await healthKitStepSources().map(StepSource.init)
    }

    private func healthKitStepSources() async -> [HKSource] {
        let descriptor = HKSourceQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: nil))
        let result = try? await descriptor.result(for: store)
        return Array(result ?? []).sorted { $0.name < $1.name }
    }

    /// Passi di un giorno: totale unito (come Salute) e passi di ogni singola fonte.
    func stepBreakdown(for day: Date) async -> StepBreakdown {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return StepBreakdown() }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let type = HKQuantityType(.stepCount)
        var result = StepBreakdown()
        let merged = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: type, predicate: predicate), options: .cumulativeSum)
        result.merged = (try? await merged.result(for: store))?.sumQuantity()?.doubleValue(for: .count()) ?? 0
        let split = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: type, predicate: predicate), options: [.cumulativeSum, .separateBySource])
        if let stats = try? await split.result(for: store) {
            result.bySource = (stats.sources ?? []).map { source in
                (name: source.name, steps: stats.sumQuantity(for: source)?.doubleValue(for: .count()) ?? 0)
            }
            .sorted { $0.steps > $1.steps }
        }
        return result
    }

    /// Fonte scelta nelle impostazioni (nil = come Salute, che unisce tutte le fonti).
    func preferredStepSources() async -> Set<HKSource>? {
        let bundle = AppSettings.stepSource.value
        guard !bundle.isEmpty else { return nil }
        let match = await healthKitStepSources().filter { $0.bundleIdentifier == bundle }
        return match.isEmpty ? nil : Set(match)
    }

    // MARK: - Allenamenti doppi

    /// Elimina gli allenamenti salvati da Elevate quando nello stesso orario ce n'è uno di un'altra fonte
    /// (es. l'app Allenamento dell'Apple Watch, che ha battiti e calorie). Elevate può cancellare solo i propri.
    func removeDuplicateWorkouts(days: Int = 14) async {
        guard let start = calendar.date(byAdding: .day, value: -days, to: .now) else { return }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        guard let workouts = try? await query.result(for: store) else { return }
        let own = workouts.filter { HealthWorkout($0).isSavedByThisApp }
        let others = workouts.filter { !HealthWorkout($0).isSavedByThisApp }
        let duplicates = own.filter { w in
            others.contains { o in
                let overlap = min(w.endDate, o.endDate).timeIntervalSince(max(w.startDate, o.startDate))
                return overlap > 0.5 * min(w.duration, o.duration)
            }
        }
        guard !duplicates.isEmpty else { return }
        try? await store.delete(duplicates)
    }

    // MARK: - Allenamenti inseriti a mano

    static let warmupMinutesKey = "ElevateWarmupMinutes"
    static let playedMinutesKey = "ElevatePlayedMinutes"

    /// Salva in Salute un allenamento senza battito (es. partita senza orologio) con le calorie stimate.
    func saveManualWorkout(_ type: HKWorkoutActivityType, start: Date, end: Date, activeKcal: Double,
                           metadata: [String: Any]) async throws {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = type
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: start)
        let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                      quantity: HKQuantity(unit: .kilocalorie(), doubleValue: activeKcal),
                                      start: start, end: end)
        try await builder.addSamples([energy])
        try await builder.addMetadata(metadata.merging([HKMetadataKeyWasUserEntered: true]) { a, _ in a })
        try await builder.endCollection(at: end)
        _ = try await builder.finishWorkout()
    }

    // MARK: - Peso inserito a mano

    /// Salva in Salute una pesata scritta a mano (es. nel diario, per un giorno senza bilancia).
    func saveBodyMass(_ kg: Double, date: Date) async throws {
        let sample = HKQuantitySample(type: HKQuantityType(.bodyMass),
                                      quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                                      start: date, end: date, metadata: [HKMetadataKeyWasUserEntered: true])
        try await store.save(sample)
    }

    // MARK: - HRV grezza

    /// Tutti i campioni di HRV (SDNN, ms) nel periodo: servono per la HRV della singola notte.
    func hrvSamples(from start: Date, to end: Date) async -> [(date: Date, value: Double)] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: HKQuantityType(.heartRateVariabilitySDNN), predicate: predicate)],
                                            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = (try? await query.result(for: store)) ?? []
        return samples.map { (date: $0.startDate, value: $0.quantity.doubleValue(for: .secondUnit(with: .milli))) }
    }

    // MARK: - Calorie

    /// Somma giornaliera di un tipo qualsiasi (es. calorie assunte o a riposo), ultimi `days` giorni.
    func dailySum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, days: Int) async -> [DailyValue] {
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today)!
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate),
            options: .cumulativeSum,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        guard let collection = try? await query.result(for: store) else { return [] }
        var values: [DailyValue] = []
        collection.enumerateStatistics(from: start, to: end) { stats, _ in
            if let q = stats.sumQuantity() {
                values.append(DailyValue(date: stats.startDate, value: q.doubleValue(for: unit)))
            }
        }
        return values
    }

    // MARK: - Valori giornalieri

    /// Un valore per giorno (somma o media) per gli ultimi `days` giorni, oggi incluso.
    func daily(_ metric: Metric, days: Int) async throws -> [DailyValue] {
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: today)!
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        var predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        if metric == .steps, let sources = await preferredStepSources() {
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [predicate, HKQuery.predicateForObjects(from: sources)])
        }

        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: metric.type, predicate: predicate),
            options: metric.isCumulative ? .cumulativeSum : .discreteAverage,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )

        do {
            let collection = try await query.result(for: store)
            var values: [DailyValue] = []
            collection.enumerateStatistics(from: start, to: end) { stats, _ in
                let quantity = metric.isCumulative ? stats.sumQuantity() : stats.averageQuantity()
                if let quantity {
                    values.append(DailyValue(date: stats.startDate, value: quantity.doubleValue(for: metric.unit)))
                }
            }
            return values
        } catch let error as HKError where error.code == .errorNoData {
            return []
        }
    }

    /// Temperatura del polso se c'è, altrimenti temperatura corporea.
    func temperature(days: Int) async throws -> (Metric, [DailyValue]) {
        let wrist = try await daily(.wristTemp, days: days)
        if !wrist.isEmpty { return (.wristTemp, wrist) }
        return (.bodyTemp, try await daily(.bodyTemp, days: days))
    }

    // MARK: - Frequenza cardiaca nel giorno

    /// Media, minimo e massimo a blocchi di `minutes` minuti.
    func intradayHeartRate(on day: Date, minutes: Int = 10) async throws -> [IntradayPoint] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return try await heartRate(from: start, to: end, minutes: minutes)
    }

    /// Frequenza cardiaca in un intervallo qualsiasi (es. durante un allenamento), a blocchi di `minutes`.
    func heartRate(from start: Date, to end: Date, minutes: Int = 1) async throws -> [IntradayPoint] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let unit = Metric.heartRate.unit

        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: Metric.heartRate.type, predicate: predicate),
            options: [.discreteAverage, .discreteMin, .discreteMax],
            anchorDate: start,
            intervalComponents: DateComponents(minute: minutes)
        )

        do {
            let collection = try await query.result(for: store)
            var points: [IntradayPoint] = []
            collection.enumerateStatistics(from: start, to: end) { stats, _ in
                if let avg = stats.averageQuantity(),
                   let low = stats.minimumQuantity(),
                   let high = stats.maximumQuantity() {
                    points.append(IntradayPoint(
                        date: stats.startDate,
                        avg: avg.doubleValue(for: unit),
                        low: low.doubleValue(for: unit),
                        high: high.doubleValue(for: unit)
                    ))
                }
            }
            return points
        } catch let error as HKError where error.code == .errorNoData {
            return []
        }
    }

    // MARK: - Sonno

    /// Notti degli ultimi `days` giorni. Se più fonti (es. Fitbit e Apple Watch)
    /// registrano la stessa notte, tiene quella con più sonno registrato.
    func sleepNights(days: Int) async throws -> [SleepNight] {
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -days, to: today)!.addingTimeInterval(-6 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now, options: [])

        let query = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let samples = try await query.result(for: store)

        // notte -> fonte -> segmenti
        var grouped: [Date: [String: [SleepSegment]]] = [:]
        var sourceNames: [String: String] = [:]

        for sample in samples {
            guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value),
                  let stage = SleepStage(value) else { continue }
            // Il sonno iniziato dopo le 18 conta per la notte del giorno dopo.
            let night = calendar.startOfDay(for: sample.startDate.addingTimeInterval(6 * 3600))
            let source = sample.sourceRevision.source.bundleIdentifier
            sourceNames[source] = sample.sourceRevision.source.name
            grouped[night, default: [:]][source, default: []]
                .append(SleepSegment(start: sample.startDate, end: sample.endDate, stage: stage))
        }

        var nights: [SleepNight] = []
        for (date, bySource) in grouped {
            let candidates = bySource.compactMap { source, segments in
                mainSession(of: segments).map {
                    SleepNight(date: date, segments: $0, source: sourceNames[source] ?? source)
                }
            }
            if let best = candidates.max(by: { $0.asleep < $1.asleep }), best.asleep > 0 {
                nights.append(best)
            }
        }
        return nights.sorted { $0.date < $1.date }
    }

    /// Toglie i doppioni "sonno generico" se ci sono le fasi e scarta i pisolini
    /// (tiene il blocco continuo più lungo, con pause massime di 2 ore).
    private func mainSession(of segments: [SleepSegment]) -> [SleepSegment]? {
        var segs = segments.sorted { $0.start < $1.start }
        if segs.contains(where: { $0.stage.isStaged }) {
            segs.removeAll { $0.stage == .unspecified }
        }
        var sessions: [[SleepSegment]] = []
        var currentEnd = Date.distantPast
        for s in segs {
            if sessions.isEmpty || s.start.timeIntervalSince(currentEnd) > 2 * 3600 {
                sessions.append([s])
            } else {
                sessions[sessions.count - 1].append(s)
            }
            currentEnd = max(currentEnd, s.end)
        }
        func asleep(_ s: [SleepSegment]) -> TimeInterval {
            s.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.duration }
        }
        return sessions.max(by: { asleep($0) < asleep($1) })
    }

    // MARK: - Allenamenti

    func workouts(days: Int) async throws -> [HealthWorkout] {
        let start = calendar.date(byAdding: .day, value: -days, to: .now)!
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now, options: [])
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        return try await query.result(for: store).map(HealthWorkout.init)
    }
}

// MARK: - Traduzione nei tipi nostri

extension StepSource {
    init(_ source: HKSource) {
        self.init(name: source.name, bundleIdentifier: source.bundleIdentifier)
    }
}

extension HealthWorkout {
    init(_ w: HKWorkout) {
        let bpm = HKUnit.count().unitDivided(by: .minute())
        let heart = w.statistics(for: HKQuantityType(.heartRate))
        let game = Self.manualGame(from: w.metadata)
        self.init(id: w.uuid,
                  activityType: w.workoutActivityType,
                  startDate: w.startDate,
                  endDate: w.endDate,
                  duration: w.duration,
                  activeKcal: w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()),
                  averageBPM: heart?.averageQuantity()?.doubleValue(for: bpm),
                  maxBPM: heart?.maximumQuantity()?.doubleValue(for: bpm),
                  distanceKm: w.totalDistance?.doubleValue(for: .meterUnit(with: .kilo)),
                  sourceName: w.sourceRevision.source.name,
                  sourceBundleID: w.sourceRevision.source.bundleIdentifier,
                  warmupMinutes: game.warmup,
                  playedMinutes: game.played)
    }

    /// Minuti della partita inserita a mano, salvati nei metadata come numeri (Salute restituisce NSNumber).
    static func manualGame(from metadata: [String: Any]?) -> (warmup: Double?, played: Double?) {
        (metadata?[HealthService.warmupMinutesKey] as? Double, metadata?[HealthService.playedMinutesKey] as? Double)
    }
}

extension HKWorkoutActivityType {
    var italianName: String {
        switch self {
        case .walking: return "Camminata"
        case .running: return "Corsa"
        case .cycling: return "Bici"
        case .swimming: return "Nuoto"
        case .hiking: return "Escursione"
        case .yoga: return "Yoga"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Forza"
        case .highIntensityIntervalTraining: return "HIIT"
        case .elliptical: return "Ellittica"
        case .rowing: return "Vogatore"
        case .soccer: return "Calcio"
        case .tennis: return "Tennis"
        case .pilates: return "Pilates"
        case .basketball: return "Basket"
        default: return "Allenamento"
        }
    }

    var symbol: String {
        switch self {
        case .walking: return "figure.walk"
        case .running: return "figure.run"
        case .cycling: return "figure.outdoor.cycle"
        case .swimming: return "figure.pool.swim"
        case .hiking: return "figure.hiking"
        case .yoga: return "figure.yoga"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "dumbbell"
        case .highIntensityIntervalTraining: return "figure.highintensity.intervaltraining"
        case .soccer: return "figure.soccer"
        case .tennis: return "figure.tennis"
        default: return "figure.mixed.cardio"
        }
    }
}
