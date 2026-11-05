import Foundation

/// Regole delle postazioni: proposta, scelta e "Assegna alle sessioni passate". Funzioni senza interfaccia,
/// testate in StationTests; il salvataggio lo fa chi le chiama.
enum Stations {
    /// Postazioni da proporre per un esercizio: prima quelle già usate per lui, poi le altre, per nome.
    static func suggested(for key: String, in stations: [Station]) -> (forExercise: [Station], others: [Station]) {
        let sorted = stations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (sorted.filter { $0.exerciseKeys.contains(key) }, sorted.filter { !$0.exerciseKeys.contains(key) })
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
