import Foundation
import SwiftData
import SwiftUI

// MARK: - Muscoli e attrezzi

enum Muscle: String, CaseIterable, Identifiable, Codable {
    case chest = "Petto"
    case lats = "Gran dorsale"
    case traps = "Trapezi"
    case lowerBack = "Lombari"
    case frontDelt = "Deltoide anteriore"
    case sideDelt = "Deltoide laterale"
    case rearDelt = "Deltoide posteriore"
    case biceps = "Bicipiti"
    case triceps = "Tricipiti"
    case forearms = "Avambracci"
    case quads = "Quadricipiti"
    case hamstrings = "Femorali"
    case glutes = "Glutei"
    case adductors = "Adduttori"
    case calves = "Polpacci"
    case core = "Core"
    case fullBody = "Corpo intero"

    var id: String { rawValue }

    /// Legge anche i valori salvati dalle versioni precedenti ("Schiena" = gran dorsale).
    static func parse(_ raw: String) -> Muscle? {
        if raw == "Schiena" { return .lats }
        return Muscle(rawValue: raw)
    }

    var group: MuscleGroup {
        switch self {
        case .chest: return .chest
        case .lats: return .lats
        case .traps: return .traps
        case .lowerBack: return .lowerBack
        case .frontDelt, .sideDelt, .rearDelt: return .shoulders
        case .biceps: return .biceps
        case .triceps: return .triceps
        case .forearms: return .forearms
        case .quads: return .quads
        case .hamstrings: return .hamstrings
        case .glutes: return .glutes
        case .adductors: return .adductors
        case .calves: return .calves
        case .core: return .core
        case .fullBody: return .total
        }
    }
}

enum MuscleGroup: String, CaseIterable, Identifiable {
    case chest = "Petto", lats = "Dorsali", traps = "Trapezi", lowerBack = "Lombari", shoulders = "Spalle"
    case biceps = "Bicipiti", triceps = "Tricipiti", forearms = "Avambracci"
    case quads = "Quadricipiti", hamstrings = "Femorali", glutes = "Glutei", adductors = "Adduttori", calves = "Polpacci"
    case core = "Core", total = "Total body"
    var id: String { rawValue }

    var color: Color {
        switch self {
        // famiglia del blu, per gruppo: spinta in blu chiaro, trazione in azzurro, gambe in bianco, core in brand
        case .chest, .shoulders, .triceps: return Theme.blueLight
        case .lats, .traps, .lowerBack, .biceps, .forearms: return Theme.azure
        case .quads, .hamstrings, .glutes, .adductors, .calves: return Theme.text
        case .core: return Theme.brand
        case .total: return Theme.textSecondary
        }
    }
}

enum Equipment: String, CaseIterable, Identifiable, Codable {
    case barbell = "Bilanciere"
    case dumbbell = "Manubri"
    case machine = "Macchina"
    case cable = "Cavo"
    case bodyweight = "Corpo libero"
    case band = "Elastici"
    case kettlebell = "Kettlebell"
    case smith = "Multipower"
    case plateLoaded = "Carico a dischi"
    case ezBar = "Bilanciere EZ"
    case trapBar = "Trap bar"
    case pullupBar = "Sbarra trazioni"
    case dipBars = "Parallele"
    case rings = "Anelli"
    case plate = "Disco"
    var id: String { rawValue }
}

// MARK: - Esercizio (libreria)

@Model
final class Exercise {
    @Attribute(.unique) var key: String
    var name: String
    var variant: String
    var muscleRaw: String
    var secondaryRaw: [String]
    var equipmentRaw: String
    var unilateral: Bool
    var isCustom: Bool
    var isFavorite: Bool = false
    var lastUsed: Date?
    var note: String = ""
    /// Marca del macchinario (es. "Technogym"), "" = generico.
    var brand: String = ""
    /// Il peso indicato è per lato (es. un manubrio per mano) invece che totale.
    var perSideLoad: Bool = false
    /// Muscoli modificati da te: la libreria non li sovrascrive più.
    var musclesEditedByUser: Bool = false
    /// Ultima postazione usata (`Station.id`), proposta alla volta successiva ("" = nessuna).
    var lastStationID: String = ""

    init(key: String, name: String, variant: String, muscle: Muscle, secondary: [Muscle],
         equipment: Equipment, unilateral: Bool, isCustom: Bool) {
        self.key = key
        self.name = name
        self.variant = variant
        self.muscleRaw = muscle.rawValue
        self.secondaryRaw = secondary.map(\.rawValue)
        self.equipmentRaw = equipment.rawValue
        self.unilateral = unilateral
        self.isCustom = isCustom
    }

    var muscle: Muscle { Muscle.parse(muscleRaw) ?? .fullBody }
    var secondary: [Muscle] { secondaryRaw.compactMap(Muscle.parse) }
    var equipment: Equipment { Equipment(rawValue: equipmentRaw) ?? .bodyweight }
    var fullName: String { variant.isEmpty ? name : "\(name) · \(variant)" }
    /// Un muscolo salvato non si riconosce (es. scritto da una versione futura): `muscle` ripiega su
    /// "Corpo intero" e i secondari ignoti spariscono. Calcolata: il valore salvato resta com'è.
    var hasUnknownMuscle: Bool {
        Muscle.parse(muscleRaw) == nil || secondaryRaw.contains { Muscle.parse($0) == nil }
    }
    var subtitle: String {
        "\(hasUnknownMuscle ? "Muscolo non riconosciuto" : muscle.rawValue) · \(equipment.rawValue.lowercased())"
    }
}

// MARK: - Postazione

/// Postazione o attrezzo preciso su cui fai un esercizio (es. "Cavi doppi, sala pesi"): a parità di esercizio,
/// cavi e macchine diverse danno carichi non confrontabili. Le sessioni la ricordano con `LoggedExercise.stationID`.
@Model
final class Station {
    @Attribute(.unique) var id: UUID
    var name: String
    /// Palestra ("" = non indicata).
    var gym: String = ""
    /// Marca, se è un macchinario ("" = generica).
    var brand: String = ""
    var note: String = ""
    /// Esercizi per cui proporla.
    var exerciseKeys: [String] = []
    /// Categoria di attrezzo (`StationCategory`, "" = non ancora indicata): il menu di un esercizio propone
    /// solo le postazioni della sua categoria.
    var categoryRaw: String = ""

    init(name: String) {
        self.id = UUID()
        self.name = name
    }
}

// MARK: - Programma

enum ScheduleMode: String, Codable {
    case weekly, cycle
}

@Model
final class Program {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var startDate: Date
    var weeks: Int
    var modeRaw: String
    /// 7 caselle, da lunedì a domenica: id dell'allenamento oppure "" = riposo.
    var weekPlan: [String]
    /// Sequenza del ciclo: id dell'allenamento oppure "" = riposo.
    var cycle: [String]
    var isActive: Bool
    /// true = il programma non ha una data di fine.
    var isIndefinite: Bool = false
    /// Tipo di giornata (calorie) dei giorni di riposo.
    var restDayTypeID: String = ""
    @Relationship(deleteRule: .cascade, inverse: \ProgramDay.program) var days: [ProgramDay] = []

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = .now
        self.startDate = Calendar.current.startOfDay(for: .now)
        self.weeks = 8
        self.modeRaw = ScheduleMode.weekly.rawValue
        self.weekPlan = Array(repeating: "", count: 7)
        self.cycle = []
        self.isActive = false
    }

    var mode: ScheduleMode {
        get { ScheduleMode(rawValue: modeRaw) ?? .weekly }
        set { modeRaw = newValue.rawValue }
    }

    var sortedDays: [ProgramDay] { days.sorted { $0.order < $1.order } }

    func day(id: String) -> ProgramDay? {
        guard !id.isEmpty else { return nil }
        return days.first { $0.id.uuidString == id }
    }

    var endDate: Date {
        if isIndefinite { return .distantFuture }
        return Calendar.current.date(byAdding: .day, value: weeks * 7, to: startDate) ?? startDate
    }

    func isRunning(on date: Date) -> Bool {
        let d = Calendar.current.startOfDay(for: date)
        return d >= startDate && (isIndefinite || d < endDate)
    }

    /// Settimana corrente (1…weeks, oppure senza limite).
    func week(on date: Date) -> Int {
        let days = Calendar.current.dateComponents([.day], from: startDate, to: Calendar.current.startOfDay(for: date)).day ?? 0
        let w = max(1, days / 7 + 1)
        return isIndefinite ? w : min(weeks, w)
    }

    /// "12 settimane" oppure "senza scadenza".
    var durationLabel: String { isIndefinite ? "senza scadenza" : "\(weeks) settimane" }

    /// Allenamento previsto in una data (nil = riposo o fuori programma).
    func plannedDay(on date: Date) -> ProgramDay? {
        guard isRunning(on: date) else { return nil }
        switch mode {
        case .weekly:
            let weekday = Calendar.current.component(.weekday, from: date) // 1 = domenica
            let index = (weekday + 5) % 7                                     // 0 = lunedì
            return weekPlan.indices.contains(index) ? day(id: weekPlan[index]) : nil
        case .cycle:
            guard !cycle.isEmpty else { return nil }
            let elapsed = Calendar.current.dateComponents([.day], from: startDate, to: Calendar.current.startOfDay(for: date)).day ?? 0
            return day(id: cycle[elapsed % cycle.count])
        }
    }

    /// Serie a settimana per allenamento ripetuto.
    var weeklySets: Int {
        switch mode {
        case .weekly:
            return weekPlan.compactMap { day(id: $0) }.reduce(0) { $0 + $1.totalSets }
        case .cycle:
            guard !cycle.isEmpty else { return 0 }
            let perCycle = cycle.compactMap { day(id: $0) }.reduce(0) { $0 + $1.totalSets }
            return Int((Double(perCycle) * 7 / Double(cycle.count)).rounded())
        }
    }
}

@Model
final class ProgramDay {
    @Attribute(.unique) var id: UUID
    var name: String
    var focus: String
    var note: String
    var order: Int
    var program: Program?
    /// Tipo di giornata (calorie) quando fai questo allenamento.
    var dayTypeID: String = ""
    @Relationship(deleteRule: .cascade, inverse: \PlannedExercise.day) var exercises: [PlannedExercise] = []

    init(name: String, focus: String = "", note: String = "", order: Int) {
        self.id = UUID()
        self.name = name
        self.focus = focus
        self.note = note
        self.order = order
    }

    var sortedExercises: [PlannedExercise] { exercises.sorted { $0.order < $1.order } }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }
}

@Model
final class PlannedExercise {
    @Attribute(.unique) var id: UUID
    var exerciseKey: String
    var order: Int
    var sets: Int
    var repsMin: Int
    var repsMax: Int
    var unilateral: Bool
    var restSeconds: Int
    var rir: Int?
    var note: String
    var day: ProgramDay?
    /// "Diverse per ogni serie": ripetizioni e RIR obiettivo serie per serie.
    var perSetEnabled: Bool = false
    var setRepsMin: [Int] = []
    var setRepsMax: [Int] = []
    /// RIR obiettivo per serie: -2 = nessuno, -1 = cedimento, 0…5.
    var setRIR: [Int] = []
    /// Tecnica di intensità prevista per ogni serie ("" = nessuna).
    var setTechnique: [String] = []
    /// Superset: gli esercizi consecutivi con lo stesso valore si fanno a giro ("" = nessuno).
    var supersetGroup: String = ""

    func technique(for index: Int) -> IntensityTechnique {
        guard setTechnique.indices.contains(index) else { return .none }
        return IntensityTechnique(rawValue: setTechnique[index]) ?? .none
    }

    init(exercise: Exercise, order: Int) {
        self.id = UUID()
        self.exerciseKey = exercise.key
        self.order = order
        self.sets = 3
        self.repsMin = 8
        self.repsMax = 12
        self.unilateral = exercise.unilateral
        self.restSeconds = 90
        self.rir = nil
        self.note = ""
    }

    var summary: String {
        let techniques = (0..<sets).compactMap { i -> String? in
            let t = technique(for: i)
            return t == .none ? nil : "S\(i + 1) \(t.short)"
        }
        let tech = techniques.isEmpty ? "" : " · " + techniques.joined(separator: " ")
        if perSetEnabled {
            let mins = sized(setRepsMin, fill: repsMin), maxs = sized(setRepsMax, fill: repsMax)
            let reps = (0..<sets).map { i in repsLabel(min: mins[i], max: maxs[i], unilateral: false) }
            return "\(sets) serie · \(reps.joined(separator: " / "))\(unilateral ? " / lato" : "") · \(restLabel(restSeconds))" + tech
        }
        var text = "\(sets) × \(repsLabel(min: repsMin, max: repsMax, unilateral: unilateral)) · \(restLabel(restSeconds))"
        if let rir { text += " · \(rirLabel(rir))" }
        return text + tech
    }

    /// Lista lunga quanto le serie (le serie in più copiano l'ultimo valore).
    func sized(_ list: [Int], fill: Int) -> [Int] {
        let n = max(sets, 1)
        return list.count >= n ? Array(list.prefix(n)) : list + Array(repeating: list.last ?? fill, count: n - list.count)
    }

    /// Allinea le liste per serie al numero di serie (da usare quando si modifica la scheda).
    func normalizeSets() {
        let mins = sized(setRepsMin, fill: repsMin), maxs = sized(setRepsMax, fill: repsMax), rirs = sized(setRIR, fill: rir ?? -2)
        if mins != setRepsMin { setRepsMin = mins }
        if maxs != setRepsMax { setRepsMax = maxs }
        if rirs != setRIR { setRIR = rirs }
    }

    /// Obiettivo della serie i (ripetizioni min, max, RIR).
    func target(for index: Int) -> (min: Int, max: Int, rir: Int?) {
        if perSetEnabled {
            let mins = sized(setRepsMin, fill: repsMin), maxs = sized(setRepsMax, fill: repsMax), rirs = sized(setRIR, fill: rir ?? -2)
            let i = min(max(index, 0), mins.count - 1)
            return (mins[i], maxs[i], rirs[i] == -2 ? nil : rirs[i])
        }
        return (repsMin, repsMax, rir)
    }
}

/// "RIR 2", "Cedimento" o "—".
func rirLabel(_ value: Int?) -> String {
    guard let value else { return "—" }
    return value < 0 ? "Cedimento" : "RIR \(value)"
}

// MARK: - Sessioni di allenamento

@Model
final class WorkoutSession {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var endedAt: Date?
    var title: String
    var programName: String
    var programDayID: String
    var note: String = ""
    /// Allenamento fatto senza Elevate (registrato da orologio o braccialetto) e completato dopo: niente timer,
    /// Live Activity né Watch, e alla fine non si salva un secondo allenamento in Salute.
    var isRetroactive: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \LoggedExercise.session) var exercises: [LoggedExercise] = []

    init(title: String, programName: String = "", programDayID: String = "") {
        self.id = UUID()
        self.startedAt = .now
        self.title = title
        self.programName = programName
        self.programDayID = programDayID
    }

    var sortedExercises: [LoggedExercise] { exercises.sorted { $0.order < $1.order } }
    var doneSets: [LoggedSet] { exercises.flatMap { $0.sets }.filter(\.done) }
    var volume: Double { doneSets.reduce(0) { $0 + $1.volume } }
    var duration: TimeInterval { (endedAt ?? .now).timeIntervalSince(startedAt) }
}

@Model
final class LoggedExercise {
    @Attribute(.unique) var id: UUID
    var exerciseKey: String
    var name: String
    var order: Int
    var repsMin: Int
    var repsMax: Int
    var unilateral: Bool
    var restSeconds: Int
    var rir: Int?
    var note: String
    var session: WorkoutSession?
    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.exercise) var sets: [LoggedSet] = []

    // Confronto con la scheda
    /// Esercizio previsto dalla routine ("" = aggiunto durante l'allenamento).
    var originalExerciseKey: String = ""
    var originalName: String = ""
    /// Posizione prevista nella routine (-1 = non previsto).
    var plannedPosition: Int = -1
    /// Id dell'esercizio pianificato nella routine.
    var plannedExerciseID: String = ""
    /// Nota valida solo per questo allenamento.
    var sessionNote: String = ""
    /// Il peso è per lato (vale per esercizi a due braccia/gambe con due attrezzi, es. manubri).
    var perSideLoad: Bool = false
    /// Postazione usata (`Station.id`; "" = non indicata, come tutte le sessioni registrate prima).
    /// Una stringa e non una relazione: eliminare una postazione non tocca lo storico.
    var stationID: String = ""
    /// "Non confrontare": esclusa da serie precedenti, frecce, regressione e grafico.
    var excludeFromComparison: Bool = false
    /// Superset (copiato dalla scheda o scelto durante l'allenamento; "" = nessuno).
    var supersetGroup: String = ""

    init(exercise: Exercise, order: Int, plan: PlannedExercise?) {
        self.id = UUID()
        self.exerciseKey = exercise.key
        self.name = exercise.fullName
        self.order = order
        self.repsMin = plan?.repsMin ?? 8
        self.repsMax = plan?.repsMax ?? 12
        self.unilateral = plan?.unilateral ?? exercise.unilateral
        self.restSeconds = plan?.restSeconds ?? 90
        self.rir = plan?.rir
        self.note = ""
        self.perSideLoad = exercise.perSideLoad
        if let plan {
            self.originalExerciseKey = plan.exerciseKey
            self.originalName = exercise.fullName
            self.plannedPosition = order
            self.plannedExerciseID = plan.id.uuidString
            self.supersetGroup = plan.supersetGroup
        }
    }

    /// true se in questo allenamento hai fatto un esercizio diverso da quello della scheda.
    var isSwapped: Bool { !originalExerciseKey.isEmpty && originalExerciseKey != exerciseKey }

    var sortedSets: [LoggedSet] { sets.sorted { $0.index < $1.index } }

    var target: String {
        var text = "\(sets.count) × \(repsLabel(min: repsMin, max: repsMax, unilateral: unilateral)) · \(restLabel(restSeconds))"
        if let rir { text += " · \(rirLabel(rir))" }
        return text
    }

    /// Miglior 1RM stimato tra le serie fatte.
    var bestEstimated1RM: Double? {
        sets.filter(\.done).compactMap { $0.estimated1RM }.max()
    }
}

@Model
final class LoggedSet {
    @Attribute(.unique) var id: UUID
    var index: Int
    var weight: Double?
    var reps: Int?
    var done: Bool
    var completedAt: Date?
    /// (vecchio campo RPE, non più usato)
    var rpe: Double?
    /// Ripetizioni in riserva registrate (nil = non indicato).
    var rir: Int?
    /// Serie portata a cedimento (oltre RIR 0).
    var failure: Bool = false
    /// Obiettivo della scheda per questa serie.
    var targetMin: Int?
    var targetMax: Int?
    /// -1 = cedimento, 0…5, nil = nessuno.
    var targetRIR: Int?
    var exercise: LoggedExercise?
    /// Mezza ripetizione in più (es. 8½).
    var halfRep: Bool = false
    /// Nota su questa singola serie.
    var note: String = ""
    /// Lato destro, per gli esercizi unilaterali (il lato sinistro usa weight/reps).
    var weightRight: Double?
    var repsRight: Int?
    var halfRepRight: Bool = false
    /// Negli unilaterali: RIR e completamento di ciascun lato (la serie è fatta quando lo sono entrambi).
    var rirRight: Int?
    var failureRight: Bool = false
    var doneLeft: Bool = false
    var doneRight: Bool = false
    /// Ripetizioni fatte dopo una pausa breve per riprendere fiato (es. 8+1): non è una tecnica.
    var breathReps: [Int] = []
    /// Tecnica di intensità (rawValue di IntensityTechnique, "" = nessuna) e tecnica prevista dalla scheda.
    var techniqueRaw: String = ""
    var targetTechniqueRaw: String = ""
    /// Mini-serie (rest-pause, myo-reps), ripetizioni parziali o ripetizioni di ogni scalata (drop set).
    var extraReps: [Int] = []
    /// Peso di ogni scalata del drop set.
    var dropWeights: [Double] = []
    /// Secondi di pausa tra le parti (tecnica o rep dopo pausa).
    var pauseSeconds: Int?

    init(index: Int) {
        self.id = UUID()
        self.index = index
        self.done = false
    }

    private var isUnilateral: Bool { exercise?.unilateral ?? false }

    var technique: IntensityTechnique {
        get { IntensityTechnique(rawValue: techniqueRaw) ?? .none }
        set { techniqueRaw = newValue.rawValue }
    }

    /// Volume aggiunto da tecnica e rep dopo pausa, per un lato.
    private var extraVolume: Double {
        let w = weight ?? 0
        var v = Double(breathReps.reduce(0, +)) * w
        switch technique {
        case .none: break
        case .restPause, .myoReps: v += Double(extraReps.reduce(0, +)) * w
        case .partials: v += Double(extraReps.reduce(0, +)) * w * 0.5
        case .dropSet:
            for (i, r) in extraReps.enumerated() {
                v += Double(r) * (dropWeights.indices.contains(i) ? dropWeights[i] : w)
            }
        }
        return v
    }

    /// Peso della serie nella fatica muscolare: tecnica > RIR (lato più vicino al cedimento negli unilaterali).
    var fatigueWeight: Double {
        if technique != .none {
            let blocks = technique == .partials ? min(extraReps.filter { $0 > 0 }.count, 1) : extraReps.filter { $0 > 0 }.count
            return 1.3 + technique.perBlock * Double(blocks)
        }
        func base(_ rir: Int?, _ failure: Bool) -> Double {
            if failure { return 1.25 }
            switch rir {
            case .some(0): return 1.15
            case .some(1): return 1.05
            case .some(2), .none: return 1.0
            case .some(3): return 0.85
            default: return 0.7
            }
        }
        let left = base(rir, failure)
        guard isUnilateral else { return left }
        return max(left, base(rirRight, failureRight))
    }

    /// Ripetizioni con l'eventuale mezza (8½ = 8,5).
    var repsValue: Double? { reps.map { Double($0) + (halfRep ? 0.5 : 0) } }
    var repsRightValue: Double? { repsRight.map { Double($0) + (halfRepRight ? 0.5 : 0) } }

    /// Kg × ripetizioni della serie: somma dei due lati negli unilaterali, × 2 se il peso è per lato.
    var volume: Double {
        let left = (weight ?? 0) * (repsValue ?? 0)
        if isUnilateral {
            return left + (weightRight ?? weight ?? 0) * (repsRightValue ?? 0) + extraVolume * 2
        }
        return (left + extraVolume) * ((exercise?.perSideLoad ?? false) ? 2 : 1)
    }

    /// Formula di Epley (negli unilaterali vale il lato migliore).
    var estimated1RM: Double? {
        func epley(_ w: Double?, _ r: Double?) -> Double? {
            guard let w, let r, r > 0, w > 0 else { return nil }
            return r == 1 ? w : w * (1 + r / 30)
        }
        let left = epley(weight, repsValue)
        guard isUnilateral else { return left }
        let right = epley(weightRight ?? weight, repsRightValue)
        return [left, right].compactMap { $0 }.max()
    }

    var label: String {
        let t = techniqueSuffix
        let e = technique == .none ? effortLabel(rir, failure) : ""
        if isUnilateral && (repsRight != nil || weightRight != nil) {
            let eRight = technique == .none ? effortLabel(rirRight, failureRight) : ""
            return "Sx \(sideLabel(weight, reps, halfRep))\(breathSuffix)\(e) · Dx \(sideLabel(weightRight ?? weight, repsRight, halfRepRight))\(breathSuffix)\(eRight)\(t)"
        }
        return sideLabel(weight, reps, halfRep) + breathSuffix + t + e
    }

    /// "+1" per le rep dopo una pausa breve.
    var breathSuffix: String {
        breathReps.filter { $0 > 0 }.map { "+\($0)" }.joined()
    }

    /// Parti della tecnica, es. " + 3 + 2 · RP (15'')", " ↓ 60 kg × 6 · DS".
    var techniqueSuffix: String {
        guard technique != .none else { return "" }
        // una pausa salvata per drop set o parziali resta nei dati ma non si mostra
        let pause = technique.hasPause ? (pauseSeconds.map { " (\($0)'')" } ?? "") : ""
        let parts: String
        switch technique {
        case .dropSet:
            parts = extraReps.enumerated().map { i, r in
                let w = dropWeights.indices.contains(i) ? formatKg(dropWeights[i]) : "–"
                return " ↓ \(w) × \(r)"
            }.joined()
        case .partials:
            parts = extraReps.filter { $0 > 0 }.map { " + \($0) parz." }.joined()
        default:
            parts = extraReps.filter { $0 > 0 }.map { " + \($0)" }.joined()
        }
        return "\(parts) · \(technique.short)\(pause)"
    }

    private func effortLabel(_ rir: Int?, _ failure: Bool) -> String {
        failure ? " · ced." : (rir.map { " · RIR \($0)" } ?? "")
    }

    private func sideLabel(_ w: Double?, _ r: Int?, _ half: Bool) -> String {
        let wText = w.map { formatKg($0) } ?? "–"
        return "\(wText) × \(formatReps(r, half: half))"
    }
}

// MARK: - Tecniche di intensità

enum IntensityTechnique: String, CaseIterable, Identifiable {
    case none = ""
    case restPause, dropSet, myoReps, partials
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "Nessuna"
        case .restPause: return "Rest-pause"
        case .dropSet: return "Drop set"
        case .myoReps: return "Myo-reps"
        case .partials: return "Parziali"
        }
    }

    var short: String {
        switch self {
        case .none: return ""
        case .restPause: return "RP"
        case .dropSet: return "DS"
        case .myoReps: return "MR"
        case .partials: return "PZ"
        }
    }

    var explanation: String {
        switch self {
        case .none: return "Serie normale: indica il RIR."
        case .restPause: return "Arrivi al cedimento, pausa breve (10–20 s) e altre ripetizioni con lo stesso peso."
        case .dropSet: return "Arrivi al cedimento e continui subito con un peso più basso, una o più volte."
        case .myoReps: return "Mini-serie da poche ripetizioni con lo stesso peso, separate da pochi respiri. Segna solo le mini-serie."
        case .partials: return "Dopo il cedimento aggiungi ripetizioni a range ridotto."
        }
    }

    /// Fatica aggiunta da ogni mini-serie / scalata (la serie con tecnica parte da 1,3).
    var perBlock: Double {
        switch self {
        case .none: return 0
        case .restPause, .dropSet, .myoReps: return 0.4
        case .partials: return 0.25
        }
    }

    var color: Color {
        switch self {
        case .none: return Theme.textSecondary
        case .restPause: return Theme.azure
        case .dropSet: return Theme.text
        case .myoReps: return Theme.blueLight
        case .partials: return Theme.brand
        }
    }

    /// Le mini-serie usano lo stesso peso (tutte tranne il drop set).
    var sameWeight: Bool { self != .dropSet }

    /// Solo rest-pause e myo-reps hanno una pausa tra le parti: drop set e parziali continuano subito.
    var hasPause: Bool { self == .restPause || self == .myoReps }
}

// MARK: - Formattazione

func repsLabel(min: Int, max: Int, unilateral: Bool) -> String {
    let base = min == max ? "\(min)" : "\(min)–\(max)"
    return unilateral ? "\(base) / lato" : base
}

/// "8", "8½", "½" o "–".
func formatReps(_ reps: Int?, half: Bool) -> String {
    guard let reps else { return half ? "½" : "–" }
    if !half { return "\(reps)" }
    return reps == 0 ? "½" : "\(reps)½"
}

func restLabel(_ seconds: Int) -> String {
    if seconds < 120 && seconds % 60 != 0 || seconds < 60 { return "\(seconds)''" }
    if seconds == 60 { return "60''" }
    let m = seconds / 60, s = seconds % 60
    return s == 0 ? "\(m)'" : "\(m)'\(s)''"
}

func formatKg(_ kg: Double) -> String {
    kg.rounded() == kg ? "\(Int(kg)) kg" : String(format: "%.1f kg", kg)
}

func formatDuration(_ t: TimeInterval) -> String {
    let total = Int(t)
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

func formatRPE(_ v: Double) -> String {
    v.rounded() == v ? "\(Int(v))" : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
}

// MARK: - Cambi rispetto alla scheda

/// Posizione (1, 2, 3…) di ogni esercizio della routine: com'era prevista e com'è stata fatta.
struct OrderChange {
    let planned: Int
    let actual: Int
}

extension WorkoutSession {
    /// Esercizi previsti dalla routine, nell'ordine in cui li hai fatti.
    var plannedExercisesAsDone: [LoggedExercise] {
        sortedExercises.filter { $0.plannedPosition >= 0 }
    }

    /// Cambio d'ordine di un esercizio (nil se è nella posizione prevista).
    func orderChange(for exercise: LoggedExercise) -> OrderChange? {
        guard exercise.plannedPosition >= 0 else { return nil }
        let done = plannedExercisesAsDone
        let planned = done.sorted { $0.plannedPosition < $1.plannedPosition }
        guard let actual = done.firstIndex(where: { $0.id == exercise.id }),
              let expected = planned.firstIndex(where: { $0.id == exercise.id }),
              actual != expected else { return nil }
        return OrderChange(planned: expected + 1, actual: actual + 1)
    }

    var swappedExercises: [LoggedExercise] { sortedExercises.filter(\.isSwapped) }

    var hasOrderChanges: Bool {
        plannedExercisesAsDone.contains { orderChange(for: $0) != nil }
    }

    var hasRoutineChanges: Bool { !swappedExercises.isEmpty || hasOrderChanges }
}
