import Foundation
import HealthKit
import SwiftUI
import os

/// Punteggi di un giorno, con i dati da cui derivano.
struct DayScores: Identifiable {
    let date: Date
    var sleep: Score?
    var recovery: Score?
    var strain: Score?
    var stress: ScoreEngine.StressResult?
    var night: SleepNight?
    var sleepNeed: TimeInterval
    var sleepDebt: TimeInterval
    var hrv: Double?
    var restingHR: Double?
    var respiratory: Double?
    var temperature: Double?
    var activeEnergy: Double?
    var steps: Double?
    var workouts: [HealthWorkout] = []
    var heartRate: [IntradayPoint] = []
    var id: Date { date }

    /// true = misurata nel sonno di questa notte; false = valore giornaliero di Salute.
    var hrvFromNight = false
    var rhrFromNight = false

    /// Cosa manca per calcolare sonno e recupero (per spiegarlo invece di mostrare solo "—").
    var missingInputs: [String] {
        var list: [String] = []
        if night == nil { list.append("sonno di stanotte") }
        if hrv == nil { list.append("HRV") }
        if restingHR == nil { list.append("FC a riposo") }
        return list
    }

    var exerciseMinutes: Int { Int(workouts.reduce(0) { $0 + $1.duration } / 60) }
    var daytimeHR: Double? {
        let pts = night.map { n in heartRate.filter { $0.date >= n.end } } ?? heartRate
        return pts.map(\.avg).mean
    }
}

/// Calcola e tiene in memoria i punteggi degli ultimi mesi (per Home, calendari e trend).
@MainActor
@Observable
final class ScoreHistory {
    static let shared = ScoreHistory()

    /// Da dove legge i dati di Salute. Non è una vista, quindi niente Environment:
    /// la dipendenza arriva dall'init (constructor injection). Il default è il servizio vero.
    private let health: any HealthDataSource

    init(health: any HealthDataSource = HealthService.shared) {
        self.health = health
    }

    private(set) var days: [DayScores] = []
    private(set) var loading = false
    private(set) var lastLoad: Date?
    var age: Int?

    // DIAGNOSI TEMPORANEA (bug 3, stress dei giorni passati): esito di ogni query dell'ultimo caricamento.
    // Si legge in Impostazioni → "Diagnosi dello storico" o in Console.app (sottosistema it.solaroli.elevate).
    private(set) var diagnostics: [String] = []
    private static let log = Logger(subsystem: "it.solaroli.elevate", category: "ScoreHistory")

    var today: DayScores? { days.last.flatMap { Calendar.current.isDateInToday($0.date) ? $0 : nil } }

    func day(_ date: Date) -> DayScores? {
        let d = Calendar.current.startOfDay(for: date)
        return days.first { $0.date == d }
    }

    func values(_ keyPath: KeyPath<DayScores, Score?>) -> [DailyValue] {
        days.compactMap { d in d[keyPath: keyPath].map { DailyValue(date: d.date, value: $0.value) } }
    }

    /// Giorni di storico calcolati (circa un anno).
    nonisolated static let historyDays = 370

    /// Ricarica se sono passati più di `minutes` minuti dall'ultima volta.
    func refresh(days n: Int = ScoreHistory.historyDays, ifOlderThan minutes: Double = 3) async {
        // se oggi mancano sonno o recupero, ricontrolla prima (Google Health può averli scritti nel frattempo)
        let incomplete = today.map { $0.sleep == nil || $0.recovery == nil } ?? true
        let limit = incomplete ? 1.0 : minutes
        if let last = lastLoad, Date.now.timeIntervalSince(last) < limit * 60, !days.isEmpty { return }
        await load(days: n)
    }

    /// Legge i dati da Salute e calcola i punteggi in background: l'app resta utilizzabile.
    func load(days n: Int = ScoreHistory.historyDays) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let s = health
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let extra = n + 31
        age = s.age()
        let age = self.age
        let base = TimeInterval(AppSettings.sleepNeedHours.value * 3600)

        async let nightsQ = s.sleepNights(days: extra)
        async let hrvQ = s.daily(.hrv, days: extra)
        async let rhrQ = s.daily(.restingHR, days: extra)
        async let respQ = s.daily(.respiratoryRate, days: extra)
        async let tempQ = s.temperature(days: extra)
        async let energyQ = s.daily(.activeEnergy, days: n)
        async let stepsQ = s.daily(.steps, days: n)
        async let workoutsQ = s.workouts(days: n)
        let hrStart = cal.date(byAdding: .day, value: -(n - 1), to: today)!.addingTimeInterval(-8 * 3600)
        async let hrQ = s.heartRate(from: hrStart, to: .now, minutes: 10)
        async let hrTodayQ = s.intradayHeartRate(on: .now, minutes: 1)
        async let hrvRawQ = s.hrvSamples(from: cal.date(byAdding: .day, value: -extra, to: today) ?? today, to: .now)

        // DIAGNOSI TEMPORANEA: come prima (un errore diventa []), ma ogni esito viene annotato.
        var notes: [String] = []
        let started = Date.now
        func note<T>(_ name: String, _ value: T?, count: (T) -> Int, error: Error?) -> T? {
            let seconds = String(format: "%.1f s", Date.now.timeIntervalSince(started))
            let line: String
            if let error {
                let code = (error as? HKError).map { " (HKError \($0.code.rawValue))" } ?? ""
                line = "\(name): ERRORE\(code) \(error.localizedDescription) · \(seconds)"
                Self.log.error("\(line, privacy: .public)")
            } else {
                line = "\(name): \(value.map(count) ?? 0) · \(seconds)"
                Self.log.info("\(line, privacy: .public)")
            }
            notes.append(line)
            return value
        }
        var nights: [SleepNight]?, hrv: [DailyValue]?, rhr: [DailyValue]?, resp: [DailyValue]?
        var temp: (Metric, [DailyValue])?, energy: [DailyValue]?, steps: [DailyValue]?, workouts: [HealthWorkout]?
        var hr: [IntradayPoint]?, hrToday: [IntradayPoint]?
        do { nights = note("notti", try await nightsQ, count: \.count, error: nil) } catch { _ = note("notti", nights, count: \.count, error: error) }
        do { hrv = note("VFC", try await hrvQ, count: \.count, error: nil) } catch { _ = note("VFC", hrv, count: \.count, error: error) }
        do { rhr = note("FC a riposo", try await rhrQ, count: \.count, error: nil) } catch { _ = note("FC a riposo", rhr, count: \.count, error: error) }
        do { resp = note("respiro", try await respQ, count: \.count, error: nil) } catch { _ = note("respiro", resp, count: \.count, error: error) }
        do { temp = note("temperatura", try await tempQ, count: \.1.count, error: nil) } catch { _ = note("temperatura", temp, count: \.1.count, error: error) }
        do { energy = note("energia", try await energyQ, count: \.count, error: nil) } catch { _ = note("energia", energy, count: \.count, error: error) }
        do { steps = note("passi", try await stepsQ, count: \.count, error: nil) } catch { _ = note("passi", steps, count: \.count, error: error) }
        do { workouts = note("allenamenti", try await workoutsQ, count: \.count, error: nil) } catch { _ = note("allenamenti", workouts, count: \.count, error: error) }
        do { hr = note("battito \(n) giorni a 10 min", try await hrQ, count: \.count, error: nil) } catch { _ = note("battito \(n) giorni a 10 min", hr, count: \.count, error: error) }
        do { hrToday = note("battito di oggi", try await hrTodayQ, count: \.count, error: nil) } catch { _ = note("battito di oggi", hrToday, count: \.count, error: error) }
        let hrvRaw = await hrvRawQ
        notes.append("VFC grezza: \(hrvRaw.count)")
        if let first = hr?.first?.date, let last = hr?.last?.date {
            notes.append("battito dal \(first.formatted(date: .abbreviated, time: .shortened)) al \(last.formatted(date: .abbreviated, time: .shortened))")
        }
        diagnostics = ["Caricamento del \(started.formatted(date: .abbreviated, time: .standard))"] + notes

        let input = ScoreInput(
            n: n, today: today, base: base, age: age,
            nights: nights ?? [],
            hrv: hrv ?? [], rhr: rhr ?? [],
            resp: resp ?? [], temp: (temp ?? (.wristTemp, [])).1,
            energy: energy ?? [], steps: steps ?? [],
            workouts: workouts ?? [],
            hr: hr ?? [], hrToday: hrToday ?? [],
            hrvRaw: hrvRaw)

        // il calcolo vero e proprio fuori dal thread dell'interfaccia
        let result = await Task.detached(priority: .userInitiated) { ScoreHistory.compute(input) }.value
        days = result
        lastLoad = .now
    }

    struct ScoreInput {
        let n: Int, today: Date, base: TimeInterval, age: Int?
        let nights: [SleepNight]
        let hrv: [DailyValue], rhr: [DailyValue], resp: [DailyValue], temp: [DailyValue]
        let energy: [DailyValue], steps: [DailyValue]
        let workouts: [HealthWorkout]
        let hr: [IntradayPoint], hrToday: [IntradayPoint]
        let hrvRaw: [(date: Date, value: Double)]
    }

    nonisolated static func compute(_ x: ScoreInput) -> [DayScores] {
        let cal = Calendar.current
        func byDay(_ v: [DailyValue]) -> [Date: Double] {
            Dictionary(v.map { (cal.startOfDay(for: $0.date), $0.value) }, uniquingKeysWith: { a, _ in a })
        }
        let hrvMap = byDay(x.hrv), rhrMap = byDay(x.rhr), respMap = byDay(x.resp), tempMap = byDay(x.temp)
        let energyMap = byDay(x.energy), stepsMap = byDay(x.steps)
        let nightsByDay = Dictionary(x.nights.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        // battiti raggruppati per giorno (molto più veloce che filtrare tutto l'anno ogni volta)
        let hrByDay = Dictionary(grouping: x.hr) { cal.startOfDay(for: $0.date) }
        let workoutsByDay = Dictionary(grouping: x.workouts) { cal.startOfDay(for: $0.startDate) }
        let hrvByNightKey = Dictionary(grouping: x.hrvRaw) { cal.startOfDay(for: $0.date.addingTimeInterval(6 * 3600)) }

        func history(_ map: [Date: Double], before day: Date) -> [Double] {
            (1...30).compactMap { i in cal.date(byAdding: .day, value: -i, to: day).flatMap { map[$0] } }
        }
        func beats(from a: Date, to b: Date) -> [IntradayPoint] {
            var out: [IntradayPoint] = []
            var d = cal.startOfDay(for: a)
            while d <= b {
                out += (hrByDay[d] ?? []).filter { $0.date >= a && $0.date <= b }
                guard let next = cal.date(byAdding: .day, value: 1, to: d) else { break }
                d = next
            }
            return out
        }

        // 1° passaggio: notte e segnali notturni (HRV e FC a riposo misurate nel sonno)
        var base_: [DayScores] = []
        var nightHRV: [Date: Double] = [:], nightRHR: [Date: Double] = [:]
        for i in stride(from: x.n - 1, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -i, to: x.today),
                  let next = cal.date(byAdding: .day, value: 1, to: day) else { continue }
            var d = DayScores(date: day, sleepNeed: x.base, sleepDebt: 0)
            d.night = nightsByDay[day] ?? x.nights.last { $0.end >= day && $0.end < next }
            if let nn = d.night {
                let window = nn.start...nn.end.addingTimeInterval(30 * 60)
                let candidates = (hrvByNightKey[day] ?? []) + (hrvByNightKey[cal.date(byAdding: .day, value: -1, to: day) ?? day] ?? [])
                let hv = candidates.filter { window.contains($0.date) }.map(\.value)
                if let m = hv.mean { nightHRV[day] = m }
                let sleeping = beats(from: nn.start, to: nn.end).map(\.avg).sorted()
                if sleeping.count >= 6 {
                    nightRHR[day] = Array(sleeping.prefix(max(3, sleeping.count / 5))).mean
                }
            }
            d.hrv = nightHRV[day] ?? hrvMap[day]
            d.hrvFromNight = nightHRV[day] != nil
            d.restingHR = nightRHR[day] ?? rhrMap[day]
            d.rhrFromNight = nightRHR[day] != nil
            d.respiratory = respMap[day]; d.temperature = tempMap[day]
            d.activeEnergy = energyMap[day]; d.steps = stepsMap[day]
            d.workouts = workoutsByDay[day] ?? []
            d.heartRate = (i == 0 && !x.hrToday.isEmpty) ? x.hrToday : (hrByDay[day] ?? [])
            base_.append(d)
        }
        let usedRHR = Dictionary(base_.compactMap { d in d.restingHR.map { (d.date, $0) } }, uniquingKeysWith: { a, _ in a })
        let meanRHR = Array(usedRHR.values).mean
        func hist(fromNight: Bool, night: [Date: Double], daily: [Date: Double], before day: Date) -> [Double] {
            history(fromNight ? night : daily, before: day)
        }

        // 2° passaggio: punteggi
        var result: [DayScores] = []
        var previousStrain: Double?
        for var d in base_ {
            let day = d.date
            let nightHR = d.night.map { nn in beats(from: nn.start.addingTimeInterval(-16 * 3600), to: nn.end) } ?? []
            d.sleepDebt = ScoreEngine.sleepDebt(base: x.base, history: x.nights, before: day)
            d.sleepNeed = ScoreEngine.sleepNeed(base: x.base, history: x.nights, before: day, strainYesterday: previousStrain)
            d.sleep = ScoreEngine.sleep(night: d.night, history: x.nights, need: d.sleepNeed, heartRate: nightHR, requireRecent: false)
            d.recovery = ScoreEngine.recovery(hrv: d.hrv, hrvHistory: hist(fromNight: d.hrvFromNight, night: nightHRV, daily: hrvMap, before: day),
                                              restingHR: d.restingHR, rhrHistory: hist(fromNight: d.rhrFromNight, night: nightRHR, daily: rhrMap, before: day),
                                              respiratory: d.respiratory, respHistory: history(respMap, before: day),
                                              temperature: d.temperature, tempHistory: history(tempMap, before: day),
                                              sleep: d.sleep)
            let rest = d.restingHR ?? meanRHR
            d.strain = ScoreEngine.strain(heartRate: d.heartRate, restingHR: rest, age: x.age,
                                          activeEnergy: d.activeEnergy, workouts: d.workouts)
            d.stress = ScoreEngine.stress(heartRate: d.heartRate, restingHR: rest, hrvToday: d.hrv,
                                          hrvHistory: hist(fromNight: d.hrvFromNight, night: nightHRV, daily: hrvMap, before: day),
                                          workouts: d.workouts, night: d.night)
            previousStrain = d.strain?.value
            result.append(d)
        }
        return result
    }
}

// MARK: - Colori e livelli

extension ScoreKind {
    var color: Color {
        switch self {
        case .strain: return Theme.strain
        case .recovery: return Theme.recovery
        case .sleep: return Theme.sleep
        case .stress: return Color(hex: 0x5BD6C2)
        }
    }

    /// Colore "a semaforo" per il valore (calendari): verde/giallo/rosso, viola per il sonno, celeste per lo stress.
    func levelColor(_ value: Double) -> Color {
        switch self {
        case .recovery:
            return value >= 67 ? Color(hex: 0x3EE6A8) : (value >= 34 ? Color(hex: 0xFFE14D) : Color(hex: 0xFF6B6B))
        case .strain:
            return value >= 70 ? Color(hex: 0xFF6B6B) : (value >= 40 ? Color(hex: 0xFFB84D) : Color(hex: 0xC9A15A))
        case .sleep:
            return value >= 80 ? Color(hex: 0xB07CFF) : (value >= 60 ? Color(hex: 0x9A8CFF) : Color(hex: 0x6F86FF))
        case .stress:
            return value >= 50 ? Color(hex: 0xFF6B6B) : (value >= 25 ? Color(hex: 0xFFE14D) : Color(hex: 0x5BD6C2))
        }
    }

    /// Testo sotto il valore nel cerchio del dettaglio. Senza punteggio niente fascia: un dato mancante non è 0.
    func ringSubtitle(value: Double?, stressLevel: String?) -> String {
        guard let value else { return "In attesa dei dati" }
        switch self {
        case .strain: return "Sforzo"
        case .recovery: return value >= 67 ? "Recuperato" : (value >= 34 ? "Nella norma" : "Affaticato")
        case .sleep: return "Qualità"
        case .stress: return stressLevel ?? "Stress"
        }
    }

    func value(in day: DayScores) -> Double? {
        switch self {
        case .strain: return day.strain?.value
        case .recovery: return day.recovery?.value
        case .sleep: return day.sleep?.value
        case .stress: return day.stress?.mean
        }
    }
}
