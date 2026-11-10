import Foundation

/// Cosa mostra la colonna RIR di una serie. Prima quello che hai fatto (tecnica, cedimento, RIR),
/// poi, sbiadito, quello che prevedeva la scheda.
enum RIRColumnMark: Equatable {
    case technique(IntensityTechnique, planned: Bool)
    case failure(planned: Bool)
    case rir(Int, planned: Bool)
    case empty

    /// "PZ", "Ced.", "2" o "–": cedimento scritto come nella colonna PREC e nel foglio del RIR.
    var text: String {
        switch self {
        case .technique(let t, _): return t.short
        case .failure: return "Ced."
        case .rir(let v, _): return "\(v)"
        case .empty: return "–"
        }
    }
}

extension LoggedSet {
    func rirMark(right: Bool = false) -> RIRColumnMark {
        if technique != .none { return .technique(technique, planned: false) }
        if right ? failureRight : failure { return .failure(planned: false) }
        if let rir = right ? rirRight : rir { return .rir(rir, planned: false) }
        let plannedTechnique = IntensityTechnique(rawValue: targetTechniqueRaw) ?? .none
        if plannedTechnique != .none { return .technique(plannedTechnique, planned: true) }
        if let target = targetRIR { return target < 0 ? .failure(planned: true) : .rir(target, planned: true) }
        return .empty
    }
}
