import Foundation
import Testing
@testable import Elevate

/// Test di caratterizzazione: fotografano i valori che il codice attuale produce in situazioni fisse.
/// I valori attesi sono stati ricavati ESEGUENDO i test (prima un valore impossibile, poi quello letto
/// dal fallimento), non calcolati a mano. Se uno di questi test fallisce, il comportamento è cambiato:
/// va capito se è voluto prima di aggiornare il numero.

private func close(_ a: Double?, _ b: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) < 1e-9
}

@Suite("Valori esatti")
struct CharacterizationTests {
    let today = Fixtures.calendar.startOfDay(for: Fixtures.now)
    let base: TimeInterval = 450 * 60

    /// 14 notti da 7 h 30' (una da 6 h, 3 giorni fa), poi una da 7 h con battiti: 70 bpm di giorno, 52 di notte.
    @Test func typicalNight() throws {
        let threeDaysAgo = Fixtures.calendar.date(byAdding: .day, value: -3, to: today)!
        let history = Fixtures.nightHistory(count: 14, before: today).map {
            $0.date == threeDaysAgo ? Fixtures.typicalNight(wakeDay: threeDaysAgo, asleepMinutes: 360) : $0
        }
        let night = Fixtures.typicalNight(wakeDay: today, asleepMinutes: 420)
        let dayHR = Fixtures.constantHR(70, count: 60, step: 5, from: night.start.addingTimeInterval(-6 * 3600))
        let nightHR = Fixtures.constantHR(52, count: 80, step: 5, from: night.start)

        let debt = ScoreEngine.sleepDebt(base: base, history: history, before: today, calendar: Fixtures.calendar)
        let need = ScoreEngine.sleepNeed(base: base, history: history, before: today, strainYesterday: 75, calendar: Fixtures.calendar)
        let score = try #require(ScoreEngine.sleep(night: night, history: history, need: need, heartRate: dayHR + nightHR,
                                                   now: Fixtures.now, calendar: Fixtures.calendar))
        #expect(debt == 5400)                       // 1 h 30' di debito
        #expect(need == 29025)                      // 8 h 03' 45"
        #expect(close(score.value, 75.9111485569888))
        #expect(score.factors.map(\.name) == ["Durata", "Sonno profondo", "Sonno REM", "Efficienza",
                                               "Calo della frequenza cardiaca", "Regolarità"])
    }

    @Test func typicalRecovery() throws {
        let score = try #require(ScoreEngine.recovery(
            hrv: 62, hrvHistory: Fixtures.history(30, mean: 55, spread: 8),
            restingHR: 50, rhrHistory: Fixtures.history(30, mean: 52, spread: 3),
            respiratory: 14.5, respHistory: Fixtures.history(30, mean: 15, spread: 1),
            temperature: 36.7, tempHistory: Fixtures.history(30, mean: 36.4, spread: 0.2),
            sleep: Score(value: 85, factors: [])))
        #expect(close(score.value, 76.1656863567237))
        let expected = [78.01646689263413, 75.98873668010219, 67.86655251007664, 47.50000000000066, 91.0]
        #expect(score.factors.count == expected.count)
        #expect(zip(score.factors.map(\.score), expected).allSatisfy { close($0, $1) })
        #expect(ScoreEngine.optimalStrain(recovery: score.value) == 35...67)
    }

    /// Giornata a gradini: riposo, camminata, corsa, ripetute, defaticamento (un punto al minuto).
    @Test func steppedDayStrain() throws {
        let hr = Fixtures.steppedHR([(58, 300), (95, 60), (140, 40), (165, 25), (182, 10), (110, 20), (65, 300)])
        let zones = ScoreEngine.zoneMinutes(heartRate: hr, restingHR: 55, maxHR: 185)
        let score = try #require(ScoreEngine.strain(heartRate: hr, restingHR: 55, maxHR: 185, activeEnergy: 650))
        #expect(zones == [0, 40, 0, 25, 10])
        #expect(close(score.value, 70.98914164363448))
        #expect(score.note == "Carico 371 punti · frequenza a riposo 55 bpm, massima stimata 185 bpm.")
    }

    /// Notte a 50 bpm, mattina tranquilla, riunione a 85, pomeriggio a 72; HRV sotto il solito.
    @Test func typicalStress() throws {
        let night = Fixtures.night(bedtime: Fixtures.date(2026, 3, 9, 23), [(.core, 120), (.deep, 90), (.rem, 90), (.core, 120)])
        let hr = Fixtures.steppedHR([(50, 84), (64, 24), (85, 12), (72, 30)], step: 5, from: night.start)
        let result = try #require(ScoreEngine.stress(heartRate: hr, restingHR: 52, hrvToday: 45,
                                                     hrvHistory: Fixtures.history(30, mean: 55, spread: 8),
                                                     workouts: [], night: night))
        #expect(close(result.mean, 24.33731468531471))
        #expect(close(result.latest, 36.8006993006993))
        #expect(close(result.awake, 36.25944055944058))
        #expect(close(result.sleeping, 14.969930069930093))
        #expect(result.minutes.low == 420)
        #expect(result.minutes.moderate == 330)
        #expect(result.minutes.high == 0)
        #expect(result.level == "Medio")      // comportamento attuale, vedi TODO ("moderato" nella spiegazione)
    }

    @Test func typicalEnergy() {
        let energy = ScoreEngine.energy(recovery: 72, sleep: 81, strain: 35,
                                        wakeTime: Fixtures.now.addingTimeInterval(-6 * 3600), now: Fixtures.now)
        #expect(close(energy, 43.05))
    }
}
