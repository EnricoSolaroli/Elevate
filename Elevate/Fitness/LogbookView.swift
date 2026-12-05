import SwiftUI
import SwiftData
import Charts

/// Storico degli allenamenti conclusi, più gli allenamenti con i pesi registrati solo dall'orologio o dal
/// braccialetto ("Da completare"): si completano con esercizi e serie partendo da zero o da una routine.
struct LogbookView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.health) private var health
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]
    /// Sessioni a posteriori lasciate a metà: coprono già il loro allenamento di Salute.
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil && $0.isRetroactive })
    private var openRetroactive: [WorkoutSession]
    @Query(sort: \Program.createdAt) private var programs: [Program]

    @State private var healthWorkouts: [HealthWorkout] = []
    @State private var choosing: HealthWorkout?
    /// Sessione creata nel foglio di scelta: si apre quando il foglio è chiuso del tutto.
    @State private var pending: WorkoutSession?
    @State private var presented: SessionRef?
    /// Di solito si vedono solo i 3 più recenti, per non spingere giù lo storico.
    @State private var showAllToComplete = false

    private var toComplete: [HealthWorkout] {
        let covered = (sessions + openRetroactive).map { s in
            (start: s.startedAt, end: s.endedAt ?? s.startedAt.addingTimeInterval(3600))
        }
        return RetroactiveWorkouts.toComplete(healthWorkouts, sessions: covered)
    }

    var body: some View {
        Group {
            if sessions.isEmpty && toComplete.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(Theme.textSecondary)
                    Text("Nessun allenamento ancora").font(.headline)
                    Text("Quando termini un allenamento lo trovi qui.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    if !toComplete.isEmpty {
                        Section {
                            let all = toComplete
                            ForEach(showAllToComplete ? all : Array(all.prefix(3))) { workout in
                                Button { choosing = workout } label: { toCompleteRow(workout) }
                                    .listRowBackground(Theme.card)
                            }
                            if all.count > 3 {
                                Button(showAllToComplete ? "Mostra meno" : "Mostra tutti (\(all.count))") {
                                    withAnimation { showAllToComplete.toggle() }
                                }
                                .font(.subheadline)
                                .foregroundStyle(FitnessColors.accent)
                                .listRowBackground(Theme.card)
                            }
                        } header: {
                            Text("Da completare")
                        } footer: {
                            Text("Allenamenti con i pesi registrati dall'orologio o dal braccialetto negli ultimi 60 giorni, senza serie in Elevate. Toccane uno per inserire esercizi e serie.")
                        }
                    }
                    Section {
                        ForEach(sessions) { session in
                            NavigationLink {
                                SessionDetailView(session: session)
                            } label: {
                                sessionRow(session)
                            }
                            .listRowBackground(Theme.card)
                        }
                        .onDelete { offsets in
                            for i in offsets { context.delete(sessions[i]) }
                            try? context.save()
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .task { healthWorkouts = (try? await health.workouts(days: 60)) ?? [] }
        .sheet(item: $choosing, onDismiss: {
            if let session = pending { presented = SessionRef(session: session) }
            pending = nil
        }) { workout in
            RetroactiveStartSheet(workout: workout, programs: programs) { day, program in
                pending = Workouts.startRetroactive(at: workout.startDate, day: day, program: program, context: context)
            }
        }
        .fullScreenCover(item: $presented) { ref in
            WorkoutSessionView(session: ref.session)
        }
    }

    private func sessionRow(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized
                 + (session.isRetroactive ? " · inserito dopo" : ""))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(session.title).font(.headline)
            Text("\(formatDuration(session.duration)) · \(session.doneSets.count) serie · \(Int(session.volume)) kg")
                .font(.caption)
                .fontDesign(.monospaced)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 4)
    }

    private func toCompleteRow(_ workout: HealthWorkout) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()).capitalized)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(workout.activityType.italianName) · \(workout.sourceName)").font(.headline)
                Text(RetroactiveStartSheet.summary(workout))
                    .font(.caption)
                    .fontDesign(.monospaced)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "plus.circle.fill").foregroundStyle(FitnessColors.accent)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Scelta della base per un allenamento passato: da zero o gli esercizi di un allenamento di un programma.
struct RetroactiveStartSheet: View {
    let workout: HealthWorkout
    let programs: [Program]
    let onPick: (ProgramDay?, Program?) -> Void
    @Environment(\.dismiss) private var dismiss

    /// "55 min · 280 kcal · 112 bpm medi".
    static func summary(_ workout: HealthWorkout) -> String {
        var parts = [formatDuration(workout.duration)]
        if let kcal = workout.activeKcal { parts.append("\(Int(kcal.rounded())) kcal") }
        if let bpm = workout.averageBPM { parts.append("\(Int(bpm.rounded())) bpm medi") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(workout.activityType.italianName) · \(workout.sourceName)").font(.headline)
                        Text(workout.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()).capitalized)
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                        Text(Self.summary(workout)).font(.caption).fontDesign(.monospaced).foregroundStyle(Theme.textSecondary)
                    }
                    .listRowBackground(Theme.card)
                } footer: {
                    Text("La sessione prende data e ora di questo allenamento. Le serie che scrivi contano come fatte; quelle lasciate vuote non vengono salvate.")
                }
                Section("Parti da") {
                    pick("Da zero", detail: "Aggiungi tu ogni esercizio", day: nil, program: nil)
                }
                ForEach(programs) { program in
                    if !program.days.isEmpty {
                        Section(program.name.isEmpty ? "Programma" : program.name) {
                            ForEach(program.sortedDays) { day in
                                pick(day.name, detail: "\(day.exercises.count) esercizi", day: day, program: program)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Completa l'allenamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            }
        }
    }

    private func pick(_ title: String, detail: String, day: ProgramDay?, program: Program?) -> some View {
        Button {
            onPick(day, program)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Theme.text)
                    Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.card)
    }
}

struct SessionDetailView: View {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var copying = false
    @State private var copied: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    detailStat(formatDuration(session.duration), "durata")
                    detailStat("\(session.doneSets.count)", "serie")
                    detailStat("\(Int(session.volume))", "kg di volume")
                }
                .card()
                if !session.programName.isEmpty {
                    Text("Programma: \(session.programName)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(session.sortedExercises) { exercise in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(exercise.name).font(.headline)
                            Spacer()
                            Menu {
                                Toggle(isOn: Binding(get: { exercise.excludeFromComparison }, set: { value in
                                    exercise.excludeFromComparison = value
                                    try? context.save()
                                })) {
                                    Label("Non confrontare", systemImage: "equal.slash")
                                }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 44, height: 32)
                            }
                            .accessibilityLabel("Opzioni \(exercise.name)")
                        }
                        if exercise.excludeFromComparison {
                            Label("Non confrontato: fuori da precedente, frecce e grafico", systemImage: "equal.slash")
                                .font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        if exercise.isSwapped {
                            Label("Al posto di \(exercise.originalName)", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption).foregroundStyle(Theme.sleep)
                        }
                        if let change = session.orderChange(for: exercise) {
                            Label("Fatto per \(change.actual)° invece che per \(change.planned)°", systemImage: "arrow.up.arrow.down")
                                .font(.caption).foregroundStyle(Theme.warning)
                        }
                        if !exercise.sessionNote.isEmpty {
                            Label(exercise.sessionNote, systemImage: "doc.text")
                                .font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(exercise.sortedSets) { set in
                            HStack {
                                Text("Serie \(set.index + 1)").foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text(set.label).fontDesign(.monospaced)
                                if let e = set.estimated1RM {
                                    Text("1RM ~\(formatKg(e.rounded()))")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                        .frame(width: 90, alignment: .trailing)
                                }
                            }
                            .font(.subheadline)
                            if !set.note.isEmpty {
                                Label(set.note, systemImage: "text.bubble")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .card()
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .renameSession(session)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { copying = true } label: { Image(systemName: "doc.on.doc") }
                    .accessibilityLabel("Copia in un programma")
            }
        }
        .sheet(isPresented: $copying) {
            CopyToProgramSheet { program in
                let day = Workouts.copyToProgram(session, program: program, context: context)
                copied = "«\(day.name)» è in «\(program.name.isEmpty ? "Programma" : program.name)» con \(day.exercises.count) esercizi. Mettilo in calendario e ritocca serie e ripetizioni dall'editor del programma."
            }
        }
        .alert("Copiato nel programma", isPresented: Binding(get: { copied != nil }, set: { if !$0 { copied = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(copied ?? "")
        }
    }

    private func detailStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold()).fontDesign(.monospaced)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Scelta del programma in cui copiare un allenamento fatto (o un programma nuovo).
struct CopyToProgramSheet: View {
    let onPick: (Program) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(programs) { program in
                        Button {
                            onPick(program)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(program.name.isEmpty ? "Programma" : program.name).foregroundStyle(Theme.text)
                                    Text("\(program.days.count) allenamenti\(program.isActive ? " · attivo" : "")")
                                        .font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(FitnessColors.accent)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.card)
                    }
                } header: {
                    Text("I tuoi programmi")
                } footer: {
                    Text("Diventa un allenamento nuovo del programma, con gli esercizi e le serie che hai fatto. Non entra in calendario finché non ce lo metti tu.")
                }
                Section("Oppure un programma nuovo") {
                    TextField("Nome del programma", text: $newName)
                        .listRowBackground(Theme.card)
                    Button("Crea e copia") {
                        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        let program = Program(name: name.isEmpty ? "Nuovo programma" : name)
                        context.insert(program)
                        onPick(program)
                        dismiss()
                    }
                    .foregroundStyle(FitnessColors.accent)
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Copia in un programma")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
            }
        }
    }
}

// MARK: - Progressi

struct WeekVolume: Identifiable {
    let week: Date
    let volume: Double
    let sessions: Int
    var id: Date { week }
}

struct GroupSets: Identifiable {
    let group: MuscleGroup
    let sets: Int
    var id: String { group.rawValue }
}

struct FitnessProgressView: View {
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt)
    private var sessions: [WorkoutSession]
    @Query private var library: [Exercise]
    @Query private var stations: [Station]

    var body: some View {
        if sessions.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "chart.bar").font(.largeTitle).foregroundStyle(Theme.textSecondary)
                Text("Ancora nessun dato").font(.headline)
                Text("Dopo i primi allenamenti qui vedi volume, serie per muscolo e progressi per esercizio.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    thisWeek
                    volumeChart
                    Text("Esercizi").sectionTitle()
                    ForEach(exerciseKeys, id: \.self) { key in
                        NavigationLink {
                            ExerciseProgressView(key: key, name: name(for: key))
                        } label: {
                            exerciseRow(key)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
        }
    }

    private var startOfWeek: Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: .now)
        return calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: calendar.startOfDay(for: .now)) ?? .now
    }

    private var thisWeek: some View {
        let week = sessions.filter { $0.startedAt >= startOfWeek }
        var counts: [MuscleGroup: Int] = [:]
        for s in week {
            for ex in s.exercises {
                let group = library.first { $0.key == ex.exerciseKey }?.muscle.group ?? .total
                counts[group, default: 0] += ex.sets.filter(\.done).count
            }
        }
        let rows = MuscleGroup.allCases.compactMap { g in counts[g].map { GroupSets(group: g, sets: $0) } }
        let maxSets = max(rows.map(\.sets).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Questa settimana").font(.headline)
                Spacer()
                Text("\(week.count) allenamenti").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            if rows.isEmpty {
                Text("Nessuna serie ancora questa settimana.").font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(row.group.rawValue).font(.subheadline)
                        Spacer()
                        Text("\(row.sets) serie").font(.subheadline.weight(.semibold)).fontDesign(.monospaced)
                    }
                    ProgressBar(fraction: Double(row.sets) / Double(maxSets), color: row.group.color)
                }
            }
        }
        .card()
    }

    private var weeklyVolumes: [WeekVolume] {
        let calendar = Calendar.current
        var map: [Date: (Double, Int)] = [:]
        for s in sessions {
            let weekday = calendar.component(.weekday, from: s.startedAt)
            let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: calendar.startOfDay(for: s.startedAt)) ?? s.startedAt
            let current = map[monday] ?? (0, 0)
            map[monday] = (current.0 + s.volume, current.1 + 1)
        }
        return map.map { WeekVolume(week: $0.key, volume: $0.value.0, sessions: $0.value.1) }
            .sorted { $0.week < $1.week }
            .suffix(12)
            .map { $0 }
    }

    private var volumeChart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Volume settimanale").font(.headline)
            Text("Somma di carico × ripetizioni di tutte le serie.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Chart(weeklyVolumes) { w in
                BarMark(x: .value("Settimana", w.week, unit: .weekOfYear), y: .value("kg", w.volume))
                    .foregroundStyle(FitnessColors.accent.gradient)
            }
            .frame(height: 180)
        }
        .card()
    }

    /// Esercizi con storico, dal più recente.
    private var exerciseKeys: [String] {
        var seen = Set<String>()
        var keys: [String] = []
        for s in sessions.reversed() {
            for ex in s.sortedExercises {
                for k in [ex.exerciseKey, ex.originalExerciseKey] where !k.isEmpty && !seen.contains(k) {
                    seen.insert(k)
                    keys.append(k)
                }
            }
        }
        return keys
    }

    private func name(for key: String) -> String {
        library.first { $0.key == key }?.fullName
            ?? sessions.lazy.flatMap(\.exercises).first { $0.exerciseKey == key }?.name
            ?? sessions.lazy.flatMap(\.exercises).first { $0.originalExerciseKey == key }?.originalName
            ?? "Esercizio"
    }

    private func exerciseRow(_ key: String) -> some View {
        let history = sessions.compactMap { s -> Double? in
            s.exercises.filter { $0.exerciseKey == key }.compactMap(\.bestEstimated1RM).max()
        }
        let last = history.last
        // il confronto resta nella serie dell'ultima volta (stessa postazione, sessioni confrontabili)
        let lastEntry = sessions.reversed().lazy.flatMap(\.exercises)
            .first { $0.exerciseKey == key && !$0.excludeFromComparison && $0.bestEstimated1RM != nil }
        let series = lastEntry.map { Progression.estimated1RMHistory(of: $0.series, in: sessions) } ?? []
        let station = lastEntry.flatMap { e in stations.first { $0.id.uuidString == e.stationID } }
        let swaps = sessions.reduce(0) { n, s in n + s.exercises.filter { $0.originalExerciseKey == key && $0.exerciseKey != key }.count }
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name(for: key)).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                Text("\(history.count) sessioni" + (last.map { " · 1RM stimato \(formatKg($0.rounded()))" } ?? "")
                     + (station.map { " · \(Stations.shortName($0.name))" } ?? ""))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                if swaps > 0 {
                    Text("sostituito \(swaps) \(swaps == 1 ? "volta" : "volte")")
                        .font(.caption2)
                        .foregroundStyle(Theme.warning)
                }
            }
            Spacer()
            if let latest = series.last, let first = series.first, series.count > 1 {
                // dal primo all'ultimo della serie; il calo è corallo solo se è una regressione ripetuta
                let diff = latest - first
                Text("\(diff >= 0 ? "+" : "−")\(formatKg(abs(diff).rounded()))")
                    .font(.numeric(12, weight: .semibold))
                    .foregroundStyle(diff >= 0 ? Theme.good : (Progression.isRegressing(series) ? Theme.coral : Theme.textSecondary))
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .card(padding: 14)
    }
}

enum PointKind: String, CaseIterable {
    case normal = "Come da scheda"
    case reordered = "Ordine diverso"
    case substitute = "Al posto di un altro"

    var color: Color {
        switch self {
        case .normal: return Theme.blueLight
        case .reordered: return Theme.text
        case .substitute: return Theme.azure
        }
    }
}

struct ExercisePoint: Identifiable {
    let date: Date
    let estimated1RM: Double
    let topWeight: Double
    let volume: Double
    let sets: [String]
    let kind: PointKind
    let detail: String?
    /// Serie confrontabile (postazione; "" = nessuna): la linea unisce solo punti della stessa serie.
    var series: String = ""
    /// Segnata "non confrontare": punto vuoto, fuori dalla linea.
    var excluded = false
    var id: String { "\(date.timeIntervalSince1970)-\(series)" }
}

struct SwapEvent: Identifiable {
    let date: Date
    let substitute: String
    var id: Date { date }
}

/// Andamento di un esercizio, con i giorni in cui l'hai sostituito o fatto in un ordine diverso.
struct ExerciseProgressView: View {
    let key: String
    let name: String

    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt)
    private var sessions: [WorkoutSession]
    @Query private var library: [Exercise]
    @State private var musclesTarget: Exercise?
    @State private var selected: Date?
    /// Periodo dei grafici (lo storico sotto resta completo). Parte da tutto, come prima.
    @State private var range: RangeOption = .all
    @Query private var stations: [Station]

    // MARK: Serie per postazione

    private func seriesName(_ stationID: String) -> String {
        stationID.isEmpty ? "Senza postazione" : (stations.first { $0.id.uuidString == stationID }?.name ?? "Postazione")
    }

    /// Serie nell'ordine in cui compaiono; con più di una il grafico le distingue per colore e tratto.
    private func seriesKeys(_ data: [ExercisePoint]) -> [String] {
        var seen: [String] = []
        for p in data where !seen.contains(p.series) { seen.append(p.series) }
        return seen
    }

    private static let seriesColors: [Color] = [Theme.blueLight, Theme.text, Theme.azure, Theme.brand]
    private func seriesColor(_ i: Int) -> Color { Self.seriesColors[i % Self.seriesColors.count] }
    /// Tratteggio per le serie in posizione dispari: si distinguono anche senza vedere i colori.
    private func seriesDash(_ i: Int) -> [CGFloat] { i.isMultiple(of: 2) ? [] : [5, 4] }

    private var points: [ExercisePoint] {
        sessions.flatMap { s -> [ExercisePoint] in
            // un punto per serie confrontabile (di solito una sola per sessione)
            let groups = Dictionary(grouping: s.exercises.filter { $0.exerciseKey == key }, by: \.stationID)
            return groups.keys.sorted().compactMap { station in point(s, entries: groups[station] ?? [], series: station) }
        }
    }

    private func point(_ s: WorkoutSession, entries: [LoggedExercise], series: String) -> ExercisePoint? {
        let sets = entries.flatMap(\.sortedSets).filter(\.done)
        guard let best = sets.compactMap(\.estimated1RM).max() else { return nil }
        let top = sets.compactMap(\.weight).max() ?? 0
        let volume = sets.reduce(0) { $0 + $1.volume }
        var kind = PointKind.normal
        var detail: String?
        if let swapped = entries.first(where: \.isSwapped) {
            kind = .substitute
            detail = "Al posto di \(swapped.originalName)"
        } else if let entry = entries.first, let change = s.orderChange(for: entry) {
            kind = .reordered
            detail = "Fatto per \(change.actual)° invece che per \(change.planned)°"
        }
        return ExercisePoint(date: s.startedAt, estimated1RM: best, topWeight: top, volume: volume,
                             sets: sets.map(\.label), kind: kind, detail: detail, series: series,
                             excluded: entries.allSatisfy(\.excludeFromComparison))
    }

    /// Sessioni della routine in cui questo esercizio è stato sostituito con un altro.
    private var swapOuts: [SwapEvent] {
        sessions.compactMap { s -> SwapEvent? in
            guard let ex = s.exercises.first(where: { $0.originalExerciseKey == key && $0.exerciseKey != key }) else { return nil }
            return SwapEvent(date: s.startedAt, substitute: ex.name)
        }
    }

    private func nearest(to date: Date, in data: [ExercisePoint]) -> ExercisePoint? {
        data.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }

    var body: some View {
        let data = points.filter { range.contains($0.date) }
        let swaps = swapOuts.filter { range.contains($0.date) }
        let picked = selected.flatMap { nearest(to: $0, in: data) }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PROGRESSI").font(.numeric(12, weight: .regular)).foregroundStyle(Theme.textSecondary)
                    Text(name).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.text)
                }
                RangePicker(selection: $range)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("MASSIMALE STIMATO · KG")
                        Spacer()
                        Text("EPLEY")
                    }
                    .font(.numeric(11, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    Text("Serie migliore di ogni sessione (formula di Epley). Tocca il grafico per i dettagli.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    if data.isEmpty {
                        Text(points.isEmpty ? "Ancora nessuna serie registrata per questo esercizio." : "Nessuna sessione in questo periodo.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        let keys = seriesKeys(data)
                        let multi = keys.count > 1
                        Chart {
                            if multi {
                                // più postazioni: colore e tratto per postazione, una linea ciascuna; legenda nelle schede sotto
                                ForEach(data.filter { !$0.excluded }) { p in
                                    let i = keys.firstIndex(of: p.series) ?? 0
                                    LineMark(x: .value("Data", p.date), y: .value("kg", p.estimated1RM),
                                             series: .value("Serie", p.series))
                                        .foregroundStyle(by: .value("Postazione", seriesName(p.series)))
                                        .lineStyle(StrokeStyle(lineWidth: 2.5, dash: seriesDash(i)))
                                }
                                ForEach(data) { p in
                                    PointMark(x: .value("Data", p.date), y: .value("kg", p.estimated1RM))
                                        .foregroundStyle(by: .value("Postazione", seriesName(p.series)))
                                        .symbolSize(p.excluded ? 40 : 70)
                                        .opacity(p.excluded ? 0.4 : 1)
                                }
                            } else {
                                // una linea per serie confrontabile; le sessioni "non confrontare" restano fuori
                                ForEach(data.filter { !$0.excluded }) { p in
                                    LineMark(x: .value("Data", p.date), y: .value("kg", p.estimated1RM),
                                             series: .value("Serie", p.series))
                                        .foregroundStyle(Theme.blueLight.opacity(0.6))
                                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                                }
                                // una sola legenda: il colore dice il tipo di sessione
                                ForEach(data) { p in
                                    PointMark(x: .value("Data", p.date), y: .value("kg", p.estimated1RM))
                                        .foregroundStyle(by: .value("Tipo", p.kind.rawValue))
                                        .symbolSize(p.excluded ? 40 : 70)
                                        .opacity(p.excluded ? 0.4 : 1)
                                }
                            }
                            ForEach(swaps) { e in
                                RuleMark(x: .value("Data", e.date))
                                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                            if let picked {
                                RuleMark(x: .value("Data", picked.date))
                                    .foregroundStyle(Theme.tick)
                            }
                        }
                        .chartForegroundStyleScale(domain: multi ? keys.map(seriesName) : PointKind.allCases.map(\.rawValue),
                                                   range: multi ? keys.indices.map(seriesColor) : PointKind.allCases.map(\.color))
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartYAxis { AxisMarks(position: .trailing) { _ in
                            AxisGridLine().foregroundStyle(Theme.border)
                            AxisValueLabel().font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                        } }
                        .chartYAxisLabel(position: .trailing, alignment: .top) { Text("kg").font(.numeric(11, weight: .regular)) }
                        .chartLegend(multi ? .hidden : .visible)
                        .chartLegend(position: .bottom, alignment: .leading)
                        .chartXSelection(value: $selected)
                        .frame(height: 220)

                        if multi {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(Array(keys.enumerated()), id: \.element) { i, key in
                                    seriesCard(i, key, data.filter { $0.series == key && !$0.excluded }.map(\.estimated1RM))
                                }
                            }
                        }

                        if !swaps.isEmpty {
                            Label("Linee tratteggiate: giorni in cui l'hai sostituito", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    if let picked {
                        pointDetail(picked)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 10) {
                    Text("CARICO MASSIMO · KG").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                    Chart(data) { p in
                        BarMark(x: .value("Data", p.date, unit: .day), y: .value("kg", p.topWeight))
                            .foregroundStyle(by: .value("Tipo", p.kind.rawValue))
                    }
                    .chartForegroundStyleScale(domain: PointKind.allCases.map(\.rawValue),
                                               range: PointKind.allCases.map(\.color))
                    .chartLegend(.hidden)
                    .chartYAxis { AxisMarks(position: .trailing) { _ in
                        AxisGridLine().foregroundStyle(Theme.border)
                        AxisValueLabel().font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                    } }
                    .chartYAxisLabel(position: .trailing, alignment: .top) { Text("kg").font(.numeric(11, weight: .regular)) }
                    .frame(height: 160)
                }
                .card()

                SectionLabel(text: "Storico")
                let rows = timeline
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(row.date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.twoDigits))
                                     + (row.station.map { " · \($0)" } ?? ""))
                                    .foregroundStyle(Theme.textSecondary)
                                Spacer()
                                Text(row.value).foregroundStyle(Theme.text)
                            }
                            .font(.numeric(13, weight: .regular))
                            if let note = row.note {
                                Label(note, systemImage: row.icon)
                                    .font(.caption)
                                    .foregroundStyle(row.color)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        if row.id != rows.last?.id {
                            Rectangle().fill(Theme.border).frame(height: 1)
                        }
                    }
                }
                .panel(padding: 0)
            }
            .padding()
        }
        .background(Theme.background)
        // il nome è già in testa alla schermata
        .navigationTitle("")
        .toolbar {
            if let ex = library.first(where: { $0.key == key }) {
                ToolbarItem(placement: .primaryAction) {
                    Button { musclesTarget = ex } label: { Image(systemName: "figure.strengthtraining.traditional") }
                        .accessibilityLabel("Modifica muscoli")
                }
            }
        }
        .sheet(item: $musclesTarget) { ex in ExerciseMusclesEditor(exercise: ex) }
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Scheda di una postazione sotto il grafico: è anche la sua legenda (tratto e colore).
    private func seriesCard(_ i: Int, _ key: String, _ values: [Double]) -> some View {
        let change = values.first.flatMap { f in values.last.map { f > 0 ? ($0 - f) / f * 100 : 0 } }
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(i.isMultiple(of: 2) ? "━" : "┅") \(seriesName(key))").textCase(.uppercase).foregroundStyle(seriesColor(i))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("\(values.last.map { formatKg($0) } ?? "—")  \(change.map { String(format: "%@%.1f%%", $0 >= 0 ? "▲" : "▼", abs($0)) } ?? "")")
                .foregroundStyle(Theme.text)
            Text("\(values.count) sessioni · \(Progression.seriesStatus(values))").textCase(.uppercase)
                .foregroundStyle(Progression.isRegressing(values) ? Theme.coral : Theme.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.numeric(12, weight: .regular))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func pointDetail(_ p: ExercisePoint) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(p.date.formatted(.dateTime.weekday(.wide).day().month())).font(.subheadline.weight(.semibold))
                Spacer()
                Text("1RM ~\(formatKg(p.estimated1RM.rounded()))").font(.numeric(14))
            }
            Text(p.sets.joined(separator: "  ·  ")).font(.caption).foregroundStyle(Theme.textSecondary)
            if let detail = p.detail {
                Text(detail).font(.caption).foregroundStyle(p.kind.color)
            }
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
    }

    struct TimelineRowData: Identifiable {
        let id = UUID()
        let date: Date
        /// Sigla della postazione ("C2"), se c'è.
        var station: String? = nil
        let value: String
        let note: String?
        let icon: String
        let color: Color
    }

    /// Sessioni fatte + sessioni in cui l'hai sostituito, dalla più recente.
    private var timeline: [TimelineRowData] {
        let done = points.map { p in
            TimelineRowData(date: p.date,
                            station: p.series.isEmpty ? nil : Stations.shortName(seriesName(p.series)),
                            value: "max \(formatKg(p.topWeight)) · 1RM ~\(formatKg(p.estimated1RM.rounded()))",
                            note: p.detail,
                            icon: p.kind == .substitute ? "arrow.triangle.2.circlepath" : "arrow.up.arrow.down",
                            color: p.kind.color)
        }
        let swapped = swapOuts.map { e in
            TimelineRowData(date: e.date, value: "non fatto",
                            note: "Sostituito con \(e.substitute)",
                            icon: "arrow.triangle.2.circlepath",
                            color: Theme.textSecondary)
        }
        return (done + swapped).sorted { $0.date > $1.date }
    }
}

// MARK: - Rinomina allenamento

/// Matita nella barra in alto per dare un nome libero a un allenamento fatto.
struct RenameSessionModifier: ViewModifier {
    let session: WorkoutSession
    @Environment(\.modelContext) private var context
    @State private var showing = false
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        name = session.title
                        showing = true
                    } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("Rinomina allenamento")
                }
            }
            .alert("Rinomina allenamento", isPresented: $showing) {
                TextField("Nome dell'allenamento", text: $name)
                Button("Annulla", role: .cancel) {}
                Button("Salva") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    session.title = trimmed
                    try? context.save()
                }
            }
    }
}

extension View {
    func renameSession(_ session: WorkoutSession) -> some View {
        modifier(RenameSessionModifier(session: session))
    }
}
