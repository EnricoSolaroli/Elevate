import SwiftUI
import Charts
import HealthKit

// MARK: - Scheda trend (valore + "rispetto alla norma" + mini grafico con fascia)

struct TrendCard: View {
    let title: String
    let icon: String
    /// Serie storica (ultimi 30–60 giorni), ultimo = valore mostrato.
    let values: [DailyValue]
    let format: (Double) -> String
    /// nil = non giudicare (es. orari), true = più alto è meglio, false = più basso è meglio.
    var higherIsBetter: Bool? = nil
    var color: Color = Theme.accent
    /// Colore del punto in base al valore (es. semaforo).
    var pointColor: ((Double) -> Color)? = nil

    var latest: DailyValue? { values.last }
    var band: NormBand? { NormBand(values.dropLast().suffix(30).map(\.value)) }

    var status: (String, Color) {
        guard let latest else { return ("Nessun dato", Theme.textSecondary) }
        guard let band else { return ("Serve più storico", Theme.textSecondary) }
        switch band.position(of: latest.value) {
        case .inside: return ("Intervallo normale", Theme.good)
        case .above:
            guard let h = higherIsBetter else { return ("Superiore alla norma", Theme.neutral) }
            return ("Superiore alla norma", h ? Theme.neutral : Theme.warning)
        case .below:
            guard let h = higherIsBetter else { return ("Inferiore alla norma", Theme.neutral) }
            return ("Inferiore alla norma", h ? Theme.warning : Theme.neutral)
        }
    }

    var body: some View {
        NavigationLink {
            TrendDetailView(card: self)
        } label: {
            content
        }
        .buttonStyle(.plain)
    }

    private var content: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(latest.map { format($0.value) } ?? "Nessun dato")
                    .font(.title2.bold())
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    Image(systemName: statusIcon).font(.caption2)
                    Text(status.0).font(.caption)
                }
                .foregroundStyle(status.1)
            }
            Spacer(minLength: 4)
            sparkline
                .frame(width: 120, height: 56)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .card(padding: 14)
    }

    private var statusIcon: String {
        guard let latest, let band else { return "xmark.circle" }
        switch band.position(of: latest.value) {
        case .inside: return "checkmark.circle.fill"
        case .above: return "arrow.up.circle.fill"
        case .below: return "arrow.down.circle.fill"
        }
    }

    @ViewBuilder private var sparkline: some View {
        let pts = Array(values.suffix(30))
        if pts.count < 2 {
            Rectangle().fill(.clear)
        } else {
            // fascia "normale" calcolata su una finestra mobile di 14 giorni
            Chart {
                ForEach(pts.indices, id: \.self) { i in
                    let window = pts[max(0, i - 14)..<i].map(\.value)
                    if let b = NormBand(Array(window)) {
                        AreaMark(x: .value("g", pts[i].date), yStart: .value("min", b.low), yEnd: .value("max", b.high))
                            .foregroundStyle(color.opacity(0.18))
                            .interpolationMethod(.monotone)
                    }
                }
                ForEach(pts) { p in
                    LineMark(x: .value("g", p.date), y: .value("v", p.value))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.monotone)
                }
                if let last = pts.last {
                    PointMark(x: .value("g", last.date), y: .value("v", last.value))
                        .foregroundStyle(pointColor?(last.value) ?? color)
                        .symbolSize(50)
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
        }
    }
}

// MARK: - Calendario dei punteggi

/// Un mese di anelli: ogni giorno il suo punteggio, colorato per livello. Tocca un giorno per aprirlo.
struct ScoreCalendarView: View {
    let kind: ScoreKind
    @Binding var selected: Date
    @Environment(\.dismiss) private var dismiss
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    private var history: ScoreHistory { ScoreHistory.shared }
    private let cal = Calendar.current

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).year()).capitalized)
                        .font(.title2.bold())
                    Spacer()
                    Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                    Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                        .disabled(cal.date(byAdding: .month, value: 1, to: month)! > .now)
                }
                .padding(.horizontal)
                HStack {
                    ForEach(["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"], id: \.self) { d in
                        Text(d).font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal)
                Divider().overlay(Theme.separator)
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 14) {
                        ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 72) }
                        ForEach(daysInMonth, id: \.self) { day in
                            dayCell(day)
                        }
                    }
                    .padding()
                    legend
                }
                HStack {
                    Button("Oggi") {
                        month = cal.dateInterval(of: .month, for: .now)?.start ?? .now
                        selected = cal.startOfDay(for: .now)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } }
            }
            .task { await history.refresh() }
        }
        .presentationDetents([.large])
    }

    private var daysInMonth: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private var leadingBlanks: Int { (cal.component(.weekday, from: month) + 5) % 7 }

    private func shift(_ m: Int) { month = cal.date(byAdding: .month, value: m, to: month) ?? month }

    private func dayCell(_ day: Date) -> some View {
        let future = day > cal.startOfDay(for: .now)
        let value = history.day(day).flatMap { kind.value(in: $0) }
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        return Button {
            selected = cal.startOfDay(for: day)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 4)
                    if let value {
                        Circle()
                            .trim(from: 0, to: CGFloat(value / 100))
                            .stroke(kind.levelColor(value), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 30, height: 30)
                Text("\(cal.component(.day, from: day))")
                    .font(.footnote.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(future ? Theme.textSecondary.opacity(0.5) : (cal.isDateInToday(day) ? Theme.accent : .white))
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(isSelected ? Theme.cardRaised : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel("\(day.formatted(.dateTime.day().month())) \(value.map { "\(Int($0))%" } ?? "nessun dato")")
    }

    private var legend: some View {
        let items: [(String, Double)]
        switch kind {
        case .recovery: items = [("Basso", 20), ("Medio", 50), ("Alto", 80)]
        case .strain: items = [("Leggero", 20), ("Moderato", 55), ("Alto", 80)]
        case .sleep: items = [("Scarso", 40), ("Discreto", 70), ("Ottimo", 90)]
        case .stress: items = [("Ridotto", 10), ("Moderato", 35), ("Elevato", 70)]
        }
        return HStack(spacing: 16) {
            ForEach(items, id: \.0) { item in
                HStack(spacing: 5) {
                    Circle().fill(kind.levelColor(item.1)).frame(width: 8, height: 8)
                    Text(item.0).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.bottom)
    }
}

// MARK: - Intestazione con data e calendario

struct ScoreDateHeader: View {
    let kind: ScoreKind
    @Binding var selected: Date
    @State private var showCalendar = false

    var body: some View {
        Button {
            showCalendar = true
        } label: {
            HStack(spacing: 6) {
                Text(label)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)
        }
        .sheet(isPresented: $showCalendar) {
            ScoreCalendarView(kind: kind, selected: $selected)
        }
    }

    private var label: String {
        let cal = Calendar.current
        if cal.isDateInToday(selected) { return "Oggi, \(selected.formatted(.dateTime.day().month(.wide)))" }
        if cal.isDateInYesterday(selected) { return "Ieri, \(selected.formatted(.dateTime.day().month(.wide)))" }
        return selected.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized
    }
}

// MARK: - Dettaglio punteggio (stile Bevel)

struct ScoreDetailView: View {
    let kind: ScoreKind
    @State var selected: Date = Calendar.current.startOfDay(for: .now)
    @Environment(\.dismiss) private var dismiss
    @State private var showInfo = false
    @State private var showFactors = false
    private var history: ScoreHistory { ScoreHistory.shared }

    private var day: DayScores? { history.day(selected) }
    private var score: Score? {
        switch kind {
        case .strain: return day?.strain
        case .recovery: return day?.recovery
        case .sleep: return day?.sleep
        case .stress: return day?.stress.flatMap { s in s.mean.map { Score(value: $0, factors: []) } }
        }
    }
    private var color: Color { kind.color }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        Text(kind.title).font(.title2.bold())
                        ScoreDateHeader(kind: kind, selected: $selected)
                    }
                    .padding(.top, 4)

                    ring
                    if score == nil, let d = day, !d.missingInputs.isEmpty, kind == .sleep || kind == .recovery {
                        Label("Mancano in Salute: \(d.missingInputs.joined(separator: ", ")).", systemImage: "exclamationmark.circle")
                            .font(.caption)
                            .foregroundStyle(Theme.warning)
                    }
                    keyStats
                    coaching
                    insightsButton
                    chronology
                    Text("Trend").sectionTitle()
                    trends
                }
                .padding()
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showInfo = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("Come si calcola")
                }
            }
            .sheet(isPresented: $showInfo) {
                ScoreInfoSheet(kind: kind, score: score, day: day)
            }
            .sheet(isPresented: $showFactors) {
                ScoreInfoSheet(kind: kind, score: score, day: day, startOnFactors: true)
            }
            .task { await history.refresh() }
        }
    }

    // MARK: Pezzi

    private var ring: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: 16)
            if kind == .strain, let range = ScoreEngine.optimalStrain(recovery: day?.recovery?.value) {
                Circle()
                    .trim(from: CGFloat(range.lowerBound / 100), to: CGFloat(range.upperBound / 100))
                    .stroke(Theme.good.opacity(0.35), style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            Circle()
                .trim(from: 0, to: CGFloat((score?.value ?? 0) / 100))
                .stroke(score.map { kind.levelColor($0.value) } ?? color, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(score.map { kind == .stress ? "\($0.percent)" : "\($0.percent)%" } ?? "—")
                    .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                Text(subtitle).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 190, height: 190)
        .padding(.vertical, 6)
    }

    private var subtitle: String {
        switch kind {
        case .strain: return "Sforzo"
        case .recovery: return (score?.value ?? 0) >= 67 ? "Recuperato" : ((score?.value ?? 0) >= 34 ? "Nella norma" : "Affaticato")
        case .sleep: return "Qualità"
        case .stress: return day?.stress?.level ?? "Stress"
        }
    }

    @ViewBuilder private var keyStats: some View {
        switch kind {
        case .strain:
            if let range = ScoreEngine.optimalStrain(recovery: day?.recovery?.value) {
                HStack(spacing: 4) {
                    Text("Sforzo ottimale:").foregroundStyle(Theme.textSecondary)
                    Text("\(Int(range.lowerBound)) – \(Int(range.upperBound))%").fontWeight(.semibold)
                }
                .font(.subheadline)
            }
            HStack(spacing: 12) {
                statBox("Durata", "\(day?.exerciseMinutes ?? 0) min", "timer")
                statBox("Energia attiva", day?.activeEnergy.map { "\(Int($0)) kcal" } ?? "—", "flame")
            }
        case .recovery:
            HStack(spacing: 12) {
                statBox("VFC a riposo", day?.hrv.map { Metric.hrv.format($0) } ?? "—", "waveform.path.ecg")
                statBox("FC a riposo", day?.restingHR.map { Metric.restingHR.format($0) } ?? "—", "heart")
            }
        case .sleep:
            HStack(spacing: 12) {
                statBox("Tempo a letto", day?.night.map { $0.end.timeIntervalSince($0.start).hoursMinutes } ?? "—", "bed.double")
                statBox("Durata del sonno", day?.night.map { $0.asleep.hoursMinutes } ?? "—", "clock")
            }
            if let d = day {
                HStack(spacing: 12) {
                    statBox("Fabbisogno stanotte", d.sleepNeed.hoursMinutes, "target")
                    statBox("Banca del sonno (7 gg)", (d.sleepDebt > 0 ? "−" : "+") + abs(d.sleepDebt).hoursMinutes, "building.columns")
                }
            }
        case .stress:
            HStack(spacing: 12) {
                statBox("Più elevato", day?.stress?.max.map { "\(Int($0))" } ?? "—", "arrow.up")
                statBox("Minimo", day?.stress?.min.map { "\(Int($0))" } ?? "—", "arrow.down")
                statBox("Media", day?.stress?.mean.map { "\(Int($0))" } ?? "—", "equal")
            }
        }
    }

    private func statBox(_ title: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.title3.bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private var coaching: some View {
        let text: String
        switch kind {
        case .strain: text = ScoreEngine.strainCoaching(strain: day?.strain, recovery: day?.recovery?.value)
        case .recovery:
            let hist = history.days.filter { $0.date < selected }.suffix(30)
            text = ScoreEngine.recoveryCoaching(score: day?.recovery, hrv: day?.hrv, hrvMean: hist.compactMap(\.hrv).mean,
                                                rhr: day?.restingHR, rhrMean: hist.compactMap(\.restingHR).mean)
        case .sleep: text = ScoreEngine.sleepCoaching(score: day?.sleep, asleep: day?.night?.asleep, need: day?.sleepNeed ?? 8 * 3600)
        case .stress:
            let base = history.days.filter { $0.date < selected }.suffix(30).compactMap { $0.stress?.mean }
            text = ScoreEngine.stressCoaching(day?.stress, baseline: base)
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Coaching").font(.caption).foregroundStyle(Theme.textSecondary)
            Text(text).font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var insightsButton: some View {
        Button { showFactors = true } label: {
            HStack {
                Label("Da cosa dipende il punteggio", systemImage: "sparkles")
                Spacer()
                Image(systemName: "arrow.right")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var chronology: some View {
        if kind == .stress, let s = day?.stress {
            StressDayChart(result: s, night: day?.night, date: selected)
        } else {
            let events = chronologyEvents
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(kind == .sleep ? "Cronologia del sonno" : (kind == .strain ? "Cronologia dello sforzo" : "Cronologia del recupero"))
                        .font(.headline)
                    Spacer()
                    Text("\(events.count) event\(events.count == 1 ? "o" : "i")").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if events.isEmpty {
                    Text("Nessun evento").font(.subheadline).foregroundStyle(Theme.textSecondary)
                }
                ForEach(events) { e in
                    HStack(spacing: 12) {
                        Image(systemName: e.icon).foregroundStyle(e.color).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(.subheadline)
                            Text(e.detail).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text(e.time).font(.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private struct ChronoEvent: Identifiable {
        let id = UUID()
        let time: String, title: String, detail: String, icon: String, color: Color
    }

    private var chronologyEvents: [ChronoEvent] {
        guard let d = day else { return [] }
        var list: [ChronoEvent] = []
        if kind != .strain, let n = d.night {
            list.append(ChronoEvent(time: n.end.formatted(date: .omitted, time: .shortened), title: "Sonno principale",
                                    detail: "\(d.sleep.map { "\($0.percent)%" } ?? "—") · \(n.asleep.hoursMinutes)",
                                    icon: "moon.stars.fill", color: Theme.sleep))
        }
        if kind != .sleep {
            for w in d.workouts {
                let kcal = w.activeKcal.map { " · \(Int($0)) kcal" } ?? ""
                list.append(ChronoEvent(time: w.startDate.formatted(date: .omitted, time: .shortened),
                                        title: w.workoutActivityType.italianName,
                                        detail: w.duration.hoursMinutes + kcal, icon: w.workoutActivityType.symbol, color: .green))
            }
        }
        return list
    }

    private func series(_ f: (DayScores) -> Double?) -> [DailyValue] {
        history.days.filter { $0.date <= selected }.compactMap { d in f(d).map { DailyValue(date: d.date, value: $0) } }
    }
    private func pct(_ v: Double) -> String { "\(Int(v.rounded())) %" }

    @ViewBuilder private var trends: some View {
        switch kind {
        case .recovery:
            TrendCard(title: "Punteggio di recupero", icon: "leaf", values: series { $0.recovery?.value }, format: pct, higherIsBetter: true, color: color, pointColor: kind.levelColor)
            TrendCard(title: "VFC a riposo", icon: "waveform.path.ecg", values: series(\.hrv), format: Metric.hrv.format, higherIsBetter: true, color: Theme.good)
            TrendCard(title: "FC a riposo", icon: "heart", values: series(\.restingHR), format: Metric.restingHR.format, higherIsBetter: false, color: Theme.good)
            TrendCard(title: "Frequenza respiratoria", icon: "lungs", values: series(\.respiratory), format: Metric.respiratoryRate.format, higherIsBetter: false, color: Theme.good)
            TrendCard(title: "Temperatura del polso", icon: "thermometer.medium", values: series(\.temperature), format: Metric.wristTemp.format, color: Theme.good)
        case .sleep:
            TrendCard(title: "Punteggio di sonno", icon: "zzz", values: series { $0.sleep?.value }, format: pct, higherIsBetter: true, color: color, pointColor: kind.levelColor)
            TrendCard(title: "Durata del sonno", icon: "clock", values: series { $0.night?.asleep }, format: { $0.hoursMinutes }, higherIsBetter: true, color: color)
            TrendCard(title: "Sonno REM", icon: "moon", values: series { $0.night.flatMap { $0.hasStages ? $0.total(.rem) : nil } }, format: { $0.hoursMinutes }, higherIsBetter: true, color: color)
            TrendCard(title: "Sonno profondo", icon: "moon.fill", values: series { $0.night.flatMap { $0.hasStages ? $0.total(.deep) : nil } }, format: { $0.hoursMinutes }, higherIsBetter: true, color: color)
            TrendCard(title: "Banca del sonno", icon: "building.columns", values: series { -$0.sleepDebt }, format: { ($0 < 0 ? "−" : "+") + abs($0).hoursMinutes }, higherIsBetter: true, color: Theme.warning)
            TrendCard(title: "Orario del sonno", icon: "clock", values: series { $0.night.map { $0.minutesFromEvening($0.start) } }, format: clockLabel(fromEveningMinutes:), color: color)
            TrendCard(title: "Orario di risveglio", icon: "sunrise", values: series { $0.night.map { $0.minutesFromEvening($0.end) } }, format: clockLabel(fromEveningMinutes:), color: color)
        case .strain:
            TrendCard(title: "Punteggio di sforzo", icon: "flame", values: series { $0.strain?.value }, format: pct, color: color, pointColor: kind.levelColor)
            TrendCard(title: "Durata dell'esercizio", icon: "timer", values: series { Double($0.exerciseMinutes) }, format: { "\(Int($0)) min" }, higherIsBetter: true, color: color)
            TrendCard(title: "FC diurna", icon: "heart", values: series(\.daytimeHR), format: Metric.heartRate.format, higherIsBetter: false, color: color)
            TrendCard(title: "Energia attiva", icon: "flame.fill", values: series(\.activeEnergy), format: Metric.activeEnergy.format, higherIsBetter: true, color: color)
            TrendCard(title: "Passi", icon: "figure.walk", values: series(\.steps), format: Metric.steps.format, higherIsBetter: true, color: color)
        case .stress:
            TrendCard(title: "Punteggio di stress", icon: "gauge.with.needle", values: series { $0.stress?.mean }, format: { "\(Int($0.rounded()))" }, higherIsBetter: false, color: color, pointColor: kind.levelColor)
            TrendCard(title: "Stress a riposo (da sveglio)", icon: "figure.stand", values: series { $0.stress?.awake }, format: { "\(Int($0.rounded()))" }, higherIsBetter: false, color: color)
            TrendCard(title: "Stress durante il sonno", icon: "moon.zzz", values: series { $0.stress?.sleeping }, format: { "\(Int($0.rounded()))" }, higherIsBetter: false, color: color)
        }
    }

    @ViewBuilder private var links: some View {
        switch kind {
        case .sleep:
            dataLink("Sonno: fasi, durata e orari", "bed.double.fill") { SleepView() }
        case .recovery:
            dataLink("HRV", "waveform.path.ecg") { MetricDetailView(metric: .hrv) }
            dataLink("Frequenza a riposo", "heart") { MetricDetailView(metric: .restingHR) }
            dataLink("Temperatura, respirazione, SpO₂", "thermometer.medium") { RecoveryView() }
        case .strain:
            dataLink("Frequenza cardiaca di oggi", "heart.fill") { HeartView() }
            dataLink("Allenamenti", "figure.strengthtraining.traditional") { WorkoutsListView() }
            dataLink("Attività", "figure.walk") { ActivityView() }
        case .stress:
            dataLink("Frequenza cardiaca di oggi", "heart.fill") { HeartView() }
            dataLink("HRV", "waveform.path.ecg") { MetricDetailView(metric: .hrv) }
        }
    }
}

// MARK: - Spiegazione e fattori

struct ScoreInfoSheet: View {
    let kind: ScoreKind
    let score: Score?
    let day: DayScores?
    var startOnFactors = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if startOnFactors { factors; explanation } else { explanation; factors }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(startOnFactors ? "Da cosa dipende" : "Come si calcola")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private var explanation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(kind.title, systemImage: kind.icon).font(.headline)
            Text(kind.explanation).font(.subheadline).foregroundStyle(Theme.textSecondary)
            if kind == .strain {
                Divider().overlay(Theme.separator)
                Text("Zone di frequenza cardiaca").font(.subheadline.weight(.semibold))
                Text("Le zone sono calcolate sulla tua riserva cardiaca: zona 1 = 50–60%, zona 2 = 60–70%, zona 3 = 70–80%, zona 4 = 80–90%, zona 5 = oltre il 90%. Zona 1–2 allenano la base aerobica e bruciano più grassi, zona 3 migliora la forma, zona 4–5 sono sforzi intensi e brevi.")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .card()
    }

    @ViewBuilder private var factors: some View {
        if let score, !score.factors.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text(score.factors.contains { $0.weight > 0 } ? "Fattori di oggi" : "Minuti per zona").font(.headline)
                ForEach(score.factors) { f in FactorRow(factor: f, color: kind.color) }
                if let note = score.note { Text(note).font(.caption).foregroundStyle(Theme.textSecondary) }
            }
            .card()
        } else if kind == .stress, let s = day?.stress {
            VStack(alignment: .leading, spacing: 10) {
                Text("Oggi").font(.headline)
                stressRow("Ridotto", s.minutes.low, Theme.good)
                stressRow("Moderato", s.minutes.moderate, Theme.warning)
                stressRow("Elevato", s.minutes.high, Color(hex: 0xFF6B6B))
            }
            .card()
        } else {
            Text("Dati insufficienti per calcolarlo in questo giorno.").foregroundStyle(Theme.textSecondary).card()
        }
    }

    private func stressRow(_ title: String, _ minutes: Int, _ color: Color) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(TimeInterval(minutes * 60).hoursMinutes).font(.subheadline).monospacedDigit().foregroundStyle(color)
        }
    }
}

// MARK: - Grafico stress della giornata

struct StressDayChart: View {
    let result: ScoreEngine.StressResult
    let night: SleepNight?
    let date: Date

    var body: some View {
        let total = max(result.minutes.low + result.minutes.moderate + result.minutes.high, 1)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.day().month(.wide).year())).font(.headline)
                Text("STRESS DEL GIORNO").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
            Chart {
                if let n = night {
                    RectangleMark(xStart: .value("Inizio", max(n.start, Calendar.current.startOfDay(for: date))),
                                  xEnd: .value("Fine", n.end), yStart: .value("a", 0), yEnd: .value("b", 100))
                        .foregroundStyle(Theme.sleep.opacity(0.15))
                        .annotation(position: .top) { Image(systemName: "moon.stars.fill").font(.caption).foregroundStyle(Theme.sleep) }
                }
                ForEach(result.points) { p in
                    if p.isWorkout {
                        BarMark(x: .value("Ora", p.date), y: .value("Allenamento", 100), width: 2)
                            .foregroundStyle(Theme.good.opacity(0.12))
                    } else {
                        LineMark(x: .value("Ora", p.date), y: .value("Stress", p.value))
                            .foregroundStyle(.linearGradient(colors: [Theme.good, Theme.warning, Color(hex: 0xFF6B6B)], startPoint: .bottom, endPoint: .top))
                            .interpolationMethod(.monotone)
                    }
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis { AxisMarks(position: .trailing, values: [0, 25, 50, 75, 100]) }
            .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 6)) { _ in AxisValueLabel(format: .dateTime.hour().minute()) } }
            .chartXScale(domain: Calendar.current.startOfDay(for: date)...(Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date)) ?? date))
            .frame(height: 170)
            HStack {
                Spacer()
                Text("Durata: \(TimeInterval(total * 60).hoursMinutes)").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            bar("Elevato", result.minutes.high, total, Color(hex: 0xFF6B6B))
            bar("Mod.", result.minutes.moderate, total, Theme.warning)
            bar("Ridotto", result.minutes.low, total, Color(hex: 0x5BD6C2))
            Text("La fascia viola è il sonno; le barre verdi chiare sono gli allenamenti, esclusi dal calcolo.")
                .font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private func bar(_ title: String, _ minutes: Int, _ total: Int, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.subheadline).frame(width: 64, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color).frame(width: geo.size.width * CGFloat(minutes) / CGFloat(total))
                }
            }
            .frame(height: 8)
            Text("\(Int((Double(minutes) / Double(total) * 100).rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit().frame(width: 44, alignment: .trailing)
            Text(TimeInterval(minutes * 60).hoursMinutes).font(.caption).monospacedDigit().foregroundStyle(Theme.textSecondary).frame(width: 58, alignment: .trailing)
        }
    }
}

// MARK: - Card stress ed energia per la Home

struct StressHomeCard: View {
    let stress: ScoreEngine.StressResult?
    let updated: Date?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(stress.map { ScoreKind.stress.levelColor($0.latest ?? 0) } ?? Theme.textSecondary).frame(width: 8, height: 8)
                    Text("Stress di oggi").font(.headline)
                }
                Text(updated.map { "Ultimo aggiornamento alle \($0.formatted(date: .omitted, time: .shortened))" } ?? "Nessun battito oggi")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                HStack(spacing: 0) {
                    stat("Più el.", stress?.max, Theme.warning)
                    Divider().overlay(Theme.separator).frame(height: 32)
                    stat("Minimo", stress?.min, Color(hex: 0x5BD6C2))
                    Divider().overlay(Theme.separator).frame(height: 32)
                    stat("Media", stress?.mean, Theme.good)
                }
                .padding(.top, 6)
            }
            Spacer()
            StressGauge(value: stress?.latest, size: 92)
            Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.map { "\(Int($0.rounded()))" } ?? "—").font(.title3.bold()).monospacedDigit().foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Barra dell'energia stimata (parte da sonno e recupero, scende con le ore sveglio e lo sforzo).
struct EnergyBar: View {
    let energy: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "bolt.fill").foregroundStyle(Theme.good)
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(0..<40, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Double(i) / 40 < energy / 100 ? Theme.good : Color.white.opacity(0.12))
                    }
                }
                .frame(width: geo.size.width)
            }
            .frame(height: 16)
            Text("\(Int(energy.rounded()))%").font(.subheadline.weight(.semibold)).monospacedDigit()
        }
        .card(padding: 14)
        .accessibilityLabel("Energia stimata \(Int(energy.rounded())) per cento")
    }
}

/// Quadrante a tacche 0–100 (verde → giallo → rosso) con il valore al centro.
struct StressGauge: View {
    let value: Double?
    var size: CGFloat = 120

    var body: some View {
        ZStack {
            ForEach(0..<40, id: \.self) { i in
                let frac = Double(i) / 39
                let angle = Angle(degrees: -135 + frac * 270)
                let lit = value.map { frac <= $0 / 100 } ?? false
                Capsule()
                    .fill(lit ? tickColor(frac) : Color.white.opacity(0.12))
                    .frame(width: size * 0.03, height: size * 0.11)
                    .offset(y: -size * 0.42)
                    .rotationEffect(angle)
            }
            VStack(spacing: 0) {
                Text(value.map { "\(Int($0.rounded()))" } ?? "—")
                    .font(.system(size: size * 0.3, weight: .bold, design: .rounded)).monospacedDigit()
                Text(level).font(.system(size: size * 0.11, weight: .semibold)).foregroundStyle(levelColor)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Stress \(value.map { "\(Int($0))" } ?? "non disponibile"), \(level)")
    }

    private var level: String {
        guard let v = value else { return "—" }
        return v < 25 ? "Ridotto" : (v < 50 ? "Mod." : "Elevato")
    }
    private var levelColor: Color { value.map { ScoreKind.stress.levelColor($0) } ?? Theme.textSecondary }

    private func tickColor(_ f: Double) -> Color {
        f < 0.3 ? Theme.good : (f < 0.55 ? Color(hex: 0xC9E85A) : (f < 0.75 ? Theme.warning : Color(hex: 0xFF6B6B)))
    }
}


// MARK: - Dettaglio di un trend

/// Grafico completo di una scheda trend, con periodo, fascia normale, valori toccabili e statistiche.
struct TrendDetailView: View {
    let card: TrendCard
    @State private var range: RangeOption = .month
    @State private var selected: Date?

    private var values: [DailyValue] { card.values.filter { range.contains($0.date) } }

    private var picked: DailyValue? {
        guard let selected else { return nil }
        return values.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.latest.map { card.format($0.value) } ?? "Nessun dato")
                        .font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(card.status.0).font(.subheadline).foregroundStyle(card.status.1)
                    if let b = card.band {
                        Text("Il tuo intervallo normale (ultimi 30 giorni): \(card.format(max(b.low, 0))) – \(card.format(b.high))")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                RangePicker(selection: $range)
                chart.card()
                stats
                Text("Elevate calcola i punteggi dell'ultimo anno: periodi più lunghi mostrano quello che c'è.")
                    .font(.caption2).foregroundStyle(Theme.textSecondary)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var chart: some View {
        let pts = values
        return Chart {
            ForEach(pts.indices, id: \.self) { i in
                let window = Array(card.values.filter { $0.date < pts[i].date }.suffix(14)).map(\.value)
                if let b = NormBand(window) {
                    AreaMark(x: .value("Giorno", pts[i].date, unit: .day), yStart: .value("min", b.low), yEnd: .value("max", b.high))
                        .foregroundStyle(card.color.opacity(0.15))
                        .interpolationMethod(.monotone)
                }
            }
            ForEach(pts) { p in
                LineMark(x: .value("Giorno", p.date, unit: .day), y: .value("Valore", p.value))
                    .foregroundStyle(card.color)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Giorno", p.date, unit: .day), y: .value("Valore", p.value))
                    .foregroundStyle(card.pointColor?(p.value) ?? card.color)
                    .symbolSize(pts.count > 45 ? 8 : 24)
            }
            if let p = picked {
                RuleMark(x: .value("Giorno", p.date, unit: .day))
                    .foregroundStyle(.white.opacity(0.35))
                    .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 1) {
                            Text(card.format(p.value)).font(.caption.weight(.bold)).monospacedDigit()
                            Text(p.date.formatted(.dateTime.weekday(.abbreviated).day().month())).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $selected)
        .chartYAxis { AxisMarks(position: .trailing) }
        .frame(height: 260)
    }

    private var stats: some View {
        let v = values.map(\.value)
        return HStack {
            stat("Media", v.mean)
            stat("Minimo", v.min())
            stat("Massimo", v.max())
            stat("Giorni", v.isEmpty ? nil : Double(v.count), plain: true)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Double?, plain: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.map { plain ? "\(Int($0))" : card.format($0) } ?? "—").font(.subheadline.weight(.semibold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Calendario della Home (tre anelli per giorno)

/// Ogni giorno con tre anelli concentrici: sforzo (esterno), recupero, sonno (interno). Tocca un giorno per aprirlo in Home.
struct HomeCalendarView: View {
    @Binding var selected: Date
    @Environment(\.dismiss) private var dismiss
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    private var history: ScoreHistory { ScoreHistory.shared }
    private let cal = Calendar.current

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).year()).capitalized).font(.title2.bold())
                    Spacer()
                    Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                    Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                        .disabled(cal.date(byAdding: .month, value: 1, to: month)! > .now)
                }
                .padding(.horizontal)
                HStack {
                    ForEach(["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"], id: \.self) { d in
                        Text(d).font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal)
                Divider().overlay(Theme.separator)
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 14) {
                        ForEach(0..<((cal.component(.weekday, from: month) + 5) % 7), id: \.self) { _ in Color.clear.frame(height: 72) }
                        ForEach(daysInMonth, id: \.self) { day in cell(day) }
                    }
                    .padding()
                    HStack(spacing: 16) {
                        legend("Sforzo", ScoreKind.strain.color)
                        legend("Recupero", ScoreKind.recovery.color)
                        legend("Sonno", ScoreKind.sleep.color)
                    }
                    .padding(.bottom)
                }
                HStack {
                    Button("Oggi") {
                        selected = cal.startOfDay(for: .now)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Scegli un giorno")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } } }
            .onAppear { month = cal.dateInterval(of: .month, for: selected)?.start ?? month }
        }
        .presentationDetents([.large])
    }

    private var daysInMonth: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private func shift(_ m: Int) { month = cal.date(byAdding: .month, value: m, to: month) ?? month }

    private func cell(_ day: Date) -> some View {
        let future = day > cal.startOfDay(for: .now)
        let d = history.day(day)
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        return Button {
            selected = cal.startOfDay(for: day)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    ring(d?.strain?.value, ScoreKind.strain.color, size: 34)
                    ring(d?.recovery?.value, ScoreKind.recovery.color, size: 24)
                    ring(d?.sleep?.value, ScoreKind.sleep.color, size: 14)
                }
                .frame(width: 34, height: 34)
                Text("\(cal.component(.day, from: day))")
                    .font(.footnote.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(future ? Theme.textSecondary.opacity(0.5) : (cal.isDateInToday(day) ? Theme.accent : .white))
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(isSelected ? Theme.cardRaised : Theme.card, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.formatted(.dateTime.day().month()))
    }

    private func ring(_ value: Double?, _ color: Color, size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: 3)
            if let value {
                Circle().trim(from: 0, to: CGFloat(value / 100))
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}
