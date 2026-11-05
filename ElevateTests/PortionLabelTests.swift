import Testing
@testable import Elevate

/// Etichetta della quantità ("1 vasetto (125 g)") sotto il nome dell'alimento.
@Suite("Etichetta della porzione")
struct PortionLabelTests {
    @Test func nameWithItsOwnNumberIsNotRepeated() {
        #expect(portionLabel(grams: 180, servingGrams: 180, servingName: "1 mela media") == "1 mela media (180 g)")
        #expect(portionLabel(grams: 150, servingGrams: 150, servingName: "1/2 avocado") == "1/2 avocado (150 g)")
        #expect(portionLabel(grams: 30, servingGrams: 30, servingName: "30 g") == "30 g")
    }

    @Test func severalServingsKeepTheCount() {
        #expect(portionLabel(grams: 360, servingGrams: 180, servingName: "1 mela media") == "2 × 1 mela media (360 g)")
        #expect(portionLabel(grams: 250, servingGrams: 125, servingName: "vasetto") == "2 × vasetto (250 g)")
    }

    @Test func nameWithoutNumberGetsOne() {
        #expect(portionLabel(grams: 125, servingGrams: 125, servingName: "vasetto") == "1 vasetto (125 g)")
        #expect(portionLabel(grams: 40, servingGrams: 40, servingName: nil) == "1 porzione (40 g)")
    }

    @Test func gramsWhenNotAWholeNumberOfServings() {
        #expect(portionLabel(grams: 100, servingGrams: 180, servingName: "1 mela media") == "100 g")
        #expect(portionLabel(grams: 12.5, servingGrams: nil, servingName: nil) == "12.5 g")
    }
}
