import Foundation
import Testing
@testable import Elevate

@Suite("Superset")
struct SupersetTests {
    @Test func consecutiveGroupsAreKept() {
        #expect(Supersets.effective(["", "A", "A", "", "B", "B", "B"]) == ["", "A", "A", "", "B", "B", "B"])
    }

    /// Un gruppo con un solo esercizio non è un superset.
    @Test func lonelyGroupIsIgnored() {
        #expect(Supersets.effective(["A", "", "B", "B"]) == ["", "", "B", "B"])
        #expect(Supersets.effective(["A"]) == [""])
    }

    /// Stesso gruppo ma non consecutivo (un esercizio spostato in mezzo): restano solo i pezzi da almeno due.
    @Test func groupSplitByAnotherExercise() {
        #expect(Supersets.effective(["A", "A", "", "A"]) == ["A", "A", "", ""])
        #expect(Supersets.effective(["A", "B", "A"]) == ["", "", ""])
    }

    /// La sessione avviata da una routine copia il superset dalla scheda; senza scheda resta "".
    @Test @MainActor func loggedExerciseCopiesGroupFromPlan() throws {
        let store = try FitnessStore()
        let bench = store.exercise("panca", .chest)
        let plan = PlannedExercise(exercise: bench, order: 0)
        plan.supersetGroup = "A"
        #expect(LoggedExercise(exercise: bench, order: 0, plan: plan).supersetGroup == "A")
        #expect(LoggedExercise(exercise: bench, order: 0, plan: nil).supersetGroup == "")
    }

    // MARK: Unire e separare

    /// Generatore di identificativi prevedibile per i test: N1, N2, …
    private func ids() -> () -> String {
        var n = 0
        return { n += 1; return "N\(n)" }
    }

    @Test func linkTwoFreeExercisesCreatesAGroup() {
        #expect(Supersets.link(["", "", ""], at: 0, newID: ids()) == ["N1", "N1", ""])
    }

    @Test func linkJoinsAnExistingGroup() {
        // il terzo entra nel superset dei primi due, e viceversa
        #expect(Supersets.link(["A", "A", ""], at: 1, newID: ids()) == ["A", "A", "A"])
        #expect(Supersets.link(["", "B", "B"], at: 0, newID: ids()) == ["B", "B", "B"])
    }

    @Test func linkMergesTwoGroups() {
        #expect(Supersets.link(["A", "A", "B", "B", ""], at: 1, newID: ids()) == ["A", "A", "A", "A", ""])
    }

    @Test func linkOnTheLastExerciseChangesNothing() {
        #expect(Supersets.link(["A", "A"], at: 1, newID: ids()) == ["A", "A"])
    }

    @Test func unlinkAtTheEdges() {
        #expect(Supersets.unlink(["A", "A", "A"], at: 0, newID: ids()) == ["", "A", "A"])
        #expect(Supersets.unlink(["A", "A", "A"], at: 2, newID: ids()) == ["A", "A", ""])
        // da un superset di due resta un esercizio solo: niente più superset
        #expect(Supersets.unlink(["A", "A"], at: 0, newID: ids()) == ["", ""])
    }

    @Test func unlinkInTheMiddleSplitsTheGroup() {
        #expect(Supersets.unlink(["A", "A", "A", "A", "A"], at: 2, newID: ids()) == ["A", "A", "", "N1", "N1"])
        // in mezzo a tre: restano due esercizi soli
        #expect(Supersets.unlink(["A", "A", "A"], at: 1, newID: ids()) == ["", "", ""])
    }

    @Test func unlinkAnExerciseNotInASupersetChangesNothing() {
        #expect(Supersets.unlink(["", "A", "A"], at: 0, newID: ids()) == ["", "A", "A"])
    }

    @Test func emptyList() {
        #expect(Supersets.effective([]) == [])
    }

    /// Proprietà: stessa lunghezza, e ogni gruppo non vuoto nel risultato ha un vicino con lo stesso gruppo.
    @Test(arguments: [["A", "A", "B"], ["", "", ""], ["X", "Y", "Y", "X", "X"], ["A", "A", "A", "A"]])
    func everyKeptGroupHasANeighbour(groups: [String]) {
        let result = Supersets.effective(groups)
        #expect(result.count == groups.count)
        for i in result.indices where !result[i].isEmpty {
            let neighbours = [i > 0 ? result[i - 1] : nil, i + 1 < result.count ? result[i + 1] : nil]
            #expect(neighbours.contains(result[i]))
        }
    }
}
