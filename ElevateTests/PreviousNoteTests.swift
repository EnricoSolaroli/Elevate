import Foundation
import Testing
@testable import Elevate

/// Nota della volta precedente sotto ogni serie: viene dalla stessa serie della colonna PRECEDENTE
/// (ultima sessione con l'esercizio, stessa postazione, stesso indice) e solo da quella.
@MainActor
@Suite("Nota della volta precedente")
struct PreviousNoteTests {
    private let store: FitnessStore
    private let bench: Exercise

    init() throws {
        store = try FitnessStore()
        bench = store.exercise("panca", .chest)
    }

    private func day(_ d: Int) -> Date { Fixtures.date(2026, 3, d, 18) }
    private let series = ComparisonSeries(exerciseKey: "panca", stationID: "")

    /// Serie fatte della volta precedente, come le riceve la sessione di oggi.
    private func previous(_ sessions: [WorkoutSession]) -> [LoggedSet] {
        Progression.previousSets(in: sessions, excluding: UUID())[series] ?? []
    }

    @Test func noteOfSetTwoAppearsOnSetTwo() {
        let last = store.session(at: day(5), [(bench, FitnessStore.sets(3))])
        last.exercises[0].sortedSets[1].note = "recuperato poco"
        let prev = previous([last])
        #expect(Progression.previousNote(for: 1, in: prev) == "recuperato poco")
        #expect(Progression.previousNote(for: 0, in: prev) == nil)
        // numero e nota dalla stessa serie
        #expect(Progression.previousSet(for: 1, in: prev)?.note == "recuperato poco")
    }

    @Test func setWithoutNoteHasNoRow() {
        let last = store.session(at: day(5), [(bench, FitnessStore.sets(2))])
        last.exercises[0].sortedSets[0].note = "  \n "
        let prev = previous([last])
        #expect(Progression.previousNote(for: 0, in: prev) == nil)
        #expect(Progression.previousNote(for: 1, in: prev) == nil)
    }

    @Test func extraSetTodayHasNoRow() {
        let last = store.session(at: day(5), [(bench, FitnessStore.sets(2))])
        last.exercises[0].sortedSets[1].note = "panca regolata male"
        #expect(Progression.previousNote(for: 2, in: previous([last])) == nil)
    }

    @Test func onlyTheLastSessionCounts() {
        let old = store.session(at: day(1), [(bench, FitnessStore.sets(2))])
        old.exercises[0].sortedSets[1].note = "nota vecchia"
        let last = store.session(at: day(5), [(bench, FitnessStore.sets(2))])
        #expect(Progression.previousNote(for: 1, in: previous([last, old])) == nil)
    }
}
