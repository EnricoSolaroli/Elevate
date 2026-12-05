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

@MainActor
@Suite("Postazioni: proposta, scelta, sessioni passate")
struct StationRulesTests {
    private let store: FitnessStore
    private let fly: Exercise

    init() throws {
        store = try FitnessStore()
        fly = store.exercise("croci-cavi", .chest)
    }

    private func station(_ name: String, keys: [String] = []) -> Station {
        let s = Station(name: name)
        s.exerciseKeys = keys
        store.context.insert(s)
        return s
    }

    @Test func suggestionsPutTheExerciseStationsFirst() {
        let all = [station("Cavo 2", keys: ["croci-cavi"]), station("Altro"), station("Cavo 1", keys: ["croci-cavi"])]
        let s = Stations.suggested(for: "croci-cavi", category: .cable, in: all)
        #expect(s.forExercise.map(\.name) == ["Cavo 1", "Cavo 2"])
        // senza categoria (creata prima delle categorie) si propone ancora
        #expect(s.others.map(\.name) == ["Altro"])
    }

    private func station(_ name: String, _ category: StationCategory, keys: [String] = []) -> Station {
        let s = station(name, keys: keys)
        s.categoryRaw = category.rawValue
        return s
    }

    /// Esercizio al cavo: tra le altre postazioni solo i cavi, non manubri, multipower o macchine.
    @Test func otherStationsOnlyFromTheSameCategory() {
        let all = [station("Cavo 1", .cable, keys: ["pushdown"]), station("Manubri 2-30", .dumbbell),
                   station("MPW Technogym", .smith), station("Leg press", .machine, keys: ["leg-press"]),
                   station("Cavo 2", .cable, keys: ["croci-cavi"])]
        let s = Stations.suggested(for: "croci-cavi", category: .cable, in: all)
        #expect(s.forExercise.map(\.name) == ["Cavo 2"])
        #expect(s.others.map(\.name) == ["Cavo 1"])
    }

    /// Macchine: solo quelle già usate per l'esercizio, mai quelle degli altri esercizi.
    @Test func machinesAreNotSharedBetweenExercises() {
        let all = [station("Leg press A", .machine, keys: ["leg-press"]), station("Pectoral", .machine, keys: ["pec-deck"]),
                   station("Vecchia")]
        let s = Stations.suggested(for: "leg-press", category: .machine, in: all)
        #expect(s.forExercise.map(\.name) == ["Leg press A"])
        #expect(s.others.isEmpty)
        // attrezzo senza categoria (corpo libero): solo quelle dell'esercizio
        #expect(Stations.suggested(for: "trazioni", category: nil, in: all).others.isEmpty)
    }

    @Test func equipmentCategories() {
        #expect(StationCategory(equipment: .cable) == .cable)
        #expect(StationCategory(equipment: .smith) == .smith)
        #expect(StationCategory(equipment: .plateLoaded) == .machine)
        #expect(StationCategory(equipment: .ezBar) == .barbell)
        #expect(StationCategory(equipment: .bodyweight) == nil)
        #expect(!StationCategory.machine.isShared && StationCategory.cable.isShared)
    }

    /// Postazioni vecchie: categoria dall'attrezzo del primo esercizio collegato; le altre non si toccano.
    @Test func missingCategoriesFromLinkedExercises() {
        let old = station("Cavo vecchio", keys: ["sconosciuto", "croci-cavi"])
        let unlinked = station("Senza esercizi")
        let done = station("MPW", .smith, keys: ["croci-cavi"])
        let updates = Stations.missingCategories([old, unlinked, done],
                                                 equipment: ["croci-cavi": .cable, "panca": .barbell])
        #expect(updates.count == 1)
        #expect(updates.first?.0 === old && updates.first?.1 == .cable)
    }

    @Test func choosingRemembersTheStationOnce() {
        let cable = station("Cavo 2")
        let s = store.session(at: Fixtures.date(2026, 3, 10, 18), [(fly, [FitnessStore.SetSpec()])])
        let logged = s.exercises[0]
        Stations.choose(cable, for: logged, exercise: fly)
        Stations.choose(cable, for: logged, exercise: fly)
        #expect(logged.stationID == cable.id.uuidString)
        #expect(fly.lastStationID == cable.id.uuidString)
        #expect(cable.exerciseKeys == ["croci-cavi"])
        Stations.choose(nil, for: logged, exercise: fly)
        #expect(logged.stationID.isEmpty && fly.lastStationID.isEmpty)
    }

    @Test func pastWithoutStationSkipsCurrentOpenOtherAndAssigned() {
        let bench = store.exercise("panca", .chest)
        let old1 = store.session(at: Fixtures.date(2026, 3, 1, 18), [(fly, [FitnessStore.SetSpec()]), (bench, [FitnessStore.SetSpec()])])
        let old2 = store.session(at: Fixtures.date(2026, 3, 3, 18), [(fly, [FitnessStore.SetSpec()])])
        let assigned = store.session(at: Fixtures.date(2026, 3, 5, 18), [(fly, [FitnessStore.SetSpec()])])
        assigned.exercises[0].stationID = "B"
        let open = store.session(at: Fixtures.date(2026, 3, 7, 18), [(fly, [FitnessStore.SetSpec()])])
        open.endedAt = nil
        let current = store.session(at: Fixtures.date(2026, 3, 9, 18), [(fly, [FitnessStore.SetSpec()])])
        let all = [old1, old2, assigned, open, current]
        let past = Stations.pastWithoutStation(key: "croci-cavi", excluding: current.id, in: all)
        #expect(Set(past.map(\.id)) == Set([old1.exercises.first { $0.exerciseKey == "croci-cavi" }!.id, old2.exercises[0].id]))

        let cable = station("Cavo 2")
        Stations.assign(cable, to: past)
        #expect(Stations.pastWithoutStation(key: "croci-cavi", excluding: current.id, in: all).isEmpty)
        #expect(assigned.exercises[0].stationID == "B")
        #expect(old1.exercises.first { $0.exerciseKey == "panca" }!.stationID.isEmpty)
    }

    @Test func shortNames() {
        #expect(Stations.shortName("Cavo 2") == "C2")
        #expect(Stations.shortName("Cavo alto 3") == "CA3")
        #expect(Stations.shortName("Smith") == "SMI")
        #expect(Stations.shortName("lat machine") == "LM")
    }
}
