import Foundation
import Testing
@testable import Elevate

/// Risposte con la stessa forma di quelle vere della Google Health API (v4), valori inventati.
private enum GoogleJSON {
    static func points(_ json: String) throws -> [GoogleHealthPoint] {
        try JSONDecoder().decode(GoogleHealthPage.self, from: Data(json.utf8)).dataPoints ?? []
    }

    static let fitbit = #"{"recordingMethod": "DERIVED", "device": {"formFactor": "FITNESS_BAND", "displayName": "Fitbit Air"}, "platform": "FITBIT"}"#
    static let healthKit = #"{"recordingMethod": "PASSIVELY_MEASURED", "application": {"packageName": "com.apple.health"}, "platform": "HEALTH_KIT"}"#

    /// Sessione di sonno: orari in UTC come li manda Google.
    static func sleep(start: String, end: String, stages: [(String, String, String)], main: Bool = true) -> String {
        let list = stages.map { #"{"startTime": "\#($0.0)", "startUtcOffset": "3600s", "endTime": "\#($0.1)", "endUtcOffset": "3600s", "type": "\#($0.2)", "createTime": "2026-03-10T07:10:00.172351Z"}"# }
        return #"""
        {"name": "users/1/dataTypes/sleep/dataPoints/9", "dataSource": \#(fitbit),
         "sleep": {"interval": {"startTime": "\#(start)", "startUtcOffset": "3600s", "endTime": "\#(end)", "endUtcOffset": "3600s"},
                   "type": "STAGES", "stages": [\#(list.joined(separator: ","))],
                   "metadata": {"stagesStatus": "SUCCEEDED", "processed": true, "mainSleep": \#(main)},
                   "summary": {"minutesAsleep": "420", "minutesAwake": "20"},
                   "createTime": "2026-03-10T07:10:00.284751Z"}}
        """#
    }
}

@Suite("Traduzione dei dati di Google Health")
struct GoogleHealthMappingTests {
    private let calendar = Fixtures.calendar

    // MARK: sonno

    @Test func nightWithStagesBecomesASleepNight() throws {
        // dalle 23:30 alle 06:30 ora di Roma (UTC+1 a marzo)
        let json = #"{"dataPoints": ["# + GoogleJSON.sleep(start: "2026-03-09T22:30:00Z", end: "2026-03-10T05:30:00Z", stages: [
            ("2026-03-09T22:30:00Z", "2026-03-09T22:40:00Z", "AWAKE"),
            ("2026-03-09T22:40:00Z", "2026-03-10T01:40:00Z", "LIGHT"),
            ("2026-03-10T01:40:00Z", "2026-03-10T03:10:00Z", "DEEP"),
            ("2026-03-10T03:10:00Z", "2026-03-10T05:30:00Z", "REM"),
        ]) + "]}"
        let nights = GoogleHealthMapping.sleepNights(try GoogleJSON.points(json), calendar: calendar)
        let night = try #require(nights.first)
        #expect(nights.count == 1)
        // il sonno iniziato dopo le 18 conta per il giorno dopo
        #expect(night.date == Fixtures.date(2026, 3, 10))
        #expect(night.start == Fixtures.date(2026, 3, 9, 23, 30))
        #expect(night.end == Fixtures.date(2026, 3, 10, 6, 30))
        #expect(night.total(.awake) == 600)
        #expect(night.total(.core) == 3 * 3600)
        #expect(night.total(.deep) == 90 * 60)
        #expect(night.total(.rem) == 140 * 60)
        #expect(night.asleep == 410 * 60)
        #expect(night.source == "Google Health")
    }

    @Test func mainSleepWinsOverALongerNapOfTheSameDay() throws {
        let main = GoogleJSON.sleep(start: "2026-03-09T23:00:00Z", end: "2026-03-10T02:00:00Z",
                                    stages: [("2026-03-09T23:00:00Z", "2026-03-10T02:00:00Z", "LIGHT")])
        let nap = GoogleJSON.sleep(start: "2026-03-10T12:00:00Z", end: "2026-03-10T16:00:00Z",
                                   stages: [("2026-03-10T12:00:00Z", "2026-03-10T16:00:00Z", "LIGHT")], main: false)
        let nights = GoogleHealthMapping.sleepNights(try GoogleJSON.points(#"{"dataPoints": [\#(nap), \#(main)]}"#), calendar: calendar)
        #expect(nights.count == 1)
        let night = try #require(nights.first)
        #expect(night.asleep == 3 * 3600)
    }

    @Test func sessionWithoutStagesIsGenericSleep() throws {
        let json = #"{"dataPoints": ["# + GoogleJSON.sleep(start: "2026-03-09T23:00:00Z", end: "2026-03-10T05:00:00Z", stages: []) + "]}"
        let night = try #require(GoogleHealthMapping.sleepNights(try GoogleJSON.points(json), calendar: calendar).first)
        #expect(night.segments.count == 1)
        #expect(night.total(.unspecified) == 6 * 3600)
    }

    @Test func unknownStagesAndBrokenIntervalsAreSkipped() throws {
        let odd = GoogleJSON.sleep(start: "2026-03-09T23:00:00Z", end: "2026-03-10T05:00:00Z", stages: [
            ("2026-03-09T23:00:00Z", "2026-03-10T04:00:00Z", "LIGHT"),
            ("2026-03-10T04:00:00Z", "2026-03-10T05:00:00Z", "QUALCOSA_DI_NUOVO"),
        ])
        let backwards = GoogleJSON.sleep(start: "2026-03-11T05:00:00Z", end: "2026-03-10T23:00:00Z", stages: [])
        let nights = GoogleHealthMapping.sleepNights(try GoogleJSON.points(#"{"dataPoints": [\#(odd), \#(backwards)]}"#), calendar: calendar)
        #expect(nights.count == 1)
        #expect(nights.first?.segments.count == 1)
    }

    @Test func emptyOrMissingListGivesNoNights() throws {
        #expect(GoogleHealthMapping.sleepNights(try GoogleJSON.points("{}"), calendar: calendar).isEmpty)
        #expect(GoogleHealthMapping.sleepNights(try GoogleJSON.points(#"{"dataPoints": [], "nextPageToken": ""}"#), calendar: calendar).isEmpty)
    }

    // MARK: valori giornalieri

    @Test func dailyHRVKeepsOnlyTheDeviceValue() throws {
        // lo stesso giorno arriva due volte: dal Fitbit (notte) e da Salute (Apple Watch, di giorno)
        let json = #"""
        {"dataPoints": [
          {"dataSource": \#(GoogleJSON.healthKit), "dailyHeartRateVariability": {"date": {"year": 2026, "month": 3, "day": 10}, "averageHeartRateVariabilityMilliseconds": 31.5, "deepSleepRootMeanSquareOfSuccessiveDifferencesMilliseconds": 0}},
          {"dataSource": \#(GoogleJSON.fitbit), "dailyHeartRateVariability": {"date": {"year": 2026, "month": 3, "day": 10}, "averageHeartRateVariabilityMilliseconds": 58.2, "nonRemHeartRateBeatsPerMinute": "47", "entropy": 2.9, "deepSleepRootMeanSquareOfSuccessiveDifferencesMilliseconds": 51.0}},
          {"dataSource": \#(GoogleJSON.fitbit), "dailyHeartRateVariability": {"date": {"year": 2026, "month": 3, "day": 9}, "averageHeartRateVariabilityMilliseconds": 61.0}},
          {"dataSource": \#(GoogleJSON.healthKit), "dailyHeartRateVariability": {"date": {"year": 2026, "month": 3, "day": 8}, "averageHeartRateVariabilityMilliseconds": 40.0}},
          {"dataSource": \#(GoogleJSON.fitbit), "dailyHeartRateVariability": {"date": {"year": 2026, "month": 3, "day": 7}}}
        ]}
        """#
        let values = GoogleHealthMapping.dailyHRV(try GoogleJSON.points(json), calendar: calendar)
        // in ordine di data; l'8 c'è solo da Salute e il 7 non ha il valore: restano fuori
        #expect(values == [DailyValue(date: Fixtures.date(2026, 3, 9), value: 61.0),
                           DailyValue(date: Fixtures.date(2026, 3, 10), value: 58.2)])
    }

    @Test func restingHeartRateArrivesAsText() throws {
        let json = #"""
        {"dataPoints": [
          {"dataSource": \#(GoogleJSON.fitbit), "dailyRestingHeartRate": {"date": {"year": 2026, "month": 3, "day": 10}, "beatsPerMinute": "53", "dailyRestingHeartRateMetadata": {"calculationMethod": "WITH_SLEEP"}}},
          {"dataSource": \#(GoogleJSON.fitbit), "dailyRestingHeartRate": {"date": {"year": 2026, "month": 3, "day": 9}, "beatsPerMinute": 51}},
          {"dataSource": \#(GoogleJSON.healthKit), "dailyRestingHeartRate": {"date": {"year": 2026, "month": 3, "day": 10}, "beatsPerMinute": "60"}},
          {"dataSource": \#(GoogleJSON.fitbit), "dailyRestingHeartRate": {"date": {"year": 2026, "month": 3, "day": 8}, "beatsPerMinute": "0"}}
        ]}
        """#
        let values = GoogleHealthMapping.dailyRestingHR(try GoogleJSON.points(json), calendar: calendar)
        #expect(values == [DailyValue(date: Fixtures.date(2026, 3, 9), value: 51),
                           DailyValue(date: Fixtures.date(2026, 3, 10), value: 53)])
    }

    // MARK: istanti e filtri

    @Test func instantsWithAndWithoutFractions() {
        #expect(GoogleHealthMapping.instant("2026-03-10T05:30:00Z") == Fixtures.date(2026, 3, 10, 6, 30))
        #expect(GoogleHealthMapping.instant("2026-03-10T05:30:00.172351Z") != nil)
        #expect(GoogleHealthMapping.instant("ieri") == nil)
    }

    @Test func filtersUseTheNamesTheAPIAccepts() {
        #expect(GoogleHealthMapping.sleepFilter(from: Fixtures.date(2026, 3, 1))
                == #"sleep.interval.end_time >= "2026-02-28T23:00:00Z""#)
        #expect(GoogleHealthMapping.dailyFilter(type: "daily_heart_rate_variability", from: Fixtures.date(2026, 3, 1, 15), calendar: calendar)
                == #"daily_heart_rate_variability.date >= "2026-03-01""#)
    }

    // MARK: pagine

    @Test func clientFollowsPagesAndSendsTheToken() async throws {
        let point = #"{"dataSource": \#(GoogleJSON.fitbit), "dailyRestingHeartRate": {"date": {"year": 2026, "month": 3, "day": 10}, "beatsPerMinute": "53"}}"#
        var requests: [URLRequest] = []
        let all = try await GoogleHealthClient.points(type: "daily-resting-heart-rate", filter: "f", pageSize: 2,
                                                      token: { "TOKEN" }, fetch: { request in
            requests.append(request)
            let first = request.url?.query?.contains("pageToken") == false
            return (Data(#"{"dataPoints": [\#(point)], "nextPageToken": "\#(first ? "AVANTI" : "")"}"#.utf8), 200)
        })
        #expect(all.count == 2)
        #expect(requests.count == 2)
        #expect(requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer TOKEN")
        #expect(requests[0].url?.absoluteString.hasPrefix("https://health.googleapis.com/v4/users/me/dataTypes/daily-resting-heart-rate/dataPoints?") == true)
        #expect(requests[1].url?.query?.contains("pageToken=AVANTI") == true)
    }

    @Test func clientReportsHTTPErrors() async {
        await #expect(throws: GoogleHealthAuth.Failure.http(429, "piano")) {
            _ = try await GoogleHealthClient.points(type: "sleep", filter: "f", pageSize: 25, token: { "T" },
                                                    fetch: { _ in (Data("piano".utf8), 429) })
        }
    }
}
