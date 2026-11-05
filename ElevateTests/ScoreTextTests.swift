import Foundation
import Testing
@testable import Elevate

/// Testi mostrati accanto ai punteggi: un dato mancante non deve diventare 0.
@Suite("Testi dei punteggi")
struct ScoreTextTests {
    @Test(arguments: ScoreKind.allCases)
    func missingScoreIsWaitingForData(kind: ScoreKind) {
        #expect(kind.ringSubtitle(value: nil, stressLevel: "Basso") == "In attesa dei dati")
    }

    @Test(arguments: [(0.0, "Affaticato"), (33.99, "Affaticato"), (34, "Nella norma"), (66.99, "Nella norma"),
                      (67, "Recuperato"), (100, "Recuperato")])
    func recoveryBands(value: Double, expected: String) {
        #expect(ScoreKind.recovery.ringSubtitle(value: value, stressLevel: nil) == expected)
    }

    @Test func otherKindsWithAValue() {
        #expect(ScoreKind.strain.ringSubtitle(value: 0, stressLevel: nil) == "Sforzo")
        #expect(ScoreKind.sleep.ringSubtitle(value: 80, stressLevel: nil) == "Qualità")
        #expect(ScoreKind.stress.ringSubtitle(value: 30, stressLevel: "Medio") == "Medio")
        #expect(ScoreKind.stress.ringSubtitle(value: 30, stressLevel: nil) == "Stress")
    }
}
