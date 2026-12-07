import Testing
@testable import Elevate

/// Lettura dei numeri scritti nei campi decimali (peso delle serie): virgola o punto, testo parziale.
struct DecimalInputTests {
    @Test(arguments: [("22,5", 22.5), ("22.5", 22.5), ("22,", 22.0), ("22", 22.0), (" 7,25 ", 7.25), ("0,5", 0.5), (",5", 0.5)])
    func parsesCommaAndPoint(text: String, expected: Double) {
        #expect(DecimalInput.parse(text) == expected)
    }

    @Test(arguments: ["", " ", ",", ".", "abc", "22,5,1", "1e400"])
    func rejectsTextThatIsNotANumber(text: String) {
        #expect(DecimalInput.parse(text) == nil)
    }

    /// Il testo mostrato per un valore si rilegge uguale: nessun separatore delle migliaia che lo cambi.
    @Test(arguments: [0.5, 22.5, 1000, 1250.75, 0])
    func shownTextReadsBackTheSameValue(value: Double) {
        #expect(DecimalInput.parse(DecimalInput.text(value)) == value)
    }

    @Test func missingValueIsEmptyText() {
        #expect(DecimalInput.text(nil) == "")
    }
}
