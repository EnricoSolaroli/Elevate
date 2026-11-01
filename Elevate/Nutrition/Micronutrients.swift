import SwiftUI
import HealthKit

/// Vitamine, minerali e colesterolo. Valori salvati per 100 g, in µg o mg come indicato da `unit`.
enum Micro: String, CaseIterable, Identifiable, Codable, Sendable {
    case vitA, vitC, vitD, vitE, vitK, b1, b2, b3, b6, b9, b12
    case calcium, iron, magnesium, potassium, zinc, phosphorus, iodine
    case cholesterol

    var id: String { rawValue }

    enum Group: String, CaseIterable { case vitamin = "Vitamine", mineral = "Minerali", other = "Altro" }

    var group: Group {
        switch self {
        case .vitA, .vitC, .vitD, .vitE, .vitK, .b1, .b2, .b3, .b6, .b9, .b12: return .vitamin
        case .calcium, .iron, .magnesium, .potassium, .zinc, .phosphorus, .iodine: return .mineral
        case .cholesterol: return .other
        }
    }

    var title: String {
        switch self {
        case .vitA: return "Vitamina A"
        case .vitC: return "Vitamina C"
        case .vitD: return "Vitamina D"
        case .vitE: return "Vitamina E"
        case .vitK: return "Vitamina K"
        case .b1: return "Vitamina B1 (tiamina)"
        case .b2: return "Vitamina B2 (riboflavina)"
        case .b3: return "Vitamina B3 (niacina)"
        case .b6: return "Vitamina B6"
        case .b9: return "Vitamina B9 (folati)"
        case .b12: return "Vitamina B12"
        case .calcium: return "Calcio"
        case .iron: return "Ferro"
        case .magnesium: return "Magnesio"
        case .potassium: return "Potassio"
        case .zinc: return "Zinco"
        case .phosphorus: return "Fosforo"
        case .iodine: return "Iodio"
        case .cholesterol: return "Colesterolo"
        }
    }

    /// "µg" o "mg".
    var unit: String {
        switch self {
        case .vitA, .vitD, .vitK, .b9, .b12, .iodine: return "µg"
        default: return "mg"
        }
    }

    /// Valore di riferimento giornaliero (VNR, Reg. UE 1169/2011). Per il colesterolo è un limite.
    var reference: Double {
        switch self {
        case .vitA: return 800
        case .vitC: return 80
        case .vitD: return 5
        case .vitE: return 12
        case .vitK: return 75
        case .b1: return 1.1
        case .b2: return 1.4
        case .b3: return 16
        case .b6: return 1.4
        case .b9: return 200
        case .b12: return 2.5
        case .calcium: return 800
        case .iron: return 14
        case .magnesium: return 375
        case .potassium: return 2000
        case .zinc: return 10
        case .phosphorus: return 700
        case .iodine: return 150
        case .cholesterol: return 300
        }
    }

    /// true = da non superare (colesterolo), false = da raggiungere.
    var isLimit: Bool { self == .cholesterol }

    var hkIdentifier: HKQuantityTypeIdentifier {
        switch self {
        case .vitA: return .dietaryVitaminA
        case .vitC: return .dietaryVitaminC
        case .vitD: return .dietaryVitaminD
        case .vitE: return .dietaryVitaminE
        case .vitK: return .dietaryVitaminK
        case .b1: return .dietaryThiamin
        case .b2: return .dietaryRiboflavin
        case .b3: return .dietaryNiacin
        case .b6: return .dietaryVitaminB6
        case .b9: return .dietaryFolate
        case .b12: return .dietaryVitaminB12
        case .calcium: return .dietaryCalcium
        case .iron: return .dietaryIron
        case .magnesium: return .dietaryMagnesium
        case .potassium: return .dietaryPotassium
        case .zinc: return .dietaryZinc
        case .phosphorus: return .dietaryPhosphorus
        case .iodine: return .dietaryIodine
        case .cholesterol: return .dietaryCholesterol
        }
    }

    var hkUnit: HKUnit { unit == "µg" ? .gramUnit(with: .micro) : .gramUnit(with: .milli) }

    static func from(hk identifier: HKQuantityTypeIdentifier) -> Micro? {
        allCases.first { $0.hkIdentifier == identifier }
    }

    /// Nome del nutriente in Open Food Facts (i valori `_100g` sono in grammi).
    var offKey: String {
        switch self {
        case .vitA: return "vitamin-a"
        case .vitC: return "vitamin-c"
        case .vitD: return "vitamin-d"
        case .vitE: return "vitamin-e"
        case .vitK: return "vitamin-k"
        case .b1: return "vitamin-b1"
        case .b2: return "vitamin-b2"
        case .b3: return "vitamin-pp"
        case .b6: return "vitamin-b6"
        case .b9: return "vitamin-b9"
        case .b12: return "vitamin-b12"
        case .calcium: return "calcium"
        case .iron: return "iron"
        case .magnesium: return "magnesium"
        case .potassium: return "potassium"
        case .zinc: return "zinc"
        case .phosphorus: return "phosphorus"
        case .iodine: return "iodine"
        case .cholesterol: return "cholesterol"
        }
    }

    /// Da grammi (Open Food Facts) all'unità di Elevate.
    func fromGrams(_ g: Double) -> Double { unit == "µg" ? g * 1_000_000 : g * 1000 }

    func format(_ value: Double) -> String {
        if value >= 100 { return "\(Int(value.rounded())) \(unit)" }
        if value >= 10 { return String(format: "%.0f %@", value, unit) }
        return String(format: "%.1f %@", value, unit).replacingOccurrences(of: ".", with: ",")
    }
}

/// Salvataggio dei micronutrienti in SwiftData come testo JSON.
enum MicroCodec {
    static func encode(_ micros: [Micro: Double]) -> String {
        guard !micros.isEmpty else { return "" }
        let dict = Dictionary(uniqueKeysWithValues: micros.map { ($0.key.rawValue, $0.value) })
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func decode(_ text: String) -> [Micro: Double] {
        guard !text.isEmpty, let data = text.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Double] else { return [:] }
        return fromKeys(dict)
    }

    static func fromKeys(_ dict: [String: Double]) -> [Micro: Double] {
        var out: [Micro: Double] = [:]
        for (k, v) in dict { if let m = Micro(rawValue: k) { out[m] = v } }
        return out
    }
}

// MARK: - Tabella micronutrienti

/// Vitamine e minerali con barra rispetto al fabbisogno; segnala quando il dato manca per alcuni alimenti.
struct MicronutrientsPanel: View {
    let totals: Nutrients
    /// Per ogni micronutriente: quanti alimenti del giorno non hanno il dato.
    var missing: [Micro: Int] = [:]
    var foodCount: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Micro.Group.allCases, id: \.self) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.rawValue).font(.headline)
                    ForEach(Micro.allCases.filter { $0.group == group }) { m in
                        row(m)
                    }
                    if group == .mineral {
                        sodiumRow
                    }
                }
                .card()
            }
            Text("Riferimenti: valori nutritivi di riferimento per un adulto (Reg. UE 1169/2011); per il colesterolo, limite indicativo di 300 mg. Molti prodotti confezionati non riportano vitamine e minerali in etichetta: in quel caso il totale è sottostimato.")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func row(_ m: Micro) -> some View {
        let value = totals.micros[m] ?? 0
        let fraction = value / m.reference
        let miss = missing[m] ?? 0
        let color: Color = m.isLimit ? (fraction > 1 ? Color(hex: 0xFF6B6B) : Theme.good)
                                     : (fraction >= 1 ? Theme.good : (fraction >= 0.5 ? Theme.warning : Color(hex: 0x6FA0FF)))
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(m.title).font(.subheadline)
                Spacer()
                Text("\(m.format(value)) / \(m.format(m.reference))")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
            ProgressBar(fraction: min(fraction, 1), color: color)
            if miss > 0 && foodCount > 0 {
                Text("Dato mancante per \(miss) aliment\(miss == 1 ? "o" : "i") su \(foodCount)")
                    .font(.caption2)
                    .foregroundStyle(Theme.warning)
            }
        }
    }

    /// Sodio dal sale (sodio ≈ 40% del sale); limite indicativo 2.000 mg (OMS).
    private var sodiumRow: some View {
        let mg = (totals.salt ?? 0) * 400
        let fraction = mg / 2000
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Sodio").font(.subheadline)
                Spacer()
                Text("\(Int(mg.rounded())) mg / 2000 mg (limite)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }
            ProgressBar(fraction: min(fraction, 1), color: fraction > 1 ? Color(hex: 0xFF6B6B) : Theme.good)
        }
    }
}
