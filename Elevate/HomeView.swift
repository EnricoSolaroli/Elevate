import SwiftUI
import HealthKit

struct HomeView: View {
    @Environment(\.health) private var health
    @AppStorage(AppSettings.sleepNeedHours) private var sleepNeedHours: Double
    @AppStorage(AppSettings.stepGoal) private var stepGoal: Double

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
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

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

    private func color(for kind: ScoreKind) -> Color { kind.color }

    private var coachingText: String {
        if history.loading && todayScores == nil { return "Sto calcolando i punteggi…" }
        if let d = todayScores, (sleepScore == nil || recoveryScore == nil), !d.missingInputs.isEmpty {
            return "In attesa dei dati della notte: in Salute mancano ancora \(d.missingInputs.joined(separator: ", ")). Apri Google Health per sincronizzare e poi trascina giù questa schermata."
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
                VStack(spacing: 14) {
                    header
                    scoresCard
                    Text("Stress ed energia").sectionTitle()
                    Button { openScore = .stress } label: {
                        StressHomeCard(stress: stressToday, updated: todayScores?.heartRate.last?.date)
                    }
                    .buttonStyle(.plain)
                    if let energy = energyToday { EnergyBar(energy: energy) }
                    Text("Monitor della salute").sectionTitle()
                    vitalsGrid
                    Text("Questa settimana").sectionTitle()
                    NavigationLink {
                        WeeklyJournalView()
                    } label: {
                        WeekSummaryCard(weights: biomarkers[.bodyMass] ?? [], steps: recentSteps)
                    }
                    .buttonStyle(.plain)
                    Text("Nutrizione").sectionTitle()
                    Button {
                        selectTab(.nutrition)
                    } label: {
                        NutritionHomeCard(day: selectedDay)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .padding(14)
                            }
                    }
                    .buttonStyle(.plain)
                    Text("Sequenza temporale").sectionTitle()
                    timeline
                    Text("Biomarcatori").sectionTitle()
                    ForEach(biomarkerMetrics) { metric in
                        NavigationLink {
                            MetricDetailView(metric: metric, initialRange: .quarter)
                        } label: {
                            BiomarkerRow(metric: metric, values: biomarkers[metric] ?? [])
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Impostazioni")
                }
            }
            .refreshable {
                await history.load()
                await load()
            }
            .task { await load() }
            .onChange(of: sleepNeedHours) { _, _ in Task { await history.load() } }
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

    private var header: some View {
        HStack(alignment: .bottom) {
            Button {
                showCalendar = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(selectedDay.formatted(.dateTime.weekday(.wide)).capitalized)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    HStack(spacing: 6) {
                        Text(titleText)
                            .font(.largeTitle.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down")
                            .font(.headline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Apre il calendario per vedere un altro giorno")
            Spacer()
            if !isToday {
                Button("Oggi") { selectedDay = Calendar.current.startOfDay(for: .now) }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleText: String {
        let cal = Calendar.current
        let date = selectedDay.formatted(.dateTime.day().month(.wide))
        if cal.isDateInToday(selectedDay) { return "Oggi, \(date)" }
        if cal.isDateInYesterday(selectedDay) { return "Ieri, \(date)" }
        return date
    }

    private var scoresCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 4) {
                ForEach([ScoreKind.strain, .recovery, .sleep]) { kind in
                    Button {
                        openScore = kind
                    } label: {
                        ScoreRing(kind: kind, score: score(for: kind),
                                  color: score(for: kind).map { kind.levelColor($0.value) } ?? color(for: kind),
                                  size: 74, lineWidth: 8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                NavigationLink {
                    MetricDetailView(metric: .steps)
                } label: {
                    StepsRing(steps: stepsToday, goal: stepGoal, size: 74, lineWidth: 8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
            Divider().overlay(Theme.separator)
            VStack(alignment: .leading, spacing: 4) {
                Text("COACHING")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(coachingText)
                    .font(.subheadline)
            }
        }
        .card(padding: 18)
    }

    // MARK: Monitor della salute

    private var vitalsGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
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
            icon: metric.icon,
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
            icon: metric.icon,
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
                ? VitalStatus(text: "Normale", color: Theme.good)
                : VitalStatus(text: z > 0 ? "Più elevato" : "Più ridotto", color: z > 0 ? Theme.neutral : Theme.warning)
        }
        return VitalTile(
            title: "Sonno",
            icon: "bed.double",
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
            let detail = [night.asleep.hoursMinutes, sleepScore.map { "\($0.percent)%" }]
                .compactMap { $0 }.joined(separator: " · ")
            list.append(TimelineEvent(time: night.end, icon: "moon.fill", color: Theme.sleep,
                                      title: "Sonno principale", detail: detail))
        }
        for w in (isToday ? workoutsToday : (todayScores?.workouts ?? [])) {
            let kcal = w.activeKcal
            let detail = [w.duration.hoursMinutes, kcal.map { "\(Int($0)) kcal" }].compactMap { $0 }.joined(separator: " · ")
            list.append(TimelineEvent(time: w.startDate, icon: w.activityType.symbol, color: Theme.strain,
                                      title: w.activityType.italianName, detail: detail))
        }
        return list.sorted { $0.time < $1.time }
    }

    @ViewBuilder private var timeline: some View {
        let items = events
        if items.isEmpty {
            Text(isToday ? "Nessun evento registrato oggi." : "Nessun evento registrato in questo giorno.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .card()
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(items) { event in
                    NavigationLink {
                        if event.icon == "moon.fill" { SleepView() } else { ActivityView() }
                    } label: {
                        HStack {
                            TimelineRow(event: event)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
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
    @State private var sources: [StepSource] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.health) private var health

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Fabbisogno di sonno: \(String(format: "%.1f", sleepNeedHours)) h",
                            value: $sleepNeedHours, in: 5...11, step: 0.25)
                    Stepper("Obiettivo passi: \(Int(stepGoal).formatted())",
                            value: $stepGoal, in: 2000...30000, step: 500)
                } footer: {
                    Text("L'età per la frequenza massima viene letta da Salute (data di nascita).")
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
                    Text("Salute unisce iPhone, Apple Watch e le altre app e conta ogni momento una sola volta, usando la fonte più in alto nel suo elenco. Per avere lo stesso numero di Google Health scegli Google Health.")
                }
                Section("Nutrizione") {
                    NavigationLink("Obiettivi calorie e macro") {
                        NutritionGoalsView()
                    }
                }
                // DIAGNOSI TEMPORANEA (bug 3): esito delle query dell'ultimo caricamento dello storico.
                Section("Diagnosi dello storico (temporanea)") {
                    let lines = ScoreHistory.shared.diagnostics
                    if lines.isEmpty { Text("Nessun caricamento ancora").foregroundStyle(Theme.textSecondary) }
                    ForEach(lines, id: \.self) { Text($0).font(.caption.monospaced()).textSelection(.enabled) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .task {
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
                Text(Int(data.merged).formatted()).monospacedDigit().fontWeight(.semibold)
            }
            ForEach(Array(data.bySource.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.name)
                    Spacer()
                    Text(Int(item.steps).formatted()).monospacedDigit().foregroundStyle(Theme.textSecondary)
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
