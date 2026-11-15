import Foundation
import Testing
@testable import Elevate

/// Test di proprietà di TrainingLoad.swift. I modelli SwiftData vivono in un FitnessStore in memoria.

private func isMonotonic(_ values: [Double], increasing: Bool) -> Bool {
    zip(values, values.dropFirst()).allSatisfy { increasing ? $0 <= $1 : $0 >= $1 }
}

@Suite("Fitness: funzioni pure")
@MainActor
struct FitnessPureTests {
    // MARK: LoadState.from(ratio:)

    @Test(arguments: [
        (0.0, LoadState.insufficient), (0.7999, .insufficient), (0.8, .nearPeak), (0.9499, .nearPeak),
        (0.95, .maintenance), (1.0499, .maintenance), (1.05, .productive), (1.2999, .productive),
        (1.3, .fatigued), (1.4999, .fatigued), (1.5, .excessive), (10, .excessive),
    ])
    func loadStateThresholds(ratio: Double, expected: LoadState) {
        #expect(LoadState.from(ratio: ratio) == expected)
    }

    @Test func loadStateNeverGoesBackAsRatioGrows() {
        let order: [LoadState] = [.insufficient, .nearPeak, .maintenance, .productive, .fatigued, .excessive]
        let ranks = stride(from: 0.0, through: 3, by: 0.01).map { order.firstIndex(of: LoadState.from(ratio: $0))! }
        #expect(zip(ranks, ranks.dropFirst()).allSatisfy { $0 <= $1 })
    }

    // MARK: LoggedSet.fatigueWeight

    @Test func failureWeighsMoreThanAnyRIR() throws {
        let store = try FitnessStore()
        let failure = store.loggedSet(0, .init(rir: 3, failure: true)).fatigueWeight
        for rir in [nil, 0, 1, 2, 3, 4, 5] as [Int?] {
            #expect(failure > store.loggedSet(0, .init(rir: rir)).fatigueWeight)
        }
    }

    @Test func lowerRIRNeverWeighsLess() throws {
        let store = try FitnessStore()
        let weights = (0...6).map { store.loggedSet(0, .init(rir: $0)).fatigueWeight }
        #expect(isMonotonic(weights, increasing: false))
        #expect(store.loggedSet(0, .init(rir: nil)).fatigueWeight == store.loggedSet(0, .init(rir: 2)).fatigueWeight)
    }

    @Test func unilateralUsesTheSideClosestToFailure() throws {
        let store = try FitnessStore()
        let row = store.exercise("row", .lats, unilateral: true)
        let session = store.session(at: Fixtures.daysAgo(1), [(row, [.init(rir: 3)])])
        let set = try #require(session.exercises.first?.sets.first)
        let leftOnly = set.fatigueWeight
        set.rirRight = 0
        #expect(set.fatigueWeight > leftOnly)
        #expect(set.fatigueWeight == store.loggedSet(0, .init(rir: 0)).fatigueWeight)
    }

    @Test(arguments: [IntensityTechnique.restPause, .dropSet, .myoReps, .partials])
    func techniqueWeighsAtLeastAsMuchAsFailure(technique: IntensityTechnique) throws {
        let store = try FitnessStore()
        let set = store.loggedSet(0, .init(rir: 4))
        set.technique = technique
        set.extraReps = [3, 2]
        #expect(set.fatigueWeight >= store.loggedSet(0, .init(failure: true)).fatigueWeight)
    }

    // MARK: CardioFocus (minuti per zona già dati)

    @Test func cardioFocusWithoutTrainingMinutes() {
        let focus = CardioFocus(zoneMinutes: [45, 0, 0, 0, 0, 0])
        #expect(focus.trainingMinutes == 0)
        #expect(focus.label == "—")
        #expect(focus.share(focus.reducedAerobic) == 0)
    }

    @Test(arguments: [[0, 10, 20, 5, 3, 1], [30, 0, 0, 0, 0, 40], [0, 1, 0, 0, 0, 0], [5, 12, 9, 30, 25, 2]])
    func cardioFocusSharesAddUpToOne(minutes: [Int]) {
        let f = CardioFocus(zoneMinutes: minutes)
        let shares = [f.reducedAerobic, f.elevatedAerobic, f.anaerobic].map(f.share)
        #expect(shares.allSatisfy { (0...1).contains($0) })
        #expect(abs(shares.reduce(0, +) - 1) < 1e-9)
    }

    @Test func cardioFocusLabels() {
        #expect(CardioFocus(zoneMinutes: [0, 30, 10, 5, 5, 25]).label == "Anaerobico")
        #expect(CardioFocus(zoneMinutes: [0, 10, 10, 20, 20, 5]).label == "Aerobico elevato")
        #expect(CardioFocus(zoneMinutes: [0, 30, 20, 10, 5, 5]).label == "Aerobico ridotto")
    }

    // MARK: BodyPart

    // "Corpo intero" non appartiene a nessun gruppo, per scelta: contano i secondari
    @Test(arguments: Muscle.allCases)
    func everyMuscleButFullBodyBelongsToExactlyOneBodyPart(muscle: Muscle) {
        let count = BodyPart.allCases.filter { $0.muscles.contains(muscle) }.count
        #expect(count == (muscle == .fullBody ? 0 : 1))
        #expect((BodyPart.of(muscle) == nil) == (muscle == .fullBody))
    }

    @Test func fullBodyExerciseCountsItsSecondariesFully() throws {
        let store = try FitnessStore()
        let burpees = store.exercise("burpees", .fullBody, secondary: [.chest, .quads])
        let bench = store.exercise("bench", .chest, secondary: [.triceps])
        let session = store.session(at: Fixtures.daysAgo(1), [(burpees, FitnessStore.sets(4)), (bench, FitnessStore.sets(2))])
        let range = RangeOption(kind: .custom, start: Fixtures.date(2026, 3, 1), end: Fixtures.date(2026, 3, 10))
        let sets = MuscleRecoveryEngine.sets(sessions: [session], library: [burpees, bench], in: range)
        #expect(sets == [.chest: 6, .quads: 4, .triceps: 1])
    }

    /// Nella libreria e nel catalogo delle macchine "Corpo intero" resta solo dove non c'è un muscolo principale.
    @Test func fullBodyOnlyWhereThereIsNoMainMuscle() {
        #expect(ExerciseLibrary.seeds.filter { $0.muscle == .fullBody }.map(\.name) == ["Burpees"])
        #expect(ExerciseLibrary.seeds.allSatisfy { !$0.secondary.contains(.fullBody) })
        #expect(!MachineCatalog.all.isEmpty)
        #expect(MachineCatalog.all.allSatisfy { $0.muscle != .fullBody && !$0.secondary.contains(.fullBody) })
    }

    @Test func recoveryHoursArePositive() {
        #expect(BodyPart.allCases.allSatisfy { $0.recoveryHours > 0 })
    }
}

@Suite("Carico di allenamento")
@MainActor
struct TrainingLoadTests {
    let today = Fixtures.calendar.startOfDay(for: Fixtures.now)

    private func load(_ values: [Double], sessions42: Int = 12, sessions28: Int = 6) -> TrainingLoad {
        TrainingLoad(daily: Fixtures.dailyLoad(values), sessions42: sessions42, sessions28: sessions28,
                     now: Fixtures.now, calendar: Fixtures.calendar)
    }

    // MARK: acute, chronic, optimal

    @Test func noDataMeansZeroLoad() {
        let l = load([])
        #expect(l.acute == 0 && l.chronic == 0)
    }

    @Test(arguments: [0.0, 1, 37.5, 120])
    func constantLoadGivesEqualAcuteAndChronic(value: Double) {
        let l = load(Array(repeating: value, count: 60))
        #expect(abs(l.acute - value) < 1e-9)
        #expect(abs(l.chronic - value) < 1e-9)
    }

    @Test func windowIncludesTheDayAndIgnoresTheFuture() {
        let tomorrow = Fixtures.calendar.date(byAdding: .day, value: 1, to: today)!
        var daily = Fixtures.dailyLoad(Array(repeating: 0, count: 59) + [70])
        daily.append(DailyValue(date: tomorrow, value: 1000))
        let l = TrainingLoad(daily: daily, sessions42: 12, sessions28: 6, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(abs(l.acute - 10) < 1e-9)          // 70 di oggi su 7 giorni
        #expect(abs(l.chronic - 70.0 / 42) < 1e-9)
    }

    @Test(arguments: [[], Array(repeating: 0.5, count: 60), Array(repeating: 40.0, count: 60),
                      Array(repeating: 10.0, count: 50) + Array(repeating: 90, count: 10)])
    func optimalRangeIsOrdered(values: [Double]) {
        let range = load(values).optimal()
        #expect(range.lowerBound <= range.upperBound)
        #expect(range.lowerBound >= 1)
    }

    @Test func optimalUsesOneWhenChronicIsBelowOne() {
        #expect(load(Array(repeating: 0.3, count: 60)).optimal() == 1...1)
    }

    // MARK: state

    @Test func calibratingWithFewSessionsOrLowChronic() {
        let steady = Array(repeating: 40.0, count: 60)
        #expect(load(steady, sessions42: 9).state() == .calibration)
        #expect(load(steady, sessions28: 0).state() == .calibration)
        #expect(load(Array(repeating: 0.5, count: 60)).state() == .calibration)
        #expect(load(steady).isCalibrating == false)
    }

    @Test func steadyLoadIsMaintenance() {
        #expect(load(Array(repeating: 40.0, count: 60)).state() == .maintenance)
    }

    @Test func heavierLastWeekRaisesTheState() {
        let order: [LoadState] = [.insufficient, .nearPeak, .maintenance, .productive, .fatigued, .excessive]
        let ranks = stride(from: 10.0, through: 120, by: 10).map { lastWeek in
            order.firstIndex(of: load(Array(repeating: 40, count: 53) + Array(repeating: lastWeek, count: 7)).state())!
        }
        #expect(zip(ranks, ranks.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test(arguments: [1, 7, 30, 90])
    func distributionCoversEveryDayAndState(days: Int) {
        let dist = load(Array(repeating: 10.0, count: 30) + Array(repeating: 60, count: 30)).distribution(days: days)
        #expect(dist.map(\.0) == LoadState.allCases)
        #expect(dist.map(\.1).reduce(0, +) == days)
    }

    // MARK: isCalibrating

    @Test func distributionUsesTodaysSessionCountForEveryDay() {
        // le sessioni si contano solo per oggi: con poche sessioni tutti i 30 giorni sono "Calibrazione"
        let dist = load(Array(repeating: 40.0, count: 60), sessions42: 5).distribution(days: 30)
        #expect(dist.first { $0.0 == .calibration }?.1 == 30)
    }

    @Test func pastDayWithLowChronicIsCalibrating() {
        // 15 giorni fa il carico cronico era 20/42 ≈ 0,48: a quella data si era in calibrazione,
        // anche se oggi la calibrazione è finita
        var values = Array(repeating: 0.0, count: 60)
        values[60 - 1 - 20] = 20
        for i in 50..<60 { values[i] = 50 }
        let l = load(values)
        let fifteenDaysAgo = Fixtures.calendar.date(byAdding: .day, value: -15, to: Fixtures.now)!
        #expect(l.chronic(at: fifteenDaysAgo) < 1)
        #expect(l.isCalibrating == false)
        #expect(l.isCalibrating(at: fifteenDaysAgo))
        #expect(l.state(at: fifteenDaysAgo) == .calibration)
    }

    // MARK: cardioLoad

    @Test func cardioLoadFromStrain() throws {
        let days = [nil, nil, 0, 30, nil, 60, 99.9, 100].enumerated().map { i, strain in
            Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: i - 7, to: today)!, strain: strain)
        }
        let values = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar).daily.map(\.value)
        // i giorni senza sforzo mancano, prima e dopo il primo dato; sforzo 0 misurato vale 0
        try #require(values.count == 5)
        #expect(values[0] == 0)
        // da 99,9% in su il carico è fisso a 5 volte la scala dello sforzo
        let cap = 5 * ScoreEngine.strainScale / 6
        #expect(values[3] == cap && values[4] == cap)
        #expect(values[1] > 0 && values[2] > values[1] && values[3] > values[2])
    }

    /// Giorno con lo sforzo dalle sole calorie (orologio non indossato): manca, non abbassa le medie.
    @Test func dayWithoutHeartRateIsMissing() {
        let days = [Fixtures.day(today.addingTimeInterval(-86400), strain: 40),
                    Fixtures.day(today, strain: 5, heartRate: false)]
        let daily = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar).daily
        #expect(daily.map(\.date) == [today.addingTimeInterval(-86400)])
    }

    /// Allenamento senza battito: lo sforzo è stimato dalla durata, il giorno conta.
    @Test func dayWithWorkoutButNoHeartRateCounts() {
        var day = Fixtures.day(today, strain: 30, heartRate: false)
        day.workouts = [Fixtures.workout(at: Fixtures.now, minutes: 40)]
        let daily = TrainingLoadEngine.cardioLoad(from: [day], now: Fixtures.now, calendar: Fixtures.calendar).daily
        #expect(daily.count == 1)
        #expect(daily.first.map { $0.value > 0 } == true)
    }

    @Test func cardioLoadWithoutAnyStrainIsEmpty() {
        let days = (0..<10).map { Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: -$0, to: today)!, strain: nil) }
        #expect(TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar).daily.isEmpty)
    }

    @Test func cardioLoadWithoutWorkoutsIsCalibrating() {
        // nessun allenamento in Salute: 0 sessioni, sempre in calibrazione
        let days = (0..<60).map { Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: -$0, to: today)!, strain: 50) }
        let l = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.sessions42 == 0 && l.sessions28 == 0)
        #expect(l.state() == .calibration)
    }

    // MARK: muscularLoad

    @Test func muscularLoadWithoutSessionsIsEmpty() {
        #expect(TrainingLoadEngine.muscularLoad(sessions: [], days: 60, now: Fixtures.now, calendar: Fixtures.calendar).daily.isEmpty)
    }

    @Test(arguments: [(60, 20, 21), (60, 59, 60), (30, 45, 30), (1, 5, 1)])
    func muscularLoadStartsAtTheFirstSession(days: Int, firstSessionDaysAgo: Int, expectedCount: Int) throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest)
        let sessions = [
            store.session(at: Fixtures.daysAgo(firstSessionDaysAgo + 3), [(bench, FitnessStore.sets(3, .init(done: false)))]),
            store.session(at: Fixtures.daysAgo(firstSessionDaysAgo), [(bench, FitnessStore.sets(3))]),
        ]
        let l = TrainingLoadEngine.muscularLoad(sessions: sessions, days: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.daily.count == expectedCount)
        #expect(l.daily.last?.date == today)
    }

    // MARK: giorni mancanti prima del primo dato

    @Test func missingDaysDoNotLowerTheAverages() {
        // 20 giorni di dati a 30: senza gli zeri prima del primo dato, acuto e cronico valgono 30
        let l = load(Array(repeating: 30.0, count: 20))
        #expect(abs(l.acute - 30) < 1e-9 && abs(l.chronic - 30) < 1e-9)
    }

    @Test(arguments: [(27, LoadState.calibration), (28, .maintenance), (42, .maintenance)])
    func calibratingUntilTwentyEightDaysOfData(days: Int, expected: LoadState) {
        #expect(load(Array(repeating: 30.0, count: days)).state() == expected)
    }

    /// Utente nuovo con mesi di storia in Salute: lo sforzo c'è già per i 370 giorni di ScoreHistory, quindi il
    /// cardio non è in calibrazione; il carico muscolare (sessioni registrate nell'app da 20 giorni) sì.
    /// Le sessioni cardio sono gli allenamenti di Salute di almeno 10 minuti (qui uno ogni 3 giorni).
    @Test func newUserWithHealthHistoryHasCardioButNotMuscularLoad() throws {
        let days = (0..<ScoreHistory.historyDays).reversed().map { back in
            var d = Fixtures.day(Fixtures.calendar.date(byAdding: .day, value: -back, to: today)!, strain: 45)
            if back % 3 == 1 { d.workouts = [Fixtures.workout(at: Fixtures.daysAgo(back, hour: 8), minutes: 40)] }
            return d
        }
        let cardio = TrainingLoadEngine.cardioLoad(from: days, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(cardio.daily.count == ScoreHistory.historyDays)
        #expect(cardio.sessions42 >= 10 && cardio.sessions28 > 0)
        #expect(cardio.state() == .maintenance)
        #expect(cardio.distribution(days: 30).first { $0.0 == .calibration }?.1 == 0)

        let store = try FitnessStore()
        let squat = store.exercise("squat", .quads)
        let sessions = stride(from: 20, through: 1, by: -2).map { store.session(at: Fixtures.daysAgo($0), [(squat, FitnessStore.sets(4))]) }
        let muscular = TrainingLoadEngine.muscularLoad(sessions: sessions, days: 60, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(muscular.sessions42 == 10 && muscular.sessions28 == 10)
        #expect(muscular.state() == .calibration)
    }

    @Test func muscularLoadIsFourPointsPerSetTimesFatigue() throws {
        let store = try FitnessStore()
        let squat = store.exercise("squat", .quads)
        let s = store.session(at: Fixtures.daysAgo(0, hour: 9), [(squat, FitnessStore.sets(3) + [.init(failure: true), .init(done: false)])])
        let l = TrainingLoadEngine.muscularLoad(sessions: [s], days: 7, now: Fixtures.now, calendar: Fixtures.calendar)
        let expected = 4 * s.doneSets.map(\.fatigueWeight).reduce(0, +)
        #expect(l.daily.last?.value == expected)
        #expect(s.doneSets.count == 4)
    }

    @Test func muscularLoadCountsOnlySessionsWithDoneSets() throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest)
        let sessions = [
            store.session(at: Fixtures.daysAgo(2), [(bench, FitnessStore.sets(3))]),
            store.session(at: Fixtures.daysAgo(3), [(bench, FitnessStore.sets(3, .init(done: false)))]),
            store.session(at: Fixtures.daysAgo(35), [(bench, FitnessStore.sets(3))]),
            store.session(at: Fixtures.daysAgo(50), [(bench, FitnessStore.sets(3))]),
        ]
        let l = TrainingLoadEngine.muscularLoad(sessions: sessions, days: 60, now: Fixtures.now, calendar: Fixtures.calendar)
        #expect(l.sessions42 == 2)
        #expect(l.sessions28 == 1)
    }
}

@Suite("Fascia normale (NormBand)")
struct NormBandTests {
    @Test(arguments: [0, 1, 2])
    func nilWithFewerThanThreeValues(count: Int) {
        #expect(NormBand(Array(repeating: 5, count: count)) == nil)
    }

    @Test(arguments: [[60.0, 60, 60], [1, 2, 3], Fixtures.history(30, mean: 55, spread: 8), [-5, 0, 100, 3]])
    func bandIsOrderedAroundTheMean(values: [Double]) throws {
        let band = try #require(NormBand(values))
        #expect(band.low <= band.mean && band.mean <= band.high)
        #expect(abs(band.mean - values.reduce(0, +) / Double(values.count)) < 1e-9)
        #expect(abs((band.high - band.mean) - (band.mean - band.low)) < 1e-9)
    }

    @Test func equalValuesGiveAZeroWidthBand() throws {
        let band = try #require(NormBand([42, 42, 42, 42]))
        #expect(band.low == 42 && band.high == 42)
        #expect(band.position(of: 42) == .inside)
    }

    @Test func positionRelativeToTheBand() throws {
        let band = try #require(NormBand(Fixtures.history(30, mean: 55, spread: 8)))
        #expect(band.position(of: band.low - 0.01) == .below)
        #expect(band.position(of: band.low) == .inside)
        #expect(band.position(of: band.mean) == .inside)
        #expect(band.position(of: band.high) == .inside)
        #expect(band.position(of: band.high + 0.01) == .above)
    }
}

@Suite("Recupero muscolare")
@MainActor
struct MuscleRecoveryTests {
    let march = RangeOption(kind: .custom, start: Fixtures.date(2026, 3, 1), end: Fixtures.date(2026, 3, 10))

    private func recovery(_ sessions: [WorkoutSession], _ library: [Exercise], at now: Date = Fixtures.now) -> [BodyPart: MuscleRecovery] {
        let list = MuscleRecoveryEngine.compute(sessions: sessions, library: library, at: now, calendar: Fixtures.calendar)
        return Dictionary(uniqueKeysWithValues: list.map { ($0.part, $0) })
    }

    @Test func withoutSessionsEverythingIsRecoveredAndCalibrating() {
        let list = MuscleRecoveryEngine.compute(sessions: [], library: [], at: Fixtures.now, calendar: Fixtures.calendar)
        #expect(list.map(\.part) == BodyPart.allCases)
        #expect(list.allSatisfy { $0.recovered == 100 && $0.state == .calibration && $0.weeklySets == 0 && $0.capacity == 8 && $0.lastTrained == nil })
    }

    @Test(arguments: [1, 10, 60])
    func recoveredIsInRangeAndCapacityAtLeastEight(sets: Int) throws {
        let store = try FitnessStore()
        let squat = store.exercise("squat", .quads, secondary: [.glutes])
        let s = store.session(at: Fixtures.now.addingTimeInterval(-3600), [(squat, FitnessStore.sets(sets, .init(failure: true)))])
        for r in recovery([s], [squat]).values {
            #expect((0...100).contains(r.recovered))
            #expect(r.capacity >= 8)
        }
    }

    @Test func calibratingWithFewerThanThreeSessions() throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest)
        let sessions = (1...3).map { store.session(at: Fixtures.daysAgo($0 * 4), [(bench, FitnessStore.sets(3))]) }
        #expect(recovery(Array(sessions.prefix(2)), [bench])[.chest]?.state == .calibration)
        #expect(recovery(sessions, [bench])[.chest]?.state != .calibration)
    }

    @Test func moreRecentSetsNeverRaiseRecovery() throws {
        let store = try FitnessStore()
        let squat = store.exercise("squat", .quads)
        let history = (2...5).map { store.session(at: Fixtures.daysAgo($0 * 3), [(squat, FitnessStore.sets(4))]) }
        let values = try (0...20).map { n in
            let today = store.session(at: Fixtures.now.addingTimeInterval(-7200), [(squat, FitnessStore.sets(n))])
            return try #require(recovery(history + [today], [squat])[.quads]).recovered
        }
        #expect(isMonotonic(values, increasing: false))
    }

    @Test func recoveryNeverDropsAsTimePasses() throws {
        let store = try FitnessStore()
        let row = store.exercise("row", .lats, secondary: [.biceps])
        let sessions = (0...3).map { store.session(at: Fixtures.daysAgo($0 * 2, hour: 8), [(row, FitnessStore.sets(5, .init(rir: 1)))]) }
        for part in [BodyPart.lats, .biceps] {
            let values = try stride(from: 0, through: 120, by: 6).map { hours in
                try #require(recovery(sessions, [row], at: Fixtures.now.addingTimeInterval(Double(hours) * 3600))[part]).recovered
            }
            #expect(isMonotonic(values, increasing: true))
        }
    }

    @Test func secondaryMusclesCountHalf() throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest, secondary: [.triceps, .frontDelt])
        let s = store.session(at: Fixtures.daysAgo(1), [(bench, FitnessStore.sets(6))])
        let r = recovery([s], [bench])
        #expect(r[.chest]?.weeklySets == 6)
        #expect(r[.triceps]?.weeklySets == 3)
        #expect(r[.shoulders]?.weeklySets == 3)
        #expect(r[.quads]?.weeklySets == 0)
    }

    @Test func futureSetsAreIgnored() throws {
        let store = try FitnessStore()
        let squat = store.exercise("squat", .quads)
        let s = store.session(at: Fixtures.now.addingTimeInterval(3600), [(squat, FitnessStore.sets(8))])
        let r = try #require(recovery([s], [squat])[.quads])
        #expect(r.recovered == 100 && r.weeklySets == 0 && r.lastTrained == nil)
    }

    @Test func lastTrainedIsTheLatestCompletedSet() throws {
        let store = try FitnessStore()
        let curl = store.exercise("curl", .biceps)
        let done = Fixtures.daysAgo(1, hour: 19)
        let s = store.session(at: Fixtures.daysAgo(1, hour: 18), [(curl, [.init(completedAt: done.addingTimeInterval(-600)), .init(completedAt: done)])])
        #expect(recovery([s], [curl])[.biceps]?.lastTrained == done)
    }

    // MARK: sets e volume

    @Test func setsCountDoneSetsWithShares() throws {
        let store = try FitnessStore()
        let row = store.exercise("row", .lats, secondary: [.biceps])
        let inRange = store.session(at: Fixtures.daysAgo(2), [(row, FitnessStore.sets(4) + [.init(done: false)])])
        let outOfRange = store.session(at: Fixtures.date(2026, 2, 20, 18), [(row, FitnessStore.sets(10))])
        let sets = MuscleRecoveryEngine.sets(sessions: [inRange, outOfRange], library: [row], in: march)
        #expect(sets == [.lats: 4, .biceps: 2])
    }

    @Test func volumeIsWeightTimesRepsWithShares() throws {
        let store = try FitnessStore()
        let press = store.exercise("press", .frontDelt, secondary: [.triceps])
        let s = store.session(at: Fixtures.daysAgo(2), [(press, [.init(weight: 40, reps: 10), .init(weight: 40, reps: 8),
                                                                  .init(weight: 100, reps: 10, done: false)])])
        let volume = MuscleRecoveryEngine.volume(sessions: [s], library: [press], in: march)
        #expect(volume == [.shoulders: 720, .triceps: 360])
    }

    @Test func unknownExerciseCountsNothing() throws {
        let store = try FitnessStore()
        let ghost = store.exercise("ghost", .chest)
        let s = store.session(at: Fixtures.daysAgo(2), [(ghost, FitnessStore.sets(5))])
        #expect(MuscleRecoveryEngine.sets(sessions: [s], library: [], in: march).isEmpty)
    }
}

@Suite("Muscoli non riconosciuti")
@MainActor
struct UnknownMuscleTests {
    @Test func knownAndLegacyMusclesAreRecognized() throws {
        let store = try FitnessStore()
        let bench = store.exercise("bench", .chest, secondary: [.triceps])
        #expect(!bench.hasUnknownMuscle)
        #expect(bench.subtitle == "Petto · bilanciere")
        bench.muscleRaw = "Schiena"            // vecchio valore, letto come gran dorsale
        #expect(!bench.hasUnknownMuscle && bench.muscle == .lats)
    }

    @Test func unknownMuscleIsVisibleAndTheSavedValueIsKept() throws {
        let store = try FitnessStore()
        let e = store.exercise("x", .chest)
        e.muscleRaw = "Muscolo del futuro"
        #expect(e.hasUnknownMuscle)
        #expect(e.muscle == .fullBody)
        #expect(e.subtitle == "Muscolo non riconosciuto · bilanciere")
        #expect(e.muscleRaw == "Muscolo del futuro")
    }

    @Test func unknownSecondaryIsVisible() throws {
        let store = try FitnessStore()
        let e = store.exercise("x", .chest)
        e.secondaryRaw = [Muscle.triceps.rawValue, "Boh"]
        #expect(e.hasUnknownMuscle)
        #expect(e.secondary == [.triceps])
    }

    /// Il catalogo delle macchine si scrive a mano: una chiave sbagliata va bloccata qui, non mostrata all'utente.
    @Test func machineCatalogUsesOnlyKnownKeys() {
        #expect(!MachineCatalog.all.isEmpty)
        for m in MachineCatalog.all {
            #expect(MachineCatalog.muscle(m.muscleKey) != nil, "\(m.brand) \(m.name): muscolo \(m.muscleKey)")
            for k in m.secondaryKeys {
                #expect(MachineCatalog.muscle(k) != nil, "\(m.brand) \(m.name): secondario \(k)")
            }
            #expect(Equipment.allCases.contains { String(describing: $0) == m.equipmentKey }, "\(m.brand) \(m.name): attrezzo \(m.equipmentKey)")
        }
    }
}
