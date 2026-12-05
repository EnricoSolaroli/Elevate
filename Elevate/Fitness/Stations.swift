import Foundation

/// Categoria di attrezzo di una postazione. Cavi, multipower, manubri e bilancieri si usano per tanti esercizi
/// (lo stesso cavo per croci e push-down); una macchina invece è specifica del suo esercizio.
enum StationCategory: String, CaseIterable, Identifiable {
    case cable, smith, dumbbell, barbell, machine

    var id: String { rawValue }

    /// Categoria delle postazioni di un attrezzo; nil = attrezzo senza postazioni (corpo libero, elastici…).
    init?(equipment: Equipment) {
        switch equipment {
        case .cable: self = .cable
        case .smith: self = .smith
        case .dumbbell: self = .dumbbell
        case .barbell, .ezBar, .trapBar: self = .barbell
        case .machine, .plateLoaded: self = .machine
        default: return nil
        }
    }

    var name: String {
        switch self {
        case .cable: "Cavi"
        case .smith: "Multipower"
        case .dumbbell: "Manubri"
        case .barbell: "Bilancieri"
        case .machine: "Macchine"
        }
    }

    /// "Altri cavi", "Altri multipower"…: le postazioni condivise tra esercizi. Le macchine non si propongono
    /// da un esercizio all'altro.
    var isShared: Bool { self != .machine }
}

/// Regole delle postazioni: proposta, scelta e "Assegna alle sessioni passate". Funzioni senza interfaccia,
/// testate in StationTests; il salvataggio lo fa chi le chiama.
enum Stations {
    /// Postazioni da proporre per un esercizio, per nome: prima quelle già usate per lui; poi, se la sua categoria
    /// si condivide (cavi, multipower, manubri, bilancieri), le altre della stessa categoria e quelle senza
    /// categoria. Le macchine di altri esercizi e le postazioni di altre categorie non compaiono.
    static func suggested(for key: String, category: StationCategory?,
                          in stations: [Station]) -> (forExercise: [Station], others: [Station]) {
        let sorted = stations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let mine = sorted.filter { $0.exerciseKeys.contains(key) }
        guard let category, category.isShared else { return (mine, []) }
        let others = sorted.filter { s in
            !s.exerciseKeys.contains(key) && (s.categoryRaw == category.rawValue || s.categoryRaw.isEmpty)
        }
        return (mine, others)
    }

    /// Categoria per le postazioni create prima delle categorie: quella dell'attrezzo del primo esercizio
    /// collegato che ne ha una. Restituisce solo le postazioni da aggiornare con la loro categoria (nessun
    /// cambiamento per quelle che ne hanno già una o non hanno esercizi riconoscibili).
    static func missingCategories(_ stations: [Station], equipment: [String: Equipment]) -> [(Station, StationCategory)] {
        stations.compactMap { s in
            guard s.categoryRaw.isEmpty,
                  let category = s.exerciseKeys.lazy.compactMap({ equipment[$0].flatMap(StationCategory.init(equipment:)) }).first
            else { return nil }
            return (s, category)
        }
    }

    /// Lo stesso esercizio in sessioni concluse senza postazione: quelle che "Assegna alle sessioni passate"
    /// sposterebbe sulla postazione scelta (la sessione in corso esclusa).
    static func pastWithoutStation(key: String, excluding sessionID: UUID, in sessions: [WorkoutSession]) -> [LoggedExercise] {
        sessions.filter { $0.endedAt != nil && $0.id != sessionID }
            .flatMap(\.exercises)
            .filter { $0.exerciseKey == key && $0.stationID.isEmpty }
    }

    /// Sceglie la postazione (nil = nessuna) per un esercizio della sessione. La ricorda come proposta per la
    /// prossima volta e la aggiunge a quelle dell'esercizio.
    static func choose(_ station: Station?, for logged: LoggedExercise, exercise: Exercise?) {
        logged.stationID = station?.id.uuidString ?? ""
        exercise?.lastStationID = logged.stationID
        if let station, !station.exerciseKeys.contains(logged.exerciseKey) {
            station.exerciseKeys.append(logged.exerciseKey)
        }
    }

    /// "Assegna alle sessioni passate": la storia senza postazione diventa della postazione scelta.
    static func assign(_ station: Station, to past: [LoggedExercise]) {
        for logged in past { logged.stationID = station.id.uuidString }
    }

    /// Sigla per spazi stretti ("Cavo 2" → "C2", "Smith" → "SMI"): iniziali delle parole, numeri interi.
    static func shortName(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace)
        let initials = words.map { w in w.allSatisfy(\.isNumber) ? String(w) : String(w.prefix(1)) }.joined()
        return (initials.count > 1 ? initials : String(name.prefix(3))).uppercased()
    }
}
