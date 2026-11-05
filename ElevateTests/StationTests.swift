import Foundation
import SwiftData
import Testing
@testable import Elevate

/// Postazioni (passo 1): solo il modello. I campi nuovi hanno valori predefiniti, così le sessioni
/// registrate prima restano valide senza migrazione scritta a mano.
@Suite("Postazioni: modello")
@MainActor
struct StationModelTests {
    @Test func newFieldsDefaultToNoStationAndCompared() throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest)
        let session = store.session(at: Fixtures.now, [(bench, FitnessStore.sets(3))])
        let logged = try #require(session.exercises.first)
        #expect(logged.stationID == "")
        #expect(logged.excludeFromComparison == false)
        #expect(bench.lastStationID == "")
    }

    @Test func stationIsSavedWithItsDefaults() throws {
        let store = try FitnessStore()
        let station = Station(name: "Cavi doppi")
        store.context.insert(station)
        try store.context.save()
        let saved = try #require(try store.context.fetch(FetchDescriptor<Station>()).first)
        #expect(saved.name == "Cavi doppi")
        #expect(saved.gym == "" && saved.brand == "" && saved.note == "" && saved.exerciseKeys.isEmpty)
    }
}
