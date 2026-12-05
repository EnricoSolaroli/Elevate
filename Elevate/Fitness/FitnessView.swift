import SwiftUI
import SwiftData

/// Tab "Allenamento": allenamento, panoramica, logbook, progressi.
struct FitnessView: View {
    enum FitnessSection: String, CaseIterable {
        case train = "Allenamento", overview = "Panoramica", logbook = "Logbook", progress = "Progressi"
    }

    @Environment(\.modelContext) private var context
    @State private var section: FitnessSection = .train

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Sezione", selection: $section) {
                    ForEach(FitnessSection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch section {
                case .train: TrainHomeView()
                case .overview: FitnessOverviewView()
                case .logbook: LogbookView()
                case .progress: FitnessProgressView()
                }
            }
            .background(Theme.background)
            .navigationTitle("Allenamento")
        }
        .task {
            ExerciseLibrary.seedIfNeeded(context: context)
            Self.fillStationCategories(context: context)
        }
    }
}

extension FitnessView {
    /// Postazioni create prima delle categorie: prendono quella dell'attrezzo dei loro esercizi (scrive solo il
    /// campo nuovo `categoryRaw`, una volta; le altre restano come sono).
    static func fillStationCategories(context: ModelContext) {
        let stations = (try? context.fetch(FetchDescriptor<Station>())) ?? []
        guard stations.contains(where: { $0.categoryRaw.isEmpty }) else { return }
        let library = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let equipment = Dictionary(library.map { ($0.key, $0.equipment) }, uniquingKeysWith: { a, _ in a })
        let updates = Stations.missingCategories(stations, equipment: equipment)
        guard !updates.isEmpty else { return }
        for (station, category) in updates { station.categoryRaw = category.rawValue }
        try? context.save()
    }
}

/// Wrapper identificabile per presentare la sessione a schermo intero.
struct SessionRef: Identifiable {
    let session: WorkoutSession
    var id: UUID { session.id }
}

struct ProgramRef: Identifiable {
    let program: Program
    let isNew: Bool
    var id: UUID { program.id }
}

struct TrainHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Program.createdAt) private var programs: [Program]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var openSessions: [WorkoutSession]
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var finishedSessions: [WorkoutSession]
    @Query private var library: [Exercise]

    @State private var presentedSession: SessionRef?
    @State private var editing: ProgramRef?
    @State private var collapsed: Set<UUID> = []
    @State private var programToDelete: Program?
    @State private var showBasket = false

    /// Allenamento dal vivo aperto (quelli a posteriori hanno la loro card e non bloccano un allenamento nuovo).
    private var liveSession: WorkoutSession? { openSessions.first { !$0.isRetroactive } }
    private var retroactiveOpen: [WorkoutSession] { openSessions.filter(\.isRetroactive) }

    /// Programmi con quello attivo per primo.
    private var orderedPrograms: [Program] {
        programs.sorted { a, b in a.isActive != b.isActive ? a.isActive : a.createdAt < b.createdAt }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let open = liveSession {
                    resumeCard(open)
                }
                ForEach(retroactiveOpen) { session in
                    retroactiveCard(session)
                }

                Button {
                    start(day: nil, program: nil)
                } label: {
                    Label("Inizia un allenamento vuoto", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .panelBackground(radius: 10)
                }
                .buttonStyle(.plain)

                Button {
                    showBasket = true
                } label: {
                    Label("Registra partita di basket", systemImage: "basketball.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 46)
                        .panelBackground(radius: 10)
                }
                .buttonStyle(.plain)

                Text("Routine").font(.title3.weight(.semibold)).padding(.top, 6)
                Button {
                    newProgram()
                } label: {
                    Label("Nuovo programma", systemImage: "list.clipboard")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .panelBackground(radius: 10)
                }
                .buttonStyle(.plain)

                ForEach(orderedPrograms) { program in
                    programSection(program)
                }
            }
            .padding()
            .padding(.bottom, 20)
        }
        .fullScreenCover(item: $presentedSession) { ref in
            WorkoutSessionView(session: ref.session)
        }
        .sheet(isPresented: $showBasket) { BasketballGameView() }
        .fullScreenCover(item: $editing) { ref in
            ProgramEditorView(program: ref.program, isNew: ref.isNew)
        }
        .confirmationDialog("Eliminare il programma?", isPresented: Binding(
            get: { programToDelete != nil }, set: { if !$0 { programToDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Elimina", role: .destructive) {
                if let p = programToDelete { context.delete(p); try? context.save() }
                programToDelete = nil
            }
        } message: {
            Text("Gli allenamenti già fatti restano nel logbook.")
        }
    }

    // MARK: Programma (cartella di routine)

    @ViewBuilder private func programSection(_ program: Program) -> some View {
        let isCollapsed = collapsed.contains(program.id)
        HStack(spacing: 8) {
            Button {
                withAnimation {
                    if isCollapsed { collapsed.remove(program.id) } else { collapsed.insert(program.id) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    Text("\(program.name.isEmpty ? "Programma" : program.name) (\(program.days.count))")
                        .font(.subheadline.weight(.semibold))
                    if program.isActive {
                        Text("ATTIVO")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.plain)
            Spacer()
            Menu {
                Button { editing = ProgramRef(program: program, isNew: false) } label: {
                    Label("Modifica programma", systemImage: "pencil")
                }
                if !program.isActive {
                    Button {
                        for p in programs { p.isActive = false }
                        program.isActive = true
                        try? context.save()
                    } label: {
                        Label("Attiva programma", systemImage: "checkmark.circle")
                    }
                }
                Button(role: .destructive) { programToDelete = program } label: {
                    Label("Elimina programma", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 40, height: 32)
            }
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(.top, 6)

        if !isCollapsed {
            if program.isActive && program.isRunning(on: .now) {
                weekStrip(program)
            }
            if program.days.isEmpty {
                Button {
                    editing = ProgramRef(program: program, isNew: false)
                } label: {
                    Text("Nessuna routine: tocca per aggiungerne una")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .panelBackground(radius: 12)
                }
                .buttonStyle(.plain)
            }
            ForEach(program.sortedDays) { day in
                routineCard(day, program: program)
            }
        }
    }

    private func routineCard(_ day: ProgramDay, program: Program) -> some View {
        let isToday = program.isActive && program.plannedDay(on: .now)?.id == day.id
        let preview = day.sortedExercises.compactMap { p in library.first { $0.key == p.exerciseKey }?.fullName }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(day.name).font(.headline)
                        if isToday {
                            Text("OGGI")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.brand, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    Text(preview.isEmpty ? "Nessun esercizio" : preview.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
                Spacer()
                Menu {
                    Button { editing = ProgramRef(program: program, isNew: false) } label: {
                        Label("Modifica routine", systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 40, height: 32)
                }
                .foregroundStyle(Theme.textSecondary)
            }
            Button {
                start(day: day, program: program)
            } label: {
                Text("Avvia la routine")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(day.exercises.isEmpty)
            .opacity(day.exercises.isEmpty ? 0.5 : 1)
        }
        .card(padding: 14)
    }

    private func resumeCard(_ session: WorkoutSession) -> some View {
        Button {
            presentedSession = SessionRef(session: session)
        } label: {
            HStack {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(FitnessColors.accent, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allenamento in corso").font(.headline).foregroundStyle(.white)
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text("\(session.title) · \(formatDuration(ctx.date.timeIntervalSince(session.startedAt)))")
                            .font(.caption)
                            .fontDesign(.monospaced)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Text("Riprendi").font(.subheadline.weight(.semibold)).foregroundStyle(FitnessColors.accent)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    /// Allenamento passato lasciato a metà: si riprende da qui o dal Logbook.
    private func retroactiveCard(_ session: WorkoutSession) -> some View {
        Button {
            presentedSession = SessionRef(session: session)
        } label: {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Theme.panel, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Allenamento passato da completare").font(.headline).foregroundStyle(.white)
                    Text("\(session.title) · \(session.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))")
                        .font(.caption)
                        .fontDesign(.monospaced)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Text("Continua").font(.subheadline.weight(.semibold)).foregroundStyle(FitnessColors.accent)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private func weekStrip(_ program: Program) -> some View {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: .now)
        let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: calendar.startOfDay(for: .now)) ?? .now
        return HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                let date = calendar.date(byAdding: .day, value: i, to: monday) ?? monday
                let day = program.plannedDay(on: date)
                let done = finishedSessions.contains { calendar.isDate($0.startedAt, inSameDayAs: date) }
                VStack(spacing: 6) {
                    Text(weekdayShort[i]).font(.caption2.weight(.semibold))
                        .foregroundStyle(calendar.isDateInToday(date) ? FitnessColors.accent : Theme.textSecondary)
                    ZStack {
                        Circle()
                            .fill(done ? Theme.brand : (day == nil ? Theme.panel : dayColor(day!.order).opacity(0.3)))
                        if done {
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                        } else if day == nil {
                            Image(systemName: "moon").font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .frame(width: 30, height: 30)
                    Text(day?.name ?? "")
                        .font(.system(size: 9))
                        .lineLimit(1)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .card(padding: 10)
    }

    // MARK: Azioni

    private func newProgram() {
        let program = Program(name: "")
        context.insert(program)
        editing = ProgramRef(program: program, isNew: true)
    }

    private func start(day: ProgramDay?, program: Program?) {
        if let open = liveSession {
            presentedSession = SessionRef(session: open)
            return
        }
        let session = Workouts.start(day: day, program: program, context: context)
        presentedSession = SessionRef(session: session)
    }
}
