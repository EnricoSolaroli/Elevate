import Foundation
import SwiftData
import HealthKit
import UserNotifications

@MainActor
enum Workouts {
    /// Crea una sessione da un allenamento del programma (o vuota per l'allenamento libero).
    static func start(day: ProgramDay?, program: Program?, context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(title: day?.name ?? "Allenamento libero",
                                     programName: program?.name ?? "",
                                     programDayID: day?.id.uuidString ?? "")
        context.insert(session)
        if let day {
            let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
            for (i, planned) in day.sortedExercises.enumerated() {
                guard let exercise = library.first(where: { $0.key == planned.exerciseKey }) else { continue }
                add(exercise, plan: planned, order: i, sets: planned.sets, to: session)
            }
        }
        try? context.save()
        RestTimer.requestPermission()
        return session
    }

    static func add(_ exercise: Exercise, plan: PlannedExercise?, order: Int, sets: Int, to session: WorkoutSession) {
        let logged = LoggedExercise(exercise: exercise, order: order, plan: plan)
        logged.stationID = exercise.lastStationID       // proposta: l'ultima postazione usata
        session.exercises.append(logged)
        for i in 0..<max(sets, 1) {
            let set = LoggedSet(index: i)
            if let plan {
                let t = plan.target(for: i)
                set.targetMin = t.min
                set.targetMax = t.max
                set.targetRIR = t.rir
                // tecnica prevista dalla scheda: già impostata, la completi durante l'allenamento
                set.targetTechniqueRaw = plan.technique(for: i).rawValue
                set.techniqueRaw = set.targetTechniqueRaw
            }
            logged.sets.append(set)
        }
        exercise.lastUsed = .now
    }

    /// Dopo una serie fatta di `logged`: parte il recupero? (Regola dei superset in `Supersets.restsAfterSet`.)
    static func restsAfterSet(of logged: LoggedExercise, in session: WorkoutSession) -> Bool {
        let ordered = session.sortedExercises
        guard let i = ordered.firstIndex(where: { $0.id == logged.id }) else { return true }
        return Supersets.restsAfterSet(groups: ordered.map(\.supersetGroup),
                                       pending: ordered.map { $0.sets.contains { !$0.done } }, at: i)
    }

    /// Prossima serie da fare: nel superset si va a giro (regola in `Supersets.nextExercise`).
    static func nextSet(in session: WorkoutSession) -> (exercise: LoggedExercise, set: LoggedSet)? {
        let ordered = session.sortedExercises
        guard let i = Supersets.nextExercise(groups: ordered.map(\.supersetGroup),
                                             done: ordered.map { $0.sets.filter(\.done).count },
                                             total: ordered.map(\.sets.count)),
              let set = ordered[i].sortedSets.first(where: { !$0.done }) else { return nil }
        return (ordered[i], set)
    }

    /// Sostituisce l'esercizio solo in questo allenamento (la scheda resta com'è finché non decidi a fine allenamento).
    static func swap(_ logged: LoggedExercise, with exercise: Exercise, context: ModelContext) {
        logged.exerciseKey = exercise.key
        logged.name = exercise.fullName
        logged.unilateral = exercise.unilateral
        logged.perSideLoad = exercise.perSideLoad
        logged.stationID = exercise.lastStationID       // la postazione segue l'esercizio nuovo
        exercise.lastUsed = .now
        try? context.save()
    }

    /// Nuovo ordine degli esercizi nella sessione.
    static func reorder(_ session: WorkoutSession, to ordered: [LoggedExercise], context: ModelContext) {
        for (i, ex) in ordered.enumerated() { ex.order = i }
        try? context.save()
    }

    /// Applica alla routine le sostituzioni e/o il nuovo ordine scelti a fine allenamento.
    static func applyToRoutine(_ session: WorkoutSession, keepSwaps: Set<UUID>, keepOrder: Bool, context: ModelContext) {
        let planned = (try? context.fetch(FetchDescriptor<PlannedExercise>())) ?? []
        func plan(for ex: LoggedExercise) -> PlannedExercise? {
            planned.first { $0.id.uuidString == ex.plannedExerciseID }
        }
        for ex in session.swappedExercises where keepSwaps.contains(ex.id) {
            guard let p = plan(for: ex) else { continue }
            p.exerciseKey = ex.exerciseKey
            p.unilateral = ex.unilateral
        }
        if keepOrder {
            // gli esercizi della routine prendono l'ordine in cui li hai fatti;
            // quelli non fatti restano in fondo nel loro ordine
            let doneIDs = session.plannedExercisesAsDone.map(\.plannedExerciseID)
            if let day = session.plannedExercisesAsDone.compactMap({ plan(for: $0)?.day }).first {
                let rest = day.sortedExercises.filter { !doneIDs.contains($0.id.uuidString) }
                let newOrder = doneIDs.compactMap { id in day.exercises.first { $0.id.uuidString == id } } + rest
                for (i, p) in newOrder.enumerated() { p.order = i }
            }
        }
        try? context.save()
    }

    /// Serie fatte l'ultima volta per ogni serie confrontabile (esercizio + postazione) nelle ultime
    /// 60 sessioni concluse iniziate prima di questa (per una sessione dal vivo: tutte). La regola è in
    /// `Progression.previousSets`.
    static func previousSets(excluding session: WorkoutSession, context: ModelContext) -> [ComparisonSeries: [LoggedSet]] {
        let start = session.startedAt
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil && $0.startedAt < start },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 60
        let sessions = (try? context.fetch(descriptor)) ?? []
        return Progression.previousSets(in: sessions, excluding: session.id, before: start)
    }

    /// Chiude la sessione: tiene solo le serie fatte e salva l'allenamento in Salute.
    static func finish(_ session: WorkoutSession, context: ModelContext,
                       health: any HealthDataSource = HealthService.shared) {
        session.endedAt = .now
        for ex in session.exercises {
            for set in ex.sets where !set.done {
                ex.sets.removeAll { $0.id == set.id }
                context.delete(set)
            }
        }
        for ex in session.exercises where ex.sets.isEmpty {
            session.exercises.removeAll { $0.id == ex.id }
            context.delete(ex)
        }
        try? context.save()
        WorkoutRuntime.shared.skip()
        let start = session.startedAt
        let end = session.endedAt ?? .now
        if WatchSync.shared.watchWorkoutActive {
            // il Watch registra l'allenamento con la frequenza cardiaca e lo salva lui in Salute
            WatchSync.shared.sendFinish()
        } else if !session.doneSets.isEmpty {
            Task { await health.saveStrengthWorkout(start: start, end: end) }
        }
        WorkoutBroadcast.clear()
    }
}

extension HealthService {
    func saveStrengthWorkout(start: Date, end: Date) async {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        // Se in quell'intervallo c'è già un allenamento di un'altra fonte (es. l'app Allenamento
        // dell'Apple Watch, con battiti e calorie), non ne creo un doppione. Se il Watch lo salva
        // dopo, il doppione viene tolto da removeDuplicateWorkouts() alla riapertura dell'app.
        let overlap = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.workout(overlap)], sortDescriptors: [], limit: 20)
        if let existing = try? await query.result(for: store),
           existing.contains(where: { !HealthWorkout($0).isSavedByThisApp }) {
            return
        }
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            try await builder.endCollection(at: end)
            _ = try await builder.finishWorkout()
        } catch {
            // permesso negato o errore: l'allenamento resta comunque nel logbook
        }
    }
}

/// Notifica di fine recupero (utile se lo schermo è spento o l'app in background).
enum RestTimer {
    private static let id = "elevate.rest"

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func schedule(at date: Date, exercise: String) {
        cancel()
        let seconds = date.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Recupero finito"
        content.body = "Prossima serie: \(exercise)"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
