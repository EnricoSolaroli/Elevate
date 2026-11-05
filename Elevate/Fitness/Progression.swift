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

    // MARK: Regressione ripetuta

    /// Calo minimo del 1RM stimato rispetto al riferimento perché una sessione conti come peggiore.
    static let regressionThreshold = 0.025
    /// Sessioni peggiori consecutive perché sia una regressione: una sola può essere una giornata storta.
    static let regressionSessions = 2
    /// Sessioni prima di quelle peggiori tra cui si prende il migliore come riferimento.
    static let referenceSessions = 5

    /// Miglior 1RM stimato di ogni sessione della serie, dalla più vecchia alla più recente. Salta gli
    /// esercizi "non confrontare" e quelli senza 1RM (nessuna serie fatta con peso e ripetizioni).
    static func estimated1RMHistory(of series: ComparisonSeries, in sessions: [WorkoutSession]) -> [Double] {
        sessions.sorted { $0.startedAt < $1.startedAt }.flatMap { s in
            s.exercises.filter { $0.series == series && !$0.excludeFromComparison }.compactMap(\.bestEstimated1RM)
        }
    }

    /// true se le ultime `regressionSessions` sessioni sono tutte sotto il riferimento (il migliore delle
    /// `referenceSessions` precedenti) di più di `regressionThreshold`. Basta una sessione tornata vicina
    /// al riferimento perché non lo sia più. `history` va dalla più vecchia alla più recente.
    static func isRegressing(_ history: [Double]) -> Bool {
        let recent = history.suffix(regressionSessions)
        guard recent.count == regressionSessions,
              let reference = history.dropLast(regressionSessions).suffix(referenceSessions).max() else { return false }
        return recent.allSatisfy { $0 < reference * (1 - regressionThreshold) }
    }
}
