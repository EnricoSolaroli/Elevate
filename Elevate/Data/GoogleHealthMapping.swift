import Foundation

/// Un punto della Google Health API (`dataPoints`): solo i campi che Elevate usa.
struct GoogleHealthPoint: Decodable {
    struct Source: Decodable { let platform: String? }
    struct CivilDate: Decodable { let year: Int, month: Int, day: Int }
    struct Interval: Decodable { let startTime: String, endTime: String }
    struct Stage: Decodable { let startTime: String, endTime: String, type: String }
    struct SleepMetadata: Decodable { let mainSleep: Bool? }
    struct Sleep: Decodable {
        let interval: Interval
        let stages: [Stage]?
        let metadata: SleepMetadata?
    }
    struct DailyHRV: Decodable {
        let date: CivilDate
        /// RMSSD medio della notte, in millisecondi.
        let averageHeartRateVariabilityMilliseconds: Double?
    }
    struct DailyRestingHR: Decodable {
        let date: CivilDate
        let beatsPerMinute: Double?

        private enum CodingKeys: String, CodingKey { case date, beatsPerMinute }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            date = try container.decode(CivilDate.self, forKey: .date)
            // Google manda gli interi a 64 bit come testo ("53"); si accetta anche il numero
            if let text = try? container.decode(String.self, forKey: .beatsPerMinute) {
                beatsPerMinute = Double(text)
            } else {
                beatsPerMinute = try? container.decode(Double.self, forKey: .beatsPerMinute)
            }
        }
    }

    let dataSource: Source?
    let sleep: Sleep?
    let dailyHeartRateVariability: DailyHRV?
    let dailyRestingHeartRate: DailyRestingHR?
}

struct GoogleHealthPage: Decodable {
    let dataPoints: [GoogleHealthPoint]?
    let nextPageToken: String?
}

/// Traduzione delle risposte di Google nei tipi di Elevate: funzioni pure, senza rete.
enum GoogleHealthMapping {
    static let sourceName = "Google Health"

    /// Google restituisce anche i dati che la sua app ha letto da Salute (es. la VFC diurna dell'Apple Watch):
    /// quelli li abbiamo già da Salute e non vanno mescolati con le misure del dispositivo.
    static func isFromHealthKit(_ point: GoogleHealthPoint) -> Bool {
        point.dataSource?.platform == "HEALTH_KIT"
    }

    /// Istante da un testo RFC 3339 in UTC, con o senza frazioni di secondo.
    static func instant(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }

    static func stage(_ type: String) -> SleepStage? {
        switch type {
        case "LIGHT": return .core
        case "DEEP": return .deep
        case "REM": return .rem
        case "AWAKE": return .awake
        // registrazioni senza fasi: sonno generico
        case "ASLEEP": return .unspecified
        default: return nil
        }
    }

    /// Una notte per giorno, con la stessa regola di `HealthService.sleepNights`: il sonno iniziato dopo le 18
    /// conta per il giorno dopo. Tra più sessioni dello stesso giorno vince il sonno principale secondo
    /// Google, poi quella con più sonno. Una sessione senza fasi diventa un solo tratto di sonno generico.
    static func sleepNights(_ points: [GoogleHealthPoint], calendar: Calendar = .current) -> [SleepNight] {
        var best: [Date: (night: SleepNight, main: Bool)] = [:]
        for point in points where !isFromHealthKit(point) {
            guard let sleep = point.sleep,
                  let start = instant(sleep.interval.startTime), let end = instant(sleep.interval.endTime),
                  end > start else { continue }
            var segments = (sleep.stages ?? []).compactMap { s -> SleepSegment? in
                guard let stage = stage(s.type), let a = instant(s.startTime), let b = instant(s.endTime), b > a else { return nil }
                return SleepSegment(start: a, end: b, stage: stage)
            }
            if segments.isEmpty { segments = [SleepSegment(start: start, end: end, stage: .unspecified)] }
            let date = calendar.startOfDay(for: start.addingTimeInterval(6 * 3600))
            let night = SleepNight(date: date, segments: segments, source: sourceName)
            let main = sleep.metadata?.mainSleep ?? false
            if let old = best[date], (old.main && !main) || (old.main == main && old.night.asleep >= night.asleep) { continue }
            best[date] = (night, main)
        }
        return best.values.map(\.night).filter { $0.asleep > 0 }.sorted { $0.date < $1.date }
    }

    /// VFC della notte (RMSSD medio, ms), un valore per giorno di risveglio.
    static func dailyHRV(_ points: [GoogleHealthPoint], calendar: Calendar = .current) -> [DailyValue] {
        daily(points, calendar: calendar) { p in
            p.dailyHeartRateVariability.flatMap { v in v.averageHeartRateVariabilityMilliseconds.map { (v.date, $0) } }
        }
    }

    /// Frequenza a riposo del giorno (bpm).
    static func dailyRestingHR(_ points: [GoogleHealthPoint], calendar: Calendar = .current) -> [DailyValue] {
        daily(points, calendar: calendar) { p in
            p.dailyRestingHeartRate.flatMap { v in v.beatsPerMinute.map { (v.date, $0) } }
        }
    }

    /// Un valore per giorno, in ordine di data: senza i punti arrivati da Salute, e se ne restano più di uno
    /// per lo stesso giorno vale il primo. I valori non positivi si scartano.
    private static func daily(_ points: [GoogleHealthPoint], calendar: Calendar,
                              value: (GoogleHealthPoint) -> (GoogleHealthPoint.CivilDate, Double)?) -> [DailyValue] {
        var byDay: [Date: Double] = [:]
        for point in points where !isFromHealthKit(point) {
            guard let (civil, number) = value(point), number > 0,
                  let day = calendar.date(from: DateComponents(year: civil.year, month: civil.month, day: civil.day)),
                  byDay[day] == nil else { continue }
            byDay[day] = number
        }
        return byDay.map { DailyValue(date: $0.key, value: $0.value) }.sorted { $0.date < $1.date }
    }

    // MARK: Filtri delle richieste

    /// Sessioni di sonno finite da `start` in poi (istante in UTC).
    static func sleepFilter(from start: Date) -> String {
        "sleep.interval.end_time >= \"\(start.formatted(.iso8601))\""
    }

    /// Valori giornalieri da `start` in poi; `type` è il nome con i trattini bassi (es. "daily_resting_heart_rate").
    static func dailyFilter(type: String, from start: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: start)
        return String(format: "%@.date >= \"%04d-%02d-%02d\"", type, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
