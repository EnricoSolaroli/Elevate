import SwiftUI
import HealthKit
import Charts

struct HomeView: View {
    @Environment(\.health) private var health
    @AppStorage(AppSettings.sleepNeedHours) private var sleepNeedHours: Double
    @AppStorage(AppSettings.stepGoal) private var stepGoal: Double
    @AppStorage(AppSettings.maxHeartRate) private var maxHeartRate: Double
    @AppStorage(AppSettings.googleHealthEnabled) private var googleHealthEnabled: Bool

    @State private var nights: [SleepNight] = []
    @State private var restingHR: [DailyValue] = []
    @State private var hrv: [DailyValue] = []
    @State private var respiration: [DailyValue] = []
    @State private var oxygen: [DailyValue] = []
    @State private var temperature: (Metric, [DailyValue]) = (.wristTemp, [])
    @State private var energy: [DailyValue] = []
    @State private var heartToday: [IntradayPoint] = []
    @State private var workoutsToday: [HealthWorkout] = []
    @State private var biomarkers: [Metric: [DailyValue]] = [:]
    @State private var recentSteps: [DailyValue] = []
    @State private var age: Int?

    @State private var openScore: ScoreKind?
    @State private var showSettings = false
    /// Giorno mostrato nella Home (tocca la data per cambiarlo).
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var showCalendar = false
    private var isToday: Bool { Calendar.current.isDateInToday(selectedDay) }
    /// Fine del giorno scelto (escluso).
    private var dayEnd: Date { Calendar.current.date(byAdding: .day, value: 1, to: selectedDay) ?? selectedDay }
    /// Dati fino al giorno scelto, e "recente" = quel giorno o il precedente.
    private func upTo(_ v: [DailyValue]) -> [DailyValue] { v.filter { $0.date < dayEnd } }
    private func isRecent(_ d: Date) -> Bool {
        let day = Calendar.current.startOfDay(for: d)
        return day == selectedDay || Calendar.current.date(byAdding: .day, value: 1, to: day) == selectedDay
    }
    @Environment(\.selectTab) private var selectTab
    private var history: ScoreHistory { ScoreHistory.shared }

    private let biomarkerMetrics: [Metric] = [.bodyMass, .hrv, .restingHR, .bodyFat, .leanMass, .vo2Max]

    // MARK: Punteggi (calcolati da ScoreHistory, gli stessi dei calendari)

    private var lastNight: SleepNight? { nights.last { $0.date < dayEnd } }
    private var todayScores: DayScores? { history.day(selectedDay) }
    private var sleepScore: Score? { todayScores?.sleep }
    private var recoveryScore: Score? { todayScores?.recovery }
    private var strainScore: Score? { todayScores?.strain }
    private var stressToday: ScoreEngine.StressResult? { todayScores?.stress }
    private var stepsToday: Double? {
        guard isToday else { return todayScores?.steps }
        return recentSteps.last.flatMap { Calendar.current.isDateInToday($0.date) ? $0.value : nil }
    }
    private var energyToday: Double? {
        guard isToday else { return nil }
        return ScoreEngine.energy(recovery: recoveryScore?.value, sleep: sleepScore?.value, strain: strainScore?.value,
                           wakeTime: todayScores?.night?.end)
    }

    private var coachingText: String {
        if history.loading && todayScores == nil { return "Sto calcolando i punteggi…" }
        if let d = todayScores, (sleepScore == nil || recoveryScore == nil), !d.missingInputs.isEmpty {
            return "In attesa dei dati della notte: mancano ancora \(d.missingInputs.joined(separator: ", ")). Apri l'app del tuo orologio o braccialetto per sincronizzare, poi trascina giù questa schermata."
        }
        if let d = todayScores, d.heartRateUnavailable {
            return "Salute non ha restituito il battito di questo giorno, quindi sforzo e stress non si possono calcolare. Trascina giù questa schermata per riprovare."
        }
        return ScoreEngine.coaching(strain: strainScore, recovery: recoveryScore, sleep: sleepScore)
    }

    /// Mentre i punteggi si ricalcolano all'apertura, mostra gli ultimi salvati (gli stessi del widget).
    private func cached(_ kind: ScoreKind) -> Score? {
        guard isToday, todayScores == nil else { return nil }
        let snap = WidgetSnapshot.load()
        guard snap.isToday else { return nil }
        let v: Int?
        switch kind {
        case .strain: v = snap.strain
        case .recovery: v = snap.recovery
        case .sleep: v = snap.sleep
        case .stress: v = nil
        }
        return v.map { Score(value: Double($0), factors: []) }
    }

    private func score(for kind: ScoreKind) -> Score? {
        if let c = cached(kind) { return c }
        switch kind {
        case .strain: return strainScore
        case .recovery: return recoveryScore
        case .sleep: return sleepScore
        case .stress: return stressToday.flatMap { s in s.mean.map { Score(value: $0, factors: []) } }
        }
    }

    // MARK: Vista

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    header
                    ringsGrid
                    Text(coachingText)
                        .font(.system(size: 14))
                        .lineSpacing(2)
                        .foregroundStyle(Theme.text)
                        .accentPanel()
                    stressAndEnergy
                        .padding(.top, 4)
                    SectionLabel(text: "Monitor della salute")
                    vitalsGrid
                    weekAndNutrition
                        .padding(.top, 4)
                    SectionLabel(text: "Sequenza temporale")
                    timeline
                    SectionLabel(text: "Biomarcatori · 90 giorni")
                    LazyVGrid(columns: tileColumns, spacing: 8) {
                        ForEach(biomarkerMetrics) { metric in
                            NavigationLink {
                                MetricDetailView(metric: metric, initialRange: .quarter)
                            } label: {
                                BiomarkerTile(metric: metric, values: biomarkers[metric] ?? [])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await history.load()
                await load()
            }
            .task { await load() }
            .onChange(of: sleepNeedHours) { _, _ in Task { await history.load() } }
            .onChange(of: maxHeartRate) { _, _ in Task { await history.load() } }
            .onChange(of: googleHealthEnabled) { _, _ in
                // cambia la fonte di sonno e VFC: si ricarica tutto, senza aspettare il prossimo aggiornamento
                Task { await history.load(); await load() }
            }
            .sheet(item: $openScore) { kind in
                ScoreDetailView(kind: kind, selected: selectedDay)
                    .presentationDetents([.large])
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showCalendar) {
                HomeCalendarView(selected: $selectedDay)
            }
        }
    }

    private let tileColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                showCalendar = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(titleText)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(dateText + " ▾")
                        .font(.numeric(13, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Apre il calendario per vedere un altro giorno")
            Spacer()
            if !isToday {
                PillButton(title: "Oggi", active: true) { selectedDay = Calendar.current.startOfDay(for: .now) }
            }
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Impostazioni")
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    /// "Oggi", "Ieri" o il giorno della settimana.
    private var titleText: String {
        let cal = Calendar.current
        if cal.isDateInToday(selectedDay) { return "Oggi" }
        if cal.isDateInYesterday(selectedDay) { return "Ieri" }
        return selectedDay.formatted(.dateTime.weekday(.wide)).capitalized
    }

    /// "GIO 05.11"
    private var dateText: String {
        let cal = Calendar.current
        let weekday = selectedDay.formatted(.dateTime.weekday(.abbreviated)).uppercased()
        return String(format: "%@ %02d.%02d", weekday, cal.component(.day, from: selectedDay), cal.component(.month, from: selectedDay))
    }

    // MARK: Anelli

    private var ringsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            scoreButton(.recovery) {
                if recoveryLacks(ScoreEngine.hrvFactor) {
                    Text("VFC — parziale").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.warning)
                } else {
                    ringLine("VFC", todayScores?.hrv, trend: nightlyTrend(\.hrv, metric: .hrv))
                }
                if recoveryLacks(ScoreEngine.restingHRFactor) {
                    Text("FC — parziale").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.warning)
                } else {
                    ringLine("FC", todayScores?.restingHR, trend: nightlyTrend(\.restingHR, metric: .restingHR))
                }
            }
            scoreButton(.sleep) {
                Text(sleepLine).font(.numeric(11, weight: .regular)).foregroundStyle(Theme.text)
                if let debt = todayScores?.sleepDebt, todayScores?.night != nil {
                    Text("debito \(debt.hoursMinutes)").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                }
            }
            scoreButton(.strain) {
                if let range = optimalStrain {
                    Text("ottimale \(Int(range.lowerBound))–\(Int(range.upperBound))").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.text)
                    if let strain = score(for: .strain)?.value, strain < range.lowerBound {
                        Text("mancano \(Int((range.lowerBound - strain).rounded()))").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    Text("ottimale —").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                }
            }
            NavigationLink {
                MetricDetailView(metric: .steps)
            } label: {
                ringCard(fraction: stepsToday.map { $0 / max(stepGoal, 1) },
                         text: stepsToday.map { "\(Int(($0 / max(stepGoal, 1) * 100).rounded()))%" },
                         color: Theme.brand, title: "Passi") {
                    Text(stepsToday.map { "\(Int($0))" } ?? "—").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.text)
                    Text("di \(Int(stepGoal))").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Passi \(stepsToday.map { Int($0).formatted() } ?? "nessun dato") su \(Int(stepGoal).formatted())")
        }
    }

    private var optimalStrain: ClosedRange<Double>? { ScoreEngine.optimalStrain(recovery: recoveryScore?.value) }

    private var sleepLine: String {
        guard let night = todayScores?.night else { return "—" }
        return "\(night.asleep.hoursMinutes) / \((todayScores?.sleepNeed ?? 0).hoursMinutes)"
    }

    /// Il recupero è parziale perché manca questo fattore (VFC o FC a riposo): la sua riga lo dice al posto del valore.
    private func recoveryLacks(_ factor: String) -> Bool {
        guard let score = recoveryScore, score.isPartial else { return false }
        return !score.factors.contains { $0.name == factor }
    }

    private func scoreButton<Lines: View>(_ kind: ScoreKind, @ViewBuilder lines: () -> Lines) -> some View {
        let s = score(for: kind)
        return Button {
            openScore = kind
        } label: {
            ringCard(fraction: s.map { $0.value / 100 }, text: s.map { "\($0.percent)" }, color: kind.color,
                     optimal: kind == .strain ? optimalStrain : nil, title: kind.title, lines: lines)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(kind.title) \(s.map { "\($0.percent) per cento" } ?? "nessun dato")")
    }

    private func ringCard<Lines: View>(fraction: Double?, text: String?, color: Color, optimal: ClosedRange<Double>? = nil,
                                       title: String, @ViewBuilder lines: () -> Lines) -> some View {
        HStack(spacing: 10) {
            ValueRing(fraction: fraction, text: text, color: color, size: optimal == nil ? 58 : 51, optimal: optimal)
                .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).textCase(.uppercase).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                lines()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .panel(padding: 12)
    }

    /// "VFC 58 ▲": la freccia c'è solo se il valore esce dalla tua norma (una deviazione standard).
    private func ringLine(_ label: String, _ value: Double?, trend: (String, Color)?) -> some View {
        let number = value.map { "\(Int($0.rounded()))" } ?? "—"
        return Text("\(label) \(number) \(Text(trend?.0 ?? "").foregroundStyle(trend?.1 ?? Theme.textSecondary))")
            .font(.numeric(11, weight: .regular))
            .foregroundStyle(Theme.text)
    }

    private func nightlyTrend(_ keyPath: KeyPath<DayScores, Double?>, metric: Metric) -> (String, Color)? {
        guard let status = VitalStatus.from(metric: metric, baseline: Baseline(upTo(nightly(keyPath)))),
              status.mark != .normal else { return nil }
        return (status.mark == .up ? "▲" : "▼", status.color)
    }

    // MARK: Stress ed energia

    private var stressAndEnergy: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { openScore = .stress } label: { stressPanel }
                .buttonStyle(.plain)
                .layoutPriority(1)
            if let energy = energyToday {
                VStack(alignment: .leading) {
                    Text("ENERGIA").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 6)
                    Text("\(Int(energy.rounded()))%").font(.numeric(24)).foregroundStyle(Theme.text)
                    Spacer(minLength: 6)
                    LinearBar(fraction: energy / 100, color: Theme.blueLight)
                }
                .frame(maxHeight: .infinity, alignment: .leading)
                .panel(padding: 12)
                .frame(width: 112)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Energia stimata \(Int(energy.rounded())) per cento")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var stressPanel: some View {
        let stress = stressToday
        let points = stress?.points.filter { !$0.isWorkout } ?? []
        func n(_ v: Double?) -> String { v.map { "\(Int($0.rounded()))" } ?? "—" }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("STRESS").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                Spacer()
                if let level = stress?.level, stress?.latest != nil {
                    Text(level).font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
                Text(n(stress?.latest)).font(.numeric(18)).foregroundStyle(Theme.text)
            }
            if points.count > 1 {
                Chart(points) { p in
                    LineMark(x: .value("Ora", p.date), y: .value("Stress", p.value))
                        .foregroundStyle(Theme.stress)
                        .lineStyle(StrokeStyle(lineWidth: 1.8))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: 0...100)
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 40)
            } else {
                Color.clear.frame(height: 40)
            }
            Text("MED \(n(stress?.mean)) · MAX \(n(stress?.max)) · MIN \(n(stress?.min))")
                .font(.numeric(10, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
            Text(todayScores?.heartRate.last.map { "agg. \($0.date.formatted(date: .omitted, time: .shortened))" } ?? "Nessun battito oggi")
                .font(.numeric(10, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
        }
        .panel(padding: 12)
    }

    // MARK: Settimana e nutrizione

    private var weekAndNutrition: some View {
        HStack(alignment: .top, spacing: 10) {
            NavigationLink {
                WeeklyJournalView()
            } label: {
                WeekSummaryCard(weights: biomarkers[.bodyMass] ?? [], steps: recentSteps)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .buttonStyle(.plain)
            Button {
                selectTab(.nutrition)
            } label: {
                NutritionHomeCard(day: selectedDay)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .buttonStyle(.plain)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Monitor della salute

    private var vitalsGrid: some View {
        LazyVGrid(columns: tileColumns, spacing: 8) {
            link(MetricDetailView(metric: .respiratoryRate)) {
                vitalTile(.respiratoryRate, title: "FR", unit: "giri/min", values: respiration) { String(format: "%.1f", $0) }
            }
            link(TrendDetailView(card: nightlyCard(.restingHR))) {
                vitalTile(.restingHR, title: "FCR", unit: "bpm", values: nightly(\.restingHR)) { String(format: "%.1f", $0) }
            }
            link(TrendDetailView(card: nightlyCard(.hrv))) {
                vitalTile(.hrv, title: "VFC", unit: "ms", values: nightly(\.hrv)) { String(format: "%.1f", $0) }
            }
            link(MetricDetailView(metric: .oxygen)) {
                vitalTile(.oxygen, title: "SpO₂", unit: "%", values: oxygen) { String(format: "%.1f", $0 * 100) }
            }
            link(MetricDetailView(metric: temperature.0)) { temperatureTile }
            link(SleepView()) { sleepTile }
        }
    }

    /// VFC e FC a riposo misurate nel sonno (le stesse del recupero).
    private func nightly(_ keyPath: KeyPath<DayScores, Double?>) -> [DailyValue] {
        history.days.compactMap { d in d[keyPath: keyPath].map { DailyValue(date: d.date, value: $0) } }
    }

    private func nightlyCard(_ metric: Metric) -> TrendCard {
        metric == .hrv
            ? TrendCard(title: "VFC a riposo", icon: "waveform.path.ecg", values: nightly(\.hrv),
                        format: Metric.hrv.format, higherIsBetter: true, color: Theme.good, referenceDay: selectedDay)
            : TrendCard(title: "FC a riposo", icon: "heart", values: nightly(\.restingHR),
                        format: Metric.restingHR.format, higherIsBetter: false, color: Theme.good, referenceDay: selectedDay)
    }

    private func vitalTile(_ metric: Metric, title: String, unit: String, values all: [DailyValue],
                           format: (Double) -> String) -> some View {
        let values = upTo(all)
        let recent = values.last.flatMap { isRecent($0.date) ? $0 : nil }
        return VitalTile(
            title: title,
            value: recent.map { format($0.value) },
            unit: unit,
            status: recent == nil ? nil : VitalStatus.from(metric: metric, baseline: Baseline(values)),
            position: recent == nil ? nil : position(of: recent!.value, in: values)
        )
    }

    private var temperatureTile: some View {
        let metric = temperature.0
        let values = upTo(temperature.1)
        let baseline = Baseline(values)
        let recent = baseline.flatMap { isRecent($0.latest.date) ? $0 : nil }
        return VitalTile(
            title: "Temp",
            value: recent.map { String(format: "%+.1f", $0.delta) },
            unit: "°C",
            status: VitalStatus.from(metric: metric, baseline: recent),
            position: recent.flatMap { position(of: $0.latest.value, in: values) }
        )
    }

    private var sleepTile: some View {
        let durations = nights.filter { $0.date < dayEnd }.map { DailyValue(date: $0.date, value: $0.asleep / 3600) }
        let night = lastNight.flatMap { isRecent($0.date) ? $0 : nil }
        let baseline = Baseline(durations)
        var status: VitalStatus? = nil
        if let baseline, night != nil {
            let z = baseline.zScore ?? 0
            status = abs(z) < 1
                ? VitalStatus(text: "Normale", color: Theme.textSecondary)
                : VitalStatus(text: z > 0 ? "Più elevato" : "Più ridotto", color: z > 0 ? Theme.neutral : Theme.warning,
                              mark: z > 0 ? .up : .down)
        }
        return VitalTile(
            title: "Sonno",
            value: night.map { $0.asleep.hoursMinutes },
            unit: "",
            status: status,
            position: night.flatMap { position(of: $0.asleep / 3600, in: durations) }
        )
    }

    private func link<Destination: View, Content: View>(_ destination: Destination,
                                                        @ViewBuilder label: () -> Content) -> some View {
        NavigationLink {
            destination
        } label: {
            label()
        }
        .buttonStyle(.plain)
    }

    private func position(of value: Double, in values: [DailyValue]) -> Double? {
        let numbers = values.map(\.value)
        guard let lo = numbers.min(), let hi = numbers.max(), hi > lo else { return 0.5 }
        return (value - lo) / (hi - lo)
    }

    // MARK: Sequenza temporale

    private var events: [TimelineEvent] {
        var list: [TimelineEvent] = []
        if let night = todayScores?.night ?? lastNight.flatMap({ $0.date == selectedDay ? $0 : nil }) {
            let detail = [sleepScore.map { "\($0.percent)%" }, night.asleep.hoursMinutes]
                .compactMap { $0 }.joined(separator: " · ")
            list.append(TimelineEvent(time: night.start, end: night.end, icon: "moon.fill", color: Theme.sleep,
                                      title: "Sonno principale", detail: detail))
        }
        for w in (isToday ? workoutsToday : (todayScores?.workouts ?? [])) {
            let kcal = w.activeKcal
            let detail = [w.duration.hoursMinutes, kcal.map { "\(Int($0)) kcal" }].compactMap { $0 }.joined(separator: " · ")
            list.append(TimelineEvent(time: w.startDate, end: w.startDate.addingTimeInterval(w.duration),
                                      icon: w.activityType.symbol, color: Theme.strain,
                                      title: w.activityType.italianName, detail: detail))
        }
        // in ordine di fine, come prima (il sonno conta al risveglio)
        return list.sorted { ($0.end ?? $0.time) < ($1.end ?? $1.time) }
    }

    @ViewBuilder private var timeline: some View {
        let items = events
        VStack(alignment: .leading, spacing: 8) {
            DayTimelineBar(day: selectedDay, events: items)
            if items.isEmpty {
                Text(isToday ? "Nessun evento registrato oggi." : "Nessun evento registrato in questo giorno.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items) { event in
                        NavigationLink {
                            if event.icon == "moon.fill" { SleepView() } else { ActivityView() }
                        } label: {
                            TimelineRow(event: event).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .panel(padding: 12)
    }

    // MARK: Caricamento

    private func load() async {
        let s = health
        async let scoresTask: Void = history.refresh()
        age = s.age()

        async let n = s.sleepNights(days: ScoreHistory.historyDays)
        async let r = s.daily(.restingHR, days: 30)
        async let h = s.daily(.hrv, days: 30)
        async let resp = s.daily(.respiratoryRate, days: ScoreHistory.historyDays)
        async let o = s.daily(.oxygen, days: ScoreHistory.historyDays)
        async let t = s.temperature(days: ScoreHistory.historyDays)
        async let e = s.daily(.activeEnergy, days: 30)
        async let hr = s.intradayHeartRate(on: .now, minutes: 1)
        async let w = s.workouts(days: 1)

        nights = (try? await n) ?? []
        restingHR = (try? await r) ?? []
        hrv = (try? await h) ?? []
        respiration = (try? await resp) ?? []
        oxygen = (try? await o) ?? []
        temperature = (try? await t) ?? (.wristTemp, [])
        energy = (try? await e) ?? []
        heartToday = (try? await hr) ?? []
        workoutsToday = ((try? await w) ?? []).filter { Calendar.current.isDateInToday($0.startDate) }

        var markers: [Metric: [DailyValue]] = [:]
        for metric in biomarkerMetrics {
            markers[metric] = (try? await s.daily(metric, days: 90)) ?? []
        }
        biomarkers = markers
        recentSteps = (try? await s.daily(.steps, days: 14)) ?? []
        await scoresTask

        // widget della schermata Home / blocco
        let todayScoresForWidget = history.today
        let todaySteps = recentSteps.last.flatMap { Calendar.current.isDateInToday($0.date) ? $0.value : nil }
        WidgetSnapshot.update { snap in
            snap.strain = todayScoresForWidget?.strain?.percent
            snap.recovery = todayScoresForWidget?.recovery?.percent
            snap.sleep = todayScoresForWidget?.sleep?.percent
            snap.steps = todaySteps
            snap.stepGoal = stepGoal
        }
    }
}

// MARK: - Impostazioni

struct SettingsView: View {
    @AppStorage(AppSettings.sleepNeedHours) private var sleepNeedHours: Double
    @AppStorage(AppSettings.stepGoal) private var stepGoal: Double
    @AppStorage(AppSettings.stepSource) private var stepSource: String
    @AppStorage(AppSettings.maxHeartRate) private var maxHeartRate: Double
    @State private var age: Int?
    @State private var sources: [StepSource] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.health) private var health

    private var automaticMaxHR: Double { ScoreEngine.maxHeartRate(age: age, custom: 0) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Fabbisogno di sonno: \(String(format: "%.1f", sleepNeedHours)) h",
                            value: $sleepNeedHours, in: 5...11, step: 0.25)
                    Stepper("Obiettivo passi: \(Int(stepGoal).formatted())",
                            value: $stepGoal, in: 2000...30000, step: 500)
                }
                Section {
                    Toggle("FC massima automatica", isOn: Binding(
                        get: { maxHeartRate == 0 },
                        set: { maxHeartRate = $0 ? 0 : automaticMaxHR }))
                    if maxHeartRate > 0 {
                        Stepper("FC massima: \(Int(maxHeartRate)) bpm", value: $maxHeartRate, in: 140...220, step: 1)
                    }
                } header: {
                    Text("Frequenza cardiaca")
                } footer: {
                    if age == nil {
                        Text("Serve per lo sforzo e per le zone cardiache. Salute non ci dà la tua data di nascita, quindi si usa \(Int(automaticMaxHR)) bpm (età presunta \(ScoreEngine.assumedAge) anni). Aggiungila in Salute (profilo → Dettagli sanitari) oppure imposta qui la tua frequenza massima reale.")
                    } else {
                        Text("Serve per lo sforzo e per le zone cardiache. Automatica: 220 − età = \(Int(automaticMaxHR)) bpm, con l'età letta da Salute (data di nascita). Se conosci la tua frequenza massima reale, impostala.")
                    }
                }
                Section {
                    Picker("Fonte dei passi", selection: $stepSource) {
                        Text("Tutte (come Salute)").tag("")
                        ForEach(sources, id: \.bundleIdentifier) { source in
                            Text(source.name).tag(source.bundleIdentifier)
                        }
                    }
                    NavigationLink("Confronta le fonti") { StepSourcesView() }
                } header: {
                    Text("Passi")
                } footer: {
                    Text("Salute unisce iPhone, Apple Watch e le altre app e conta ogni momento una sola volta, usando la fonte più in alto nel suo elenco. Per avere lo stesso numero dell'app del tuo dispositivo, scegli quella.")
                }
                Section("Nutrizione") {
                    NavigationLink("Obiettivi calorie e macro") {
                        NutritionGoalsView()
                    }
                }
                GoogleHealthSettingsSection()
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .task {
                age = health.age()
                var seen = Set<String>()
                sources = await health.stepSources().filter { seen.insert($0.bundleIdentifier).inserted }
            }
            .navigationTitle("Impostazioni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Passi per fonte

/// Mostra quanti passi ha scritto in Salute ciascuna fonte, oggi e ieri, e il totale unito.
struct StepSourcesView: View {
    @Environment(\.health) private var health
    @State private var today = StepBreakdown()
    @State private var yesterday = StepBreakdown()

    var body: some View {
        List {
            section("Oggi", today)
            section("Ieri", yesterday)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Passi per fonte")
        .task { await load() }
        .refreshable { await load() }
    }

    private func section(_ title: String, _ data: StepBreakdown) -> some View {
        Section {
            HStack {
                Text("Totale unito (come Salute)").fontWeight(.semibold)
                Spacer()
                Text(Int(data.merged).formatted()).fontDesign(.monospaced).fontWeight(.semibold)
            }
            ForEach(Array(data.bySource.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.name)
                    Spacer()
                    Text(Int(item.steps).formatted()).fontDesign(.monospaced).foregroundStyle(Theme.textSecondary)
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text("Le singole fonti non si sommano: Salute prende un solo valore per ogni momento, seguendo l'ordine delle fonti.")
        }
    }

    private func load() async {
        today = await health.stepBreakdown(for: .now)
        yesterday = await health.stepBreakdown(for: Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now)
    }
}

// HomeView non ha Preview: usa anche SwiftData e ScoreHistory, che non sono ancora iniettabili.
#if DEBUG
#Preview("Fonti dei passi") {
    NavigationStack { StepSourcesView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}
#endif
