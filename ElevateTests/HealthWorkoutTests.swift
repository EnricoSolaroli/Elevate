import Foundation
import Testing
@testable import Elevate

/// La parte testabile della traduzione da HealthKit (`HealthWorkout.init(_: HKWorkout)` richiede un HKWorkout vero).
@Suite("Allenamenti di Salute")
struct HealthWorkoutTests {
    private let warmupKey = HealthService.warmupMinutesKey
    private let playedKey = HealthService.playedMinutesKey

    @Test func manualGameReadsBothKeys() {
        let game = HealthWorkout.manualGame(from: [warmupKey: NSNumber(value: 15.0), playedKey: NSNumber(value: 32.5)])
        #expect(game.warmup == 15)
        #expect(game.played == 32.5)
    }

    @Test func manualGameWithOneKeyOrNone() {
        let onlyWarmup = HealthWorkout.manualGame(from: [warmupKey: 15.0])
        #expect(onlyWarmup.warmup == 15)
        #expect(onlyWarmup.played == nil)
        let none = HealthWorkout.manualGame(from: nil)
        #expect(none.warmup == nil && none.played == nil)
        let other = HealthWorkout.manualGame(from: ["HKIndoorWorkout": NSNumber(value: true)])
        #expect(other.warmup == nil && other.played == nil)
    }

    /// Un Int di Swift non passa `as? Double`, un NSNumber sì: Salute restituisce sempre NSNumber,
    /// quindi in pratica conta solo il secondo caso.
    @Test func manualGameNumberTypes() {
        #expect(HealthWorkout.manualGame(from: [warmupKey: 15]).warmup == nil)
        #expect(HealthWorkout.manualGame(from: [warmupKey: NSNumber(value: 15)]).warmup == 15)
        #expect(HealthWorkout.manualGame(from: [warmupKey: "15"]).warmup == nil)
    }

    @Test(arguments: [
        ("it.solaroli.elevate", true, true),
        ("it.solaroli.elevate.watchkitapp", true, false),
        ("com.apple.health.5C3A", false, false),
        ("", false, false),
    ])
    func sourceRules(bundle: String, fromElevate: Bool, savedByThisApp: Bool) {
        let w = Fixtures.workout(at: Fixtures.now, minutes: 30, source: bundle)
        #expect(w.isFromElevate == fromElevate)
        #expect(w.isSavedByThisApp == savedByThisApp)
    }
}
