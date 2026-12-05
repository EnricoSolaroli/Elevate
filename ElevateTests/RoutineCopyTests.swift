import Foundation
import Testing
import SwiftData
@testable import Elevate

/// Copia di una sessione fatta come allenamento di un programma.
@Suite("Copia in un programma")
@MainActor
struct RoutineCopyTests {
    @Test func specsFromDoneSets() throws {
        let store = try FitnessStore()
        let bench = store.exercise("panca", .chest), fly = store.exercise("croci", .chest), dip = store.exercise("dip", .chest)
        var undone = FitnessStore.SetSpec(); undone.done = false
        let session = store.session(at: Fixtures.now, [
            (bench, [FitnessStore.SetSpec(reps: 10), FitnessStore.SetSpec(reps: 8), FitnessStore.SetSpec(reps: 6), undone]),
            (fly, FitnessStore.sets(2, FitnessStore.SetSpec(reps: 12))),
            (dip, [undone]),
        ])
        let ordered = session.sortedExercises
        ordered[0].restSeconds = 150
        ordered[0].rir = 1
        ordered[0].supersetGroup = "S"; ordered[1].supersetGroup = "S"
        ordered[1].sortedSets[1].techniqueRaw = "dropSet"

        let specs = RoutineCopy.specs(from: ordered)
        #expect(specs.map(\.exerciseKey) == ["panca", "croci"])      // dip senza serie fatte: escluso
        #expect(specs[0].sets == 3)
        #expect(specs[0].repsMin == 6 && specs[0].repsMax == 10)
        #expect(specs[0].restSeconds == 150 && specs[0].rir == 1)
        #expect(specs[0].setTechnique.isEmpty)
        #expect(specs[1].setTechnique == ["", "dropSet"])
        #expect(specs[0].supersetGroup == "S" && specs[1].supersetGroup == "S")
    }

    /// Superset rimasto con un solo esercizio copiato: nella scheda non è più un superset.
    @Test func lonelySupersetIsNotCopied() throws {
        let store = try FitnessStore()
        let a = store.exercise("a", .chest)
        let session = store.session(at: Fixtures.now, [(a, FitnessStore.sets(1, FitnessStore.SetSpec(reps: 5)))])
        session.sortedExercises[0].supersetGroup = "S"
        #expect(RoutineCopy.specs(from: session.sortedExercises)[0].supersetGroup == "")
    }

    @Test func noRepsWrittenUsesTheDefaultRange() throws {
        let store = try FitnessStore()
        let a = store.exercise("a", .chest)
        var spec = FitnessStore.SetSpec(); spec.reps = 0
        let session = store.session(at: Fixtures.now, [(a, [spec])])
        let copied = RoutineCopy.specs(from: session.sortedExercises)[0]
        #expect(copied.repsMin == 8 && copied.repsMax == 12)
    }

    @Test func copyAddsADayToTheProgramWithoutScheduling() throws {
        let store = try FitnessStore()
        let bench = store.exercise("panca", .chest)
        let session = store.session(at: Fixtures.now, [(bench, FitnessStore.sets(3, FitnessStore.SetSpec(reps: 8)))])
        session.title = "Petto improvvisato"
        let program = Program(name: "Forza")
        store.context.insert(program)
        let day = Workouts.copyToProgram(session, program: program, context: store.context)
        #expect(program.days.count == 1)
        #expect(day.name == "Petto improvvisato")
        #expect(day.sortedExercises.map(\.exerciseKey) == ["panca"])
        #expect(day.sortedExercises.first?.sets == 3)
        #expect(program.weekPlan.allSatisfy { $0.isEmpty })
    }
}
