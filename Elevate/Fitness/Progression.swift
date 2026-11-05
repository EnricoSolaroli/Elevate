import Foundation

// MARK: - Serie confrontabili

/// Le sessioni di un esercizio si confrontano solo se fatte sulla stessa postazione: con cavi o macchine
/// diverse lo stesso peso non vale la stessa fatica. Le sessioni senza postazione (`stationID == ""`,
/// tutte quelle registrate prima delle postazioni) formano una serie loro.
struct ComparisonSeries: Hashable {
    let exerciseKey: String
    let stationID: String
}

extension LoggedExercise {
    var series: ComparisonSeries { ComparisonSeries(exerciseKey: exerciseKey, stationID: stationID) }
}

enum Progression {
    /// Serie fatte l'ultima volta in ogni serie confrontabile. `sessions` va dalla più recente alla più
    /// vecchia; si salta `excluded` (la sessione in corso), gli esercizi segnati "non confrontare" e
    /// quelli senza serie fatte, così il riferimento è l'ultima volta in cui l'esercizio è stato fatto davvero.
    static func previousSets(in sessions: [WorkoutSession], excluding excluded: UUID) -> [ComparisonSeries: [LoggedSet]] {
        var result: [ComparisonSeries: [LoggedSet]] = [:]
        for s in sessions where s.id != excluded {
            for ex in s.exercises where !ex.excludeFromComparison && result[ex.series] == nil {
                let done = ex.sortedSets.filter(\.done)
                if !done.isEmpty { result[ex.series] = done }
            }
        }
        return result
    }
}
