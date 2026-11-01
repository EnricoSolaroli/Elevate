import Foundation
import Testing
@testable import Elevate

/// Test di proprietà di `ScoreEngine`: range, monotonia, casi limite.
/// I valori esatti (caratterizzazione) stanno in un file a parte.

private func factor(_ score: Double, weight: Double) -> ScoreFactor {
    ScoreFactor(name: "f", detail: "", score: score, weight: weight)
}

@Suite("Funzioni di base")
struct BaseFunctionTests {
    @Test(arguments: [-1e9, -500, -0.1, 0, 37.5, 100, 100.1, 1e9])
    func clampStaysInRange(x: Double) {
        #expect((0...100).contains(ScoreEngine.clamp(x)))
    }

    @Test func fromZOfZeroIsFifty() {
        #expect(ScoreEngine.fromZ(0) == 50)
    }

    @Test func fromZIsInRangeAndMonotonic() {
        let zs = stride(from: -10.0, through: 10, by: 0.25).map { $0 }
        let values = zs.map(ScoreEngine.fromZ)
        #expect(values.allSatisfy { (0...100).contains($0) })
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test(arguments: [0, 1, 2])
    func rankIsFiftyWithShortHistory(count: Int) {
        let history = Array(repeating: 60.0, count: count)
        #expect(ScoreEngine.rank(90, in: history, higherIsBetter: true) == 50)
        #expect(ScoreEngine.rank(10, in: history, higherIsBetter: false) == 50)
    }

    @Test(arguments: [[60.0, 60, 60], Fixtures.history(30, mean: 60)])
    func rankIsInRangeAndMonotonic(history: [Double]) {
        let values = stride(from: 0.0, through: 150, by: 0.5).map {
            ScoreEngine.rank($0, in: history, higherIsBetter: true)
        }
        #expect(values.allSatisfy { (0...100).contains($0) })
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test(arguments: [20.0, 55, 60, 62.5, 64, 120])
    func rankDirectionsAreComplementary(value: Double) {
        let history = Fixtures.history(30, mean: 60)
        let up = ScoreEngine.rank(value, in: history, higherIsBetter: true)
        let down = ScoreEngine.rank(value, in: history, higherIsBetter: false)
        #expect(abs(up + down - 100) < 1e-9)
    }

    @Test func weightedIsNilWithoutWeight() {
        #expect(ScoreEngine.weighted([]) == nil)
        #expect(ScoreEngine.weighted([factor(80, weight: 0), factor(20, weight: 0)]) == nil)
    }

    @Test func weightedIsBetweenMinAndMaxFactor() throws {
        let factors = [factor(80, weight: 0.5), factor(20, weight: 0.3), factor(55, weight: 0.2), factor(100, weight: 0)]
        let value = try #require(ScoreEngine.weighted(factors)).value
        #expect(value >= 20 && value <= 100)
    }

    @Test(arguments: [0.0, 42, 100])
    func weightedOfEqualFactorsIsThatValue(score: Double) throws {
        let factors = [factor(score, weight: 0.6), factor(score, weight: 0.1), factor(score, weight: 0.3)]
        let value = try #require(ScoreEngine.weighted(factors)).value
        #expect(abs(value - score) < 1e-9)
    }

    @Test func optimalStrainIsNilWithoutRecovery() {
        #expect(ScoreEngine.optimalStrain(recovery: nil) == nil)
    }

    @Test(arguments: stride(from: 0.0, through: 100, by: 5).map { $0 })
    func optimalStrainIsOrderedAndInRange(recovery: Double) throws {
        let range = try #require(ScoreEngine.optimalStrain(recovery: recovery))
        #expect(range.lowerBound <= range.upperBound)
        #expect((0...100).contains(range.lowerBound) && (0...100).contains(range.upperBound))
    }
}
