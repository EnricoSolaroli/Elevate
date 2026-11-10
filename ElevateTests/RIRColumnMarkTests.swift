import Testing
@testable import Elevate

/// Colonna RIR della sessione: prima quello che hai fatto, poi (sbiadito) quello che prevedeva la scheda.
@Suite("Colonna RIR")
@MainActor
struct RIRColumnMarkTests {
    @Test func failureIsWrittenAsCed() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: nil, failure: true))
        #expect(set.rirMark() == .failure(planned: false))
        #expect(set.rirMark().text == "Ced.")
    }

    @Test func partialsAlwaysShowPZ() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: nil))
        set.targetRIR = -1
        set.technique = .partials
        #expect(set.rirMark().text == "PZ")
        // anche se un cedimento fosse rimasto salvato, la tecnica fatta vince
        set.failure = true
        #expect(set.rirMark() == .technique(.partials, planned: false))
    }

    @Test func actualFailureBeatsPlannedTechnique() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: nil, failure: true))
        set.targetTechniqueRaw = IntensityTechnique.partials.rawValue
        #expect(set.rirMark() == .failure(planned: false))
    }

    @Test func plannedValuesWhenNothingDone() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: nil))
        #expect(set.rirMark() == .empty)
        set.targetRIR = -1
        #expect(set.rirMark() == .failure(planned: true))
        set.targetRIR = 2
        #expect(set.rirMark() == .rir(2, planned: true))
        set.targetTechniqueRaw = IntensityTechnique.dropSet.rawValue
        #expect(set.rirMark() == .technique(.dropSet, planned: true))
    }

    @Test func rightSideUsesItsOwnValues() throws {
        let f = try FitnessStore()
        let set = f.loggedSet(0, FitnessStore.SetSpec(rir: 1))
        set.failureRight = true
        #expect(set.rirMark() == .rir(1, planned: false))
        #expect(set.rirMark(right: true) == .failure(planned: false))
    }
}
