import Foundation
import SwiftData

/// Copia di un allenamento fatto come allenamento di un programma (es. una sessione partita da zero che ti è
/// piaciuta). Regola pura, testabile.
enum RoutineCopy {
    /// Esercizio da mettere nella scheda, ricavato da quello che hai fatto.
    struct Spec: Equatable {
        var exerciseKey: String
        var sets: Int
        var repsMin: Int
        var repsMax: Int
        var restSeconds: Int
        var unilateral: Bool
        var rir: Int?
        var supersetGroup: String
        /// Tecnica di ogni serie ("" = nessuna), solo se almeno una serie ne aveva una.
        var setTechnique: [String]
    }

    /// Per ogni esercizio con serie fatte: serie = quelle fatte, ripetizioni = da minimo a massimo fatte
    /// (8–12 se non ne hai scritte), recupero, unilaterale, RIR obiettivo e superset come nella sessione.
    /// Gli esercizi senza serie fatte non vengono copiati.
    static func specs(from exercises: [LoggedExercise]) -> [Spec] {
        let groups = Supersets.effective(exercises.map(\.supersetGroup))
        return exercises.indices.compactMap { i in
            let ex = exercises[i]
            let done = ex.sortedSets.filter(\.done)
            guard !done.isEmpty else { return nil }
            let reps = done.compactMap { set -> Int? in
                let values = [set.reps, set.repsRight].compactMap { $0 }.filter { $0 > 0 }
                return values.min()
            }
            let techniques = done.map(\.techniqueRaw)
            return Spec(exerciseKey: ex.exerciseKey, sets: done.count,
                        repsMin: reps.min() ?? 8, repsMax: reps.max() ?? 12,
                        restSeconds: ex.restSeconds, unilateral: ex.unilateral, rir: ex.rir,
                        supersetGroup: groups[i],
                        setTechnique: techniques.contains { !$0.isEmpty } ? techniques : [])
        }
    }
}

@MainActor
extension Workouts {
    /// Aggiunge al programma un allenamento con gli esercizi della sessione (nome = titolo della sessione).
    /// Non lo mette in calendario: lo decidi tu nell'editor del programma. Restituisce l'allenamento creato.
    @discardableResult
    static func copyToProgram(_ session: WorkoutSession, program: Program, context: ModelContext) -> ProgramDay {
        let order = (program.days.map(\.order).max() ?? -1) + 1
        let title = session.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let day = ProgramDay(name: title.isEmpty ? "Allenamento \(order + 1)" : title, order: order)
        program.days.append(day)
        let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var position = 0
        for spec in RoutineCopy.specs(from: session.sortedExercises) {
            guard let exercise = library.first(where: { $0.key == spec.exerciseKey }) else { continue }
            let planned = PlannedExercise(exercise: exercise, order: position)
            planned.sets = spec.sets
            planned.repsMin = spec.repsMin
            planned.repsMax = spec.repsMax
            planned.restSeconds = spec.restSeconds
            planned.unilateral = spec.unilateral
            planned.rir = spec.rir
            planned.supersetGroup = spec.supersetGroup
            planned.setTechnique = spec.setTechnique
            day.exercises.append(planned)
            position += 1
        }
        try? context.save()
        return day
    }
}
