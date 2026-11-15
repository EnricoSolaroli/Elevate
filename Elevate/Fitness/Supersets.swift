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
