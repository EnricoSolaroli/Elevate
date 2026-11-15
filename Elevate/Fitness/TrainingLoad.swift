import Foundation
import SwiftUI
import HealthKit

// MARK: - Stato del carico (acuto 7 gg rispetto a cronico 42 gg)

enum LoadState: String, CaseIterable, Identifiable {
    case calibration = "Calibrazione"
    case insufficient = "Allenamento insufficiente"
    case nearPeak = "Vicino al picco"
    case maintenance = "Mantenimento"
    case productive = "Produttivo"
    case fatigued = "Affaticato"
    case excessive = "Allenamento eccessivo"
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .calibration: return Theme.textSecondary
        case .insufficient: return Theme.azure
        case .nearPeak: return Theme.text
        case .maintenance: return Theme.blueLight
        case .productive: return Theme.brand
        case .fatigued, .excessive: return Theme.coral
        }
    }

    func description(cardio: Bool) -> String {
        let what = cardio ? "forma cardiovascolare" : "forza"
        switch self {
        case .calibration:
            return "Elevate calibra il carico in base alla cronologia recente dei tuoi allenamenti. Servono almeno 10 sessioni nelle ultime 6 settimane, con attività nelle ultime 4 e almeno 4 settimane di dati. Per risultati più precisi registra ogni allenamento."
        case .insufficient: return "La tua \(what) è in calo ed è il momento di aumentare l'intensità degli allenamenti."
        case .nearPeak: return "Hai raggiunto il massimo della \(what) e hai recuperato bene: è il momento ideale per una prestazione."
        case .maintenance: return "Il tuo allenamento mantiene il tuo attuale livello di \(what)."
        case .productive: return "Il tuo allenamento migliora la \(what) consentendo al tempo stesso un recupero adeguato."
        case .fatigued: return "Il tuo carico di allenamento supera l'attuale capacità di recupero del tuo organismo."
        case .excessive: return "Il tuo carico supera di molto la tua capacità di recupero, aumentando il rischio di infortuni."
        }
    }

    static func from(ratio: Double) -> LoadState {
        switch ratio {
        case ..<0.8: return .insufficient
        case ..<0.95: return .nearPeak
        case ..<1.05: return .maintenance
        case ..<1.3: return .productive
        case ..<1.5: return .fatigued
        default: return .excessive
        }
    }
}

/// Carico di allenamento (cardio o muscolare) nel tempo.
struct TrainingLoad {
    /// Punti di carico per giorno, dal primo giorno con dati (anche a 0). I giorni prima mancano:
    /// non sono carico zero, e le medie usano solo i giorni presenti nella finestra.
    let daily: [DailyValue]
    /// Sessioni negli ultimi 42 giorni e nelle ultime 4 settimane.
    let sessions42: Int
    let sessions28: Int
    /// "Adesso" e calendario del calcolo (iniettati per i test): dati e istante restano coerenti.
    var now: Date = .now
    var calendar: Calendar = .current

    private static func mean(_ values: ArraySlice<DailyValue>) -> Double { values.map(\.value).mean ?? 0 }

    /// Media degli ultimi 7 giorni fino a `date` inclusa.
    func acute(at date: Date) -> Double { Self.mean(window(ending: date, days: 7)) }
    /// Media degli ultimi 42 giorni fino a `date` inclusa.
    func chronic(at date: Date) -> Double { Self.mean(window(ending: date, days: 42)) }

    private func window(ending date: Date, days: Int) -> ArraySlice<DailyValue> {
        let end = calendar.startOfDay(for: date)
        guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: end) else { return [] }
        let slice = daily.filter { $0.date >= start && $0.date <= end }
        return slice[...]
    }

    var acute: Double { acute(at: now) }
    var chronic: Double { chronic(at: now) }
    var isCalibrating: Bool { isCalibrating(at: now) }
    /// Le sessioni sono contate solo per `now`; dati e carico cronico sono quelli della data:
    /// servono almeno 28 giorni di dati nella finestra di 42.
    func isCalibrating(at date: Date) -> Bool {
        sessions42 < 10 || sessions28 == 0 || window(ending: date, days: 42).count < 28 || chronic(at: date) < 1
    }

    /// Intervallo consigliato: 0,8–1,3 × carico cronico.
    func optimal() -> ClosedRange<Double> { optimal(at: now) }
    func optimal(at date: Date) -> ClosedRange<Double> {
        let c = max(chronic(at: date), 1)
        return (c * 0.8).rounded()...(c * 1.3).rounded()
    }

    func state() -> LoadState { state(at: now) }
    func state(at date: Date) -> LoadState {
        if isCalibrating(at: date) { return .calibration }
        return .from(ratio: acute(at: date) / chronic(at: date))
    }

    /// Giorni per stato negli ultimi `days` giorni (per la "ripartizione").
    func distribution(days: Int = 30) -> [(LoadState, Int)] {
        var counts: [LoadState: Int] = [:]
        for i in 0..<days {
            guard let d = calendar.date(byAdding: .day, value: -i, to: now) else { continue }
            counts[state(at: d), default: 0] += 1
        }
        return LoadState.allCases.map { ($0, counts[$0] ?? 0) }
    }
}

enum TrainingLoadEngine {
    /// Carico cardio di un giorno dai punteggi di sforzo (il carico interno in punti, diviso 6).
    static func cardioLoad(from history: [DayScores], now: Date = .now, calendar: Calendar = .current) -> TrainingLoad {
        // Contano solo i giorni con lo sforzo misurato: dal battito, o con un allenamento (stimato dalla durata
        // se manca il battito). Gli altri mancano, non valgono zero: prima del primo dato, i giorni senza
        // nessun dato e quelli con lo sforzo dalle sole calorie (orologio non indossato), che nelle medie
        // peserebbero quasi come uno zero.
        let daily = history.compactMap { d -> DailyValue? in
            guard let strain = d.strain, !d.heartRate.isEmpty || !d.workouts.isEmpty else { return nil }
            return DailyValue(date: d.date, value: ScoreEngine.strainLoad(value: strain.value) / 6)
        }
        let d42 = calendar.date(byAdding: .day, value: -42, to: now) ?? now
        let d28 = calendar.date(byAdding: .day, value: -28, to: now) ?? now
        let all = history.flatMap(\.workouts).filter { $0.duration >= 600 }
        return TrainingLoad(daily: daily,
                            sessions42: all.filter { $0.startDate >= d42 }.count,
                            sessions28: all.filter { $0.startDate >= d28 }.count,
                            now: now, calendar: calendar)
    }

    /// Carico muscolare di un giorno: 4 punti per serie dura, scalati con il RIR.
    static func muscularLoad(sessions: [WorkoutSession], days: Int,
                             now: Date = .now, calendar: Calendar = .current) -> TrainingLoad {
        let cal = calendar
        let today = cal.startOfDay(for: now)
        var map: [Date: Double] = [:]
        for s in sessions {
            let day = cal.startOfDay(for: s.startedAt)
            let points = s.doneSets.reduce(0.0) { $0 + 4 * $1.fatigueWeight }
            map[day, default: 0] += points
        }
        // i giorni prima della prima sessione con serie fatte mancano (non sono carico zero)
        let done = sessions.filter { !$0.doneSets.isEmpty }
        let first = done.map { cal.startOfDay(for: $0.startedAt) }.min()
        let daily = (0..<days).reversed().compactMap { i -> DailyValue? in
            cal.date(byAdding: .day, value: -i, to: today).map { DailyValue(date: $0, value: map[$0] ?? 0) }
        }.filter { d in first.map { d.date >= $0 } ?? false }
        let d42 = cal.date(byAdding: .day, value: -42, to: now) ?? now
        let d28 = cal.date(byAdding: .day, value: -28, to: now) ?? now
        return TrainingLoad(daily: daily,
                            sessions42: done.filter { $0.startedAt >= d42 }.count,
                            sessions28: done.filter { $0.startedAt >= d28 }.count,
                            now: now, calendar: calendar)
    }
}

// MARK: - Recupero muscolare

enum MuscleState: String {
    case recovered = "Recuperato", fatigued = "Affaticato", exhausted = "Estenuato", calibration = "Calibrazione"
    var color: Color {
        switch self {
        case .recovered: return Theme.good
        case .fatigued: return Theme.text
        case .exhausted: return Theme.coral
        case .calibration: return Theme.textSecondary
        }
    }
}

/// Gruppi muscolari mostrati (le tre parti della spalla sono unite).
enum BodyPart: String, CaseIterable, Identifiable {
    case chest = "Pettorali", lats = "Dorsali", traps = "Trapezi e schiena alta", lowerBack = "Lombari"
    case shoulders = "Spalle", biceps = "Bicipiti", triceps = "Tricipiti", forearms = "Avambracci"
    case quads = "Quadricipiti", hamstrings = "Femorali", glutes = "Glutei", adductors = "Adduttori"
    case calves = "Polpacci", core = "Addominali e obliqui"
    var id: String { rawValue }

    var muscles: [Muscle] {
        switch self {
        case .chest: return [.chest]
        case .lats: return [.lats]
        case .traps: return [.traps]
        case .lowerBack: return [.lowerBack]
        case .shoulders: return [.frontDelt, .sideDelt, .rearDelt]
        case .biceps: return [.biceps]
        case .triceps: return [.triceps]
        case .forearms: return [.forearms]
        case .quads: return [.quads]
        case .hamstrings: return [.hamstrings]
        case .glutes: return [.glutes]
        case .adductors: return [.adductors]
        case .calves: return [.calves]
        case .core: return [.core]
        }
    }

    static func of(_ m: Muscle) -> BodyPart? { allCases.first { $0.muscles.contains(m) } }

    /// Tempo di recupero tipico (ore per tornare al 63% dalla fatica): muscoli grandi più lenti.
    var recoveryHours: Double {
        switch self {
        case .quads, .hamstrings, .glutes, .lats, .chest, .lowerBack: return 60
        case .shoulders, .traps, .biceps, .triceps, .adductors: return 45
        case .forearms, .calves, .core: return 34
        }
    }

    var icon: String {
        switch self {
        case .quads, .hamstrings, .glutes, .adductors, .calves: return "figure.walk"
        case .chest, .shoulders, .triceps: return "figure.strengthtraining.traditional"
        case .lats, .traps, .lowerBack, .biceps, .forearms: return "figure.rower"
        case .core: return "figure.core.training"
        }
    }
}

struct MuscleRecovery: Identifiable {
    let part: BodyPart
    /// 0–100 % recuperato.
    let recovered: Double
    let state: MuscleState
    /// Serie-equivalenti negli ultimi 7 giorni e capacità settimanale stimata.
    let weeklySets: Double
    let capacity: Double
    let lastTrained: Date?
    var id: BodyPart { part }
}

enum MuscleRecoveryEngine {
    /// Serie-equivalenti (primario 1, secondario 0,5) per ogni gruppo, da una serie.
    /// "Corpo intero" non ha un gruppo: in quel caso i secondari contano 1.
    private static func contributions(_ exercise: Exercise?) -> [(BodyPart, Double)] {
        guard let exercise else { return [] }
        var list: [(BodyPart, Double)] = []
        if let p = BodyPart.of(exercise.muscle) { list.append((p, 1.0)) }
        let secondaryShare = exercise.muscle == .fullBody ? 1.0 : 0.5
        for m in exercise.secondary {
            if let p = BodyPart.of(m), !list.contains(where: { $0.0 == p }) { list.append((p, secondaryShare)) }
        }
        return list
    }

    static func compute(sessions: [WorkoutSession], library: [Exercise], at now: Date = .now,
                        calendar: Calendar = .current) -> [MuscleRecovery] {
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let cal = calendar
        let from42 = cal.date(byAdding: .day, value: -42, to: now) ?? now
        let from7 = cal.date(byAdding: .day, value: -7, to: now) ?? now

        var fatigue: [BodyPart: Double] = [:]
        var weekly: [BodyPart: Double] = [:]
        var total42: [BodyPart: Double] = [:]
        var sessionsPerPart: [BodyPart: Set<UUID>] = [:]
        var last: [BodyPart: Date] = [:]

        for s in sessions where s.startedAt >= from42 {
            for ex in s.exercises {
                let parts = contributions(byKey[ex.exerciseKey])
                for set in ex.sets where set.done {
                    let when = set.completedAt ?? s.endedAt ?? s.startedAt
                    guard when <= now else { continue }
                    let intensity = set.fatigueWeight
                    for (part, share) in parts {
                        let eq = share * intensity
                        total42[part, default: 0] += eq
                        sessionsPerPart[part, default: []].insert(s.id)
                        if when >= from7 { weekly[part, default: 0] += eq }
                        let hours = now.timeIntervalSince(when) / 3600
                        fatigue[part, default: 0] += eq * exp(-hours / part.recoveryHours)
                        if (last[part] ?? .distantPast) < when { last[part] = when }
                    }
                }
            }
        }

        return BodyPart.allCases.map { part in
            let sessionsCount = sessionsPerPart[part]?.count ?? 0
            // capacità = serie-equivalenti che reggi in una settimana (media delle ultime 6), minimo 8
            let capacity = max(8, (total42[part] ?? 0) / 6 * 1.4)
            let f = fatigue[part] ?? 0
            let recovered = ScoreEngine.clamp(100 - f / capacity * 100)
            let state: MuscleState
            if sessionsCount < 3 { state = .calibration }
            else if recovered >= 80 { state = .recovered }
            else if recovered >= 50 { state = .fatigued }
            else { state = .exhausted }
            return MuscleRecovery(part: part, recovered: recovered, state: state,
                                  weeklySets: weekly[part] ?? 0, capacity: capacity, lastTrained: last[part])
        }
    }

    /// Serie (non equivalenti) per gruppo in un periodo, per la vista "Carico muscolare".
    static func sets(sessions: [WorkoutSession], library: [Exercise], in range: RangeOption) -> [BodyPart: Double] {
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [BodyPart: Double] = [:]
        for s in sessions where range.contains(s.startedAt) {
            for ex in s.exercises {
                let done = Double(ex.sets.filter(\.done).count)
                for (part, share) in contributions(byKey[ex.exerciseKey]) { out[part, default: 0] += done * share }
            }
        }
        return out
    }

    static func volume(sessions: [WorkoutSession], library: [Exercise], in range: RangeOption) -> [BodyPart: Double] {
        let byKey = Dictionary(library.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [BodyPart: Double] = [:]
        for s in sessions where range.contains(s.startedAt) {
            for ex in s.exercises {
                let v = ex.sets.filter(\.done).reduce(0) { $0 + $1.volume }
                for (part, share) in contributions(byKey[ex.exerciseKey]) { out[part, default: 0] += v * share }
            }
        }
        return out
    }
}

// MARK: - Zone cardiache e focus cardio su un periodo

struct CardioFocus {
    /// Minuti nelle zone 0…5 (0 = sotto il 50% della riserva, solo durante gli allenamenti).
    let zoneMinutes: [Int]
    var trainingMinutes: Int { zoneMinutes.dropFirst().reduce(0, +) }
    var reducedAerobic: Int { zoneMinutes[1] + zoneMinutes[2] }
    var elevatedAerobic: Int { zoneMinutes[3] + zoneMinutes[4] }
    var anaerobic: Int { zoneMinutes[5] }

    func share(_ m: Int) -> Double { trainingMinutes > 0 ? Double(m) / Double(trainingMinutes) : 0 }

    var label: String {
        guard trainingMinutes > 0 else { return "—" }
        let r = share(reducedAerobic), e = share(elevatedAerobic), a = share(anaerobic)
        if a >= 0.25 { return "Anaerobico" }
        return e > r ? "Aerobico elevato" : "Aerobico ridotto"
    }

    /// Zone dalla più leggera alla più intensa: luminosità crescente nella famiglia del blu.
    static let zoneColors: [Color] = [Theme.tick, Theme.textSecondary, Theme.brand, Theme.blueLight, Theme.azure, Theme.text]

    /// Minuti per zona durante gli allenamenti del periodo.
    static func compute(days: [DayScores], range: RangeOption, maxHR: Double) -> CardioFocus {
        var minutes = [0, 0, 0, 0, 0, 0]
        for d in days where range.contains(d.date) {
            let rest = d.restingHR ?? 60
            let reserve = max(maxHR - rest, 1)
            let step = ScoreEngine.minutesBetween(d.heartRate)
            for w in d.workouts {
                let pts = d.heartRate.filter { $0.date >= w.startDate && $0.date <= w.endDate }
                if pts.count < 2, let warm = w.warmupMinutes, let played = w.playedMinutes {
                    minutes[2] += Int(warm)
                    minutes[4] += Int(played)
                    continue
                }
                if pts.count < 2 {
                    // nessun battito: tutta la durata in zona 1
                    minutes[1] += Int(w.duration / 60)
                    continue
                }
                for p in pts {
                    let pct = (p.avg - rest) / reserve
                    let z = pct < 0.5 ? 0 : min(5, Int((pct - 0.5) / 0.1) + 1)
                    minutes[z] += step
                }
            }
        }
        return CardioFocus(zoneMinutes: minutes)
    }
}
