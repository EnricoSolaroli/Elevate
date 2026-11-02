import Foundation
import Testing
@testable import Elevate

/// Test di proprietà di TrainingLoad.swift. I modelli SwiftData vivono in un FitnessStore in memoria.

private func isMonotonic(_ values: [Double], increasing: Bool) -> Bool {
    zip(values, values.dropFirst()).allSatisfy { increasing ? $0 <= $1 : $0 >= $1 }
}

@Suite("Fitness: funzioni pure")
@MainActor
struct FitnessPureTests {
    // MARK: LoadState.from(ratio:)

    @Test(arguments: [
        (0.0, LoadState.insufficient), (0.7999, .insufficient), (0.8, .nearPeak), (0.9499, .nearPeak),
        (0.95, .maintenance), (1.0499, .maintenance), (1.05, .productive), (1.2999, .productive),
        (1.3, .fatigued), (1.4999, .fatigued), (1.5, .excessive), (10, .excessive),
    ])
    func loadStateThresholds(ratio: Double, expected: LoadState) {
        #expect(LoadState.from(ratio: ratio) == expected)
    }

    @Test func loadStateNeverGoesBackAsRatioGrows() {
        let order: [LoadState] = [.insufficient, .nearPeak, .maintenance, .productive, .fatigued, .excessive]
        let ranks = stride(from: 0.0, through: 3, by: 0.01).map { order.firstIndex(of: LoadState.from(ratio: $0))! }
        #expect(zip(ranks, ranks.dropFirst()).allSatisfy { $0 <= $1 })
    }

    // MARK: LoggedSet.fatigueWeight

    @Test func failureWeighsMoreThanAnyRIR() throws {
        let store = try FitnessStore()
        let failure = store.loggedSet(0, .init(rir: 3, failure: true)).fatigueWeight
        for rir in [nil, 0, 1, 2, 3, 4, 5] as [Int?] {
            #expect(failure > store.loggedSet(0, .init(rir: rir)).fatigueWeight)
        }
    }

    @Test func lowerRIRNeverWeighsLess() throws {
        let store = try FitnessStore()
        let weights = (0...6).map { store.loggedSet(0, .init(rir: $0)).fatigueWeight }
        #expect(isMonotonic(weights, increasing: false))
        #expect(store.loggedSet(0, .init(rir: nil)).fatigueWeight == store.loggedSet(0, .init(rir: 2)).fatigueWeight)
    }

    @Test func unilateralUsesTheSideClosestToFailure() throws {
        let store = try FitnessStore()
        let row = store.exercise("row", .lats, unilateral: true)
        let session = store.session(at: Fixtures.daysAgo(1), [(row, [.init(rir: 3)])])
        let set = try #require(session.exercises.first?.sets.first)
        let leftOnly = set.fatigueWeight
        set.rirRight = 0
        #expect(set.fatigueWeight > leftOnly)
        #expect(set.fatigueWeight == store.loggedSet(0, .init(rir: 0)).fatigueWeight)
    }

    @Test(arguments: [IntensityTechnique.restPause, .dropSet, .myoReps, .partials])
    func techniqueWeighsAtLeastAsMuchAsFailure(technique: IntensityTechnique) throws {
        let store = try FitnessStore()
        let set = store.loggedSet(0, .init(rir: 4))
        set.technique = technique
        set.extraReps = [3, 2]
        #expect(set.fatigueWeight >= store.loggedSet(0, .init(failure: true)).fatigueWeight)
    }

    // MARK: CardioFocus (minuti per zona già dati)

    @Test func cardioFocusWithoutTrainingMinutes() {
        let focus = CardioFocus(zoneMinutes: [45, 0, 0, 0, 0, 0])
        #expect(focus.trainingMinutes == 0)
        #expect(focus.label == "—")
        #expect(focus.share(focus.reducedAerobic) == 0)
    }

    @Test(arguments: [[0, 10, 20, 5, 3, 1], [30, 0, 0, 0, 0, 40], [0, 1, 0, 0, 0, 0], [5, 12, 9, 30, 25, 2]])
    func cardioFocusSharesAddUpToOne(minutes: [Int]) {
        let f = CardioFocus(zoneMinutes: minutes)
        let shares = [f.reducedAerobic, f.elevatedAerobic, f.anaerobic].map(f.share)
        #expect(shares.allSatisfy { (0...1).contains($0) })
        #expect(abs(shares.reduce(0, +) - 1) < 1e-9)
    }

    @Test func cardioFocusLabels() {
        #expect(CardioFocus(zoneMinutes: [0, 30, 10, 5, 5, 25]).label == "Anaerobico")
        #expect(CardioFocus(zoneMinutes: [0, 10, 10, 20, 20, 5]).label == "Aerobico elevato")
        #expect(CardioFocus(zoneMinutes: [0, 30, 20, 10, 5, 5]).label == "Aerobico ridotto")
    }

    // MARK: BodyPart

    // comportamento attuale, vedi TODO (A): "Corpo intero" non appartiene a nessun gruppo
    @Test(arguments: Muscle.allCases)
    func everyMuscleButFullBodyBelongsToExactlyOneBodyPart(muscle: Muscle) {
        let count = BodyPart.allCases.filter { $0.muscles.contains(muscle) }.count
        #expect(count == (muscle == .fullBody ? 0 : 1))
        #expect((BodyPart.of(muscle) == nil) == (muscle == .fullBody))
    }

    // comportamento attuale, vedi TODO (A): un esercizio "Corpo intero" conta solo i secondari, a 0,5
    @Test func fullBodyExerciseCountsOnlyItsSecondariesAtHalf() throws {
        let store = try FitnessStore()
        let swing = store.exercise("swing", .fullBody, secondary: [.glutes, .hamstrings])
        let session = store.session(at: Fixtures.daysAgo(1), [(swing, FitnessStore.sets(4))])
        let range = RangeOption(kind: .custom, start: Fixtures.date(2026, 3, 1), end: Fixtures.date(2026, 3, 10))
        let sets = MuscleRecoveryEngine.sets(sessions: [session], library: [swing], in: range)
        #expect(sets == [.glutes: 2, .hamstrings: 2])
    }

    @Test func recoveryHoursArePositive() {
        #expect(BodyPart.allCases.allSatisfy { $0.recoveryHours > 0 })
    }
}
