import SwiftUI
import SwiftData

enum SetField: Hashable {
    case weight(UUID)
    case reps(UUID)
    case weightRight(UUID)
    case repsRight(UUID)
}

/// Allenamento in corso.
struct WorkoutSessionView: View {
    @Bindable var session: WorkoutSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var library: [Exercise]
    @Query private var plannedExercises: [PlannedExercise]

    @AppStorage(AppSettings.keepAwake) private var keepAwake: Bool
    @AppStorage(AppSettings.showRIR) private var showRIR: Bool
    @AppStorage(AppSettings.defaultRest) private var defaultRest: Int

    @State private var previous: [ComparisonSeries: [LoggedSet]] = [:]
    /// Recupero condiviso con Watch e Live Activity.
    private var runtime: WorkoutRuntime { WorkoutRuntime.shared }
    private var restEnd: Date? {
        get { runtime.restEnd }
        nonmutating set { runtime.restEnd = newValue }
    }
    private var restTotal: Int { runtime.restTotal }
    @State private var finished = false
    @FocusState private var focus: SetField?

    // fogli
    @State private var showAddPicker = false
    @State private var swapTarget: LoggedExercise?
    @State private var noteTarget: LoggedExercise?
    @State private var restTarget: LoggedExercise?
    @State private var rirTarget: RIRTarget?
    @State private var setNoteTarget: LoggedSet?
    @State private var musclesTarget: Exercise?
    @State private var historyTarget: LoggedExercise?
    @State private var showReorder = false
    @State private var showSettings = false
    @State private var showManualTimer = false
    @State private var showChanges = false
    @State private var confirmFinish = false
    @State private var confirmEmpty = false
    @State private var confirmAbandon = false

    var body: some View {
        NavigationStack {
            Group {
                if finished {
                    WorkoutSummaryView(session: session, previous: previous) { dismiss() }
                } else {
                    logging
                }
            }
            .background(Theme.background)
        }
        .onAppear {
            previous = Workouts.previousSets(excluding: session, context: context)
            UIApplication.shared.isIdleTimerDisabled = keepAwake
            WorkoutBroadcast.push(session)
        }
        .onChange(of: syncSignature) { _, _ in
            if !finished { WorkoutBroadcast.push(session) }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: keepAwake) { _, value in UIApplication.shared.isIdleTimerDisabled = value }
    }

    private func exercise(_ key: String) -> Exercise? { library.first { $0.key == key } }

    /// Cambia quando cambia qualcosa da mostrare sul Watch o nella Live Activity.
    private var syncSignature: String {
        let sets = session.sortedExercises.map { ex in
            ex.id.uuidString + ex.name + ex.sortedSets.map { "\($0.done ? 1 : 0)\($0.weight ?? -1)\($0.reps ?? -1)\($0.rir ?? -9)" }.joined()
        }.joined(separator: "|")
        return sets + "\(restEnd?.timeIntervalSince1970 ?? 0)"
    }
    /// Mezza ripetizione della serie su cui stai scrivendo le ripetizioni (per il tasto "½" sopra la tastiera).
    private var focusedHalfRep: Binding<Bool>? {
        let id: UUID
        let right: Bool
        switch focus {
        case .some(.reps(let x)): id = x; right = false
        case .some(.repsRight(let x)): id = x; right = true
        default: return nil
        }
        guard let set = session.exercises.flatMap(\.sets).first(where: { $0.id == id }) else { return nil }
        return Binding(get: { right ? set.halfRepRight : set.halfRep },
                       set: { if right { set.halfRepRight = $0 } else { set.halfRep = $0 } })
    }

    private func plan(for logged: LoggedExercise) -> PlannedExercise? {
        plannedExercises.first { $0.id.uuidString == logged.plannedExerciseID }
    }

    // MARK: Schermata

    private var logging: some View {
        List {
            statsRow
                .listRowBackground(Theme.background)
                .listRowSeparator(.hidden)

            if session.exercises.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "dumbbell").font(.largeTitle).foregroundStyle(Theme.textSecondary)
                    Text("Inizia").font(.headline)
                    Text("Aggiungi un esercizio per iniziare il tuo allenamento")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                .listRowBackground(Theme.background)
                .listRowSeparator(.hidden)
            }

            ForEach(session.sortedExercises) { logged in
                WorkoutExerciseSection(
                    session: session, logged: logged,
                    exercise: exercise(logged.exerciseKey), planned: plan(for: logged),
                    previous: previous[logged.series] ?? [], showRIR: showRIR, focus: $focus,
                    historyTarget: $historyTarget, musclesTarget: $musclesTarget, swapTarget: $swapTarget,
                    restTarget: $restTarget, noteTarget: $noteTarget, rirTarget: $rirTarget,
                    setNoteTarget: $setNoteTarget, showReorder: $showReorder)
            }

            bottomButtons
                .listRowBackground(Theme.background)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 120, trailing: 16))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if let restEnd {
                RestBar(end: restEnd, total: restTotal) { delta in
                    adjustRest(by: delta)
                } onSkip: {
                    runtime.skip()
                }
            }
        }
        .task(id: restEnd) {
            guard let end = restEnd else { return }
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled, restEnd == end else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            restEnd = nil
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    try? context.save()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .accessibilityLabel("Riduci")
            }
            ToolbarItem(placement: .principal) {
                Text("Registra allenamento").font(.headline)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showManualTimer = true
                } label: {
                    Image(systemName: "timer")
                }
                .accessibilityLabel("Timer di riposo")
                Button("Termina") { tapFinish() }
                    .buttonStyle(.borderedProminent)
                    .tint(FitnessColors.accent)
            }
            ToolbarItemGroup(placement: .keyboard) {
                if let half = focusedHalfRep {
                    Button {
                        half.wrappedValue.toggle()
                    } label: {
                        Text(half.wrappedValue ? "Togli ½" : "+ ½ rip")
                    }
                }
                Spacer()
                Button("Fine") { focus = nil }
            }
        }
        .confirmationDialog("Terminare l'allenamento?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Termina e salva") { finish(keepSwaps: [], keepOrder: false) }
            Button("Continua", role: .cancel) {}
        } message: {
            Text("Le serie non spuntate non vengono salvate.")
        }
        .confirmationDialog("Il tuo allenamento non contiene serie completate", isPresented: $confirmEmpty, titleVisibility: .visible) {
            Button("Abbandona l'allenamento", role: .destructive) { abandon() }
            Button("Continua l'allenamento", role: .cancel) {}
        }
        .confirmationDialog("Sei sicuro di voler abbandonare questo allenamento?", isPresented: $confirmAbandon, titleVisibility: .visible) {
            Button("Abbandona allenamento", role: .destructive) { abandon() }
            Button("Annulla", role: .cancel) {}
        }
        .sheet(isPresented: $showAddPicker) {
            ExercisePickerView { picked in
                let order = (session.exercises.map(\.order).max() ?? -1) + 1
                Workouts.add(picked, plan: nil, order: order, sets: 1, to: session)
                if let added = session.sortedExercises.last { added.restSeconds = defaultRest }
                try? context.save()
                previous = Workouts.previousSets(excluding: session, context: context)
            }
        }
        .sheet(item: $swapTarget) { target in
            ExercisePickerView(title: "Sostituisci esercizio") { picked in
                Workouts.swap(target, with: picked, context: context)
                previous = Workouts.previousSets(excluding: session, context: context)
            }
        }
        .sheet(item: $noteTarget) { target in
            NoteEditorSheet(logged: target, exercise: exercise(target.exerciseKey), plan: plan(for: target))
        }
        .sheet(item: $restTarget) { target in
            RestPickerSheet(title: "Timer di riposo", subtitle: target.name, seconds: target.restSeconds, actionTitle: "Fatto") { value in
                target.restSeconds = value
                try? context.save()
            }
            .presentationDetents([.height(380)])
        }
        .sheet(isPresented: $showManualTimer) {
            RestPickerSheet(title: "Timer", subtitle: "Avvia un recupero manuale", seconds: defaultRest, actionTitle: "Avvia") { value in
                runtime.startRest(seconds: value, exercise: "")
            }
            .presentationDetents([.height(380)])
        }
        .sheet(item: $musclesTarget) { ex in ExerciseMusclesEditor(exercise: ex) }
        .sheet(item: $setNoteTarget) { set in
            SetNoteSheet(set: set)
                .presentationDetents([.medium])
        }
        .sheet(item: $rirTarget) { target in
            RIRSheet(set: target.loggedSet, right: target.right)
                .presentationDetents([.height(500), .large])
        }
        .sheet(isPresented: $showReorder) {
            ReorderSheet(exercises: session.sortedExercises) { ordered in
                Workouts.reorder(session, to: ordered, context: context)
            }
        }
        .sheet(isPresented: $showSettings) {
            WorkoutSettingsSheet()
        }
        .sheet(item: $historyTarget) { target in
            NavigationStack {
                ExerciseProgressView(key: target.exerciseKey, name: target.name)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Chiudi") { historyTarget = nil }
                        }
                    }
            }
        }
        .sheet(isPresented: $showChanges) {
            RoutineChangesSheet(session: session) { keepSwaps, keepOrder in
                finish(keepSwaps: keepSwaps, keepOrder: keepOrder)
            }
            .interactiveDismissDisabled()
        }
    }

    private var statsRow: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Durata").font(.caption).foregroundStyle(Theme.textSecondary)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(formatDuration(ctx.date.timeIntervalSince(session.startedAt)))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(FitnessColors.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("Volume").font(.caption).foregroundStyle(Theme.textSecondary)
                Text("\(Int(session.volume)) kg").font(.headline).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("Serie").font(.caption).foregroundStyle(Theme.textSecondary)
                Text("\(session.doneSets.count)").font(.headline).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private var bottomButtons: some View {
        VStack(spacing: 10) {
            Button {
                showAddPicker = true
            } label: {
                Label("Aggiungi esercizio", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button {
                    showSettings = true
                } label: {
                    Text("Impostazioni")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                Button {
                    confirmAbandon = true
                } label: {
                    Text("Abbandona l'allenamento")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Azioni

    private func tapFinish() {
        focus = nil
        if session.doneSets.isEmpty {
            confirmEmpty = true
        } else if session.hasRoutineChanges && !session.programDayID.isEmpty {
            showChanges = true
        } else {
            confirmFinish = true
        }
    }

    private func finish(keepSwaps: Set<UUID>, keepOrder: Bool) {
        if !keepSwaps.isEmpty || keepOrder {
            Workouts.applyToRoutine(session, keepSwaps: keepSwaps, keepOrder: keepOrder, context: context)
        }
        Workouts.finish(session, context: context)
        restEnd = nil
        withAnimation { finished = true }
    }

    private func abandon() {
        runtime.skip()
        WorkoutBroadcast.clear()
        context.delete(session)
        try? context.save()
        dismiss()
    }

    private func adjustRest(by seconds: Int) {
        runtime.adjust(by: seconds)
    }
}

func iconFor(_ equipment: Equipment) -> String {
    switch equipment {
    case .barbell, .ezBar, .smith, .trapBar: return "figure.strengthtraining.traditional"
    case .dumbbell, .kettlebell, .plate: return "dumbbell.fill"
    case .machine, .plateLoaded: return "gearshape.2"
    case .cable, .band: return "figure.strengthtraining.functional"
    case .bodyweight, .pullupBar, .dipBars, .rings: return "figure.cross.training"
    }
}

// MARK: - Barra recupero

struct RestBar: View {
    let end: Date
    let total: Int
    let onAdjust: (Int) -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = max(0, end.timeIntervalSince(context.date))
            VStack(spacing: 10) {
                HStack {
                    Text("Recupero").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(formatDuration(remaining.rounded(.up)))
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                }
                ProgressBar(fraction: total > 0 ? remaining / Double(total) : 0, color: FitnessColors.accent, height: 6)
                HStack(spacing: 10) {
                    Button("−15s") { onAdjust(-15) }.buttonStyle(.bordered)
                    Button("+15s") { onAdjust(15) }.buttonStyle(.bordered)
                    Spacer()
                    Button("Salta") { onSkip() }
                        .buttonStyle(.borderedProminent)
                        .tint(FitnessColors.accent)
                }
            }
            .padding()
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal)
            .padding(.bottom, 6)
        }
    }
}
