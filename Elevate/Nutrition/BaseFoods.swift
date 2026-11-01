import Foundation
import SwiftData

/// Alimento "base" senza codice a barre (frutta, verdura, pasta, carne…).
/// Valori per 100 g dalla tabella Ciqual 2025 (ANSES, Licence Ouverte / Etalab 2.0),
/// nomi italiani e porzioni tipiche aggiunti a mano.
struct BaseFood: Decodable, Identifiable {
    let id: String
    let name: String
    let category: String
    let kcal: Double
    let carbs: Double
    let protein: Double
    let fat: Double
    let fiber: Double?
    let sugars: Double?
    let saturatedFat: Double?
    let salt: Double?
    let servingGrams: Double?
    let servingName: String?
    /// Vitamine e minerali Ciqual per 100 g (chiavi di `Micro`).
    let micros: [String: Double]?

    var per100: Nutrients {
        Nutrients(kcal: kcal, carbs: carbs, protein: protein, fat: fat,
                  fiber: fiber, sugars: sugars, saturatedFat: saturatedFat, salt: salt,
                  micros: MicroCodec.fromKeys(micros ?? [:]))
    }
}

enum BaseFoodDatabase {
    static let all: [BaseFood] = {
        guard let url = Bundle.main.url(forResource: "BaseFoods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let foods = try? JSONDecoder().decode([BaseFood].self, from: data) else { return [] }
        return foods
    }()

    /// Categorie nell'ordine del file.
    static let categories: [String] = {
        var seen = Set<String>()
        return all.map(\.category).filter { seen.insert($0).inserted }
    }()

    static func foods(in category: String) -> [BaseFood] {
        all.filter { $0.category == category }
    }

    /// Ricerca istantanea: tutte le parole devono comparire nel nome (accenti ignorati).
    static func search(_ text: String) -> [BaseFood] {
        let words = normalize(text).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return all.filter { food in
            let name = normalize(food.name + " " + food.category)
            return words.allSatisfy { name.contains($0) }
        }
        .sorted { a, b in
            // prima quelli il cui nome inizia con la prima parola
            let aStarts = normalize(a.name).hasPrefix(words[0])
            let bStarts = normalize(b.name).hasPrefix(words[0])
            if aStarts != bStarts { return aStarts }
            return a.name < b.name
        }
    }

    static func normalize(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT"))
            .replacingOccurrences(of: "'", with: " ")
    }
}

extension Diary {
    /// Trova o crea nel catalogo personale l'alimento base.
    static func upsert(_ base: BaseFood, context: ModelContext) -> Food {
        let key = base.id
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.key == key })
        if let existing = try? context.fetch(descriptor).first {
            // alimenti aggiunti prima dei micronutrienti: completali
            if existing.microsJSON.isEmpty, let m = base.micros, !m.isEmpty {
                existing.microsJSON = MicroCodec.encode(MicroCodec.fromKeys(m))
            }
            return existing
        }
        let food = Food(key: key, name: base.name, brand: "", barcode: nil, per100: base.per100,
                        servingGrams: base.servingGrams, servingName: base.servingName)
        context.insert(food)
        try? context.save()
        return food
    }
}
