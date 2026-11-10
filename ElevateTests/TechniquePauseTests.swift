import Testing
@testable import Elevate

/// La pausa tra le parti esiste solo per rest-pause e myo-reps: drop set e parziali continuano subito.
@Suite("Pausa delle tecniche di intensità")
struct TechniquePauseTests {
    @Test(arguments: [(IntensityTechnique.restPause, true), (.myoReps, true), (.dropSet, false), (.partials, false), (.none, false)])
    func onlyRestPauseAndMyoRepsHaveAPause(technique: IntensityTechnique, expected: Bool) {
        #expect(technique.hasPause == expected)
    }

    @MainActor @Test(arguments: [IntensityTechnique.dropSet, .partials])
    func savedPauseIsIgnoredWithoutChangingTheData(technique: IntensityTechnique) throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(weight: 60, reps: 8))
        set.technique = technique
        set.extraReps = [4]
        set.dropWeights = [50]
        set.pauseSeconds = 15
        #expect(!set.techniqueSuffix.contains("''"))
        #expect(set.pauseSeconds == 15)
    }

    @MainActor @Test(arguments: [IntensityTechnique.restPause, .myoReps])
    func pauseStillShownWhereItExists(technique: IntensityTechnique) throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(weight: 60, reps: 8))
        set.technique = technique
        set.extraReps = [3]
        set.pauseSeconds = 15
        #expect(set.techniqueSuffix.hasSuffix("(15'')"))
    }
}
