import Testing
@testable import Elevate

/// Colonna PREC della sessione: "80 × 12" e sotto RIR, cedimento o tecnica.
@Suite("Testo della serie precedente")
struct PreviousSetTextTests {
    @Test func withRIR() {
        let t = PreviousSetText(weight: 80, reps: 12, halfRep: false, rir: 1, failure: false)
        #expect(t == PreviousSetText(main: "80 × 12", effort: "RIR 1"))
    }

    @Test func toFailure() {
        let t = PreviousSetText(weight: 80, reps: 10, halfRep: false, rir: nil, failure: true)
        #expect(t == PreviousSetText(main: "80 × 10", effort: "Ced."))
    }

    @Test func withoutRIRHasNoSecondLine() {
        let t = PreviousSetText(weight: 80, reps: 12, halfRep: false, rir: nil, failure: false)
        #expect(t.effort == nil)
        #expect(!t.main.contains("kg"))
    }

    @Test(arguments: [(IntensityTechnique.dropSet, "DS"), (.restPause, "RP"), (.myoReps, "MR"), (.partials, "PZ")])
    func techniqueAbbreviationWinsOverRIR(technique: IntensityTechnique, short: String) {
        let t = PreviousSetText(weight: 60, reps: 8, halfRep: false, rir: 0, failure: true, technique: technique)
        #expect(t == PreviousSetText(main: "60 × 8", effort: short))
    }

    @Test func halfRep() {
        #expect(PreviousSetText(weight: 40, reps: 8, halfRep: true, rir: 2, failure: false).main == "40 × 8½")
        #expect(PreviousSetText(weight: 40, reps: 0, halfRep: true, rir: nil, failure: false).main == "40 × ½")
    }

    @Test func weightsWithDecimals() {
        #expect(PreviousSetText(weight: 102.5, reps: 12, halfRep: false, rir: nil, failure: false).main == "102,5 × 12")
        #expect(PreviousSetText.weightText(41.25) == "41,25")
        #expect(PreviousSetText.weightText(7.5) == "7,5")
        #expect(PreviousSetText.weightText(100) == "100")
        #expect(PreviousSetText.weightText(0) == "0")
    }

    @Test func missingValuesAndBreathReps() {
        #expect(PreviousSetText(weight: nil, reps: 12, halfRep: false, rir: nil, failure: false).main == "– × 12")
        #expect(PreviousSetText(weight: 60, reps: nil, halfRep: false, rir: nil, failure: false).main == "60 × –")
        #expect(PreviousSetText(weight: 60, reps: 8, halfRep: false, breathReps: [1, 0], rir: 0, failure: false)
                == PreviousSetText(main: "60 × 8+1", effort: "RIR 0"))
    }

    @MainActor @Test func unilateralSidesHaveTheirOwnEffort() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: 2, weight: 20, reps: 10))
        set.repsRight = 9
        set.halfRepRight = true
        set.failureRight = true
        #expect(set.previousText() == PreviousSetText(main: "20 × 10", effort: "RIR 2"))
        // il destro senza peso proprio usa quello del sinistro
        #expect(set.previousText(right: true) == PreviousSetText(main: "20 × 9½", effort: "Ced."))
    }
}
