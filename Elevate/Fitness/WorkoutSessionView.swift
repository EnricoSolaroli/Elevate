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
    @Environment(\.health) private var health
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
            // a posteriori: niente schermo sempre acceso, Watch né Live Activity
            guard !session.isRetroactive else { return }
            UIApplication.shared.isIdleTimerDisabled = keepAwake
            WorkoutBroadcast.push(session)
        }
        .onChange(of: syncSignature) { _, _ in
            if !finished && !session.isRetroactive { WorkoutBroadcast.push(session) }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: keepAwake) { _, value in
            if !session.isRetroactive { UIApplication.shared.isIdleTimerDisabled = value }
        }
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

    /// Scrive i gruppi nuovi negli esercizi della sessione (solo quelli cambiati).
    private func applySupersets(_ groups: [String], to list: [LoggedExercise]) {
        for (logged, group) in zip(list, groups) where logged.supersetGroup != group {
            logged.supersetGroup = group
        }
        try? context.save()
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

            let ordered = session.sortedExercises
            let groups = Supersets.effective(ordered.map(\.supersetGroup))
            ForEach(Array(ordered.enumerated()), id: \.element.id) { i, logged in
                WorkoutExerciseSection(
                    session: session, logged: logged, position: i + 1, count: ordered.count,
                    exercise: exercise(logged.exerciseKey), planned: plan(for: logged),
                    previous: previous[logged.series] ?? [], showRIR: showRIR, focus: $focus,
                    historyTarget: $historyTarget, musclesTarget: $musclesTarget, swapTarget: $swapTarget,
                    restTarget: $restTarget, noteTarget: $noteTarget, rirTarget: $rirTarget,
                    setNoteTarget: $setNoteTarget, showReorder: $showReorder,
                    supersetLabel: Supersets.label(groups: groups, at: i),
                    restsAfterSet: { !session.isRetroactive && Workouts.restsAfterSet(of: logged, in: session) },
                    onLinkNext: i + 1 < ordered.count && (groups[i].isEmpty || groups[i] != groups[i + 1])
                        ? { applySupersets(Supersets.link(groups, at: i), to: ordered) } : nil,
                    onUnlink: groups[i].isEmpty ? nil : { applySupersets(Supersets.unlink(groups, at: i), to: ordered) })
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
                Text(session.isRetroactive ? "Allenamento passato" : "Allenamento").font(.headline).lineLimit(1)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !session.isRetroactive {
                    Button {
                        showManualTimer = true
                    } label: {
                        Image(systemName: "timer")
                    }
                    .accessibilityLabel("Timer di riposo")
                }
                Button(session.isRetroactive ? "Salva" : "Termina") { tapFinish() }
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
                Button("Fine") {
                    focus = nil
                    // le serie di drop set e mini-serie non sono legate a focus, e una riga uscita dallo schermo lo perde
                    dismissKeyboard()
                }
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
        }
        .sheet(isPresented: $showManualTimer) {
            RestPickerSheet(title: "Timer", subtitle: "Avvia un recupero manuale", seconds: defaultRest, actionTitle: "Avvia") { value in
                runtime.startRest(seconds: value, exercise: "")
            }
        }
        .sheet(item: $musclesTarget) { ex in ExerciseMusclesEditor(exercise: ex) }
        .sheet(item: $setNoteTarget) { set in
            SetNoteSheet(set: set)
        }
        .sheet(item: $rirTarget) { target in
            RIRSheet(set: target.loggedSet, right: target.right)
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
        HStack(spacing: 0) {
            statCell(session.title.isEmpty ? "Durata" : session.title) {
                if session.isRetroactive {
                    // allenamento già fatto: la data registrata dall'orologio, non un cronometro
                    Text(session.startedAt.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(formatDuration(ctx.date.timeIntervalSince(session.startedAt)))
                    }
                }
            }
            Rectangle().fill(Theme.border).frame(width: 1)
            statCell("Volume kg") { Text("\(Int(session.volume))") }
            Rectangle().fill(Theme.border).frame(width: 1)
            statCell("Serie") {
                let done = session.isRetroactive
                    ? session.exercises.flatMap(\.sets).filter(RetroactiveWorkouts.isFilled).count
                    : session.doneSets.count
                Text("\(done)/\(session.exercises.reduce(0) { $0 + $1.sets.count })")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        .padding(.vertical, 4)
    }

    private func statCell<V: View>(_ title: String, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).textCase(.uppercase).font(.system(size: 11)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            value().font(.numeric(20)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .accessibilityElement(children: .combine)
    }

    private var bottomButtons: some View {
        VStack(spacing: 10) {
            Button {
                showAddPicker = true
            } label: {
                Text("+ Aggiungi esercizio")
                    .textCase(.uppercase)
                    .font(.numeric(14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.brand, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                Button {
                    showSettings = true
                } label: {
                    secondaryButton("Impostazioni", color: Theme.text)
                }
                .buttonStyle(.plain)
                Button {
                    confirmAbandon = true
                } label: {
                    secondaryButton("Abbandona l'allenamento", color: Theme.coral)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func secondaryButton(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    // MARK: Azioni

    private func tapFinish() {
        focus = nil
        if session.isRetroactive {
            dismissKeyboard()
            if session.exercises.flatMap(\.sets).contains(where: RetroactiveWorkouts.isFilled) {
                finishRetroactive()
            } else {
                confirmEmpty = true
            }
            return
        }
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

    /// Fine = quella dell'allenamento registrato dall'orologio (lo stesso inizio), cercata in Salute.
    private func finishRetroactive() {
        let start = session.startedAt
        Task {
            let workouts = (try? await health.workouts(days: 120)) ?? []
            let end = workouts.first { abs($0.startDate.timeIntervalSince(start)) < 1 }?.endDate
            Workouts.finishRetroactive(session, end: end, context: context)
            withAnimation { finished = true }
        }
    }

    private func abandon() {
        guard !session.isRetroactive else {
            context.delete(session)
            try? context.save()
            dismiss()
            return
        }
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
            HStack(spacing: 14) {
                InstrumentRing(fraction: total > 0 ? remaining / Double(total) : 0, size: 74) { EmptyView() }
                VStack(alignment: .leading, spacing: 0) {
                    Text("RECUPERO").font(.numeric(11, weight: .regular)).foregroundStyle(Theme.textSecondary)
                    Text(formatDuration(remaining.rounded(.up)))
                        .font(.numeric(30))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        restButton("−15s") { onAdjust(-15) }
                        restButton("+15s") { onAdjust(15) }
                    }
                    Button { onSkip() } label: {
                        Text("SALTA")
                            .font(.numeric(12, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Theme.brand, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .frame(width: 112)
            }
            .padding(14)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.brand, lineWidth: 1))
            .padding(.horizontal)
            .padding(.bottom, 6)
        }
    }

    private func restButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.numeric(12, weight: .medium))
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, minHeight: 36)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
