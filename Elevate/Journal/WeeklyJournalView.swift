import SwiftUI
import SwiftData
import HealthKit

// MARK: - Dati

struct JournalDay: Identifiable {
    let date: Date
    var weight: Double?
    var steps: Double?
    /// Calorie dagli alimenti registrati in Elevate.
    var eaten: Double?
    var manualKcal: Double?
    var target: Double
    var typeName: String?
    var cheat: Bool
    /// Alimentazione non registrata per intero: fuori dalla media, ma non conta come sgarro.
    var untracked: Bool = false
    /// ✅ giornata perfetta: niente sgarro e almeno 10.000 passi (con o senza allenamento).
    var perfect: Bool { !isFuture && !cheat && (steps ?? 0) >= 10_000 }
    var note: String
    /// Allenamenti fatti con Elevate.
    var workouts: [String]
    /// Altri allenamenti trovati in Salute (bici, corsa, cardio…).
    var otherWorkouts: [String]
    /// Routine prevista dalla scheda.
    var planned: String?

    var id: Date { date }
    var kcal: Double? { DayCalories.total(eaten: eaten, manual: manualKcal) }
    var trained: Bool { !workouts.isEmpty || !otherWorkouts.isEmpty }
    var isFuture: Bool { date > Calendar.current.startOfDay(for: .now) }
}

struct JournalWeek: Identifiable {
    let start: Date
    let days: [JournalDay]
    var id: Date { start }

    private var past: [JournalDay] { days.filter { !$0.isFuture } }
    var weights: [Double] { past.compactMap(\.weight) }
    var avgWeight: Double? { weights.mean }
    /// Media delle calorie nei giorni registrati, sgarri e giorni non tracciati esclusi.
    var avgKcal: Double? { past.filter { !$0.cheat && !$0.untracked }.compactMap(\.kcal).mean }
    var avgTarget: Double? { past.map(\.target).mean }
    var cheats: Int { past.filter(\.cheat).count }
    var avgSteps: Double? { past.compactMap(\.steps).mean }
    var trainedDays: Int { past.filter(\.trained).count }
    var plannedDays: Int { days.filter { $0.planned != nil }.count }
    var sessions: Int { past.reduce(0) { $0 + $1.workouts.count + $1.otherWorkouts.count } }

    var end: Date { Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start }
    var isCurrent: Bool { Calendar.current.isDate(start, equalTo: .now, toGranularity: .weekOfYear) && start <= .now && end >= Calendar.current.startOfDay(for: .now) }
}

func italianNumber(_ v: Double, decimals: Int = 1) -> String {
    String(format: "%.\(decimals)f", v).replacingOccurrences(of: ".", with: ",")
}

func mondayOf(_ date: Date) -> Date {
    let calendar = Calendar.current
    let weekday = calendar.component(.weekday, from: date)
    return calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: calendar.startOfDay(for: date)) ?? date
}

// MARK: - Vista

/// Il tuo diario giorno per giorno, raggruppato per settimana, senza doverlo scrivere a mano.
struct WeeklyJournalView: View {
    @Environment(\.health) private var health
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }) private var sessions: [WorkoutSession]
    @Query private var dayLogs: [DayLog]
    @Query private var programs: [Program]
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]
    private var goalsReader = GoalsReader()

    @AppStorage(AppSettings.phaseName) private var phaseName: String
    @AppStorage(AppSettings.phaseStart) private var phaseStart: Double

    @State private var weeksShown = 8
    @State private var weights: [Date: Double] = [:]
    @State private var steps: [Date: Double] = [:]
    @State private var healthWorkouts: [Date: [String]] = [:]
    /// Calorie registrate in Salute da altre app, per giorno.
    @State private var externalKcal: [Date: Double] = [:]
    @State private var expanded: Set<Date> = []
    @State private var editingDay: Date?
    @State private var showPhase = false
    @State private var copiedWeek: Date?

    var body: some View {
        let weeks = buildWeeks()
        ScrollView {
            VStack(spacing: 14) {
                ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                    let previous = index + 1 < weeks.count ? weeks[index + 1] : nil
                    weekCard(week, previous: previous)
                }
                Button("Mostra settimane precedenti") { weeksShown += 8 }
                    .font(.subheadline.weight(.semibold))
                    .padding(.vertical, 8)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Diario settimanale")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showPhase = true } label: { Image(systemName: "flag") }
                    .accessibilityLabel("Fase (cut, bulk…)")
            }
        }
        .task(id: weeksShown) { await loadHealth() }
        .onAppear {
            if expanded.isEmpty { expanded = [mondayOf(.now)] }
        }
        .sheet(item: Binding(get: { editingDay.map { DateRef(date: $0) } }, set: { editingDay = $0?.date })) { ref in
            DayEditSheet(date: ref.date, currentWeight: weights[ref.date], dayTypes: dayTypes) {
                Task { await loadHealth() }
            }
        }
        .sheet(isPresented: $showPhase) {
            PhaseSheet(name: phaseName, start: phaseStart > 0 ? Date(timeIntervalSince1970: phaseStart) : mondayOf(.now)) { name, start in
                phaseName = name
                phaseStart = name.isEmpty ? 0 : mondayOf(start).timeIntervalSince1970
            }
        }
    }

    // MARK: Scheda settimana

    private func weekLabel(_ week: JournalWeek) -> String {
        if phaseStart > 0 {
            let start = Date(timeIntervalSince1970: phaseStart)
            let days = Calendar.current.dateComponents([.day], from: mondayOf(start), to: week.start).day ?? 0
            let n = days / 7 + 1
            if n >= 1 { return "Settimana \(n)" + (phaseName.isEmpty ? "" : " · \(phaseName)") }
        }
        return "Settimana \(Calendar.current.component(.weekOfYear, from: week.start))"
    }

    private func weekCard(_ week: JournalWeek, previous: JournalWeek?) -> some View {
        let isOpen = expanded.contains(week.start)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(weekLabel(week)).font(.headline)
                        if week.isCurrent {
                            Text("IN CORSO")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    Text("\(week.start.formatted(.dateTime.day().month())) – \(week.end.formatted(.dateTime.day().month()))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Menu {
                    Button {
                        UIPasteboard.general.string = noteText(week)
                        copiedWeek = week.start
                        // la spunta "copiato" resta solo un attimo
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            if copiedWeek == week.start { copiedWeek = nil }
                        }
                    } label: {
                        Label("Copia come nota", systemImage: "doc.on.doc")
                    }
                    ShareLink(item: noteText(week)) {
                        Label("Condividi", systemImage: "square.and.arrow.up")
                    }
                } label: {
                    Image(systemName: copiedWeek == week.start ? "checkmark.circle.fill" : "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(copiedWeek == week.start ? Theme.good : Theme.textSecondary)
                        .frame(width: 44, height: 36)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                stat("Peso medio", week.avgWeight.map { "\(italianNumber($0, decimals: 2)) kg" } ?? "—",
                     detail: weightDelta(week, previous))
                stat("Calorie medie", week.avgKcal.map { "\(Int($0.rounded()))" } ?? "—",
                     detail: week.avgTarget.map { ("obiettivo \(Int($0.rounded()))", Theme.textSecondary) })
                stat("Sgarri", "\(week.cheats)", detail: nil, color: week.cheats > 0 ? Theme.warning : .white)
                stat("Passi medi", week.avgSteps.map { Int($0.rounded()).formatted() } ?? "—", detail: nil)
                stat("Allenamenti", week.plannedDays > 0 ? "\(week.trainedDays)/\(week.plannedDays)" : "\(week.trainedDays)",
                     detail: week.plannedDays > 0 ? ("giorni fatti / previsti", Theme.textSecondary) : ("giorni con allenamento", Theme.textSecondary))
                stat("Sessioni", "\(week.sessions)", detail: nil)
            }

            Button {
                withAnimation {
                    if isOpen { expanded.remove(week.start) } else { expanded.insert(week.start) }
                }
            } label: {
                HStack {
                    Text(isOpen ? "Nascondi i giorni" : "Mostra i giorni").font(.subheadline.weight(.medium))
                    Image(systemName: "chevron.down").rotationEffect(.degrees(isOpen ? 180 : 0)).font(.caption)
                }
                .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)

            if isOpen {
                VStack(spacing: 0) {
                    ForEach(week.days) { day in
                        HStack(alignment: .top, spacing: 6) {
                            Button {
                                editingDay = day.date
                            } label: {
                                dayRow(day)
                            }
                            .buttonStyle(.plain)
                            if day.perfect {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Theme.good)
                                    .frame(width: 36, height: 36)
                                    .padding(.top, 6)
                                    .accessibilityLabel("Giornata perfetta: 10.000 passi e niente sgarro")
                            }
                        }
                        if day.id != week.days.last?.id { Divider().overlay(Theme.separator) }
                    }
                }
                if let mean = week.avgWeight {
                    Text("media: (\(week.weights.map { italianNumber($0) }.joined(separator: "+")))/\(week.weights.count) = \(italianNumber(mean, decimals: 3))")
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .card()
    }

    private func weightDelta(_ week: JournalWeek, _ previous: JournalWeek?) -> (String, Color)? {
        guard let now = week.avgWeight, let before = previous?.avgWeight else { return nil }
        let d = now - before
        return ("\(d >= 0 ? "+" : "−")\(italianNumber(abs(d), decimals: 2)) vs prima", d <= 0 ? Theme.good : Theme.warning)
    }

    private func stat(_ title: String, _ value: String, detail: (String, Color)?, color: Color = .white) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text(value).font(.subheadline.weight(.bold)).fontDesign(.monospaced).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let detail {
                Text(detail.0).font(.caption2).foregroundStyle(detail.1).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    private func dayRow(_ day: JournalDay) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day.date.formatted(.dateTime.weekday(.abbreviated)).capitalized)
                    .font(.caption2)
                    .foregroundStyle(Calendar.current.isDateInToday(day.date) ? Theme.accent : Theme.textSecondary)
                Text(day.date.formatted(.dateTime.day().month(.twoDigits)))
                    .font(.subheadline.weight(.semibold))
                    .fontDesign(.monospaced)
            }
            .frame(width: 48, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    Label(day.weight.map { italianNumber($0) } ?? "—", systemImage: "scalemass")
                    if day.cheat {
                        Label("sgarro", systemImage: "fork.knife").foregroundStyle(Theme.warning)
                    } else if day.untracked {
                        Label("non tracciato", systemImage: "questionmark.circle").foregroundStyle(Theme.textSecondary)
                    } else {
                        Label(day.kcal.map { "\(Int($0.rounded()))" } ?? "—", systemImage: "flame")
                            .foregroundStyle(kcalColor(day))
                    }
                    if let steps = day.steps {
                        Label(Int(steps).formatted(), systemImage: "figure.walk")
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .font(.caption.monospaced())
                let all = day.workouts + day.otherWorkouts
                if !all.isEmpty {
                    Text(all.joined(separator: " + "))
                        .font(.caption)
                        .foregroundStyle(.white)
                } else if !day.isFuture {
                    Text("rest").font(.caption).foregroundStyle(Theme.textSecondary)
                } else if let planned = day.planned {
                    Text("Previsto: \(planned)").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if let type = day.typeName {
                    Text("\(type) · obiettivo \(Int(day.target)) kcal").font(.caption2).foregroundStyle(Theme.textSecondary)
                }
                if !day.note.isEmpty {
                    Text(day.note).font(.caption2).italic().foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func kcalColor(_ day: JournalDay) -> Color {
        guard let kcal = day.kcal, day.target > 0 else { return .white }
        let ratio = kcal / day.target
        if ratio > 1.08 { return Theme.warning }
        if ratio < 0.85 { return Theme.neutral }
        return Theme.good
    }

    // MARK: Nota nel tuo formato

    private func noteText(_ week: JournalWeek) -> String {
        var lines: [String] = [weekLabel(week)]
        for day in week.days where !day.isFuture {
            var parts = ["-\(day.date.formatted(.dateTime.day().month(.twoDigits)))"]
            if let w = day.weight { parts.append("peso \(italianNumber(w))") }
            if day.cheat {
                parts.append("cal sgarro")
            } else if day.untracked {
                parts.append("cal non tracciate")
            } else if let k = day.kcal {
                parts.append("cal \(Int(k.rounded()))")
            }
            let all = (day.workouts + day.otherWorkouts).map { $0.lowercased().replacingOccurrences(of: " ", with: "") }
            parts.append((all.isEmpty ? "rest" : all.joined(separator: "+")) + (day.perfect ? "✅" : ""))
            if !day.note.isEmpty { parts.append(day.note) }
            lines.append(parts.joined(separator: " "))
        }
        if let mean = week.avgWeight {
            lines.append("media: (\(week.weights.map { italianNumber($0) }.joined(separator: "+")))/\(week.weights.count) = \(italianNumber(mean, decimals: 3))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Costruzione

    private func buildWeeks() -> [JournalWeek] {
        let calendar = Calendar.current
        let thisMonday = mondayOf(.now)
        var kcalByDay: [Date: Double] = [:]
        for e in entries { kcalByDay[e.day, default: 0] += e.nutrients.kcal }
        for (d, k) in externalKcal { kcalByDay[d, default: 0] += k }
        var sessionsByDay: [Date: [String]] = [:]
        for s in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            sessionsByDay[calendar.startOfDay(for: s.startedAt), default: []].append(s.title)
        }
        let active = programs.first(where: \.isActive)

        return (0..<weeksShown).map { w in
            let start = calendar.date(byAdding: .day, value: -7 * w, to: thisMonday) ?? thisMonday
            let days = (0..<7).map { i -> JournalDay in
                let date = calendar.date(byAdding: .day, value: i, to: start) ?? start
                let log = dayLogs.first { $0.day == date }
                let resolved = GoalResolver.resolve(date: date, types: dayTypes, logs: dayLogs, programs: programs,
                                                    fallback: goalsReader.goals)
                return JournalDay(date: date,
                                  weight: weights[date],
                                  steps: steps[date],
                                  eaten: kcalByDay[date],
                                  manualKcal: log?.manualKcal,
                                  target: resolved.goals.kcal,
                                  typeName: resolved.type?.name,
                                  cheat: log?.isCheat ?? false,
                                  untracked: log?.isUntracked ?? false,
                                  note: log?.note ?? "",
                                  workouts: sessionsByDay[date] ?? [],
                                  otherWorkouts: healthWorkouts[date] ?? [],
                                  planned: active?.plannedDay(on: date)?.name)
            }
            return JournalWeek(start: start, days: days)
        }
    }

    private func loadHealth() async {
        let days = weeksShown * 7 + 7
        let s = health
        async let w = s.daily(.bodyMass, days: days)
        async let st = s.daily(.steps, days: days)
        async let wk = s.workouts(days: days)
        let calendar = Calendar.current
        var wMap: [Date: Double] = [:]
        for v in (try? await w) ?? [] { wMap[calendar.startOfDay(for: v.date)] = v.value }
        var sMap: [Date: Double] = [:]
        for v in (try? await st) ?? [] { sMap[calendar.startOfDay(for: v.date)] = v.value }
        var hMap: [Date: [String]] = [:]
        // Nel diario solo: allenamenti di Elevate (già in `sessions`), basket e partite di basket,
        // e la forza registrata con l'Apple Watch nei giorni in cui su Elevate non c'è nulla. Niente camminate.
        let elevateDays = Set(sessions.map { calendar.startOfDay(for: $0.startedAt) })
        for workout in ((try? await wk) ?? []).reversed() {
            let day = calendar.startOfDay(for: workout.startDate)
            let isManualGame = workout.warmupMinutes != nil
            switch workout.activityType {
            case .basketball:
                let label = isManualGame ? "partita basket" : "basket"
                if !(hMap[day] ?? []).contains(label) { hMap[day, default: []].append(label) }
            case .traditionalStrengthTraining, .functionalStrengthTraining:
                // quelli salvati da Elevate sono già nell'elenco dei tuoi allenamenti
                if workout.isFromElevate { continue }
                if elevateDays.contains(day) { continue }
                if !(hMap[day] ?? []).contains("forza") { hMap[day, default: []].append("forza") }
            default:
                continue
            }
        }
        weights = wMap
        steps = sMap
        healthWorkouts = hMap
        let from = calendar.date(byAdding: .day, value: -days, to: .now) ?? .now
        externalKcal = await s.externalFoods(from: from, to: .now).kcalByDay
    }
}

struct DateRef: Identifiable {
    let date: Date
    var id: Date { date }
}

// MARK: - Modifica di un giorno

/// Pesata scritta a mano nel diario.
enum ManualWeight {
    /// Valori accettati (kg): fuori da qui è un errore di battitura.
    static let range = 20.0...400.0

    /// Ora della pesata: adesso se è oggi, le 8:00 se è un giorno passato, nil per i giorni futuri.
    static func date(for day: Date, now: Date = .now, calendar: Calendar = .current) -> Date? {
        let start = calendar.startOfDay(for: day)
        if calendar.isDate(start, inSameDayAs: now) { return now }
        guard start < now else { return nil }
        return calendar.date(byAdding: .hour, value: 8, to: start)
    }
}

struct DayEditSheet: View {
    let date: Date
    let currentWeight: Double?
    let dayTypes: [CalorieDayType]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.health) private var health
    @State private var cheat = false
    @State private var untracked = false
    @State private var manualWeight: Double?
    @State private var weightError: String?
    @State private var note = ""
    @State private var manualKcal: Double?
    @State private var dayTypeID = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if currentWeight == nil, ManualWeight.date(for: date) != nil {
                        HStack {
                            Text("Peso")
                            Spacer()
                            TextField("nessuna pesata", value: $manualWeight, format: .number.precision(.fractionLength(0...1)))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .fontDesign(.monospaced)
                                .frame(width: 130)
                            Text("kg").foregroundStyle(Theme.textSecondary)
                        }
                    } else {
                        LabeledContent("Peso") {
                            Text(currentWeight.map { "\(italianNumber($0)) kg" } ?? "nessuna pesata")
                                .fontDesign(.monospaced)
                        }
                    }
                    if let weightError {
                        Text(weightError).font(.caption).foregroundStyle(Theme.coral)
                    }
                } footer: {
                    Text(currentWeight == nil
                         ? "Letto da Salute (la tua bilancia). Senza pesata puoi scriverlo qui: viene salvato in Salute."
                         : "Letto da Salute (la tua bilancia). Per correggerlo usa l'app Salute.")
                }
                Section {
                    Picker("Alimentazione", selection: Binding(
                        get: { cheat ? 2 : (untracked ? 1 : 0) },
                        set: { cheat = $0 == 2; untracked = $0 == 1 })) {
                        Text("Tracciata").tag(0)
                        Text("Non tracciata").tag(1)
                        Text("Sgarro").tag(2)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Text("Calorie a mano")
                        Spacer()
                        TextField("—", value: $manualKcal, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                } footer: {
                    Text("Le calorie a mano sono il totale del giorno: prendono il posto degli alimenti registrati ed entrano nella media. Sgarri e giorni non tracciati (hai mangiato senza registrare tutto) non entrano nella media delle calorie; solo gli sgarri contano come sgarri.")
                }
                if !dayTypes.isEmpty {
                    Section("Tipo di giornata") {
                        DayTypeMenu(types: dayTypes, selection: $dayTypeID, emptyTitle: "Automatico (dalla scheda)")
                    }
                }
                Section("Nota") {
                    TextField("es. Rimini, festa, poco sonno…", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).day().month()).capitalized)
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                }
            }
            .onAppear {
                let descriptorDay = Calendar.current.startOfDay(for: date)
                if let log = try? context.fetch(FetchDescriptor<DayLog>(predicate: #Predicate { $0.day == descriptorDay })).first {
                    cheat = log.isCheat
                    untracked = log.isUntracked
                    note = log.note
                    manualKcal = log.manualKcal
                    dayTypeID = log.dayTypeID
                }
            }
        }
        .presentationDetents([.large])
    }

    private func save() {
        let log = DayLogs.log(for: date, context: context)
        log.isCheat = cheat
        log.isUntracked = untracked
        log.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        log.manualKcal = manualKcal
        log.dayTypeID = dayTypeID
        try? context.save()
        guard let kg = manualWeight, currentWeight == nil, let when = ManualWeight.date(for: date) else {
            onSaved()
            dismiss()
            return
        }
        guard ManualWeight.range.contains(kg) else {
            weightError = "Scrivi un peso tra 20 e 400 kg."
            return
        }
        Task {
            do {
                try await health.saveBodyMass(kg, date: when)
                onSaved()
                dismiss()
            } catch {
                // il resto del giorno è già salvato: manca solo il peso
                weightError = "Peso non salvato in Salute: controlla il permesso in Impostazioni → Salute → Elevate."
                onSaved()
            }
        }
    }
}

// MARK: - Fase (cut, bulk…) per numerare le settimane

struct PhaseSheet: View {
    @State var name: String
    @State var start: Date
    let onSave: (String, Date) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (es. cut, bulk, mantenimento)", text: $name)
                    DatePicker("Iniziata il", selection: $start, displayedComponents: .date)
                } footer: {
                    Text("Le settimane vengono numerate dall'inizio della fase (Settimana 1, 2, 3…), come nel tuo diario. Lascia il nome vuoto per usare il numero della settimana dell'anno.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Fase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        onSave(name.trimmingCharacters(in: .whitespaces), start)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Card per la Home

struct WeekSummaryCard: View {
    @Environment(\.health) private var health
    @Query private var entries: [FoodEntry]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }) private var sessions: [WorkoutSession]
    @Query private var dayLogs: [DayLog]
    let weights: [DailyValue]
    let steps: [DailyValue]
    @State private var externalKcal: [Date: Double] = [:]

    var body: some View {
        let monday = mondayOf(.now)
        let calendar = Calendar.current
        let weekWeights = weights.filter { $0.date >= monday }.map(\.value)
        let lastWeekWeights = weights.filter { $0.date < monday && $0.date >= calendar.date(byAdding: .day, value: -7, to: monday)! }.map(\.value)
        let weekSteps = steps.filter { $0.date >= monday }.map(\.value)
        var kcalByDay: [Date: Double] = [:]
        for e in entries where e.day >= monday && e.day <= .now { kcalByDay[e.day, default: 0] += e.nutrients.kcal }
        for (d, k) in externalKcal where d >= monday { kcalByDay[d, default: 0] += k }
        var manual: [Date: Double] = [:]
        for log in dayLogs where log.day >= monday && log.day <= .now { manual[log.day] = log.manualKcal }
        let cheatDays = Set(dayLogs.filter { $0.day >= monday && $0.isCheat }.map(\.day))
        // fuori dalla media anche i giorni non tracciati, che però non contano come sgarri
        let untrackedDays = Set(dayLogs.filter { $0.day >= monday && $0.isUntracked }.map(\.day))
        let kcal = DayCalories.average(DayCalories.byDay(eaten: kcalByDay, manual: manual),
                                       cheatDays: cheatDays.union(untrackedDays))
        let trained = sessions.filter { $0.startedAt >= monday }.count

        return VStack(alignment: .leading, spacing: 6) {
            Text("SETTIMANA →").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
            row("PESO", weekWeights.mean.map { italianNumber($0, decimals: 1) } ?? "—") {
                if let now = weekWeights.mean, let before = lastWeekWeights.mean {
                    let d = now - before
                    Text("\(d >= 0 ? "▲" : "▼")\(italianNumber(abs(d), decimals: 1))")
                        .foregroundStyle(d <= 0 ? Theme.good : Theme.warning)
                }
            }
            row("KCAL", kcal.map { "\(Int($0))/g" } ?? "—") {
                Text("\(cheatDays.count) sgarri").foregroundStyle(cheatDays.isEmpty ? Theme.textSecondary : Theme.warning)
            }
            row("PASSI", weekSteps.mean.map { "\(Int($0))/g" } ?? "—") { EmptyView() }
            row("ALLEN.", "\(trained)") { EmptyView() }
        }
        .panel(padding: 12)
        .task { externalKcal = await health.externalFoods(from: mondayOf(.now), to: .now).kcalByDay }
    }

    /// "PESO 78.4 ▼0.3": etichetta grigia, valore e un dettaglio facoltativo.
    private func row<Extra: View>(_ label: String, _ value: String, @ViewBuilder extra: () -> Extra) -> some View {
        HStack(spacing: 5) {
            Text(label).foregroundStyle(Theme.textSecondary)
            Text(value).foregroundStyle(Theme.text)
            extra().font(.numeric(11, weight: .regular))
        }
        .font(.numeric(13, weight: .regular))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
