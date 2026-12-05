import Foundation
import Testing
import HealthKit
@testable import Elevate

/// Allenamenti registrati solo dall'orologio e completati dopo in Elevate.
@Suite("Allenamento a posteriori")
struct RetroactiveWorkoutTests {
    private func at(_ day: Int, _ hour: Int) -> Date { Fixtures.date(2026, 3, day, hour) }

    @Test func onlyStrengthWorkoutsFromOtherAppsWithoutASession() {
        let fitbit = Fixtures.workout(.traditionalStrengthTraining, at: at(2, 18), minutes: 60, source: "com.fitbit.FitbitMobile")
        let functional = Fixtures.workout(.functionalStrengthTraining, at: at(4, 18), minutes: 45, source: "com.apple.health.watch")
        let run = Fixtures.workout(.running, at: at(3, 18), minutes: 30)
        let fromElevate = Fixtures.workout(.traditionalStrengthTraining, at: at(5, 18), minutes: 60, source: "it.solaroli.elevate")
        let covered = Fixtures.workout(.traditionalStrengthTraining, at: at(6, 18), minutes: 60, source: "com.fitbit.FitbitMobile")
        // una sessione di Elevate che si sovrappone anche solo in parte all'ultimo
        let sessions = [(start: at(6, 18).addingTimeInterval(1800), end: at(6, 20))]
        let result = RetroactiveWorkouts.toComplete([fitbit, functional, run, fromElevate, covered], sessions: sessions)
        #expect(result.map(\.id) == [functional.id, fitbit.id])
    }

    /// Una sessione che finisce esattamente quando l'allenamento comincia non lo copre.
    @Test func touchingSessionDoesNotCover() {
        let w = Fixtures.workout(.traditionalStrengthTraining, at: at(2, 18), minutes: 60, source: "x")
        #expect(RetroactiveWorkouts.toComplete([w], sessions: [(start: at(2, 17), end: at(2, 18))]).count == 1)
    }

    @Test @MainActor func finishKeepsWrittenSetsAndUsesTheWatchEnd() throws {
        let store = try FitnessStore()
        let bench = store.exercise("panca", .chest), fly = store.exercise("croci", .chest)
        let session = Workouts.startRetroactive(at: at(2, 18), day: nil, program: nil, context: store.context)
        Workouts.add(bench, plan: nil, order: 0, sets: 3, to: session)
        Workouts.add(fly, plan: nil, order: 1, sets: 2, to: session)
        let benchSets = session.sortedExercises[0].sortedSets
        benchSets[0].weight = 60; benchSets[0].reps = 8
        benchSets[1].weight = 60; benchSets[1].reps = 7
        // terza serie di panca e croci lasciate vuote
        Workouts.finishRetroactive(session, end: at(2, 19), context: store.context)

        #expect(session.isRetroactive)
        #expect(session.startedAt == at(2, 18))
        #expect(session.endedAt == at(2, 19))
        #expect(session.exercises.count == 1)
        #expect(session.doneSets.count == 2)
        #expect(session.sortedExercises[0].sortedSets.map { $0.reps } == [8, 7])
    }

    @Test @MainActor func finishWithoutEndLastsOneHour() throws {
        let store = try FitnessStore()
        let session = Workouts.startRetroactive(at: at(2, 18), day: nil, program: nil, context: store.context)
        Workouts.finishRetroactive(session, end: nil, context: store.context)
        #expect(session.endedAt == at(2, 19))
    }

    @Test func filledSet() {
        let set = LoggedSet(index: 0)
        #expect(!RetroactiveWorkouts.isFilled(set))
        set.repsRight = 6
        #expect(RetroactiveWorkouts.isFilled(set))
    }
}
