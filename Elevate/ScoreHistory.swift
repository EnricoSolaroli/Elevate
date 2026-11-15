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
    /// Salute non ha restituito il battito di questo giorno (errore della query): sforzo e stress mancano
    /// per questo, non perché non c'era l'orologio.
    var heartRateUnavailable = false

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

    init(health: any HealthDataSource = LiveHealth.source) {
        self.health = health
    }

    private(set) var days: [DayScores] = []
    private(set) var loading = false
    private(set) var lastLoad: Date?
    var age: Int?
    /// Frequenza massima usata per sforzo e zone: impostazione, altrimenti 220 − età.
    var maxHeartRate: Double { ScoreEngine.maxHeartRate(age: age, custom: AppSettings.maxHeartRate.value) }
    /// La frequenza massima è stimata con l'età presunta (niente data di nascita né valore a mano).
    var maxHeartRateIsAssumed: Bool { ScoreEngine.maxHeartRateIsAssumed(age: age, custom: AppSettings.maxHeartRate.value) }

    /// Dati dell'ultimo caricamento: se una query fallisce si tengono questi invece di [].
    private var lastInput: ScoreInput?
    /// Errori delle query: in Console.app con il sottosistema it.solaroli.elevate.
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
        let maxHR = maxHeartRate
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
        // a blocchi: su un anno intero la query del battito fallisce (HKError 3 sull'iPhone)
        async let hrQ = Self.heartRateInBlocks(from: hrStart, to: .now) { a, b in try await s.heartRate(from: a, to: b, minutes: 10) }
        async let hrTodayQ = s.intradayHeartRate(on: .now, minutes: 1)
        async let hrvRawQ = s.hrvSamples(from: cal.date(byAdding: .day, value: -extra, to: today) ?? today, to: .now)

        // un errore non deve sparire: si registra e si tengono i dati del caricamento precedente
        let previous = lastInput
        func failed(_ name: String, _ error: Error) {
            Self.log.error("\(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
        let nights: [SleepNight], hrv: [DailyValue], rhr: [DailyValue], resp: [DailyValue], temp: [DailyValue]
        let energy: [DailyValue], steps: [DailyValue], workouts: [HealthWorkout], hrToday: [IntradayPoint]
        do { nights = try await nightsQ } catch { failed("sonno", error); nights = previous?.nights ?? [] }
        do { hrv = try await hrvQ } catch { failed("VFC", error); hrv = previous?.hrv ?? [] }
        do { rhr = try await rhrQ } catch { failed("FC a riposo", error); rhr = previous?.rhr ?? [] }
        do { resp = try await respQ } catch { failed("respiro", error); resp = previous?.resp ?? [] }
        do { temp = try await tempQ.1 } catch { failed("temperatura", error); temp = previous?.temp ?? [] }
        do { energy = try await energyQ } catch { failed("energia", error); energy = previous?.energy ?? [] }
        do { steps = try await stepsQ } catch { failed("passi", error); steps = previous?.steps ?? [] }
        do { workouts = try await workoutsQ } catch { failed("allenamenti", error); workouts = previous?.workouts ?? [] }
        do { hrToday = try await hrTodayQ } catch { failed("battito di oggi", error); hrToday = previous?.hrToday ?? [] }
        let blocks = await hrQ
        for (interval, error) in blocks.failures {
            failed("battito dal \(interval.start.formatted()) al \(interval.end.formatted())", error)
        }
        let hr = Self.mergeHeartRate(blocks.points, failed: blocks.failures.map(\.interval), previous: previous?.hr ?? [])

        let input = ScoreInput(
            n: n, today: today, base: base, maxHR: maxHR, maxHRAssumed: maxHeartRateIsAssumed,
            nights: nights, hrv: hrv, rhr: rhr, resp: resp, temp: temp,
            energy: energy, steps: steps, workouts: workouts,
            hr: hr.points, hrToday: hrToday,
            hrvRaw: await hrvRawQ, hrMissingDays: hr.missingDays)
        lastInput = input

        // il calcolo vero e proprio fuori dal thread dell'interfaccia
        let result = await Task.detached(priority: .userInitiated) { ScoreHistory.compute(input) }.value
        days = result
        lastLoad = .now
    }

    struct ScoreInput {
        let n: Int, today: Date, base: TimeInterval, maxHR: Double
        var maxHRAssumed = false
        let nights: [SleepNight]
        let hrv: [DailyValue], rhr: [DailyValue], resp: [DailyValue], temp: [DailyValue]
        let energy: [DailyValue], steps: [DailyValue]
        let workouts: [HealthWorkout]
        let hr: [IntradayPoint], hrToday: [IntradayPoint]
        let hrvRaw: [(date: Date, value: Double)]
        /// Giorni il cui battito Salute non ha restituito (né c'era nel caricamento precedente).
        var hrMissingDays: Set<Date> = []
    }

    /// Giorni per blocco nella lettura del battito dello storico.
    nonisolated static let heartRateBlockDays = 30

    /// Legge il battito da `start` a `end` in blocchi di `heartRateBlockDays` giorni: un blocco che fallisce
    /// finisce in `failures` e non svuota gli altri. I blocchi durano un multiplo di 10 minuti, quindi gli
    /// intervalli della query restano allineati; ogni blocco tiene solo i punti che iniziano prima della sua fine.
    static func heartRateInBlocks(from start: Date, to end: Date,
                                  fetch: (Date, Date) async throws -> [IntradayPoint])
        async -> (points: [IntradayPoint], failures: [(interval: DateInterval, error: Error)]) {
        var points: [IntradayPoint] = []
        var failures: [(interval: DateInterval, error: Error)] = []
        var a = start
        while a < end {
            let b = min(a.addingTimeInterval(TimeInterval(heartRateBlockDays) * 86_400), end)
            do {
                points += try await fetch(a, b).filter { $0.date < b || b == end }
            } catch {
                failures.append((DateInterval(start: a, end: b), error))
            }
            a = b
        }
        return (points, failures)
    }

    /// Unisce il battito appena letto con quello del caricamento precedente per i blocchi falliti. I giorni
    /// toccati da un blocco fallito che restano senza battito sono "mancanti" (l'interfaccia lo dice).
    nonisolated static func mergeHeartRate(_ fresh: [IntradayPoint], failed: [DateInterval], previous: [IntradayPoint],
                                           calendar: Calendar = .current) -> (points: [IntradayPoint], missingDays: Set<Date>) {
        guard !failed.isEmpty else { return (fresh, []) }
        let kept = previous.filter { p in failed.contains { $0.start <= p.date && p.date < $0.end } }
        let points = (fresh + kept).sorted { $0.date < $1.date }
        let withBeats = Set(points.map { calendar.startOfDay(for: $0.date) })
        var missing = Set<Date>()
        for interval in failed {
            var d = calendar.startOfDay(for: interval.start)
            while d < interval.end {
                if !withBeats.contains(d) { missing.insert(d) }
                guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
                d = next
            }
        }
        return (points, missing)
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
            d.heartRateUnavailable = d.heartRate.isEmpty && x.hrMissingDays.contains(day)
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
            d.strain = ScoreEngine.strain(heartRate: d.heartRate, maxHR: x.maxHR,
                                          activeEnergy: d.activeEnergy, workouts: d.workouts, maxHRAssumed: x.maxHRAssumed)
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
        case .stress: return Theme.stress
        }
    }

    /// Colore per il livello del valore (calendari): il colore del punteggio, più luminoso quanto più alto è
    /// il livello (stesse soglie di prima). Niente semaforo: si legge anche senza distinguere i colori.
    func levelColor(_ value: Double) -> Color {
        let thresholds: (high: Double, mid: Double)
        switch self {
        case .recovery: thresholds = (67, 34)
        case .strain: thresholds = (70, 40)
        case .sleep: thresholds = (80, 60)
        case .stress: thresholds = (50, 25)
        }
        return color.opacity(value >= thresholds.high ? 1 : (value >= thresholds.mid ? 0.6 : 0.32))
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
