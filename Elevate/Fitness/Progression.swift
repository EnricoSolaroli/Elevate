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
    /// Con `before` contano solo le sessioni iniziate prima: un allenamento inserito a posteriori si confronta
    /// con quello che c'era prima di lui, non con le sessioni dei giorni dopo.
    static func previousSets(in sessions: [WorkoutSession], excluding excluded: UUID,
                             before: Date? = nil) -> [ComparisonSeries: [LoggedSet]] {
        var result: [ComparisonSeries: [LoggedSet]] = [:]
        for s in sessions where s.id != excluded && before.map({ s.startedAt < $0 }) ?? true {
            for ex in s.exercises where !ex.excludeFromComparison && result[ex.series] == nil {
                let done = ex.sortedSets.filter(\.done)
                if !done.isEmpty { result[ex.series] = done }
            }
        }
        return result
    }

    /// La serie della volta precedente che corrisponde a quella di oggi: stesso indice (come la colonna PRECEDENTE).
    static func previousSet(for index: Int, in previous: [LoggedSet]) -> LoggedSet? {
        previous.first { $0.index == index }
    }

    /// Nota che la serie corrispondente aveva la volta precedente; nil se mancava o era vuota.
    static func previousNote(for index: Int, in previous: [LoggedSet]) -> String? {
        let note = previousSet(for: index, in: previous)?.note.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return note.isEmpty ? nil : note
    }

    // MARK: Regressione ripetuta

    // Le tre regole della regressione, in un posto solo:
    // - riferimento = MEDIANA delle 5 sessioni precedenti, non il migliore: un picco isolato (una giornata
    //   eccezionale, un errore di inserimento) non alza l'asticella per le sessioni dopo;
    // - una sessione è "peggiore" se sta sotto il riferimento di più del 2,5%: piccole oscillazioni del
    //   1RM stimato (una ripetizione in meno) restano rumore;
    // - servono 2 sessioni peggiori di fila: una sola può essere una giornata storta.

    /// Calo minimo del 1RM stimato rispetto al riferimento perché una sessione conti come peggiore.
    static let regressionThreshold = 0.025
    /// Sessioni peggiori consecutive perché sia una regressione.
    static let regressionSessions = 2
    /// Sessioni prima di quelle peggiori di cui si prende la mediana come riferimento.
    static let referenceSessions = 5

    /// Miglior 1RM stimato di ogni sessione della serie, dalla più vecchia alla più recente. Salta gli
    /// esercizi "non confrontare" e quelli senza 1RM (nessuna serie fatta con peso e ripetizioni).
    static func estimated1RMHistory(of series: ComparisonSeries, in sessions: [WorkoutSession]) -> [Double] {
        sessions.sorted { $0.startedAt < $1.startedAt }.flatMap { s in
            s.exercises.filter { $0.series == series && !$0.excludeFromComparison }.compactMap(\.bestEstimated1RM)
        }
    }

    /// true se le ultime `regressionSessions` sessioni sono tutte sotto il riferimento (la mediana delle
    /// `referenceSessions` precedenti) di più di `regressionThreshold`. Basta una sessione tornata vicina
    /// al riferimento perché non lo sia più. `history` va dalla più vecchia alla più recente.
    static func isRegressing(_ history: [Double]) -> Bool {
        let recent = history.suffix(regressionSessions)
        guard recent.count == regressionSessions,
              let reference = median(history.dropLast(regressionSessions).suffix(referenceSessions)) else { return false }
        return recent.allSatisfy { $0 < reference * (1 - regressionThreshold) }
    }

    /// Esito del confronto di una sessione con la volta prima, per le frecce di riepilogo e Logbook.
    enum Trend: Equatable {
        /// Nessuna volta prima in questa serie.
        case first
        /// Differenza sotto mezzo chilo.
        case same
        case up(Double)
        /// Più basso, ma non (ancora) una regressione: una giornata storta, in grigio.
        case dip(Double)
        /// Più basso e `isRegressing`: in corallo.
        case regression(Double)
    }

    /// `now` e `before`: 1RM stimato di oggi e della volta prima nella stessa serie; `history` lo storico della
    /// serie (oggi compreso) per decidere se un calo è una regressione. nil se oggi non c'è un 1RM.
    static func trend(now: Double?, before: Double?, history: [Double]) -> Trend? {
        guard let now else { return nil }
        guard let before else { return .first }
        let diff = now - before
        if abs(diff) < 0.5 { return .same }
        if diff > 0 { return .up(diff) }
        return isRegressing(history) ? .regression(-diff) : .dip(-diff)
    }

    /// Stato di una serie nel grafico dei progressi: pochi dati (meno di 3 sessioni), regressione, oppure
    /// la direzione dal primo all'ultimo valore (oltre ±1% = in crescita / in calo, altrimenti stabile).
    static func seriesStatus(_ history: [Double]) -> String {
        guard history.count >= 3, let first = history.first, let last = history.last, first > 0 else { return "Pochi dati" }
        if isRegressing(history) { return "Regressione" }
        let change = (last - first) / first
        if change > 0.01 { return "In crescita" }
        if change < -0.01 { return "In calo" }
        return "Stabile"
    }

    /// Valore centrale (media dei due centrali se sono pari); nil se non ci sono valori.
    static func median<C: Collection<Double>>(_ values: C) -> Double? {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return nil }
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}
