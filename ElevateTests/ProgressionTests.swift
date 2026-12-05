import Foundation
import Testing
@testable import Elevate

/// Serie precedenti per serie confrontabile (esercizio + postazione), con le esclusioni.
@MainActor
@Suite("Serie precedenti per postazione")
struct PreviousSetsTests {
    private let store: FitnessStore
    private let bench: Exercise
    private let fly: Exercise

    init() throws {
        store = try FitnessStore()
        bench = store.exercise("panca", .chest)
        fly = store.exercise("croci-cavi", .chest)
    }

    private func day(_ d: Int) -> Date { Fixtures.date(2026, 3, d, 18) }
    private func sets(_ weights: [Double], done: Bool = true) -> [FitnessStore.SetSpec] {
        weights.map { FitnessStore.SetSpec(weight: $0, done: done) }
    }
    private func weights(_ s: [LoggedSet]?) -> [Double?] { (s ?? []).map(\.weight) }
    private func noStation(_ key: String) -> ComparisonSeries { ComparisonSeries(exerciseKey: key, stationID: "") }

    @Test func withoutStationsTheLastSessionOfEachExerciseWins() {
        // come prima delle postazioni: per ogni esercizio l'ultima sessione in cui è stato fatto
        let old = store.session(at: day(1), [(bench, sets([40, 40])), (fly, sets([10]))])
        let recent = store.session(at: day(5), [(bench, sets([50, 50]))])
        let p = Progression.previousSets(in: [recent, old], excluding: UUID())
        #expect(weights(p[noStation("panca")]) == [50, 50])
        #expect(weights(p[noStation("croci-cavi")]) == [10])
        #expect(p.count == 2)
    }

    /// Allenamento inserito a posteriori (giorno 3): la volta precedente è il giorno 1, non il giorno 5 dopo.
    @Test func retroactiveSessionComparesOnlyWithEarlierSessions() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let recent = store.session(at: day(5), [(bench, sets([60]))])
        let p = Progression.previousSets(in: [recent, old], excluding: UUID(), before: day(3))
        #expect(weights(p[noStation("panca")]) == [40])
        #expect(Progression.previousSets(in: [recent, old], excluding: UUID(), before: day(1)).isEmpty)
    }

    @Test func eachStationHasItsOwnPrevious() {
        let none = store.session(at: day(1), [(fly, sets([10]))])
        let cableA = store.session(at: day(3), [(fly, sets([20]))])
        let cableB = store.session(at: day(5), [(fly, sets([35]))])
        cableA.exercises[0].stationID = "A"
        cableB.exercises[0].stationID = "B"
        let p = Progression.previousSets(in: [cableB, cableA, none], excluding: UUID())
        #expect(weights(p[ComparisonSeries(exerciseKey: "croci-cavi", stationID: "A")]) == [20])
        #expect(weights(p[ComparisonSeries(exerciseKey: "croci-cavi", stationID: "B")]) == [35])
        #expect(weights(p[noStation("croci-cavi")]) == [10])
    }

    @Test func excludedExercisesAreSkipped() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let recent = store.session(at: day(5), [(bench, sets([60]))])
        recent.exercises[0].excludeFromComparison = true
        let p = Progression.previousSets(in: [recent, old], excluding: UUID())
        #expect(weights(p[noStation("panca")]) == [40])
    }

    @Test func theCurrentSessionIsSkipped() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let current = store.session(at: day(5), [(bench, sets([60]))])
        let p = Progression.previousSets(in: [current, old], excluding: current.id)
        #expect(weights(p[noStation("panca")]) == [40])
    }

    @Test func onlyDoneSetsInIndexOrder() {
        let old = store.session(at: day(1), [(bench, sets([40]))])
        let notDone = store.session(at: day(3), [(bench, sets([45, 45], done: false))])
        let mixed = store.session(at: day(5), [(bench, [FitnessStore.SetSpec(weight: 50), FitnessStore.SetSpec(weight: 55, done: false),
                                                      FitnessStore.SetSpec(weight: 52.5)])])
        // senza serie fatte la sessione non conta; altrimenti solo le serie fatte, in ordine
        #expect(weights(Progression.previousSets(in: [notDone, old], excluding: UUID())[noStation("panca")]) == [40])
        let p = Progression.previousSets(in: [mixed, notDone, old], excluding: UUID())
        #expect(p[noStation("panca")]?.map(\.index) == [0, 2])
        #expect(weights(p[noStation("panca")]) == [50, 52.5])
    }

    @Test func everyResultComesFromTheMostRecentEligibleExercise() {
        // proprietà su uno storico misto: ogni serie restituita è dell'esercizio giusto, sulla postazione giusta,
        // non escluso, e nessuna sessione più recente avrebbe potuto darla
        let stations = ["", "A", "B"]
        var sessions: [WorkoutSession] = []
        for d in 1...24 {
            let s = store.session(at: day(d), [(bench, sets([Double(d)], done: d % 5 != 0)), (fly, sets([Double(d)]))])
            s.exercises[0].stationID = stations[d % 3]
            s.exercises[1].stationID = stations[(d / 2) % 3]
            s.exercises[1].excludeFromComparison = d % 4 == 0
            sessions.insert(s, at: 0)
        }
        let p = Progression.previousSets(in: sessions, excluding: UUID())
        for (series, sets) in p {
            let owner = sets.compactMap(\.exercise).first
            #expect(owner?.series == series)
            #expect(owner?.excludeFromComparison == false)
            let eligible = sessions.flatMap(\.exercises).filter {
                $0.series == series && !$0.excludeFromComparison && $0.sets.contains(where: \.done)
            }
            #expect(eligible.first?.id == owner?.id)
        }
        #expect(p.count == 6)
    }
}

/// Regressione solo se ripetuta: una sessione peggiore non basta.
@Suite("Regressione ripetuta")
struct RegressionTests {
    private let below = 100 * (1 - Progression.regressionThreshold)

    @Test func oneWorseSessionIsNotARegression() {
        #expect(!Progression.isRegressing([100, 100, 90]))
    }

    @Test func twoConsecutiveWorseSessionsAre() {
        #expect(Progression.isRegressing([100, 90, 90]))
        #expect(Progression.isRegressing([100, 100, 97, 96]))
    }

    @Test func goingBackNearTheReferenceResets() {
        #expect(!Progression.isRegressing([100, 90, 90, 99]))
        #expect(!Progression.isRegressing([100, 90, below]))
    }

    @Test func theThresholdIsStrict() {
        #expect(!Progression.isRegressing([100, below, below]))
        #expect(Progression.isRegressing([100, below - 0.01, below - 0.01]))
    }

    @Test func withoutAReferenceThereIsNoRegression() {
        #expect(!Progression.isRegressing([]))
        #expect(!Progression.isRegressing([100]))
        #expect(!Progression.isRegressing([100, 50]))
    }

    @Test func anIsolatedPeakDoesNotRaiseTheReference() {
        // con il massimo come riferimento (130) 99 e 99 sarebbero una regressione; con la mediana (100) no
        let history: [Double] = [100, 100, 130, 100, 100, 99, 99]
        let reference = history.dropLast(Progression.regressionSessions).suffix(Progression.referenceSessions)
        #expect(history.suffix(2).allSatisfy { $0 < reference.max()! * (1 - Progression.regressionThreshold) })
        #expect(!Progression.isRegressing(history))
        // un calo vero rispetto alla mediana resta una regressione
        #expect(Progression.isRegressing([100, 100, 130, 100, 100, 95, 95]))
    }

    @Test func onlyTheLastFiveSessionsBeforeCount() {
        // un vecchio livello fuori dalla finestra non conta più
        let window = Array(repeating: 100.0, count: Progression.referenceSessions)
        #expect(!Progression.isRegressing([200, 200, 200] + window + [99, 99]))
    }

    @Test func medianOfOddAndEvenCounts() {
        #expect(Progression.median([Double]()) == nil)
        #expect(Progression.median([3, 1, 2]) == 2)
        #expect(Progression.median([4, 1, 3, 2]) == 2.5)
    }

    @Test(arguments: [0.0, 0.5, 1, 2, 2.4])
    func smallDipsNeverRegress(dropPercent: Double) {
        // proprietà: con cali sotto la soglia, nessuna lunghezza di storico dà regressione
        for n in 0...10 {
            #expect(!Progression.isRegressing([100] + Array(repeating: 100 - dropPercent, count: n)))
        }
    }

    @Test func raisingTheLatestNeverCreatesARegression() {
        // proprietà (monotonia): alzare l'ultima sessione non può far comparire una regressione
        let base: [Double] = [100, 102, 90]
        for latest in stride(from: 50.0, through: 150, by: 1) where Progression.isRegressing(base + [latest + 1]) {
            #expect(Progression.isRegressing(base + [latest]))
        }
    }
}

/// Storico del 1RM per serie: altre postazioni ed esclusioni non entrano.
@MainActor
@Suite("Storico del 1RM per serie")
struct EstimatedHistoryTests {
    @Test func otherStationsAndExcludedSessionsAreIgnored() throws {
        let store = try FitnessStore()
        let fly = store.exercise("croci-cavi", .chest)
        func session(_ d: Int, _ weight: Double, station: String = "A", excluded: Bool = false) -> WorkoutSession {
            let s = store.session(at: Fixtures.date(2026, 3, d, 18), [(fly, [FitnessStore.SetSpec(weight: weight, reps: 1)])])
            s.exercises[0].stationID = station
            s.exercises[0].excludeFromComparison = excluded
            return s
        }
        // ordine di arrivo mescolato: lo storico va comunque dal più vecchio al più recente
        let sessions = [session(5, 40), session(1, 50), session(3, 20, station: "B"), session(4, 10, excluded: true), session(2, 48)]
        let a = ComparisonSeries(exerciseKey: "croci-cavi", stationID: "A")
        let history = Progression.estimated1RMHistory(of: a, in: sessions)
        #expect(history == [50, 48, 40])
        // 48 e 40 sono sotto 50 di più del 2,5%: due sessioni peggiori di fila sulla stessa postazione
        #expect(Progression.isRegressing(history))
    }
}

/// Freccia del confronto: un calo isolato è grigio, solo la regressione ripetuta è un avviso.
@Suite("Freccia del confronto")
struct TrendTests {
    @Test func cases() {
        #expect(Progression.trend(now: nil, before: 50, history: []) == nil)
        #expect(Progression.trend(now: 50, before: nil, history: [50]) == .first)
        #expect(Progression.trend(now: 50.3, before: 50, history: [50, 50.3]) == .same)
        #expect(Progression.trend(now: 55, before: 50, history: [50, 55]) == .up(5))
        // un solo calo: grigio
        #expect(Progression.trend(now: 45, before: 50, history: [50, 50, 45]) == .dip(5))
        // due cali di fila sotto la mediana: regressione
        #expect(Progression.trend(now: 45, before: 46, history: [50, 50, 46, 45]) == .regression(1))
    }
}

@Suite("Stato di una serie nel grafico")
struct SeriesStatusTests {
    @Test func statuses() {
        #expect(Progression.seriesStatus([]) == "Pochi dati")
        #expect(Progression.seriesStatus([27, 27.6]) == "Pochi dati")
        #expect(Progression.seriesStatus([30, 31, 32]) == "In crescita")
        #expect(Progression.seriesStatus([30, 30.1, 30.2]) == "Stabile")
        #expect(Progression.seriesStatus([32, 33, 31.5]) == "In calo")
        #expect(Progression.seriesStatus([30, 30, 30, 28, 28]) == "Regressione")
    }
}
