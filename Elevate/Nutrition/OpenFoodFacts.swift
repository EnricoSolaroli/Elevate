import Foundation

/// Prodotto letto da Open Food Facts (database aperto e gratuito).
struct OFFProduct: Identifiable, Sendable {
    let code: String
    let name: String
    let brand: String
    let per100: Nutrients
    let servingGrams: Double?
    let servingName: String?
    var id: String { code }
}

enum OFFError: LocalizedError {
    case network
    case rateLimited

    var errorDescription: String? {
        switch self {
        case .network: return "Open Food Facts non risponde. Controlla la connessione e riprova."
        case .rateLimited: return "Troppe ricerche in poco tempo: aspetta un minuto e riprova."
        }
    }
}

/// Client minimo per Open Food Facts.
/// Regole del servizio: User-Agent personalizzato, massimo ~10 ricerche e ~15 prodotti al minuto,
/// niente ricerca "mentre scrivi" (cerchiamo solo quando premi Cerca).
enum OpenFoodFacts {
    static let userAgent = "Elevate-iOS/1.0 (personal app)"
    private static let fields = "code,product_name,product_name_it,generic_name_it,brands,nutriments,serving_quantity,serving_size"

    // MARK: Codice a barre

    static func product(barcode: String) async throws -> OFFProduct? {
        let code = barcode.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=\(fields)") else { return nil }
        let json = try await get(url)
        guard let product = json["product"] as? [String: Any] else { return nil }
        return parse(product, fallbackCode: code)
    }

    // MARK: Ricerca testuale

    static func search(_ text: String) async throws -> [OFFProduct] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        // 1) motore di ricerca nuovo (Search-a-licious)
        if let results = try? await searchModern(query), !results.isEmpty {
            return results
        }
        // 2) ricerca classica, limitata ai prodotti venduti in Italia
        return try await searchLegacy(query)
    }

    private static func searchModern(_ query: String) async throws -> [OFFProduct] {
        var components = URLComponents(string: "https://search.openfoodfacts.org/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "langs", value: "it,en"),
            URLQueryItem(name: "page_size", value: "30"),
            URLQueryItem(name: "fields", value: fields)
        ]
        let json = try await get(components.url!)
        let hits = json["hits"] as? [[String: Any]] ?? []
        return hits.compactMap { parse($0, fallbackCode: nil) }
    }

    private static func searchLegacy(_ query: String) async throws -> [OFFProduct] {
        var components = URLComponents(string: "https://it.openfoodfacts.org/cgi/search.pl")!
        components.queryItems = [
            URLQueryItem(name: "search_terms", value: query),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "page_size", value: "30"),
            URLQueryItem(name: "fields", value: fields)
        ]
        let json = try await get(components.url!)
        let products = json["products"] as? [[String: Any]] ?? []
        return products.compactMap { parse($0, fallbackCode: nil) }
    }

    // MARK: Rete

    private static func get(_ url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(for: request)
        } catch {
            throw OFFError.network
        }
        let (data, response) = result
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 429 || http.statusCode == 503 { throw OFFError.rateLimited }
            if http.statusCode == 404 { return [:] }
            guard (200..<300).contains(http.statusCode) else { throw OFFError.network }
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    // MARK: Lettura dei campi

    private static func parse(_ p: [String: Any], fallbackCode: String?) -> OFFProduct? {
        guard let code = (p["code"] as? String) ?? fallbackCode, !code.isEmpty else { return nil }

        let name = [p["product_name_it"], p["product_name"], p["generic_name_it"]]
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
        guard let name else { return nil }

        let brand: String
        if let s = p["brands"] as? String {
            brand = s.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
        } else if let list = p["brands"] as? [String] {
            brand = list.first ?? ""
        } else {
            brand = ""
        }

        let n = p["nutriments"] as? [String: Any] ?? [:]
        let kcal = number(n["energy-kcal_100g"]) ?? number(n["energy_100g"]).map { $0 / 4.184 }
        guard let kcal else { return nil }

        var micros: [Micro: Double] = [:]
        for m in Micro.allCases {
            if let g = number(n["\(m.offKey)_100g"]) { micros[m] = m.fromGrams(g) }
        }

        let per100 = Nutrients(
            kcal: kcal,
            carbs: number(n["carbohydrates_100g"]) ?? 0,
            protein: number(n["proteins_100g"]) ?? 0,
            fat: number(n["fat_100g"]) ?? 0,
            fiber: number(n["fiber_100g"]),
            sugars: number(n["sugars_100g"]),
            saturatedFat: number(n["saturated-fat_100g"]),
            salt: number(n["salt_100g"]),
            micros: micros
        )

        let servingGrams = number(p["serving_quantity"]).flatMap { $0 > 0 ? $0 : nil }
        let servingName = (p["serving_size"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        return OFFProduct(code: code, name: name, brand: brand, per100: per100,
                          servingGrams: servingGrams, servingName: servingName)
    }

    private static func number(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
}
