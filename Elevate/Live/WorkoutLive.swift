import Foundation
import SwiftData
import ActivityKit
import WatchConnectivity

// MARK: - Stato del recupero condiviso (iPhone, Watch, Live Activity)

@MainActor
@Observable
final class WorkoutRuntime {
    static let shared = WorkoutRuntime()

    var restEnd: Date?
    var restTotal = 90

    func startRest(seconds: Int, exercise: String) {
        guard seconds > 0 else { return }
        restTotal = seconds
        let end = Date.now.addingTimeInterval(TimeInterval(seconds))
        restEnd = end
        RestTimer.schedule(at: end, exercise: exercise)
    }

    func adjust(by seconds: Int) {
        guard let end = restEnd else { return }
        let newEnd = end.addingTimeInterval(TimeInterval(seconds))
        if newEnd <= .now {
            skip()
        } else {
            restTotal = max(restTotal + seconds, 1)
            restEnd = newEnd
            RestTimer.schedule(at: newEnd, exercise: "")
        }
    }

    func skip() {
        restEnd = nil
        RestTimer.cancel()
    }

    var activeRestEnd: Date? {
        guard let restEnd, restEnd > .now else { return nil }
        return restEnd
    }
}

/// Manda lo stato dell'allenamento all'Apple Watch e alla Live Activity.
@MainActor
enum WorkoutBroadcast {
    static func push(_ session: WorkoutSession) {
        WatchSync.shared.push(session)
        LiveWorkoutManager.shared.update(session)
    }

    static func clear() {
        WatchSync.shared.push(nil)
        LiveWorkoutManager.shared.end()
    }
}

// MARK: - Live Activity (schermata di blocco, Dynamic Island, e da lì anche l'Apple Watch)
// ATTENZIONE: questa struttura deve essere identica a quella nel target del widget.

struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var exercise: String
        var detail: String
        var restEnd: Date?
        var setsDone: Int
        var volume: Int
    }

    var title: String
    var startedAt: Date
}

@MainActor
final class LiveWorkoutManager {
    static let shared = LiveWorkoutManager()

    private var current: Activity<WorkoutActivityAttributes>? {
        Activity<WorkoutActivityAttributes>.activities.first
    }

    func update(_ session: WorkoutSession) {
        let content = ActivityContent(state: Self.state(for: session), staleDate: nil)
        if let activity = current {
            Task { await activity.update(content) }
        } else {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            let attributes = WorkoutActivityAttributes(title: session.title, startedAt: session.startedAt)
            _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    func end() {
        for activity in Activity<WorkoutActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static func state(for session: WorkoutSession) -> WorkoutActivityAttributes.ContentState {
        var exercise = session.title
        var detail = session.exercises.isEmpty ? "Aggiungi un esercizio" : "Tutte le serie fatte"
        if let (ex, set) = Workouts.nextSet(in: session) {
            exercise = ex.name
            detail = "Serie \(set.index + 1) di \(ex.sets.count)"
            if let min = set.targetMin, let max = set.targetMax {
                detail += " · \(min == max ? "\(max)" : "\(min)–\(max)") rip."
            }
        }
        return .init(exercise: exercise,
                     detail: detail,
                     restEnd: WorkoutRuntime.shared.activeRestEnd,
                     setsDone: session.doneSets.count,
                     volume: Int(session.volume))
    }
}

// MARK: - Apple Watch (WatchConnectivity)
// ATTENZIONE: questi tipi devono essere identici a quelli nel target del Watch.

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

@MainActor
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()

    private var container: ModelContainer?
    /// true quando il Watch sta registrando l'allenamento (frequenza cardiaca): in quel caso
    /// è il Watch a salvarlo in Salute, per non averlo doppio.
    private(set) var watchWorkoutActive = false

    func activate(container: ModelContainer) {
        self.container = container
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var context: ModelContext? { container?.mainContext }

    private func openSession() -> WorkoutSession? {
        guard let context else { return nil }
        var descriptor = FetchDescriptor<WorkoutSession>(
            // le sessioni a posteriori non vanno sul Watch: si compilano dal telefono
            predicate: #Predicate { $0.endedAt == nil && !$0.isRetroactive },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    // MARK: Invio

    func push(_ session: WorkoutSession?) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        var payload: [String: Any] = ["sentAt": Date.now.timeIntervalSince1970]
        if let session, let data = try? JSONEncoder().encode(dto(for: session)) {
            payload["workout"] = data
        } else {
            payload["workout"] = Data()
        }
        try? WCSession.default.updateApplicationContext(payload)
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        }
    }

    func sendFinish() {
        guard WCSession.isSupported(), WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["action": "finished"], replyHandler: nil, errorHandler: nil)
    }

    private func dto(for session: WorkoutSession) -> WatchWorkoutDTO {
        let previous = session.modelContext.map { Workouts.previousSets(excluding: session, context: $0) } ?? [:]
        return WatchWorkoutDTO(
            id: session.id,
            title: session.title,
            startedAt: session.startedAt,
            restEnd: WorkoutRuntime.shared.activeRestEnd,
            restTotal: WorkoutRuntime.shared.restTotal,
            exercises: session.sortedExercises.map { ex in
                let prev = previous[ex.series] ?? []
                let rests = Workouts.restsAfterSet(of: ex, in: session)
                return WatchExerciseDTO(
                    id: ex.id, name: ex.name, restSeconds: ex.restSeconds, unilateral: ex.unilateral,
                    sets: ex.sortedSets.map { set in
                        let p = prev.first { $0.index == set.index }
                        var target: String?
                        if let min = set.targetMin, let max = set.targetMax {
                            target = min == max ? "\(max)" : "\(min)–\(max)"
                        }
                        return WatchSetDTO(id: set.id, index: set.index, weight: set.weight, reps: set.reps,
                                           done: set.done, rir: set.rir, failure: set.failure,
                                           target: target, targetRIR: set.targetRIR,
                                           previous: p?.label, previousWeight: p?.weight, previousReps: p?.reps,
                                           restsAfter: set.done ? nil : rests)
                    })
            },
            nextSetID: Workouts.nextSet(in: session)?.set.id)
    }

    // MARK: Ricezione dal Watch

    private func handle(_ message: [String: Any]) {
        guard let action = message["action"] as? String else { return }
        switch action {
        case "watchWorkout":
            watchWorkoutActive = message["active"] as? Bool ?? false
            return
        case "requestState":
            push(openSession())
            return
        default:
            break
        }
        guard let session = openSession(), let context else { return }
        switch action {
        case "complete":
            guard let idString = message["setID"] as? String, let id = UUID(uuidString: idString) else { return }
            for ex in session.exercises {
                guard let set = ex.sets.first(where: { $0.id == id }) else { continue }
                if let w = message["weight"] as? Double { set.weight = w }
                if let r = message["reps"] as? Int { set.reps = r }
                if let rir = message["rir"] as? Int { set.rir = rir }
                set.failure = message["failure"] as? Bool ?? set.failure
                set.done = true
                set.completedAt = .now
                try? context.save()
                // stessa regola del telefono: nel superset il recupero parte a fine giro
                if Workouts.restsAfterSet(of: ex, in: session) {
                    WorkoutRuntime.shared.startRest(seconds: ex.restSeconds, exercise: ex.name)
                }
            }
        case "uncomplete":
            guard let idString = message["setID"] as? String, let id = UUID(uuidString: idString) else { return }
            for ex in session.exercises {
                if let set = ex.sets.first(where: { $0.id == id }) {
                    set.done = false
                    set.completedAt = nil
                }
            }
            try? context.save()
        case "skipRest":
            WorkoutRuntime.shared.skip()
        case "addRest":
            WorkoutRuntime.shared.adjust(by: message["seconds"] as? Int ?? 15)
        case "finish":
            Workouts.finish(session, context: context)
            return
        default:
            return
        }
        WorkoutBroadcast.push(session)
    }

    // MARK: WCSessionDelegate

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.push(self.openSession())
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let copy = message
        Task { @MainActor in self.handle(copy) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        replyHandler(["ok": true])
        let copy = message
        Task { @MainActor in self.handle(copy) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let copy = userInfo
        Task { @MainActor in self.handle(copy) }
    }
}
