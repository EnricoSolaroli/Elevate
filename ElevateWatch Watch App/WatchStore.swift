import Foundation
import Observation
import WatchConnectivity
import HealthKit
import WatchKit

// ATTENZIONE: questi tipi devono essere identici a quelli dell'app iPhone (Live/WorkoutLive.swift).

struct WatchSetDTO: Codable, Identifiable, Hashable {
    var id: UUID
    var index: Int
    var weight: Double?
    var reps: Int?
    var done: Bool
    var rir: Int?
    var failure: Bool
    var target: String?
    var targetRIR: Int?
    var previous: String?
    var previousWeight: Double?
    var previousReps: Int?
    /// Completando adesso questa serie parte il recupero? nil = sì (versioni senza superset).
    var restsAfter: Bool? = nil
}

struct WatchExerciseDTO: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var restSeconds: Int
    var unilateral: Bool
    var sets: [WatchSetDTO]
}

struct WatchWorkoutDTO: Codable, Hashable {
    var id: UUID
    var title: String
    var startedAt: Date
    var restEnd: Date?
    var restTotal: Int
    var exercises: [WatchExerciseDTO]
    /// Prossima serie da fare decisa dall'iPhone (nel superset si va a giro). nil = la prima non fatta.
    var nextSetID: UUID? = nil
}

/// Stato dell'allenamento sul Watch, sincronizzato con l'iPhone.
@MainActor
@Observable
final class WatchStore: NSObject {
    static let shared = WatchStore()

    var workout: WatchWorkoutDTO?
    var reachable = false
    /// Esercizio scelto a mano dalla lista (nil = il primo con serie da fare).
    var focusedExerciseID: UUID?

    // Frequenza cardiaca e calorie (HKWorkoutSession)
    var heartRate: Double?
    var activeCalories: Double = 0
    var tracking = false

    private let healthStore = HKHealthStore()
    private var hkSession: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var hadDoneSets = false
    private var restTask: Task<Void, Never>?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: Serie corrente

    var currentExercise: WatchExerciseDTO? {
        guard let workout else { return nil }
        if let id = focusedExerciseID, let ex = workout.exercises.first(where: { $0.id == id }) { return ex }
        if let next = suggestedSetID, let ex = workout.exercises.first(where: { $0.sets.contains { $0.id == next } }) {
            return ex
        }
        return workout.exercises.first { $0.sets.contains { !$0.done } } ?? workout.exercises.last
    }

    var currentSet: WatchSetDTO? {
        if focusedExerciseID == nil, let next = suggestedSetID,
           let set = currentExercise?.sets.first(where: { $0.id == next }) {
            return set
        }
        return currentExercise?.sets.first { !$0.done }
    }

    /// Serie indicata dall'iPhone, solo finché non è già fatta (dopo un ✓ sul Watch, fino al prossimo invio).
    private var suggestedSetID: UUID? {
        guard let workout, let id = workout.nextSetID else { return nil }
        let done = workout.exercises.flatMap(\.sets).first { $0.id == id }?.done ?? true
        return done ? nil : id
    }

    var doneSets: Int { workout?.exercises.reduce(0) { $0 + $1.sets.filter(\.done).count } ?? 0 }

    // MARK: Azioni (aggiornamento immediato sul Watch + invio all'iPhone)

    func complete(_ set: WatchSetDTO, weight: Double, reps: Int, rir: Int?, failure: Bool) {
        guard var w = workout else { return }
        var rest = 0
        for e in w.exercises.indices {
            if let s = w.exercises[e].sets.firstIndex(where: { $0.id == set.id }) {
                w.exercises[e].sets[s].weight = weight
                w.exercises[e].sets[s].reps = reps
                w.exercises[e].sets[s].rir = rir
                w.exercises[e].sets[s].failure = failure
                w.exercises[e].sets[s].done = true
                // nel superset il recupero parte a fine giro (lo decide l'iPhone in restsAfter)
                rest = set.restsAfter == false ? 0 : w.exercises[e].restSeconds
                // finito l'esercizio scelto a mano, torna a seguire l'ordine
                if !w.exercises[e].sets.contains(where: { !$0.done }) { focusedExerciseID = nil }
            }
        }
        if rest > 0 {
            w.restEnd = Date.now.addingTimeInterval(TimeInterval(rest))
            w.restTotal = rest
        }
        workout = w
        scheduleRestHaptic()
        WKInterfaceDevice.current().play(.success)
        var message: [String: Any] = ["action": "complete", "setID": set.id.uuidString,
                                      "weight": weight, "reps": reps, "failure": failure]
        if let rir { message["rir"] = rir }
        send(message)
    }

    func uncomplete(_ set: WatchSetDTO) {
        guard var w = workout else { return }
        for e in w.exercises.indices {
            if let s = w.exercises[e].sets.firstIndex(where: { $0.id == set.id }) {
                w.exercises[e].sets[s].done = false
            }
        }
        workout = w
        send(["action": "uncomplete", "setID": set.id.uuidString])
    }

    func skipRest() {
        workout?.restEnd = nil
        restTask?.cancel()
        send(["action": "skipRest"])
    }

    func addRest(_ seconds: Int) {
        if let end = workout?.restEnd {
            let newEnd = end.addingTimeInterval(TimeInterval(seconds))
            workout?.restEnd = newEnd > .now ? newEnd : nil
            scheduleRestHaptic()
        }
        send(["action": "addRest", "seconds": seconds])
    }

    func finishWorkout() {
        send(["action": "finish"])
    }

    private func send(_ message: [String: Any]) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil) { _ in
                session.transferUserInfo(message)
            }
        } else {
            session.transferUserInfo(message)
        }
    }

    private func scheduleRestHaptic() {
        restTask?.cancel()
        guard let end = workout?.restEnd, end > .now else { return }
        restTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled else { return }
            WKInterfaceDevice.current().play(.notification)
            await MainActor.run {
                if self?.workout?.restEnd == end { self?.workout?.restEnd = nil }
            }
        }
    }

    // MARK: Ricezione dall'iPhone

    fileprivate func apply(_ payload: [String: Any]) {
        if payload["action"] as? String == "finished" {
            endHealthWorkout(save: true)
            return
        }
        guard let data = payload["workout"] as? Data else { return }
        if data.isEmpty {
            workout = nil
            focusedExerciseID = nil
            restTask?.cancel()
            // chiuso sull'iPhone: salva se c'erano serie fatte, altrimenti scarta
            endHealthWorkout(save: hadDoneSets)
            return
        }
        guard let decoded = try? JSONDecoder().decode(WatchWorkoutDTO.self, from: data) else { return }
        let isNew = workout?.id != decoded.id
        workout = decoded
        hadDoneSets = doneSets > 0
        scheduleRestHaptic()
        if isNew && !tracking {
            Task { await startHealthWorkout(startDate: decoded.startedAt) }
        }
    }

    // MARK: HealthKit (frequenza cardiaca durante l'allenamento)

    func startHealthWorkout(startDate: Date) async {
        guard HKHealthStore.isHealthDataAvailable(), hkSession == nil else { return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
        do {
            try await healthStore.requestAuthorization(toShare: share, read: read)
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .traditionalStrengthTraining
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            builder.delegate = self
            self.hkSession = session
            self.builder = builder
            session.startActivity(with: startDate)
            try await builder.beginCollection(at: startDate)
            tracking = true
            send(["action": "watchWorkout", "active": true])
        } catch {
            hkSession = nil
            builder = nil
            tracking = false
        }
    }

    func endHealthWorkout(save: Bool) {
        guard let session = hkSession, let builder else { return }
        hkSession = nil
        self.builder = nil
        tracking = false
        heartRate = nil
        session.end()
        Task {
            try? await builder.endCollection(at: .now)
            if save {
                _ = try? await builder.finishWorkout()
            } else {
                builder.discardWorkout()
            }
        }
        send(["action": "watchWorkout", "active": false])
    }

    fileprivate func update(from statistics: HKStatistics) {
        switch statistics.quantityType {
        case HKQuantityType(.heartRate):
            heartRate = statistics.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        case HKQuantityType(.activeEnergyBurned):
            activeCalories = statistics.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? activeCalories
        default:
            break
        }
    }
}

// MARK: - WatchConnectivity

extension WatchStore: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        let reachable = session.isReachable
        Task { @MainActor in
            self.reachable = reachable
            self.apply(context)
            self.send(["action": "requestState"])
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.reachable = reachable
            if reachable { self.send(["action": "requestState"]) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let copy = applicationContext
        Task { @MainActor in self.apply(copy) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let copy = message
        Task { @MainActor in self.apply(copy) }
    }
}

// MARK: - HealthKit live

extension WatchStore: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        for type in collectedTypes {
            guard let quantityType = type as? HKQuantityType,
                  let statistics = workoutBuilder.statistics(for: quantityType) else { continue }
            Task { @MainActor in self.update(from: statistics) }
        }
    }
}
