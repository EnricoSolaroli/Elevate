import Foundation

/// Testo della colonna PREC nella sessione: peso × ripetizioni sulla prima riga (senza "kg", l'unità
/// è nell'intestazione della colonna accanto) e sotto, più piccolo, RIR, cedimento o la tecnica.
struct PreviousSetText: Equatable {
    /// "80 × 12", "102,5 × 8½", "60 × 8+1".
    let main: String
    /// "RIR 1", "Ced.", "DS"…; nil se la serie non aveva né RIR né tecnica.
    let effort: String?

    init(main: String, effort: String?) {
        self.main = main
        self.effort = effort
    }

    /// Una serie o un lato: la tecnica vale per tutta la serie e prevale sul RIR (con una tecnica il RIR non c'è).
    init(weight: Double?, reps: Int?, halfRep: Bool, breathReps: [Int] = [],
         rir: Int?, failure: Bool, technique: IntensityTechnique = .none) {
        let w = weight.map(Self.weightText) ?? "–"
        let breath = breathReps.filter { $0 > 0 }.map { "+\($0)" }.joined()
        main = "\(w) × \(formatReps(reps, half: halfRep))\(breath)"
        if technique != .none {
            effort = technique.short
        } else if failure {
            effort = "Ced."
        } else {
            effort = rir.map { "RIR \($0)" }
        }
    }

    /// Peso con la virgola e fino a due decimali (102,5; 41,25), senza unità.
    static func weightText(_ kg: Double) -> String {
        let hundredths = (kg * 100).rounded()
        if hundredths.truncatingRemainder(dividingBy: 100) == 0 { return "\(Int(hundredths / 100))" }
        let digits = hundredths.truncatingRemainder(dividingBy: 10) == 0 ? 1 : 2
        return String(format: "%.\(digits)f", kg).replacingOccurrences(of: ".", with: ",")
    }
}

extension LoggedSet {
    /// Testo PREC di questa serie; negli unilaterali `right` sceglie il lato (il destro senza peso usa quello del sinistro).
    func previousText(right: Bool = false) -> PreviousSetText {
        if right {
            return PreviousSetText(weight: weightRight ?? weight, reps: repsRight, halfRep: halfRepRight,
                                   breathReps: breathReps, rir: rirRight, failure: failureRight, technique: technique)
        }
        return PreviousSetText(weight: weight, reps: reps, halfRep: halfRep, breathReps: breathReps,
                               rir: rir, failure: failure, technique: technique)
    }
}
