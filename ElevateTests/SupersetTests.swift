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
