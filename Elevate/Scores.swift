import Foundation
import HealthKit

/// Un pezzo del punteggio, mostrato all'utente: niente scatole nere.
struct ScoreFactor: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    /// 0–100, quanto è "buono" questo fattore.
    let score: Double
    /// Peso nel totale (0 = solo informativo).
    let weight: Double
}

struct Score {
    let value: Double
    let factors: [ScoreFactor]
    var note: String? = nil
    /// Calcolato senza uno dei dati principali (per il recupero: senza la VFC della notte).
    var isPartial = false
    var percent: Int { Int(value.rounded()) }
}

enum ScoreKind: String, Identifiable, CaseIterable {
    case strain, recovery, sleep, stress
    var id: String { rawValue }

    var title: String {
        switch self {
        case .strain: return "Sforzo"
        case .recovery: return "Recupero"
        case .sleep: return "Sonno"
        case .stress: return "Stress"
        }
    }

    var icon: String {
        switch self {
        case .strain: return "flame.fill"
        case .recovery: return "leaf.fill"
        case .sleep: return "bed.double.fill"
        case .stress: return "gauge.with.needle"
        }
    }

    /// Spiegazione lunga, mostrata con il pulsante (i).
    var explanation: String {
        switch self {
        case .strain:
            return """
            Lo sforzo misura quanto hai caricato il corpo oggi, da 0 a 100%. Si accumula durante la giornata dal \
            battito, rispetto alla tua frequenza massima. Durante gli allenamenti ogni minuto conta, e conta di più \
            quanto più il cuore è vicino alla massima: un minuto all'80% vale circa sei minuti al 50%. Fuori dagli \
            allenamenti contano, poco, solo i minuti con il cuore sopra il 54% della massima. Gli allenamenti senza \
            battito sono stimati dalla durata. La scala è logaritmica: passare da 70 a 80% è molto più faticoso che \
            da 20 a 30%.

            L'intervallo di sforzo ottimale dipende dal recupero di oggi: con un recupero alto puoi permetterti \
            più carico, con un recupero basso conviene restare bassi. Superarlo di molto peggiora il recupero di domani.
            """
        case .recovery:
            return """
            Il recupero dice quanto il tuo corpo è pronto oggi, confrontando i segnali della notte con il tuo \
            normale degli ultimi 30 giorni. Non esiste un valore "buono" assoluto: conta dove ti trovi rispetto a te stesso.

            Pesano, in ordine: la variabilità cardiaca (HRV, più alta del solito = meglio), la frequenza a riposo \
            (più bassa = meglio), la frequenza respiratoria (più bassa = meglio), la temperatura del polso (uno \
            scostamento in più o in meno è un segnale di stress o malattia) e, in piccola parte, il sonno. \
            Un sonno scarso abbassa il recupero solo se anche gli altri segnali lo confermano.
            """
        case .sleep:
            return """
            Il punteggio di sonno confronta quanto hai dormito con quanto ti serve. Il tuo fabbisogno di stanotte \
            è il fabbisogno di base (impostazioni) più una parte del debito di sonno accumulato negli ultimi 7 giorni \
            e un extra se ieri lo sforzo è stato alto.

            La durata pesa per il 60%. Il resto viene dalla qualità: sonno profondo e REM rispetto al tuo normale, \
            efficienza (tempo dormito sul tempo a letto), calo della frequenza cardiaca durante la notte e \
            regolarità degli orari.
            """
        case .stress:
            return """
            Lo stress è stimato dalla frequenza cardiaca e dalla variabilità cardiaca durante la giornata, escludendo \
            gli allenamenti. Più il cuore batte sopra la tua frequenza a riposo senza che ti stia muovendo, più il \
            livello sale; una HRV sotto il tuo normale lo alza ulteriormente.

            Fasce: ridotto sotto 25, moderato tra 25 e 50, elevato sopra 50. Il punteggio del giorno è la media; \
            vengono mostrati anche lo stress a riposo (da sveglio, senza attività) e quello durante il sonno.
            """
        }
    }
}

struct ZoneMinutes: Identifiable {
    let zone: Int
    let minutes: Int
    var id: Int { zone }
}

/// Fascia "normale" di un valore rispetto alla tua storia: media ± 1 deviazione.
struct NormBand {
    let mean: Double
    let low: Double
    let high: Double

    init?(_ values: [Double]) {
        guard values.count >= 3, let m = values.mean else { return nil }
        let sd = values.stdDev ?? 0
        mean = m
        low = m - sd
        high = m + sd
    }

    enum Position { case below, inside, above }
    func position(of value: Double) -> Position {
        value < low ? .below : (value > high ? .above : .inside)
    }
}

enum ScoreEngine {
    static func clamp(_ x: Double) -> Double { min(100, max(0, x)) }

    /// z-score → 0–100 (media = 50, +2 deviazioni = 90).
    static func fromZ(_ z: Double) -> Double { clamp(50 + 20 * z) }

    /// Posizione del valore nella tua storia (0 = il più basso mai visto, 100 = il più alto),
    /// mischiata con lo z-score per non saltare troppo con pochi dati.
    static func rank(_ value: Double, in history: [Double], higherIsBetter: Bool) -> Double {
        guard history.count >= 3, let mean = history.mean else { return 50 }
        let below = history.filter { $0 < value }.count
        let equal = history.filter { $0 == value }.count
        var percentile = (Double(below) + Double(equal) / 2) / Double(history.count) * 100
        var z = fromZ((value - mean) / max(history.stdDev ?? 1, 0.0001))
        if !higherIsBetter { percentile = 100 - percentile; z = 100 - z }
        return clamp(0.65 * percentile + 0.35 * z)
    }

    static func weighted(_ factors: [ScoreFactor]) -> Score? {
        let total = factors.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return nil }
        // clamp: con tutti i fattori a 100 l'arrotondamento dei Double darebbe 100.00000000000001
        let value = clamp(factors.reduce(0) { $0 + $1.score * $1.weight } / total)
        return Score(value: value, factors: factors)
    }

    /// Oggi o ieri rispetto a `now` (iniettato per i test).
    private static func isRecent(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        if calendar.isDate(date, inSameDayAs: now) { return true }
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return calendar.isDate(date, inSameDayAs: yesterday)
    }

    // MARK: Sonno

    /// Fabbisogno di stanotte: base + 1/4 del debito degli ultimi 7 giorni (max 1 h) + extra per sforzo alto ieri.
    static func sleepNeed(base: TimeInterval, history: [SleepNight], before date: Date, strainYesterday: Double?,
                          calendar: Calendar = .current) -> TimeInterval {
        let debt = sleepDebt(base: base, history: history, before: date, calendar: calendar)
        var need = base + min(max(debt, 0) / 4, 3600)
        if let s = strainYesterday, s > 60 { need += TimeInterval((s - 60) / 40 * 1800) }   // fino a +30 min
        return need
    }

    /// Debito di sonno degli ultimi 7 giorni prima di `date` (positivo = hai dormito meno del fabbisogno di base).
    static func sleepDebt(base: TimeInterval, history: [SleepNight], before date: Date,
                          calendar: Calendar = .current) -> TimeInterval {
        guard let from = calendar.date(byAdding: .day, value: -7, to: date) else { return 0 }
        let nights = history.filter { $0.date >= from && $0.date < date }
        guard !nights.isEmpty else { return 0 }
        return nights.reduce(0) { $0 + (base - $1.asleep) }
    }

    /// Calo della frequenza cardiaca nel sonno rispetto alla media diurna (es. 30%).
    static func heartRateDip(night: SleepNight, heartRate: [IntradayPoint]) -> Double? {
        let inNight = heartRate.filter { $0.date >= night.start && $0.date < night.end }.map(\.avg)
        let day = heartRate.filter { $0.date < night.start && $0.date >= night.start.addingTimeInterval(-16 * 3600) }.map(\.avg)
        guard let n = inNight.mean, let d = day.mean, d > 0, inNight.count >= 10, day.count >= 10 else { return nil }
        return (d - n) / d
    }

    static func sleep(night: SleepNight?, history: [SleepNight], need: TimeInterval,
                      heartRate: [IntradayPoint] = [], requireRecent: Bool = true,
                      now: Date = .now, calendar: Calendar = .current) -> Score? {
        guard let night, !requireRecent || isRecent(night.date, now: now, calendar: calendar), night.asleep > 0 else { return nil }
        var factors: [ScoreFactor] = []
        let asleep = night.asleep
        let previous = history.filter { $0.date < night.date }.suffix(30)

        factors.append(ScoreFactor(
            name: "Durata",
            detail: "\(asleep.hoursMinutes) su un fabbisogno di \(need.hoursMinutes)",
            score: clamp(asleep / need * 100),
            weight: 0.6
        ))

        if night.hasStages {
            let deep = night.total(.deep), rem = night.total(.rem)
            let deepHist = previous.filter(\.hasStages).map { $0.total(.deep) }
            let remHist = previous.filter(\.hasStages).map { $0.total(.rem) }
            let deepScore = deepHist.count >= 3 ? rank(deep, in: deepHist, higherIsBetter: true) : clamp(deep / (0.18 * need) * 100)
            let remScore = remHist.count >= 3 ? rank(rem, in: remHist, higherIsBetter: true) : clamp(rem / (0.22 * need) * 100)
            factors.append(ScoreFactor(
                name: "Sonno profondo",
                detail: "\(deep.hoursMinutes)" + (deepHist.mean.map { " · tuo normale \($0.hoursMinutes)" } ?? ""),
                score: deepScore, weight: 0.1))
            factors.append(ScoreFactor(
                name: "Sonno REM",
                detail: "\(rem.hoursMinutes)" + (remHist.mean.map { " · tuo normale \($0.hoursMinutes)" } ?? ""),
                score: remScore, weight: 0.08))
        }

        let inBed = night.end.timeIntervalSince(night.start)
        if inBed > 0 {
            let efficiency = asleep / inBed
            factors.append(ScoreFactor(
                name: "Efficienza",
                detail: "Hai dormito il \(Int((efficiency * 100).rounded()))% del tempo a letto",
                score: clamp((efficiency - 0.75) / 0.20 * 100),
                weight: 0.07
            ))
        }

        if let dip = heartRateDip(night: night, heartRate: heartRate) {
            factors.append(ScoreFactor(
                name: "Calo della frequenza cardiaca",
                detail: "\(Int((dip * 100).rounded()))% più bassa che di giorno (ottimo dal 25%)",
                score: clamp(dip / 0.30 * 100),
                weight: 0.07
            ))
        }

        let bedtimes = previous.suffix(14).map { $0.minutesFromEvening($0.start) }
        if bedtimes.count >= 3, let usual = bedtimes.mean {
            let diff = abs(night.minutesFromEvening(night.start) - usual)
            factors.append(ScoreFactor(
                name: "Regolarità",
                detail: "A letto \(Int(diff.rounded())) min di scarto dal tuo solito orario",
                score: clamp(100 - diff / 90 * 100),
                weight: 0.08
            ))
        }
        return weighted(factors)
    }

    // MARK: Recupero

    /// Nomi dei due fattori principali del recupero: servono anche per sapere quale dei due manca.
    static let hrvFactor = "HRV"
    static let restingHRFactor = "Frequenza a riposo"

    /// `*History` = valori dei giorni precedenti (fino a 30), `*Today` = valore di oggi.
    static func recovery(hrv: Double?, hrvHistory: [Double],
                         restingHR: Double?, rhrHistory: [Double],
                         respiratory: Double? = nil, respHistory: [Double] = [],
                         temperature: Double? = nil, tempHistory: [Double] = [],
                         sleep: Score?) -> Score? {
        var factors: [ScoreFactor] = []

        if let hrv, hrvHistory.count >= 3 {
            factors.append(ScoreFactor(
                name: hrvFactor,
                detail: "\(Metric.hrv.format(hrv)) · tuo normale \(Metric.hrv.format(hrvHistory.mean ?? hrv))",
                score: rank(hrv, in: hrvHistory, higherIsBetter: true),
                weight: 0.45))
        }
        if let restingHR, rhrHistory.count >= 3 {
            factors.append(ScoreFactor(
                name: restingHRFactor,
                detail: "\(Metric.restingHR.format(restingHR)) · tuo normale \(Metric.restingHR.format(rhrHistory.mean ?? restingHR))",
                score: rank(restingHR, in: rhrHistory, higherIsBetter: false),
                weight: 0.30))
        }
        guard !factors.isEmpty else { return nil }

        if let respiratory, respHistory.count >= 3 {
            factors.append(ScoreFactor(
                name: "Frequenza respiratoria",
                detail: "\(Metric.respiratoryRate.format(respiratory)) · tuo normale \(Metric.respiratoryRate.format(respHistory.mean ?? respiratory))",
                score: rank(respiratory, in: respHistory, higherIsBetter: false),
                weight: 0.10))
        }
        if let temperature, tempHistory.count >= 3, let m = tempHistory.mean {
            let sd = max(tempHistory.stdDev ?? 0.2, 0.15)
            let dev = abs(temperature - m) / sd
            factors.append(ScoreFactor(
                name: "Temperatura del polso",
                detail: String(format: "%+.1f °C rispetto al tuo normale", temperature - m).replacingOccurrences(of: ".", with: ","),
                score: clamp(100 - max(dev - 0.5, 0) * 35),
                weight: 0.05))
        }
        if let sleep {
            // il sonno conta poco e soprattutto quando è davvero scarso
            factors.append(ScoreFactor(
                name: "Sonno",
                detail: "Punteggio sonno \(sleep.percent)%",
                score: clamp(40 + sleep.value * 0.6),
                weight: 0.10))
        }
        guard var score = weighted(factors) else { return nil }
        // senza uno dei due fattori principali (VFC 45%, FC a riposo 30%) il punteggio poggia sull'altro: si dice
        // (qui almeno uno dei due c'è, altrimenti il guard sopra ha già restituito nil)
        if !factors.contains(where: { $0.name == hrvFactor }) {
            score.isPartial = true
            score.note = "Parziale: manca la VFC della notte, quindi il recupero si basa su frequenza a riposo e sonno."
        } else if !factors.contains(where: { $0.name == restingHRFactor }) {
            score.isPartial = true
            score.note = "Parziale: manca la frequenza a riposo, quindi il recupero si basa su VFC e sonno."
        }
        return score
    }

    /// Intervallo di sforzo consigliato oggi, dal recupero (es. recupero 88 → 41–78%).
    static func optimalStrain(recovery: Double?) -> ClosedRange<Double>? {
        guard let r = recovery else { return nil }
        return (r * 0.466).rounded()...(r * 0.886).rounded()
    }

    // MARK: Sforzo

    // Lo sforzo conta ogni minuto in base alla frequenza cardiaca rispetto alla massima:
    // - durante gli allenamenti il peso è continuo, exp(6 × (FC/FCmax − 0,5)): 1 punto al minuto al 50%,
    //   circa 1,8 al 60%, 3,3 al 70%, 6 all'80%, 11 al 90%; conta anche sotto il 50% (una camminata pesa poco, non zero);
    // - fuori dagli allenamenti contano solo i minuti con il cuore sopra il 54% della massima, 3 punti l'uno;
    // - il punteggio è 100 × (1 − e^(−carico/250)): logaritmico, salire costa sempre di più.
    // Parametri tarati su 33 giorni dei miei dati (4/10–10/11/2026) contro lo sforzo di Bevel: errore medio
    // 6,8 punti, 5,7–9,3 su giorni non usati per la taratura. Vanno cambiati insieme, rifacendo la taratura.
    static let strainBucket: TimeInterval = 600
    static let strainIntensity = 6.0
    static let strainScale = 250.0
    static let strainActiveThreshold = 0.54
    static let strainActiveWeight = 3.0

    /// Punti di un minuto di allenamento alla frazione `p` della frequenza massima.
    static func strainWeight(_ p: Double) -> Double { exp(strainIntensity * (p - 0.5)) }

    static func strainValue(load: Double) -> Double { 100 * (1 - exp(-load / strainScale)) }

    /// Carico interno (punti) che corrisponde a un punteggio di sforzo: l'inverso di `strainValue`.
    static func strainLoad(value: Double) -> Double {
        value >= 99.9 ? 5 * strainScale : -strainScale * log(1 - value / 100)
    }

    /// Età usata quando Salute non ci dà la data di nascita.
    static let assumedAge = 30

    /// Frequenza massima: quella scelta nelle Impostazioni, altrimenti 220 − età (`assumedAge` se l'età manca).
    static func maxHeartRate(age: Int?, custom: Double) -> Double {
        custom > 0 ? custom : Double(220 - (age ?? assumedAge))
    }

    /// La frequenza massima è stimata con `assumedAge`: nessun valore a mano e nessuna età da Salute.
    static func maxHeartRateIsAssumed(age: Int?, custom: Double) -> Bool {
        custom <= 0 && age == nil
    }

    /// Da dove viene il carico di una giornata (punti interni, prima della curva logaritmica).
    struct StrainLoad: Equatable {
        /// Battito durante gli allenamenti.
        var workout = 0.0, workoutMinutes = 0.0
        /// Minuti con il cuore sopra la soglia fuori dagli allenamenti.
        var active = 0.0, activeMinutes = 0.0
        /// Allenamenti senza battito, stimati dalla durata.
        var estimated = 0.0, estimatedMinutes = 0.0
        /// Calorie attive: solo nei giorni senza nessun battito.
        var energy = 0.0
        var total: Double { workout + active + estimated + energy }
    }

    static func strainLoad(heartRate: [IntradayPoint], maxHR: Double, activeEnergy: Double?,
                           workouts: [HealthWorkout] = []) -> StrainLoad {
        // Blocchi da 10 minuti: i giorni passati arrivano già così, quello di oggi (un punto al minuto) si
        // raggruppa. Così lo stesso giorno dà lo stesso sforzo oggi e quando diventa ieri.
        var sums: [Int: (total: Double, count: Int)] = [:]
        for p in heartRate {
            let key = Int((p.date.timeIntervalSinceReferenceDate / strainBucket).rounded(.down))
            let old = sums[key] ?? (0, 0)
            sums[key] = (old.total + p.avg, old.count + 1)
        }
        let buckets = sums.map { key, sum in
            (start: Date(timeIntervalSinceReferenceDate: Double(key) * strainBucket), bpm: sum.total / Double(sum.count))
        }
        func overlap(_ w: HealthWorkout, _ start: Date) -> TimeInterval {
            max(0, min(w.endDate, start.addingTimeInterval(strainBucket)).timeIntervalSince(max(w.startDate, start)))
        }
        let top = max(maxHR, 1)
        var load = StrainLoad()
        var measured: [HealthWorkout] = []
        for w in workouts {
            // con il battito per almeno metà della durata l'allenamento si misura, altrimenti si stima
            let covered = buckets.reduce(0.0) { $0 + overlap(w, $1.start) }
            if w.duration > 0, covered >= w.duration / 2 {
                measured.append(w)
            } else if let warm = w.warmupMinutes, let played = w.playedMinutes {
                // partita inserita a mano: riscaldamento al 65% della massima, minuti in campo all'85%
                load.estimated += warm * strainWeight(0.65) + played * strainWeight(0.85)
                load.estimatedMinutes += warm + played
            } else {
                // battito medio dell'allenamento se c'è, altrimenti il 50% (come una seduta di pesi)
                let p = w.averageBPM.map { $0 / top } ?? 0.5
                load.estimated += w.duration / 60 * strainWeight(p)
                load.estimatedMinutes += w.duration / 60
            }
        }
        for b in buckets {
            let p = b.bpm / top
            let inWorkout = min(strainBucket, measured.reduce(0.0) { $0 + overlap($1, b.start) }) / 60
            let outside = strainBucket / 60 - inWorkout
            load.workout += inWorkout * strainWeight(p)
            load.workoutMinutes += inWorkout
            if p >= strainActiveThreshold {
                load.active += outside * strainActiveWeight
                load.activeMinutes += outside
            }
        }
        // senza battito in tutto il giorno restano le calorie attive (48 kcal = 1 punto)
        if buckets.isEmpty, let activeEnergy { load.energy = activeEnergy / 48 }
        return load
    }

    /// `maxHRAssumed`: la frequenza massima è stimata con l'età presunta, e la nota lo dice.
    static func strain(heartRate: [IntradayPoint], maxHR: Double,
                       activeEnergy: Double?, workouts: [HealthWorkout] = [], maxHRAssumed: Bool = false) -> Score? {
        guard !heartRate.isEmpty || activeEnergy != nil || !workouts.isEmpty else { return nil }
        let load = strainLoad(heartRate: heartRate, maxHR: maxHR, activeEnergy: activeEnergy, workouts: workouts)
        func factor(_ name: String, _ detail: String, _ points: Double) -> ScoreFactor {
            ScoreFactor(name: name, detail: "\(detail) · \(Int(points.rounded())) punti",
                        score: load.total > 0 ? points / load.total * 100 : 0, weight: 0)
        }
        func minutes(_ m: Double) -> String { "\(Int(m.rounded())) min" }
        var factors = [
            factor("Allenamenti", minutes(load.workoutMinutes), load.workout),
            factor("Resto della giornata",
                   "\(minutes(load.activeMinutes)) sopra \(Int((strainActiveThreshold * maxHR).rounded())) bpm", load.active),
        ]
        if load.estimatedMinutes > 0 {
            factors.append(factor("Allenamenti senza battito", "\(minutes(load.estimatedMinutes)) stimati", load.estimated))
        }
        if let activeEnergy, load.energy > 0 {
            factors.append(factor("Calorie attive", "\(Int(activeEnergy)) kcal", load.energy))
        }
        let assumed = maxHRAssumed ? ", stimata con un'età di \(assumedAge) anni" : ""
        return Score(value: strainValue(load: load.total), factors: factors,
                     note: "Carico \(Int(load.total.rounded())) punti · frequenza massima \(Int(maxHR)) bpm\(assumed).")
    }

    static func minutesBetween(_ points: [IntradayPoint]) -> Int {
        guard points.count > 1 else { return 1 }
        let seconds = points[1].date.timeIntervalSince(points[0].date)
        return max(1, Int((seconds / 60).rounded()))
    }

    // MARK: Stress

    struct StressPoint: Identifiable {
        let date: Date
        let value: Double
        /// true = durante un allenamento (non conta nello stress).
        let isWorkout: Bool
        let isSleep: Bool
        var id: Date { date }
    }

    struct StressResult {
        let points: [StressPoint]
        let latest: Double?
        let max: Double?
        let min: Double?
        let mean: Double?
        /// Media da sveglio, fuori dagli allenamenti.
        let awake: Double?
        let sleeping: Double?
        /// Minuti in ciascuna fascia: ridotto, moderato, elevato.
        let minutes: (low: Int, moderate: Int, high: Int)
        var level: String {
            guard let latest else { return "—" }
            return latest < 25 ? "Ridotto" : (latest < 50 ? "Medio" : "Elevato")
        }
    }

    /// Stress per intervallo: 11 + 52 × (FC − FC a riposo) / FC a riposo, corretto con l'HRV rispetto al tuo normale.
    /// Taratura: a riposo nel sonno ~10–15, a 76 bpm con riposo 44 ≈ 49.
    static func stress(heartRate: [IntradayPoint], restingHR: Double?, hrvToday: Double?, hrvHistory: [Double],
                       workouts: [HealthWorkout], night: SleepNight?) -> StressResult? {
        guard !heartRate.isEmpty, let rhr = restingHR, rhr > 0 else { return nil }
        var hrvAdjust = 0.0
        if let h = hrvToday, let m = hrvHistory.mean, m > 0 {
            hrvAdjust = clamp(50 + (m - h) / m * 100) - 50   // HRV bassa → +, alta → −
            hrvAdjust *= 0.3
        }
        let step = minutesBetween(heartRate)
        var low = 0, mod = 0, high = 0
        let points: [StressPoint] = heartRate.map { p in
            let inWorkout = workouts.contains { p.date >= $0.startDate.addingTimeInterval(-300) && p.date <= $0.endDate.addingTimeInterval(900) }
            let inSleep = night.map { p.date >= $0.start && p.date < $0.end } ?? false
            let raw = 11.5 + (p.avg - rhr) / rhr * 51.6 + hrvAdjust
            let v = clamp(raw)
            if !inWorkout {
                if v < 25 { low += step } else if v < 50 { mod += step } else { high += step }
            }
            return StressPoint(date: p.date, value: v, isWorkout: inWorkout, isSleep: inSleep)
        }
        let valid = points.filter { !$0.isWorkout }
        let vals = valid.map(\.value)
        return StressResult(points: points,
                            latest: valid.last?.value,
                            max: vals.max(), min: vals.min(), mean: vals.mean,
                            awake: valid.filter { !$0.isSleep }.map(\.value).mean,
                            sleeping: valid.filter(\.isSleep).map(\.value).mean,
                            minutes: (low, mod, high))
    }

    // MARK: Energia

    /// Energia residua stimata: parte da sonno+recupero, scende con le ore da sveglio e con lo sforzo.
    static func energy(recovery: Double?, sleep: Double?, strain: Double?, wakeTime: Date?, now: Date = .now) -> Double? {
        guard recovery != nil || sleep != nil else { return nil }
        let start = ((recovery ?? sleep ?? 50) + (sleep ?? recovery ?? 50)) / 2
        let awake = wakeTime.map { max(0, now.timeIntervalSince($0) / 3600) } ?? 8
        let decay = min(awake / 16, 1) * 0.8
        return clamp(start * (1 - decay) - (strain ?? 0) * 0.3)
    }

    // MARK: Coaching

    static func coaching(strain: Score?, recovery: Score?, sleep: Score?) -> String {
        guard let recovery else {
            if let sleep {
                return sleep.value >= 70
                    ? "Hai dormito bene. Mancano HRV o frequenza a riposo di oggi per stimare il recupero."
                    : "Notte sotto il tuo fabbisogno. Mancano HRV o frequenza a riposo per stimare il recupero."
            }
            return "Non ci sono ancora abbastanza dati per oggi. Indossa il tuo orologio o braccialetto anche di notte e controlla che sincronizzi con Salute."
        }
        var text: String
        let poorSleep = (sleep?.value ?? 100) < 70
        switch recovery.value {
        case 67...:
            text = poorSleep
                ? "Nonostante la scarsa qualità del sonno, il tuo recupero è eccellente! Continua questo trend positivo andando a dormire in anticipo questa notte."
                : "Sonno e recupero ottimi: il corpo è pronto, oggi puoi spingere in allenamento."
        case 34..<67:
            text = poorSleep
                ? "Recupero nella media e poco sonno: va bene un allenamento moderato, stasera cerca di recuperare ore di sonno."
                : "Recupero nella media: va bene un allenamento moderato. Cura sonno e idratazione."
        default:
            text = "Recupero basso rispetto al tuo normale: oggi meglio una giornata leggera o di riposo attivo."
        }
        if let strain, let range = optimalStrain(recovery: recovery.value) {
            if strain.value > range.upperBound + 5 {
                text += " Hai già superato il tuo sforzo ottimale (\(Int(range.lowerBound))–\(Int(range.upperBound))%): il resto della giornata tienilo leggero."
            }
        }
        return text
    }

    static func sleepCoaching(score: Score?, asleep: TimeInterval?, need: TimeInterval) -> String {
        guard let score, let asleep else { return "Nessun sonno registrato per stanotte." }
        if score.value >= 80 { return "Hai dormito bene e abbastanza rispetto al tuo fabbisogno. Mantieni questi orari." }
        if asleep < need * 0.85 {
            let missing = need - asleep
            return "Hai dormito male la scorsa notte. Non stai dormendo abbastanza: ti mancano circa \(missing.hoursMinutes). Prova ad andare a letto in anticipo questa sera."
        }
        return "Durata sufficiente ma qualità sotto il tuo normale: poco sonno profondo o REM, oppure notte frammentata. Evita schermi e pasti pesanti nelle 2 ore prima di dormire."
    }

    static func recoveryCoaching(score: Score?, hrv: Double?, hrvMean: Double?, rhr: Double?, rhrMean: Double?) -> String {
        guard let score else { return "Servono HRV e frequenza a riposo di stanotte per stimare il recupero." }
        var detail = ""
        if let rhr, let rhrMean {
            detail = " La tua FC a riposo (\(Metric.restingHR.format(rhr))) è \(rhr < rhrMean ? "inferiore" : "superiore") rispetto alla sua media di \(Metric.restingHR.format(rhrMean))."
        } else if let hrv, let hrvMean {
            detail = " La tua HRV (\(Metric.hrv.format(hrv))) è \(hrv > hrvMean ? "sopra" : "sotto") la tua media di \(Metric.hrv.format(hrvMean))."
        }
        switch score.value {
        case 67...: return "Il tuo recupero è eccellente!" + detail
        case 34..<67: return "Recupero nella norma: il corpo sta assorbendo il carico degli ultimi giorni." + detail
        default: return "Recupero basso: il corpo chiede una giornata leggera, più sonno e meno stress." + detail
        }
    }

    static func strainCoaching(strain: Score?, recovery: Double?) -> String {
        guard let range = optimalStrain(recovery: recovery) else { return "Lo sforzo ottimale sarà disponibile quando ci sarà il recupero di oggi." }
        let r = "\(Int(range.lowerBound))% e \(Int(range.upperBound))%"
        guard let strain else { return "Il tuo corpo è pronto ad allenarsi oggi. Punta a uno sforzo compreso tra \(r) per prestazioni ottimali." }
        if strain.value < range.lowerBound { return "Il tuo corpo è pronto ad allenarsi oggi. Punta a uno sforzo compreso tra \(r) per prestazioni ottimali." }
        if strain.value <= range.upperBound { return "Sei nel tuo intervallo di sforzo ottimale (\(r)). Puoi ancora aggiungere un po' di lavoro leggero." }
        return "Hai superato il tuo sforzo ottimale (\(r)). Da qui in poi riposo attivo: domani il recupero potrebbe risentirne."
    }

    static func stressCoaching(_ s: StressResult?, baseline: [Double]) -> String {
        guard let s, let mean = s.mean else { return "Servono i battiti della giornata per stimare lo stress." }
        if let b = baseline.mean, baseline.count >= 3 {
            if mean < b - 5 { return "Il tuo livello di stress è più ridotto del solito. Continua così! Un livello di stress ridotto è fondamentale per funzioni di recupero e salute ottimali." }
            if mean > b + 5 { return "Oggi lo stress è sopra il tuo normale. Qualche minuto di respirazione lenta o una camminata tranquilla aiutano a farlo scendere." }
        }
        return mean < 25 ? "Stress ridotto per gran parte della giornata: ottimo per il recupero."
            : (mean < 50 ? "Stress moderato: normale in una giornata attiva. Concediti pause vere." : "Stress elevato per molte ore: cerca di dormire bene stanotte.")
    }
}
