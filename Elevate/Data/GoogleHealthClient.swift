import Foundation

/// Letture dalla Google Health API (v4). La traduzione nei tipi di Elevate è in `GoogleHealthMapping`.
enum GoogleHealthClient {
    static let base = "https://health.googleapis.com/v4/users/me/dataTypes/"
    /// Risposta di una richiesta: corpo e codice HTTP (sostituibile nei test).
    typealias Fetch = (URLRequest) async throws -> (Data, Int)

    static func live(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Tutti i punti di un tipo che passano il filtro, seguendo le pagine (al massimo `maxPages`).
    static func points(type: String, filter: String, pageSize: Int, maxPages: Int = 40,
                       token: () async throws -> String = GoogleHealthAuth.accessToken,
                       fetch: Fetch = live) async throws -> [GoogleHealthPoint] {
        var all: [GoogleHealthPoint] = []
        var pageToken: String?
        for _ in 0..<maxPages {
            var components = URLComponents(string: base + type + "/dataPoints")!
            components.queryItems = [URLQueryItem(name: "filter", value: filter),
                                     URLQueryItem(name: "pageSize", value: String(pageSize))]
            if let pageToken { components.queryItems?.append(URLQueryItem(name: "pageToken", value: pageToken)) }
            var request = URLRequest(url: components.url!)
            request.setValue("Bearer " + (try await token()), forHTTPHeaderField: "Authorization")
            let (data, status) = try await fetch(request)
            guard status == 200 else {
                throw GoogleHealthAuth.Failure.http(status, String(decoding: data.prefix(300), as: UTF8.self))
            }
            let page = try JSONDecoder().decode(GoogleHealthPage.self, from: data)
            all += page.dataPoints ?? []
            guard let next = page.nextPageToken, !next.isEmpty else { break }
            pageToken = next
        }
        return all
    }

    private static func start(days: Int, now: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) ?? now
    }

    /// Notti degli ultimi `days` giorni (Google dà al massimo 25 sessioni di sonno per pagina).
    static func sleepNights(days: Int, now: Date = .now, calendar: Calendar = .current) async throws -> [SleepNight] {
        let from = start(days: days, now: now, calendar: calendar).addingTimeInterval(-6 * 3600)
        let points = try await points(type: "sleep", filter: GoogleHealthMapping.sleepFilter(from: from), pageSize: 25)
        return GoogleHealthMapping.sleepNights(points, calendar: calendar)
    }

    /// VFC notturna (RMSSD medio, ms) degli ultimi `days` giorni.
    static func dailyHRV(days: Int, now: Date = .now, calendar: Calendar = .current) async throws -> [DailyValue] {
        let filter = GoogleHealthMapping.dailyFilter(type: "daily_heart_rate_variability",
                                                     from: start(days: days, now: now, calendar: calendar), calendar: calendar)
        return GoogleHealthMapping.dailyHRV(try await points(type: "daily-heart-rate-variability", filter: filter, pageSize: 1000),
                                            calendar: calendar)
    }

    /// Frequenza a riposo (bpm) degli ultimi `days` giorni.
    static func dailyRestingHR(days: Int, now: Date = .now, calendar: Calendar = .current) async throws -> [DailyValue] {
        let filter = GoogleHealthMapping.dailyFilter(type: "daily_resting_heart_rate",
                                                     from: start(days: days, now: now, calendar: calendar), calendar: calendar)
        return GoogleHealthMapping.dailyRestingHR(try await points(type: "daily-resting-heart-rate", filter: filter, pageSize: 1000),
                                                  calendar: calendar)
    }
}
