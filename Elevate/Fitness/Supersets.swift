import Foundation

/// Regole dei superset, separate dalle viste così si possono testare.
enum Supersets {
    /// Gruppo effettivo di ogni esercizio, nell'ordine della scheda o della sessione: un superset esiste solo se
    /// almeno due esercizi CONSECUTIVI hanno lo stesso gruppo. Un gruppo rimasto con un solo esercizio (es. dopo
    /// una cancellazione o uno spostamento) vale "" (nessun superset), senza modificare i dati salvati.
    static func effective(_ groups: [String]) -> [String] {
        groups.indices.map { i in
            let g = groups[i]
            guard !g.isEmpty else { return "" }
            let prev = i > 0 ? groups[i - 1] : nil
            let next = i + 1 < groups.count ? groups[i + 1] : nil
            return prev == g || next == g ? g : ""
        }
    }
}

extension Supersets {
    /// Unisce l'esercizio `i` con il successivo. Se uno dei due è già in un superset l'altro ci entra; se sono
    /// in due superset diversi, quello del successivo confluisce nel primo; altrimenti nasce un gruppo nuovo.
    /// Restituisce la lista nuova (già "effettiva": i gruppi rimasti soli diventano "").
    static func link(_ groups: [String], at i: Int, newID: () -> String = { UUID().uuidString }) -> [String] {
        guard groups.indices.contains(i), groups.indices.contains(i + 1) else { return effective(groups) }
        var result = effective(groups)
        let a = result[i], b = result[i + 1]
        let target = !a.isEmpty ? a : (!b.isEmpty ? b : newID())
        result[i] = target
        // tutto il gruppo del successivo (solo il tratto consecutivo) passa nel gruppo di destinazione
        var j = i + 1
        if b.isEmpty {
            result[j] = target
        } else {
            while j < result.count, result[j] == b { result[j] = target; j += 1 }
        }
        return effective(result)
    }

    /// Toglie l'esercizio `i` dal suo superset. Se stava in mezzo, la parte dopo diventa un gruppo a sé
    /// (nuovo identificativo), così prima e dopo non restano lo stesso superset.
    static func unlink(_ groups: [String], at i: Int, newID: () -> String = { UUID().uuidString }) -> [String] {
        var result = effective(groups)
        guard result.indices.contains(i), !result[i].isEmpty else { return result }
        let g = result[i]
        result[i] = ""
        if i > 0, result[i - 1] == g {
            let id = newID()
            var j = i + 1
            while j < result.count, result[j] == g { result[j] = id; j += 1 }
        }
        return effective(result)
    }
}

extension Supersets {
    /// Dopo aver completato una serie dell'esercizio `i`, parte il recupero? Nel superset no finché un esercizio
    /// SUCCESSIVO dello stesso giro ha ancora serie da fare: si passa subito a quello. Il recupero parte dopo
    /// l'ultimo del giro (o se agli esercizi dopo non restano serie, es. ne hanno meno).
    /// `pending[k]` = l'esercizio k ha ancora serie da fare.
    static func restsAfterSet(groups: [String], pending: [Bool], at i: Int) -> Bool {
        let g = effective(groups)
        guard g.indices.contains(i), !g[i].isEmpty, pending.count == g.count else { return true }
        var j = i + 1
        while j < g.count, g[j] == g[i] {
            if pending[j] { return false }
            j += 1
        }
        return true
    }

    /// "SUPERSET 1/2": posizione dell'esercizio nel suo superset, nil se non ne fa parte.
    static func label(groups: [String], at i: Int) -> String? {
        let g = effective(groups)
        guard g.indices.contains(i), !g[i].isEmpty else { return nil }
        var start = i, end = i
        while start > 0, g[start - 1] == g[i] { start -= 1 }
        while end + 1 < g.count, g[end + 1] == g[i] { end += 1 }
        return "SUPERSET \(i - start + 1)/\(end - start + 1)"
    }
}

extension Supersets {
    /// Esercizio della prossima serie da fare (indice nella sessione), nil se le serie sono tutte fatte.
    /// Fuori dai superset è il primo esercizio con serie aperte, come sempre. Nel superset si va a giro: tra gli
    /// esercizi del giro con serie aperte quello con meno serie fatte (a parità il primo), così A1, B1, A2, B2…
    /// Senza stato: riaprendo l'app l'ordine si ricalcola uguale.
    static func nextExercise(groups: [String], done: [Int], total: [Int]) -> Int? {
        guard done.count == groups.count, total.count == groups.count else { return nil }
        let open = groups.indices.map { done[$0] < total[$0] }
        guard let first = open.firstIndex(of: true) else { return nil }
        let g = effective(groups)
        guard !g[first].isEmpty else { return first }
        var end = first
        while end + 1 < g.count, g[end + 1] == g[first] { end += 1 }
        // gli esercizi del giro prima di `first` non hanno serie aperte: si guarda da first a end
        return (first...end).filter { open[$0] }.min { done[$0] < done[$1] } ?? first
    }
}
