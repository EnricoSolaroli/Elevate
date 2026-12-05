import Foundation
import SwiftData
import HealthKit

/// Allenamenti con i pesi registrati solo da orologio o braccialetto (Fitbit, Watch…), da completare in Elevate
/// con esercizi e serie. Regole pure, testabili senza Salute.
enum RetroactiveWorkouts {
    /// Tipi di Salute che contano come "allenamento con i pesi".
    static let strengthTypes: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining]

    /// Allenamenti con i pesi di altre app che non hanno ancora una sessione di Elevate: nessuna sessione si
    /// sovrappone al loro orario. Quelli salvati da Elevate stesso hanno già la loro sessione e si saltano.
    /// Dal più recente.
    static func toComplete(_ workouts: [HealthWorkout], sessions: [(start: Date, end: Date)]) -> [HealthWorkout] {
        workouts
            .filter { strengthTypes.contains($0.activityType) && !$0.isFromElevate }
            .filter { w in !sessions.contains { $0.start < w.endDate && $0.end > w.startDate } }
            .sorted { $0.startDate > $1.startDate }
    }

    /// Una serie scritta ma non spuntata conta come fatta: inserendo un allenamento passato non serve toccare ✓.
    static func isFilled(_ set: LoggedSet) -> Bool {
        set.done || (set.reps ?? 0) > 0 || (set.repsRight ?? 0) > 0
    }
}

@MainActor
extension Workouts {
    /// Sessione per un allenamento già fatto: data e ora sono quelle registrate dall'orologio. Da zero
    /// (`day` nil) o con gli esercizi di un allenamento del programma.
    static func startRetroactive(at start: Date, day: ProgramDay?, program: Program?, context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(title: day?.name ?? "Allenamento",
                                     programName: program?.name ?? "",
                                     programDayID: day?.id.uuidString ?? "")
        session.startedAt = start
        session.isRetroactive = true
        context.insert(session)
        if let day {
            let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
            for (i, planned) in day.sortedExercises.enumerated() {
                guard let exercise = library.first(where: { $0.key == planned.exerciseKey }) else { continue }
                add(exercise, plan: planned, order: i, sets: planned.sets, to: session)
            }
        }
        try? context.save()
        return session
    }

    /// Chiude una sessione a posteriori: le serie scritte contano come fatte, le altre (e gli esercizi rimasti
    /// vuoti) spariscono. Fine = quella registrata dall'orologio (`end`); senza, un'ora dopo l'inizio.
    /// Niente Salute (l'allenamento c'è già), niente Watch né Live Activity.
    static func finishRetroactive(_ session: WorkoutSession, end: Date?, context: ModelContext) {
        session.endedAt = max(end ?? session.startedAt.addingTimeInterval(3600), session.startedAt)
        for ex in session.exercises {
            for set in ex.sets {
                if RetroactiveWorkouts.isFilled(set) {
                    set.done = true
                    if ex.unilateral { set.doneLeft = true; set.doneRight = true }
                } else {
                    ex.sets.removeAll { $0.id == set.id }
                    context.delete(set)
                }
            }
        }
        for ex in session.exercises where ex.sets.isEmpty {
            session.exercises.removeAll { $0.id == ex.id }
            context.delete(ex)
        }
        try? context.save()
    }
}
