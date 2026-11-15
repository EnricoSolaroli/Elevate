import Foundation
import Testing
@testable import Elevate

/// Fase 5: cosa fanno punteggi e testi quando manca un dato. Fotografano il comportamento ATTUALE, anche dove
/// è da cambiare (lo dice il commento): i passi successivi della fase cambiano questi valori nel diff.
/// I valori attesi sono stati ricavati eseguendo i test, non calcolati a mano.
///
/// Casi già coperti altrove, non ripetuti qui:
/// - recupero senza VFC → parziale; storie troppo corte → nessun recupero (`RecoveryStrainStressEnergyTests`)
/// - FC massima senza età → 190, cioè 30 anni presunti (`maxHeartRateFromSettingOrAge`)
/// - sforzo senza battito → calorie attive; senza niente → nessuno sforzo (`caloriesCountOnlyWithoutAnyHeartRate`)
/// - stress senza battito o FC a riposo → nessuno stress (`stressIsNilWithoutBeatsOrRestingHR`)
/// - carico cardio: giorni senza sforzo o con lo sforzo dalle sole calorie → mancanti (`TrainingLoadTests`)
/// - punteggio mancante → "In attesa dei dati" (`ScoreTextTests`)
private func close(_ a: Double?, _ b: Double) -> Bool {
    guard let a else { return false }
    return abs(a - b) < 1e-9
}

@Suite("Dati mancanti")
struct MissingDataTests {
    let today = Fixtures.calendar.startOfDay(for: Fixtures.now)
    let need: TimeInterval = 450 * 60
    let hrvHistory = Fixtures.history(30, mean: 55, spread: 8)
    let rhrHistory = Fixtures.history(30, mean: 52, spread: 3)

    // MARK: Recupero

    /// Solo la VFC, senza FC a riposo: parziale come il caso opposto (decisione A); il valore non cambia.
    @Test func recoveryWithOnlyHRVIsPartial() throws {
        let score = try #require(ScoreEngine.recovery(hrv: 62, hrvHistory: hrvHistory, restingHR: nil, rhrHistory: [],
                                                      sleep: Score(value: 85, factors: [])))
        #expect(score.isPartial)
        #expect(score.note == "Parziale: manca la frequenza a riposo, quindi il recupero si basa su VFC e sonno.")
        #expect(score.factors.map(\.name) == ["HRV", "Sonno"])
        #expect(close(score.value, 80.37710927579155))
    }

    /// FC a riposo presente ma con meno di 3 giorni di storia: non si può confrontare, quindi parziale
    /// (come la VFC con storia corta).
    @Test func restingHRWithShortHistoryIsPartial() throws {
        let score = try #require(ScoreEngine.recovery(hrv: 62, hrvHistory: hrvHistory, restingHR: 50, rhrHistory: [52, 53],
                                                      sleep: nil))
        #expect(score.isPartial)
        #expect(score.factors.map(\.name) == ["HRV"])
    }

    /// Solo la FC a riposo: parziale, con la nota attuale.
    @Test func recoveryWithOnlyRestingHRNote() throws {
        let score = try #require(ScoreEngine.recovery(hrv: nil, hrvHistory: [], restingHR: 50, rhrHistory: rhrHistory,
                                                      sleep: Score(value: 85, factors: [])))
        #expect(score.factors.map(\.name) == ["Frequenza a riposo", "Sonno"])
        #expect(close(score.value, 79.74155251007663))
        #expect(score.note == "Parziale: manca la VFC della notte, quindi il recupero si basa su frequenza a riposo e sonno.")
    }

    /// Respirazione, temperatura e sonno da soli non bastano: senza VFC e FC a riposo nessun recupero.
    @Test func recoveryWithoutHRVAndRestingHRIsNil() {
        #expect(ScoreEngine.recovery(hrv: nil, hrvHistory: [], restingHR: nil, rhrHistory: [],
                                     respiratory: 14, respHistory: Fixtures.history(30, mean: 15, spread: 1),
                                     temperature: 36.5, tempHistory: Fixtures.history(30, mean: 36.4, spread: 0.2),
                                     sleep: Score(value: 85, factors: [])) == nil)
    }

    // MARK: Sonno

    /// Dispositivo senza fasi (solo "addormentato") e senza battito: restano durata ed efficienza (più la
    /// regolarità se c'è storia), i pesi si ridistribuiscono.
    @Test func sleepWithoutStagesAndHeartRate() throws {
        let bedtime = Fixtures.calendar.date(byAdding: .hour, value: -1, to: today)!
        let night = Fixtures.night(bedtime: bedtime, [(.unspecified, 200), (.awake, 20), (.unspecified, 220)])
        let score = try #require(ScoreEngine.sleep(night: night, history: [], need: need,
                                                   now: Fixtures.now, calendar: Fixtures.calendar))
        #expect(!night.hasStages)
        #expect(score.factors.map(\.name) == ["Durata", "Efficienza"])
        #expect(close(score.value, 94.02985074626865))
    }

    /// Notte con fasi ma senza battito (es. dati inseriti da un'app senza sensore): manca il calo della FC.
    @Test func sleepWithoutHeartRateHasNoDipFactor() throws {
        let history = Fixtures.nightHistory(count: 14, before: today)
        let night = Fixtures.typicalNight(wakeDay: today, asleepMinutes: 420)
        let score = try #require(ScoreEngine.sleep(night: night, history: history, need: need,
                                                   now: Fixtures.now, calendar: Fixtures.calendar))
        #expect(score.factors.map(\.name) == ["Durata", "Sonno profondo", "Sonno REM", "Efficienza", "Regolarità"])
        #expect(close(score.value, 76.34408602150539))
    }

    // MARK: Testi

    /// Nessun punteggio: il messaggio non cita marchi (passo 2).
    @Test func coachingWithoutAnyScore() {
        #expect(ScoreEngine.coaching(strain: nil, recovery: nil, sleep: nil)
                == "Non ci sono ancora abbastanza dati per oggi. Indossa il tuo orologio o braccialetto anche di notte e controlla che sincronizzi con Salute.")
    }

    @Test func coachingWithSleepButNoRecovery() {
        #expect(ScoreEngine.coaching(strain: nil, recovery: nil, sleep: Score(value: 80, factors: []))
                == "Hai dormito bene. Mancano HRV o frequenza a riposo di oggi per stimare il recupero.")
        #expect(ScoreEngine.coaching(strain: nil, recovery: nil, sleep: Score(value: 50, factors: []))
                == "Notte sotto il tuo fabbisogno. Mancano HRV o frequenza a riposo per stimare il recupero.")
    }

    @Test func detailCoachingWithoutData() {
        #expect(ScoreEngine.sleepCoaching(score: nil, asleep: nil, need: need) == "Nessun sonno registrato per stanotte.")
        #expect(ScoreEngine.recoveryCoaching(score: nil, hrv: nil, hrvMean: nil, rhr: nil, rhrMean: nil)
                == "Servono HRV e frequenza a riposo di stanotte per stimare il recupero.")
        #expect(ScoreEngine.strainCoaching(strain: nil, recovery: nil) == "Lo sforzo ottimale sarà disponibile quando ci sarà il recupero di oggi.")
        #expect(ScoreEngine.stressCoaching(nil, baseline: []) == "Servono i battiti della giornata per stimare lo stress.")
    }

    /// Sforzo con la FC massima presunta (età mancante): la nota lo dice (passo 4).
    @Test func strainNoteWithAssumedMaxHeartRate() throws {
        let maxHR = ScoreEngine.maxHeartRate(age: nil, custom: 0)
        let score = try #require(ScoreEngine.strain(heartRate: Fixtures.constantHR(120, count: 30), maxHR: maxHR,
                                                    activeEnergy: nil,
                                                    maxHRAssumed: ScoreEngine.maxHeartRateIsAssumed(age: nil, custom: 0)))
        #expect(score.note == "Carico 90 punti · frequenza massima 190 bpm, stimata con un'età di 30 anni.")
    }

    /// Presunta solo senza valore a mano e senza età.
    @Test(arguments: [(nil, 0.0, true), (nil, 194, false), (25, 0, false), (25, 194, false)] as [(Int?, Double, Bool)])
    func maxHeartRateIsAssumedOnlyWithoutAgeAndSetting(age: Int?, custom: Double, expected: Bool) {
        #expect(ScoreEngine.maxHeartRateIsAssumed(age: age, custom: custom) == expected)
    }
}
