import Foundation
import Testing
@testable import Elevate

/// Serie precedenti per serie confrontabile (esercizio + postazione), con le esclusioni.
@MainActor
@Suite("Serie precedenti per postazione")
struct PreviousSetsTests {
    private let store: FitnessStore
    private let bench: Exercise
    private let fly: Exercise

    init() throws {
        store = try FitnessStore()
        bench = store.exercise("panca", .chest)
        fly = store.exercise("croci-cavi", .chest)
    }

    private func day(_ d: Int) -> Date { Fixtures.date(2026, 3, d, 18) }
    private func sets(_ weights: [Double], done: Bool = true) -> [FitnessStore.SetSpec] {
        weights.map { FitnessStore.SetSpec(weight: $0, done: done) }
    }
    private func weights(_ s: [LoggedSet]?) -> [Double?] { (s ?? []).map(\.weight) }
    private func noStation(_ key: String) -> ComparisonSeries { ComparisonSeries(exerciseKey: key, stationID: "") }

    @Test func withoutStationsTheLastSessionOfEachExerciseWins() {
        // come prima delle postazioni: per ogni esercizio l'ultima sessione in cui è stato fatto
        let old = store.session(at: day(1), [(bench, sets([40, 40])), (fly, sets([10]))])
        let recent = store.session(at: day(5), [(bench, sets([50, 50]))])
        let p = Progression.previousSets(in: [recent, old], excluding: UUID())
        #expect(weights(p[noStation("panca")]) == [50, 50])
        #expect(weights(p[noStation("croci-cavi")]) == [10])
        #expect(p.count == 2)
    }

    @Test func eachStationHasItsOwnPrevious() {
        let none = store.session(at: day(1), [(fly, sets([10]))])
        let cableA = store.session(at: day(3), [(fly, sets([20]))])
        let cableB = store.session(at: day(5), [(fly, sets([35]))])
        cableA.exercises[0].stationID = "A"
        cableB.exercises[0].stationID = "B"
        let p = Progression.previousSets(in: [cableB, cableA, none], excluding: UUID())
        #expect(weights(p[ComparisonSeries(exerciseKey: "croci-cavi", stationID: "A")]) == [20])
        #expect(weights(p[ComparisonSeries(exerciseKey: "croci-cavi", stationID: "B")]) == [35])
        #expect(weights(p[noStation("croci-cavi")]) == [10])
    }

    @Test func excludedExercisesAreSkipped() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let recent = store.session(at: day(5), [(bench, sets([60]))])
        recent.exercises[0].excludeFromComparison = true
        let p = Progression.previousSets(in: [recent, old], excluding: UUID())
        #expect(weights(p[noStation("panca")]) == [40])
    }

    @Test func theCurrentSessionIsSkipped() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let current = store.session(at: day(5), [(bench, sets([60]))])
        let p = Progression.previousSets(in: [current, old], excluding: current.id)
        #expect(weights(p[noStation("panca")]) == [40])
    }

    @Test func onlyDoneSetsInIndexOrder() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let notDone = store.session(at: day(3), [(bench, sets([45, 45], done: false))])
        let mixed = store.session(at: day(5), [(bench, [FitnessStore.SetSpec(weight: 50), FitnessStore.SetSpec(weight: 55, done: false),
                                                      FitnessStore.SetSpec(weight: 52.5)])])
        // senza serie fatte la sessione non conta; altrimenti solo le serie fatte, in ordine
        #expect(weights(Progression.previousSets(in: [notDone, old], excluding: UUID())[noStation("panca")]) == [40])
        let p = Progression.previousSets(in: [mixed, notDone, old], excluding: UUID())
        #expect(p[noStation("panca")]?.map(\.index) == [0, 2])
        #expect(weights(p[noStation("panca")]) == [50, 52.5])
    }

    @Test func everyResultComesFromTheMostRecentEligibleExercise() {
        // proprietà su uno storico misto: ogni serie restituita è dell'esercizio giusto, sulla postazione giusta,
        // non escluso, e nessuna sessione più recente avrebbe potuto darla
        let stations = ["", "A", "B"]
        var sessions: [WorkoutSession] = []
        for d in 1...24 {
            let s = store.session(at: day(d), [(bench, sets([Double(d)], done: d % 5 != 0)), (fly, sets([Double(d)]))])
            s.exercises[0].stationID = stations[d % 3]
            s.exercises[1].stationID = stations[(d / 2) % 3]
            s.exercises[1].excludeFromComparison = d % 4 == 0
            sessions.insert(s, at: 0)
        }
        let p = Progression.previousSets(in: sessions, excluding: UUID())
        for (series, sets) in p {
            let owner = sets.compactMap(\.exercise).first
            #expect(owner?.series == series)
            #expect(owner?.excludeFromComparison == false)
            let eligible = sessions.flatMap(\.exercises).filter {
                $0.series == series && !$0.excludeFromComparison && $0.sets.contains(where: \.done)
            }
            #expect(eligible.first?.id == owner?.id)
        }
        #expect(p.count == 6)
    }
}
