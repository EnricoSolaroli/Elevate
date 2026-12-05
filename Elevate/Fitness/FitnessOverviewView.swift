import SwiftUI
import SwiftData
import Charts
import HealthKit

// MARK: - Panoramica

struct FitnessOverviewView: View {
    @Environment(\.health) private var health
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt)
    private var sessions: [WorkoutSession]
    @Query private var library: [Exercise]
    @State private var range: RangeOption = .month
    @State private var vo2: [DailyValue] = []
    @State private var showInfo = false
    private var history: ScoreHistory { ScoreHistory.shared }

    private var cardio: TrainingLoad { TrainingLoadEngine.cardioLoad(from: history.days) }
    private var muscular: TrainingLoad { TrainingLoadEngine.muscularLoad(sessions: sessions, days: max(history.days.count, 60)) }
    private var recovery: [MuscleRecovery] { MuscleRecoveryEngine.compute(sessions: sessions, library: library) }
    private var focus: CardioFocus { CardioFocus.compute(days: history.days, range: range, maxHR: history.maxHeartRate) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                NavigationLink { TrainingCalendarView() } label: { weekStrip }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Settimana di allenamenti: apri il calendario")

                Text("Carico di allenamento").sectionTitle()
                HStack(spacing: 12) {
                    NavigationLink { TrainingLoadView(cardio: cardio, muscular: muscular, initial: 0) } label: {
                        LoadGaugeCard(title: "Cardio", load: cardio)
                    }
                    NavigationLink { TrainingLoadView(cardio: cardio, muscular: muscular, initial: 1) } label: {
                        LoadGaugeCard(title: "Muscolare", load: muscular)
                    }
                }
                .buttonStyle(.plain)

                Text("Cardio").sectionTitle()
                RangePicker(selection: $range)
                let periodWorkouts = history.days.filter { range.contains($0.date) }.flatMap(\.workouts)
                HStack(spacing: 12) {
                    NavigationLink { WorkoutsListView() } label: {
                        MiniStatCard(title: "Tutte le attività",
                                     value: periodWorkouts.reduce(0) { $0 + $1.duration }.hoursMinutes,
                                     subtitle: "Durata dell'attività", color: Theme.azure,
                                     series: history.days.filter { range.contains($0.date) }.map { DailyValue(date: $0.date, value: Double($0.exerciseMinutes)) })
                    }
                    NavigationLink { WorkoutsListView() } label: {
                        MiniStatCard(title: "Tutte le attività",
                                     value: "\(Int(periodWorkouts.compactMap(\.activeKcal).reduce(0, +)).formatted()) kcal",
                                     subtitle: "Energia attiva", color: Theme.azure,
                                     series: history.days.filter { range.contains($0.date) }.map { DailyValue(date: $0.date, value: $0.activeEnergy ?? 0) })
                    }
                }
                .buttonStyle(.plain)
                HStack(spacing: 12) {
                    NavigationLink { MetricDetailView(metric: .vo2Max) } label: {
                        MiniStatCard(title: "VO₂ max", value: vo2.last.map { String(format: "%.1f", $0.value) } ?? "—",
                                     subtitle: vo2Label, color: Theme.good, series: vo2)
                    }
                    NavigationLink { CardioFocusView(range: range) } label: {
                        FocusCard(focus: focus)
                    }
                }
                .buttonStyle(.plain)
                NavigationLink { CardioFocusView(range: range) } label: {
                    ZonesCard(focus: focus)
                }
                .buttonStyle(.plain)

                Text("Forza").sectionTitle()
                let periodSessions = sessions.filter { range.contains($0.startedAt) }
                HStack(spacing: 12) {
                    NavigationLink { MuscleRecoveryView(mode: .sets, range: range) } label: {
                        MiniStatCard(title: "Tutti i muscoli", value: "\(periodSessions.reduce(0) { $0 + $1.doneSets.count })",
                                     subtitle: "Set totali", color: Theme.coral,
                                     series: periodSessions.map { DailyValue(date: $0.startedAt, value: Double($0.doneSets.count)) })
                    }
                    NavigationLink { MuscleRecoveryView(mode: .volume, range: range) } label: {
                        MiniStatCard(title: "Tutti i muscoli", value: "\(Int(periodSessions.reduce(0) { $0 + $1.volume }).formatted()) kg",
                                     subtitle: "Volume totale", color: Theme.coral,
                                     series: periodSessions.map { DailyValue(date: $0.startedAt, value: $0.volume) })
                    }
                }
                .buttonStyle(.plain)
                NavigationLink { MuscleRecoveryView(mode: .recovery, range: range) } label: {
                    MuscleRecoveryCard(items: recovery)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .padding(.bottom, 24)
        }
        .task {
            await history.refresh()
            vo2 = (try? await health.daily(.vo2Max, days: 365)) ?? []
        }
        .refreshable { await history.load() }
    }

    /// Solo l'unità: niente giudizio ("Buono", "Eccellente"…), che dipenderebbe da età e sesso (fase 5).
    private var vo2Label: String {
        vo2.last == nil ? "Nessun dato" : Metric.vo2Max.axisUnit
    }

    /// Striscia della settimana con l'icona di quello che hai fatto ogni giorno; toccandola si apre il calendario.
    private var weekStrip: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let days = (-3...3).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
        return HStack(spacing: 6) {
            ForEach(days, id: \.self) { d in
                let ws = history.day(d)?.workouts ?? []
                let mine = sessions.filter { cal.isDate($0.startedAt, inSameDayAs: d) }
                let isToday = cal.isDateInToday(d)
                VStack(spacing: 6) {
                    Text(d.formatted(.dateTime.weekday(.narrow)).uppercased()).font(.caption2).foregroundStyle(Theme.textSecondary)
                    Text("\(cal.component(.day, from: d))").font(.subheadline.weight(isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? Theme.accent : .white)
                    TrainingDayIcon(workouts: ws, sessions: mine, isFuture: d > today)
                }
                .frame(maxWidth: .infinity)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
        .card(padding: 12)
    }
}

/// Cerchio di un giorno: l'icona della prima attività di Salute, un manubrio per un allenamento di Elevate,
/// riposo (zzz) o giorno futuro (tratteggio). Lo usano la striscia della settimana e il calendario.
struct TrainingDayIcon: View {
    let workouts: [HealthWorkout]
    let sessions: [WorkoutSession]
    let isFuture: Bool
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().fill(workouts.isEmpty && sessions.isEmpty ? Theme.panel : Theme.border).frame(width: size, height: size)
            if let w = workouts.first {
                Image(systemName: w.activityType.symbol).font(.caption).foregroundStyle(Theme.blueLight)
            } else if !sessions.isEmpty {
                Image(systemName: "dumbbell.fill").font(.caption).foregroundStyle(Theme.blueLight)
            } else if isFuture {
                Image(systemName: "circle.dashed").font(.caption2).foregroundStyle(Theme.textSecondary)
            } else {
                Image(systemName: "zzz").font(.caption2).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Card

struct LoadGaugeCard: View {
    let title: String
    let load: TrainingLoad

    var body: some View {
        let state = load.state()
        let range = load.optimal()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(Theme.textSecondary)
                Spacer()
                Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            Text(state.rawValue).font(.caption.weight(.semibold)).foregroundStyle(state.color).lineLimit(1).minimumScaleFactor(0.7)
            LoadGauge(value: load.acute, optimal: range, color: state.color, size: 110)
                .frame(maxWidth: .infinity)
            HStack(spacing: 4) {
                Image(systemName: "target").font(.caption2)
                Text("Ottimale: \(Int(range.lowerBound)) – \(Int(range.upperBound))").font(.caption2)
            }
            .foregroundStyle(Theme.textSecondary)
        }
        .card(padding: 14)
    }
}

/// Quadrante 0…max con l'arco "ottimale" in verde e il valore attuale.
struct LoadGauge: View {
    let value: Double
    let optimal: ClosedRange<Double>
    let color: Color
    var size: CGFloat = 120

    private var top: Double { max(optimal.upperBound * 1.6, value * 1.15, 10) }
    private func frac(_ v: Double) -> CGFloat { CGFloat(min(max(v / top, 0), 1)) * 0.75 }

    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75).stroke(Theme.border, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: frac(optimal.lowerBound), to: frac(optimal.upperBound))
                .stroke(Theme.good.opacity(0.35), style: StrokeStyle(lineWidth: 10, lineCap: .butt)).rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: frac(value))
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().fill(.white).frame(width: 10, height: 10)
                .offset(y: -size / 2 + 5)
                .rotationEffect(.degrees(135 + Double(frac(value)) * 360))
            VStack(spacing: 0) {
                Text("\(Int(value.rounded()))").font(.system(size: size * 0.26, weight: .bold, design: .monospaced))
            }
            HStack {
                Text("0").font(.caption2)
                Spacer()
                Text("\(Int(top))").font(.caption2)
            }
            .foregroundStyle(Theme.textSecondary)
            .frame(width: size * 0.78)
            .offset(y: size * 0.42)
        }
        .frame(width: size, height: size)
    }
}

struct MiniStatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let color: Color
    var series: [DailyValue] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                Spacer()
                Image(systemName: "arrow.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            Text(value).font(.headline).fontDesign(.monospaced).lineLimit(1).minimumScaleFactor(0.7)
            Text(subtitle).font(.caption2).foregroundStyle(color).lineLimit(1)
            if series.count >= 2 {
                Chart(series) { p in
                    LineMark(x: .value("g", p.date), y: .value("v", p.value)).foregroundStyle(color).interpolationMethod(.monotone)
                    AreaMark(x: .value("g", p.date), y: .value("v", p.value)).foregroundStyle(color.opacity(0.15)).interpolationMethod(.monotone)
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .frame(height: 36)
            } else {
                Rectangle().fill(.clear).frame(height: 36)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
}

struct FocusCard: View {
    let focus: CardioFocus
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Focus cardio").font(.caption).foregroundStyle(Theme.textSecondary)
                Spacer()
                Image(systemName: "arrow.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            Text(focus.trainingMinutes > 0 ? "\(Int((focus.share(focus.reducedAerobic) * 100).rounded()))%" : "—").font(.headline).fontDesign(.monospaced)
            Text(focus.label).font(.caption2).foregroundStyle(Theme.good)
            VStack(alignment: .leading, spacing: 4) {
                bar(focus.share(focus.reducedAerobic), Theme.good)
                bar(focus.share(focus.elevatedAerobic), Theme.blueLight)
                bar(focus.share(focus.anaerobic), Theme.text)
            }
            .frame(height: 36)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
    }
    private func bar(_ f: Double, _ c: Color) -> some View {
        GeometryReader { geo in
            Rectangle().fill(c).frame(width: max(4, geo.size.width * f), height: 6)
        }
        .frame(height: 6)
    }
}

struct ZonesCard: View {
    let focus: CardioFocus
    var body: some View {
        let top = focus.zoneMinutes.enumerated().max { $0.element < $1.element }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Zone di frequenza cardiaca").font(.caption).foregroundStyle(Theme.textSecondary)
                Spacer()
                Image(systemName: "arrow.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(top.map { "Zona \($0.offset)" } ?? "—").font(.headline)
                Text(top.map { TimeInterval($0.element * 60).hoursMinutes } ?? "").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .bottom, spacing: 6) {
                let maxM = max(focus.zoneMinutes.max() ?? 1, 1)
                ForEach(0..<6, id: \.self) { z in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3).fill(CardioFocus.zoneColors[z])
                            .frame(height: max(3, 44 * CGFloat(focus.zoneMinutes[z]) / CGFloat(maxM)))
                        Text("Z\(z)").font(.system(size: 9)).foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 60, alignment: .bottom)
        }
        .card(padding: 12)
    }
}

struct MuscleRecoveryCard: View {
    let items: [MuscleRecovery]
    private let shown: [BodyPart] = [.chest, .lats, .biceps, .triceps, .quads, .glutes]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recupero muscolare").font(.caption).foregroundStyle(Theme.textSecondary)
                Spacer()
                Image(systemName: "arrow.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(shown) { part in
                    if let r = items.first(where: { $0.part == part }) {
                        HStack(spacing: 8) {
                            Image(systemName: part.icon).font(.caption).foregroundStyle(Theme.textSecondary).frame(width: 18)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(part.rawValue).font(.caption).lineLimit(1)
                                Text(r.state == .calibration ? "Calibrazione" : "Recupero al \(Int(r.recovered.rounded()))%")
                                    .font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
                                RecoveryTicks(fraction: r.recovered / 100, color: r.state.color)
                            }
                        }
                    }
                }
            }
        }
        .card(padding: 12)
    }
}

struct RecoveryTicks: View {
    let fraction: Double
    let color: Color
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1).fill(Double(i) / 10 < fraction ? color : Theme.border).frame(height: 6)
            }
        }
    }
}

// MARK: - Carico di allenamento (dettaglio)

struct TrainingLoadView: View {
    let cardio: TrainingLoad
    let muscular: TrainingLoad
    @State var initial: Int
    @State private var showInfo = false

    private var load: TrainingLoad { initial == 0 ? cardio : muscular }
    private var isCardio: Bool { initial == 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                let state = load.state()
                let range = load.optimal()
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(load.acute.rounded()))").font(.system(size: 40, weight: .bold, design: .monospaced))
                        Text(Date.now.formatted(.dateTime.day().month(.wide).year())).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(state.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(state.color)
                        Label("Ottimale: \(Int(range.lowerBound)) – \(Int(range.upperBound))", systemImage: "target")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                Picker("Tipo", selection: $initial) {
                    Text("Carico cardiaco").tag(0)
                    Text("Carico muscolare").tag(1)
                }
                .pickerStyle(.segmented)

                loadChart
                    .card()

                Text(isCardio ? "Ripartizione del carico cardiaco" : "Distribuzione del carico muscolare").sectionTitle()
                VStack(spacing: 8) {
                    let dist = load.distribution(days: 30)
                    HStack {
                        Text("Stato").font(.caption).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("Durata").font(.caption).foregroundStyle(Theme.textSecondary).frame(width: 120, alignment: .leading)
                        Text("%").font(.caption).foregroundStyle(Theme.textSecondary).frame(width: 40, alignment: .trailing)
                    }
                    ForEach(dist.indices, id: \.self) { i in
                        let item = dist[i]
                        HStack {
                            Text(item.0.rawValue).font(.subheadline).lineLimit(2).minimumScaleFactor(0.8)
                            Spacer()
                            HStack(spacing: 8) {
                                Text("\(item.1)g").font(.caption).fontDesign(.monospaced).frame(width: 28, alignment: .leading)
                                ProgressBar(fraction: Double(item.1) / 30, color: item.0.color).frame(width: 84)
                            }
                            .frame(width: 120, alignment: .leading)
                            Text("\(Int((Double(item.1) / 30 * 100).rounded()))%").font(.caption).fontDesign(.monospaced).frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                .card()

                Text("Cos'è").sectionTitle()
                VStack(alignment: .leading, spacing: 10) {
                    Text(isCardio
                         ? "Il carico cardiaco ti aiuta a capire se ti stai allenando troppo, troppo poco o se stai mantenendo una routine equilibrata. Confronta il carico a breve termine (media degli ultimi 7 giorni) con quello a lungo termine (ultime 6 settimane): l'intervallo ottimale va da 0,8 a 1,3 volte il carico a lungo termine e si sposta con te, man mano che il tuo corpo si adatta."
                         : "Il carico muscolare misura quanto lavoro di forza stai facendo: ogni serie completata vale 4 punti, di più se portata vicino al cedimento (RIR 0–1) e di meno se lasci molte ripetizioni in riserva. Il carico degli ultimi 7 giorni viene confrontato con quello delle ultime 6 settimane.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    Divider().overlay(Theme.separator)
                    ForEach(LoadState.allCases.filter { $0 != .calibration } + [.calibration]) { s in
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(s.color).frame(width: 8, height: 8).padding(.top, 6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.rawValue).font(.subheadline.weight(.semibold))
                                Text(s.description(cardio: isCardio)).font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .card()
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(isCardio ? "Carico cardiaco" : "Carico muscolare")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Carico giornaliero (barre), media 7 giorni (linea) e fascia ottimale (area).
    private var loadChart: some View {
        let cal = Calendar.current
        let days = load.daily.suffix(42)
        let points = days.map { d -> (Date, Double, Double, ClosedRange<Double>) in
            (d.date, d.value, load.acute(at: d.date), load.optimal(at: d.date))
        }
        return Chart {
            ForEach(points.indices, id: \.self) { i in
                let p = points[i]
                AreaMark(x: .value("g", p.0), yStart: .value("min", p.3.lowerBound), yEnd: .value("max", p.3.upperBound))
                    .foregroundStyle(Theme.good.opacity(0.18)).interpolationMethod(.monotone)
            }
            ForEach(points.indices, id: \.self) { i in
                let p = points[i]
                BarMark(x: .value("g", p.0), y: .value("Carico", p.1)).foregroundStyle(Theme.tick)
            }
            ForEach(points.indices, id: \.self) { i in
                let p = points[i]
                LineMark(x: .value("g", p.0), y: .value("7 gg", p.2)).foregroundStyle(load.state(at: p.0).color).interpolationMethod(.monotone)
                PointMark(x: .value("g", p.0), y: .value("7 gg", p.2)).foregroundStyle(load.state(at: p.0).color).symbolSize(cal.isDateInToday(p.0) ? 60 : 12)
            }
        }
        .chartYAxis { AxisMarks(position: .trailing) }
        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
        .frame(height: 220)
    }
}

// MARK: - Gruppi muscolari (recupero, serie, volume) con figura

struct MuscleRecoveryView: View {
    enum Mode: String, CaseIterable { case recovery = "Recupero", sets = "Serie", volume = "Volume" }
    @State var mode: Mode
    @State var range: RangeOption
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt)
    private var sessions: [WorkoutSession]
    @Query private var library: [Exercise]
    @State private var selected: BodyPart?

    private var recovery: [MuscleRecovery] { MuscleRecoveryEngine.compute(sessions: sessions, library: library) }
    private var sets: [BodyPart: Double] { MuscleRecoveryEngine.sets(sessions: sessions, library: library, in: range) }
    private var volume: [BodyPart: Double] { MuscleRecoveryEngine.volume(sessions: sessions, library: library, in: range) }

    private func color(_ part: BodyPart) -> Color {
        switch mode {
        case .recovery:
            return recovery.first { $0.part == part }?.state.color ?? Theme.textSecondary
        case .sets, .volume:
            let map = mode == .sets ? sets : volume
            let top = max(map.values.max() ?? 1, 1)
            let f = (map[part] ?? 0) / top
            return f == 0 ? Theme.border : Theme.coral.opacity(0.35 + 0.65 * f)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Vista", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if mode != .recovery { RangePicker(selection: $range) }

                BodyMapView(colors: Dictionary(uniqueKeysWithValues: BodyPart.allCases.map { ($0, color($0)) }), selected: $selected)
                    .frame(height: 300)
                    .card()

                legend

                VStack(spacing: 0) {
                    ForEach(rows) { part in
                        row(part)
                        if part != rows.last { Divider().overlay(Theme.separator) }
                    }
                }
                .panelBackground(radius: 16)

                Text(mode == .recovery
                     ? "Ogni serie completata affatica i muscoli che allena (per intero il muscolo principale, per metà i secondari), di più se vicina al cedimento. La fatica si smaltisce in modo esponenziale: muscoli grandi come gambe, dorsali e petto in circa 2,5 giorni, braccia e spalle in meno di 2, polpacci, avambracci e core in circa 1,5. Il recupero è la fatica residua rispetto a quanto quel muscolo regge di solito in una settimana. Serve almeno 3 allenamenti di quel muscolo nelle ultime 6 settimane per uscire dalla calibrazione."
                     : "Serie e volume (kg × ripetizioni) per gruppo nel periodo scelto. Gli esercizi contano per intero sul muscolo principale e per metà sui secondari.")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Gruppi muscolari")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var rows: [BodyPart] {
        switch mode {
        case .recovery:
            return recovery.sorted { a, b in
                if (a.state == .calibration) != (b.state == .calibration) { return b.state == .calibration }
                return a.recovered < b.recovered
            }.map(\.part)
        case .sets: return BodyPart.allCases.sorted { (sets[$0] ?? 0) > (sets[$1] ?? 0) }
        case .volume: return BodyPart.allCases.sorted { (volume[$0] ?? 0) > (volume[$1] ?? 0) }
        }
    }

    private func row(_ part: BodyPart) -> some View {
        HStack(spacing: 12) {
            Image(systemName: part.icon).foregroundStyle(Theme.textSecondary).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(part.rawValue).font(.subheadline)
                switch mode {
                case .recovery:
                    if let r = recovery.first(where: { $0.part == part }) {
                        Text(r.state == .calibration
                             ? "Calibrazione · \(Int(r.weeklySets.rounded())) serie negli ultimi 7 gg"
                             : "\(r.state.rawValue) · \(Int(r.recovered.rounded()))%" + (r.lastTrained.map { " · ultimo \($0.formatted(.dateTime.weekday(.abbreviated).day()))" } ?? ""))
                            .font(.caption).foregroundStyle(r.state.color)
                    }
                case .sets:
                    Text("\(Int((sets[part] ?? 0).rounded())) serie").font(.caption).foregroundStyle(Theme.textSecondary)
                case .volume:
                    Text("\(Int((volume[part] ?? 0).rounded()).formatted()) kg").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if mode == .recovery, let r = recovery.first(where: { $0.part == part }) {
                RecoveryTicks(fraction: r.state == .calibration ? 0 : r.recovered / 100, color: r.state.color).frame(width: 70)
            } else {
                let map = mode == .sets ? sets : volume
                ProgressBar(fraction: (map[part] ?? 0) / max(map.values.max() ?? 1, 1), color: Theme.coral).frame(width: 70)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(selected == part ? Theme.brand : .clear)
        .contentShape(Rectangle())
        .onTapGesture { selected = selected == part ? nil : part }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            if mode == .recovery {
                ForEach([MuscleState.recovered, .fatigued, .exhausted, .calibration], id: \.self) { s in
                    HStack(spacing: 5) { Circle().fill(s.color).frame(width: 8, height: 8); Text(s.rawValue).font(.caption).foregroundStyle(Theme.textSecondary) }
                }
            } else {
                HStack(spacing: 5) { Circle().fill(Theme.coral.opacity(0.4)).frame(width: 8, height: 8); Text("Meno").font(.caption).foregroundStyle(Theme.textSecondary) }
                HStack(spacing: 5) { Circle().fill(Theme.coral).frame(width: 8, height: 8); Text("Più").font(.caption).foregroundStyle(Theme.textSecondary) }
            }
            Spacer()
        }
    }
}

/// Figura schematica, fronte e retro, con i gruppi colorati.
struct BodyMapView: View {
    let colors: [BodyPart: Color]
    @Binding var selected: BodyPart?

    var body: some View {
        HStack(spacing: 24) {
            figure(front: true)
            figure(front: false)
        }
        .padding(.vertical, 8)
    }

    /// Un pezzo della figura, in coordinate relative (0–1).
    private func piece(_ part: BodyPart?, _ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ r: CGFloat, in size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: r, style: .continuous)
            .fill(part.flatMap { colors[$0] } ?? Theme.border)
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(part != nil && selected == part ? Color.white : .clear, lineWidth: 2))
            .frame(width: size.width * rw, height: size.height * rh)
            .position(x: size.width * x, y: size.height * y)
            .onTapGesture { if let part { selected = selected == part ? nil : part } }
    }

    private func figure(front: Bool) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let rect = { (part: BodyPart?, x: CGFloat, y: CGFloat, rw: CGFloat, rh: CGFloat, r: CGFloat) in
                self.piece(part, x, y, rw, rh, r, in: geo.size)
            }
            ZStack {
                // sagoma
                Circle().fill(Theme.border).frame(width: w * 0.2, height: w * 0.2).position(x: w * 0.5, y: h * 0.07)
                rect(nil, 0.5, 0.33, 0.44, 0.36, 18)             // tronco
                rect(nil, 0.17, 0.33, 0.12, 0.36, 12)            // braccio sx
                rect(nil, 0.83, 0.33, 0.12, 0.36, 12)            // braccio dx
                rect(nil, 0.39, 0.73, 0.18, 0.5, 14)             // gamba sx
                rect(nil, 0.61, 0.73, 0.18, 0.5, 14)             // gamba dx
                if front {
                    rect(.shoulders, 0.27, 0.2, 0.12, 0.07, 10); rect(.shoulders, 0.73, 0.2, 0.12, 0.07, 10)
                    rect(.chest, 0.4, 0.26, 0.19, 0.1, 8); rect(.chest, 0.6, 0.26, 0.19, 0.1, 8)
                    rect(.core, 0.5, 0.41, 0.2, 0.17, 6)
                    rect(.biceps, 0.17, 0.3, 0.1, 0.13, 8); rect(.biceps, 0.83, 0.3, 0.1, 0.13, 8)
                    rect(.forearms, 0.15, 0.45, 0.09, 0.12, 8); rect(.forearms, 0.85, 0.45, 0.09, 0.12, 8)
                    rect(.quads, 0.39, 0.62, 0.15, 0.2, 10); rect(.quads, 0.61, 0.62, 0.15, 0.2, 10)
                    rect(.adductors, 0.47, 0.6, 0.05, 0.14, 4); rect(.adductors, 0.53, 0.6, 0.05, 0.14, 4)
                    rect(.calves, 0.39, 0.86, 0.11, 0.17, 8); rect(.calves, 0.61, 0.86, 0.11, 0.17, 8)
                } else {
                    rect(.traps, 0.5, 0.21, 0.3, 0.09, 8)
                    rect(.shoulders, 0.27, 0.2, 0.12, 0.07, 10); rect(.shoulders, 0.73, 0.2, 0.12, 0.07, 10)
                    rect(.lats, 0.4, 0.34, 0.17, 0.15, 8); rect(.lats, 0.6, 0.34, 0.17, 0.15, 8)
                    rect(.lowerBack, 0.5, 0.46, 0.16, 0.08, 6)
                    rect(.triceps, 0.17, 0.3, 0.1, 0.13, 8); rect(.triceps, 0.83, 0.3, 0.1, 0.13, 8)
                    rect(.forearms, 0.15, 0.45, 0.09, 0.12, 8); rect(.forearms, 0.85, 0.45, 0.09, 0.12, 8)
                    rect(.glutes, 0.42, 0.56, 0.15, 0.09, 10); rect(.glutes, 0.58, 0.56, 0.15, 0.09, 10)
                    rect(.hamstrings, 0.39, 0.7, 0.14, 0.16, 10); rect(.hamstrings, 0.61, 0.7, 0.14, 0.16, 10)
                    rect(.calves, 0.39, 0.87, 0.11, 0.17, 8); rect(.calves, 0.61, 0.87, 0.11, 0.17, 8)
                }
                Text(front ? "Fronte" : "Retro").font(.caption2).foregroundStyle(Theme.textSecondary).position(x: w * 0.5, y: h * 0.99)
            }
        }
        .aspectRatio(0.45, contentMode: .fit)
    }
}

// MARK: - Focus cardio e zone (dettaglio)

struct CardioFocusView: View {
    @State var range: RangeOption
    private var history: ScoreHistory { ScoreHistory.shared }
    private var focus: CardioFocus { CardioFocus.compute(days: history.days, range: range, maxHR: history.maxHeartRate) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                RangePicker(selection: $range)
                let f = focus
                VStack(alignment: .leading, spacing: 10) {
                    Text("Focus cardio").font(.headline)
                    Text(f.label).font(.title2.bold())
                    focusRow("Aerobico ridotto", f.reducedAerobic, f, Theme.good)
                    focusRow("Aerobico elevato", f.elevatedAerobic, f, Theme.blueLight)
                    focusRow("Anaerobico", f.anaerobic, f, Theme.text)
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Zone di frequenza cardiaca").font(.headline)
                    Text("Durante gli allenamenti del periodo · \(TimeInterval(f.trainingMinutes * 60).hoursMinutes) in zona")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                    Chart {
                        ForEach(0..<6, id: \.self) { z in
                            BarMark(x: .value("Zona", "Z\(z)"), y: .value("Minuti", f.zoneMinutes[z]))
                                .foregroundStyle(CardioFocus.zoneColors[z])
                                .annotation(position: .top) {
                                    Text(f.zoneMinutes[z] > 0 ? TimeInterval(f.zoneMinutes[z] * 60).hoursMinutes : "")
                                        .font(.caption2).foregroundStyle(Theme.textSecondary)
                                }
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 180)
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Cosa sono").font(.headline)
                    Text("Le zone sono calcolate sulla tua riserva cardiaca (differenza tra frequenza massima stimata e frequenza a riposo). Il focus cardio mostra come si distribuisce il tempo di allenamento tra le tre soglie di intensità.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    zoneText(0, "Zona 0 · sotto il 50%", "Riposo o attività molto leggera.")
                    zoneText(1, "Zona 1 · 50–60%", "Riscaldamento e recupero attivo.")
                    zoneText(2, "Zona 2 · 60–70%", "Base aerobica: sforzo sostenibile a lungo, brucia più grassi.")
                    zoneText(3, "Zona 3 · 70–80%", "Aerobico elevato: migliora la forma cardiovascolare.")
                    zoneText(4, "Zona 4 · 80–90%", "Soglia: sforzo duro, sostenibile per poco.")
                    zoneText(5, "Zona 5 · oltre il 90%", "Anaerobico: sforzi massimali e brevi.")
                }
                .card()
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Focus cardio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await history.refresh() }
    }

    private func focusRow(_ title: String, _ minutes: Int, _ f: CardioFocus, _ color: Color) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            ProgressBar(fraction: f.share(minutes), color: color).frame(width: 110)
            Text("\(Int((f.share(minutes) * 100).rounded()))%").font(.subheadline.weight(.semibold)).fontDesign(.monospaced).frame(width: 44, alignment: .trailing)
            Text(TimeInterval(minutes * 60).hoursMinutes).font(.caption).fontDesign(.monospaced).foregroundStyle(Theme.textSecondary).frame(width: 60, alignment: .trailing)
        }
    }

    private func zoneText(_ z: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(CardioFocus.zoneColors[z]).frame(width: 8, height: 8).padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
