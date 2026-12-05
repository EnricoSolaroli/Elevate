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

    // MARK: Recupero ed etichetta nella sessione

    @Test func noRestWhileTheNextExerciseOfTheRoundHasSets() {
        let groups = ["A", "A", ""]
        // dopo il primo del superset si passa al secondo
        #expect(!Supersets.restsAfterSet(groups: groups, pending: [true, true, true], at: 0))
        // dopo il secondo (ultimo del giro) parte il recupero
        #expect(Supersets.restsAfterSet(groups: groups, pending: [true, true, true], at: 1))
        // fuori dal superset il recupero parte sempre
        #expect(Supersets.restsAfterSet(groups: groups, pending: [true, true, true], at: 2))
    }

    /// Il secondo esercizio ha meno serie: finite le sue, dopo il primo si recupera normalmente.
    @Test func restWhenTheRestOfTheRoundIsDone() {
        #expect(Supersets.restsAfterSet(groups: ["A", "A"], pending: [true, false], at: 0))
        // giro di tre: il secondo è finito ma il terzo no → ancora niente recupero
        #expect(!Supersets.restsAfterSet(groups: ["A", "A", "A"], pending: [true, false, true], at: 0))
    }

    @Test func mismatchedInputRestsAsUsual() {
        #expect(Supersets.restsAfterSet(groups: ["A", "A"], pending: [true], at: 0))
        #expect(Supersets.restsAfterSet(groups: ["A"], pending: [true], at: 0))
    }

    @Test func labelShowsThePositionInTheSuperset() {
        let groups = ["", "A", "A", "A", "B", "B"]
        #expect(Supersets.label(groups: groups, at: 0) == nil)
        #expect(Supersets.label(groups: groups, at: 1) == "SUPERSET 1/3")
        #expect(Supersets.label(groups: groups, at: 3) == "SUPERSET 3/3")
        #expect(Supersets.label(groups: groups, at: 5) == "SUPERSET 2/2")
    }

    /// Su una sessione vera: dopo la prima serie del primo esercizio del superset niente recupero.
    @Test @MainActor func sessionRestRuleUsesTheSupersetOrder() throws {
        let store = try FitnessStore()
        let a = store.exercise("a", .chest), b = store.exercise("b", .chest), c = store.exercise("c", .chest)
        var undone = FitnessStore.SetSpec()
        undone.done = false
        let session = store.session(at: Fixtures.now, [(a, FitnessStore.sets(3, undone)),
                                                       (b, FitnessStore.sets(3, undone)),
                                                       (c, FitnessStore.sets(3, undone))])
        let ordered = session.sortedExercises
        ordered[0].supersetGroup = "S"
        ordered[1].supersetGroup = "S"
        ordered[0].sortedSets[0].done = true
        #expect(!Workouts.restsAfterSet(of: ordered[0], in: session))
        ordered[1].sortedSets[0].done = true
        #expect(Workouts.restsAfterSet(of: ordered[1], in: session))
        #expect(Workouts.restsAfterSet(of: ordered[2], in: session))
    }

    // MARK: Prossima serie

    @Test func nextExerciseGoesRoundTheSuperset() {
        let groups = ["A", "A", ""]
        let total = [3, 3, 3]
        #expect(Supersets.nextExercise(groups: groups, done: [0, 0, 0], total: total) == 0)
        #expect(Supersets.nextExercise(groups: groups, done: [1, 0, 0], total: total) == 1)
        #expect(Supersets.nextExercise(groups: groups, done: [1, 1, 0], total: total) == 0)
        #expect(Supersets.nextExercise(groups: groups, done: [3, 3, 0], total: total) == 2)
    }

    /// Il secondo ha meno serie: finite le sue si continua col primo.
    @Test func nextExerciseWithUnevenSets() {
        #expect(Supersets.nextExercise(groups: ["A", "A"], done: [2, 2], total: [3, 2]) == 0)
    }

    @Test func nextExerciseWithoutSupersetIsTheFirstOpen() {
        #expect(Supersets.nextExercise(groups: ["", "", ""], done: [3, 1, 0], total: [3, 3, 3]) == 1)
        #expect(Supersets.nextExercise(groups: ["", ""], done: [3, 3], total: [3, 3]) == nil)
        #expect(Supersets.nextExercise(groups: ["A"], done: [0], total: [1, 2]) == nil)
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
