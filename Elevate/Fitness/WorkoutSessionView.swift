import SwiftUI
import SwiftData

enum SetField: Hashable {
    case weight(UUID)
    case reps(UUID)
    case weightRight(UUID)
    case repsRight(UUID)
}

/// Preferenze dell'allenamento (schermata Impostazioni).
enum WorkoutPrefs {
    static let keepAwake = "workoutKeepAwake"
    static let showRIR = "workoutShowRIR"
    static let defaultRest = "workoutDefaultRest"
}

/// Allenamento in corso, in stile Hevy.
struct WorkoutSessionView: View {
    @Bindable var session: WorkoutSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var library: [Exercise]
    @Query private var plannedExercises: [PlannedExercise]

    @AppStorage(WorkoutPrefs.keepAwake) private var keepAwake = true
    @AppStorage(WorkoutPrefs.showRIR) private var showRIR = true
    @AppStorage(WorkoutPrefs.defaultRest) private var defaultRest = 90

    @State private var previous: [String: [LoggedSet]] = [:]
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
                exerciseSection(logged)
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

    // MARK: Esercizio

    @ViewBuilder private func exerciseSection(_ logged: LoggedExercise) -> some View {
        let ex = exercise(logged.exerciseKey)
        let planned = plan(for: logged)

        // intestazione
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: ex.map { iconFor($0.equipment) } ?? "dumbbell")
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Theme.cardRaised, in: Circle())
                Button {
                    historyTarget = logged
                } label: {
                    Text(logged.name)
                        .font(.headline)
                        .foregroundStyle(FitnessColors.accent)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                Spacer()
                Menu {
                    Toggle(isOn: Binding(get: { logged.unilateral }, set: { value in
                        logged.unilateral = value
                        try? context.save()
                    })) {
                        Label("Sinistro e destro separati", systemImage: "arrow.left.and.right")
                    }
                    if !logged.unilateral {
                        Toggle(isOn: Binding(get: { logged.perSideLoad }, set: { value in
                            logged.perSideLoad = value
                            ex?.perSideLoad = value          // lo ricorda per le prossime volte
                            try? context.save()
                        })) {
                            Label("Peso indicato per lato", systemImage: "scalemass")
                        }
                    }
                    if let ex {
                        Button { musclesTarget = ex } label: {
                            Label("Modifica muscoli", systemImage: "figure.strengthtraining.traditional")
                        }
                    }
                    Divider()
                    Button { showReorder = true } label: { Label("Riordina gli esercizi", systemImage: "arrow.up.arrow.down") }
                    Button { swapTarget = logged } label: { Label("Sostituisci esercizio", systemImage: "arrow.triangle.2.circlepath") }
                    Button(role: .destructive) { remove(logged) } label: { Label("Rimuovi esercizio", systemImage: "xmark") }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Opzioni \(logged.name)")
            }

            if logged.isSwapped {
                Label("Al posto di \(logged.originalName)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }
            if let change = session.orderChange(for: logged) {
                Label("Fatto per \(change.actual)° invece che per \(change.planned)°", systemImage: "arrow.up.arrow.down")
                    .font(.caption)
                    .foregroundStyle(Theme.warning)
            }

            HStack(spacing: 8) {
                pill(icon: "timer", text: "Recupero: \(logged.restSeconds > 0 ? restLabel(logged.restSeconds) : "--")") {
                    restTarget = logged
                }
                pill(icon: "note.text", text: "Nota") { noteTarget = logged }
            }

            if let note = ex?.note, !note.isEmpty {
                noteLine(icon: "pin.fill", text: note)
            }
            if let note = planned?.note, !note.isEmpty {
                noteLine(icon: "list.clipboard", text: note)
            }
            if !logged.sessionNote.isEmpty {
                noteLine(icon: "doc.text", text: logged.sessionNote)
            }

            HStack(spacing: 6) {
                Text("SERIE").frame(width: 38, alignment: .leading)
                Text("PRECEDENTE").frame(maxWidth: .infinity, alignment: .leading)
                Text(logged.perSideLoad && !logged.unilateral ? "KG/LATO" : "KG").frame(width: 58)
                Text(logged.unilateral ? "RIP" : "RIPETIZIONI").frame(width: 58)
                if showRIR { Text("RIR").frame(width: 40) }
                Image(systemName: "checkmark").frame(width: 40)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .padding(.top, 14)
        .listRowBackground(Theme.background)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))

        // serie (scorri a sinistra per eliminare)
        let prev = previous[logged.exerciseKey] ?? []
        ForEach(logged.sortedSets) { set in
            HevySetRow(set: set,
                       previous: prev.first { $0.index == set.index },
                       defaultReps: set.targetMax ?? logged.repsMax,
                       showRIR: showRIR,
                       unilateral: logged.unilateral,
                       focus: $focus,
                       onRIR: { right in rirTarget = RIRTarget(loggedSet: set, right: right) },
                       onNote: { setNoteTarget = set },
                       onCompleted: { startRest(for: logged) })
                .listRowBackground(set.done ? Theme.good.opacity(0.12) : Theme.background)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        deleteSet(set, from: logged)
                    } label: {
                        Text("Elimina")
                    }
                }
        }

        Button {
            addSet(to: logged)
        } label: {
            Label("Aggiungi serie", systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .listRowBackground(Theme.background)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
    }

    private func pill(icon: String, text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(text, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .frame(minHeight: 32)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func noteLine(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
        }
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

    private func startRest(for logged: LoggedExercise) {
        try? context.save()
        runtime.startRest(seconds: logged.restSeconds, exercise: logged.name)
    }

    private func adjustRest(by seconds: Int) {
        runtime.adjust(by: seconds)
    }

    private func addSet(to logged: LoggedExercise) {
        let next = (logged.sets.map(\.index).max() ?? -1) + 1
        let set = LoggedSet(index: next)
        // la serie in più ha lo stesso obiettivo dell'ultima
        if let last = logged.sortedSets.last {
            set.targetMin = last.targetMin
            set.targetMax = last.targetMax
            set.targetRIR = last.targetRIR
        }
        logged.sets.append(set)
        try? context.save()
    }

    private func deleteSet(_ set: LoggedSet, from logged: LoggedExercise) {
        logged.sets.removeAll { $0.id == set.id }
        context.delete(set)
        // rinumera le serie rimaste
        for (i, s) in logged.sortedSets.enumerated() { s.index = i }
        try? context.save()
    }

    private func remove(_ logged: LoggedExercise) {
        session.exercises.removeAll { $0.id == logged.id }
        context.delete(logged)
        try? context.save()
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

// MARK: - Riga serie

struct HevySetRow: View {
    @Bindable var set: LoggedSet
    let previous: LoggedSet?
    let defaultReps: Int
    let showRIR: Bool
    /// Sinistro e destro registrati separatamente (conta comunque come una serie).
    let unilateral: Bool
    var focus: FocusState<SetField?>.Binding
    /// true = lato destro (unilaterali).
    let onRIR: (Bool) -> Void
    let onNote: () -> Void
    let onCompleted: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                setNumber
                if unilateral {
                    VStack(spacing: 4) {
                        sideRow(tag: "SX",
                                previous: previous.map { formatSide($0.weight, $0.reps, $0.halfRep) },
                                weight: $set.weight, reps: $set.reps, half: set.halfRep,
                                weightField: .weight(set.id), repsField: .reps(set.id),
                                weightPlaceholder: kgPlaceholder(previous?.weight),
                                repsPlaceholder: repsPlaceholder(previous?.reps),
                                side: false)
                        sideRow(tag: "DX",
                                previous: previous.map { formatSide($0.weightRight ?? $0.weight, $0.repsRight, $0.halfRepRight) },
                                weight: $set.weightRight, reps: $set.repsRight, half: set.halfRepRight,
                                weightField: .weightRight(set.id), repsField: .repsRight(set.id),
                                weightPlaceholder: set.weight.map { kgText($0) } ?? kgPlaceholder(previous?.weightRight ?? previous?.weight),
                                repsPlaceholder: set.reps.map(String.init) ?? repsPlaceholder(previous?.repsRight ?? previous?.reps),
                                side: true)
                    }
                } else {
                    sideRow(tag: nil,
                            previous: previous?.label,
                            weight: $set.weight, reps: $set.reps, half: set.halfRep,
                            weightField: .weight(set.id), repsField: .reps(set.id),
                            weightPlaceholder: kgPlaceholder(previous?.weight),
                            repsPlaceholder: repsPlaceholder(previous?.reps))
                    if showRIR { rirButton(right: false) }
                    checkButton
                }
            }
            if set.technique != .none || !set.breathReps.isEmpty {
                SetExtrasEditor(set: set)
                    .padding(.leading, 44)
            }
            if !set.note.isEmpty {
                Button(action: onNote) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "text.bubble").font(.caption2)
                        Text(set.note).font(.caption).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 44)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // numero serie: tocca per mezza ripetizione e nota
    private var setNumber: some View {
        Menu {
            if unilateral {
                Button { set.halfRep.toggle() } label: {
                    Label(set.halfRep ? "Togli ½ ripetizione (Sx)" : "Aggiungi ½ ripetizione (Sx)", systemImage: "circle.lefthalf.filled")
                }
                Button { set.halfRepRight.toggle() } label: {
                    Label(set.halfRepRight ? "Togli ½ ripetizione (Dx)" : "Aggiungi ½ ripetizione (Dx)", systemImage: "circle.righthalf.filled")
                }
            } else {
                Button { set.halfRep.toggle() } label: {
                    Label(set.halfRep ? "Togli ½ ripetizione" : "Aggiungi ½ ripetizione", systemImage: "circle.lefthalf.filled")
                }
            }
            Button {
                if set.breathReps.isEmpty { set.breathReps = [1] } else { set.breathReps = [] }
            } label: {
                Label(set.breathReps.isEmpty ? "Rep dopo una pausa breve" : "Togli rep dopo pausa", systemImage: "wind")
            }
            Picker(selection: Binding(get: { set.technique }, set: { applyTechnique($0) })) {
                ForEach(IntensityTechnique.allCases) { t in
                    Text(t.title).tag(t)
                }
            } label: {
                Label("Tecnica di intensità", systemImage: "bolt.fill")
            }
            .pickerStyle(.menu)
            Button(action: onNote) {
                Label(set.note.isEmpty ? "Aggiungi nota alla serie" : "Modifica nota della serie", systemImage: "text.bubble")
            }
        } label: {
            Text("\(set.index + 1)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 32)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    if !set.note.isEmpty {
                        Circle().fill(FitnessColors.accent).frame(width: 6, height: 6).offset(x: 2, y: -2)
                    }
                }
        }
        .frame(width: 38, alignment: .leading)
        .accessibilityLabel("Opzioni serie \(set.index + 1)")
    }

    private func sideRow(tag: String?, previous: String?, weight: Binding<Double?>, reps: Binding<Int?>, half: Bool,
                         weightField: SetField, repsField: SetField,
                         weightPlaceholder: String, repsPlaceholder: String, side: Bool? = nil) -> some View {
        HStack(spacing: 6) {
            if let tag {
                Text(tag)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 18)
            }
            Text(previous ?? "-")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            TextField(weightPlaceholder, value: weight, format: .number)
                .keyboardType(.decimalPad)
                .focused(focus, equals: weightField)
                .multilineTextAlignment(.center)
                .frame(width: 58, height: 34)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
            TextField(repsPlaceholder, value: reps, format: .number)
                .keyboardType(.numberPad)
                .focused(focus, equals: repsField)
                .multilineTextAlignment(.center)
                .frame(width: 58, height: 34)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .trailing) {
                    if half {
                        Text("½")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FitnessColors.accent)
                            .padding(.trailing, 5)
                            .allowsHitTesting(false)
                    }
                }
            if let side {
                if showRIR { rirButton(right: side) }
                sideCheckButton(right: side)
            }
        }
    }

    /// Imposta la tecnica: le serie con tecnica non hanno RIR.
    private func applyTechnique(_ t: IntensityTechnique) {
        set.technique = t
        if t != .none {
            set.rir = nil; set.failure = false; set.rirRight = nil; set.failureRight = false
            if set.extraReps.isEmpty {
                set.extraReps = [0]
                if t == .dropSet { set.dropWeights = [((set.weight ?? 0) * 0.8 / 2.5).rounded() * 2.5] }
            }
            if set.pauseSeconds == nil && t != .dropSet && t != .partials { set.pauseSeconds = t == .myoReps ? 5 : 15 }
        } else {
            set.extraReps = []; set.dropWeights = []
        }
    }

    private func rirButton(right: Bool) -> some View {
        let failure = right ? set.failureRight : set.failure
        let value = right ? set.rirRight : set.rir
        let technique = set.technique == .none ? (IntensityTechnique(rawValue: set.targetTechniqueRaw) ?? .none) : set.technique
        return Button { onRIR(right) } label: {
            Group {
                if technique != .none {
                    Text(technique.short)
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(set.technique == .none ? technique.color.opacity(0.5) : technique.color)
                } else if failure {
                    Text("F").font(.subheadline.weight(.bold)).foregroundStyle(.red)
                } else if let rir = value {
                    Text("\(rir)").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                } else if let target = set.targetRIR {
                    Text(target < 0 ? "F" : "\(target)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary.opacity(0.6))
                } else {
                    Text("–").foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 40, height: 34)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("RIR serie \(set.index + 1)\(unilateral ? (right ? " destro" : " sinistro") : "")")
    }

    /// Spunta di un solo lato: la serie è completata quando lo sono entrambi.
    private func sideCheckButton(right: Bool) -> some View {
        let done = right ? set.doneRight : set.doneLeft
        return Button {
            toggleSide(right: right)
        } label: {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(done ? .white : Theme.textSecondary)
                .frame(width: 40, height: 34)
                .background(done ? Theme.good : Theme.card, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(done ? "Fatto" : "Segna come fatto") lato \(right ? "destro" : "sinistro"), serie \(set.index + 1)")
    }

    private func toggleSide(right: Bool) {
        if (right ? set.doneRight : set.doneLeft) {
            if right { set.doneRight = false } else { set.doneLeft = false }
            set.done = false
            set.completedAt = nil
            return
        }
        if right {
            if set.weightRight == nil { set.weightRight = set.weight ?? previous?.weightRight ?? previous?.weight }
            if set.repsRight == nil { set.repsRight = set.reps ?? previous?.repsRight ?? defaultReps }
            set.doneRight = true
        } else {
            if set.weight == nil { set.weight = previous?.weight }
            if set.reps == nil { set.reps = previous?.reps ?? defaultReps }
            set.doneLeft = true
        }
        focus.wrappedValue = nil
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if set.doneLeft && set.doneRight {
            set.done = true
            set.completedAt = .now
            onCompleted()      // recupero solo a serie completa
        } else {
            set.done = false
        }
    }

    private var checkButton: some View {
        Button {
            toggle()
        } label: {
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(set.done ? .white : Theme.textSecondary)
                .frame(width: 40, height: 34)
                .background(set.done ? Theme.good : Theme.card, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.done ? "Serie \(set.index + 1) fatta" : "Segna serie \(set.index + 1) come fatta")
    }

    private func kgText(_ kg: Double) -> String {
        formatKg(kg).replacingOccurrences(of: " kg", with: "")
    }

    private func kgPlaceholder(_ kg: Double?) -> String {
        kg.map { kgText($0) } ?? "0"
    }

    private func formatSide(_ w: Double?, _ r: Int?, _ half: Bool) -> String {
        "\(w.map { kgText($0) } ?? "–") × \(formatReps(r, half: half))"
    }

    /// Segnaposto ripetizioni: obiettivo della scheda (es. "8–10"), altrimenti la volta scorsa.
    private func repsPlaceholder(_ previousReps: Int?) -> String {
        if let min = set.targetMin, let max = set.targetMax {
            return min == max ? "\(max)" : "\(min)–\(max)"
        }
        return previousReps.map(String.init) ?? "\(defaultReps)"
    }

    private func toggle() {
        if set.done {
            set.done = false
            set.completedAt = nil
            return
        }
        // campi vuoti = come la volta scorsa (o il massimo delle ripetizioni previste)
        if set.weight == nil { set.weight = previous?.weight }
        if set.reps == nil { set.reps = previous?.reps ?? defaultReps }
        if unilateral {
            // lato destro vuoto = uguale al sinistro
            if set.weightRight == nil { set.weightRight = set.weight }
            if set.repsRight == nil { set.repsRight = set.reps }
        }
        set.done = true
        set.completedAt = .now
        focus.wrappedValue = nil
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onCompleted()
    }
}

/// Nota su una singola serie.
struct SetNoteSheet: View {
    @Bindable var set: LoggedSet
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Es. presa più stretta, dolore alla spalla, ultima rip aiutata…", text: $set.note, axis: .vertical)
                        .lineLimit(3...8)
                } footer: {
                    Text("La nota resta solo su questa serie e la ritrovi nel logbook.")
                }
                if !set.note.isEmpty {
                    Button("Elimina nota", role: .destructive) {
                        set.note = ""
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .navigationTitle("Nota serie \(set.index + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        set.note = set.note.trimmingCharacters(in: .whitespacesAndNewlines)
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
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

// MARK: - Fogli

/// Tre tipi di nota, come in Hevy.
struct NoteEditorSheet: View {
    let logged: LoggedExercise
    let exercise: Exercise?
    let plan: PlannedExercise?

    enum Kind: String, CaseIterable, Identifiable {
        case exercise, routine, workout
        var id: String { rawValue }
        var title: String {
            switch self {
            case .exercise: return "Nota dell'esercizio fissata"
            case .routine: return "Nota della routine fissata"
            case .workout: return "Nota dell'allenamento"
            }
        }
        var detail: String {
            switch self {
            case .exercise: return "Appare ogni volta che registri questo esercizio, in qualsiasi allenamento."
            case .routine: return "Appare ogni volta che fai questo esercizio in questa routine."
            case .workout: return "Appare solo in questo allenamento."
            }
        }
        var icon: String {
            switch self {
            case .exercise: return "pin"
            case .routine: return "list.clipboard"
            case .workout: return "doc.text"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var kind: Kind = .workout
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Tipo di nota") {
                    ForEach(Kind.allCases) { k in
                        Button {
                            store()
                            kind = k
                            text = load(k)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: k.icon).frame(width: 22)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(k.title).foregroundStyle(.white)
                                    Text(k.detail).font(.caption).foregroundStyle(Theme.textSecondary)
                                    if k == .routine && plan == nil {
                                        Text("Disponibile solo per gli esercizi di una routine.")
                                            .font(.caption2)
                                            .foregroundStyle(Theme.warning)
                                    }
                                }
                                Spacer()
                                if kind == k {
                                    Image(systemName: "checkmark").foregroundStyle(FitnessColors.accent)
                                }
                            }
                        }
                        .disabled(k == .routine && plan == nil)
                    }
                }
                Section(kind.title) {
                    TextField("Scrivi la nota…", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    Button("Elimina nota", role: .destructive) {
                        text = ""
                        store()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(logged.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        store()
                        dismiss()
                    }
                }
            }
            .onAppear {
                // apre sul tipo di nota già presente, altrimenti su "solo questo allenamento"
                if !(exercise?.note ?? "").isEmpty { kind = .exercise }
                else if !(plan?.note ?? "").isEmpty { kind = .routine }
                text = load(kind)
            }
        }
    }

    private func load(_ k: Kind) -> String {
        switch k {
        case .exercise: return exercise?.note ?? ""
        case .routine: return plan?.note ?? ""
        case .workout: return logged.sessionNote
        }
    }

    private func store() {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .exercise: exercise?.note = value
        case .routine: plan?.note = value
        case .workout: logged.sessionNote = value
        }
        try? context.save()
    }
}

/// Ruota per scegliere il recupero.
struct RestPickerSheet: View {
    let title: String
    let subtitle: String
    @State var seconds: Int
    let actionTitle: String
    let onDone: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    private let options: [Int] = [0] + Array(stride(from: 5, through: 60, by: 5)) + [75, 90, 105, 120, 150, 180, 210, 240, 300, 360, 420, 480, 600]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding(.top, 20)
            Picker("Recupero", selection: $seconds) {
                ForEach(options, id: \.self) { s in
                    Text(s == 0 ? "disattivato" : restLabel(s)).tag(s)
                }
            }
            .pickerStyle(.wheel)
            Button {
                onDone(seconds)
                dismiss()
            } label: {
                Text(actionTitle)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        .background(Theme.background)
        .onAppear {
            if !options.contains(seconds) { seconds = options.min { abs($0 - seconds) < abs($1 - seconds) } ?? 90 }
        }
    }
}

/// RIR della serie: 0–5 oppure Cedimento (oltre RIR 0).
/// Serie (e lato) di cui stai indicando il RIR.
struct RIRTarget: Identifiable {
    let loggedSet: LoggedSet
    let right: Bool
    var id: String { loggedSet.id.uuidString + (right ? "R" : "L") }
}

struct RIRSheet: View {
    @Bindable var set: LoggedSet
    /// true = lato destro di un esercizio unilaterale.
    var right: Bool = false
    @Environment(\.dismiss) private var dismiss
    /// -1 = cedimento
    @State private var value = 2
    @State private var technique: IntensityTechnique = .none
    @State private var pause = 15

    private let values = [-1, 0, 1, 2, 3, 4, 5]

    private func label(_ v: Int) -> (String, String) {
        switch v {
        case -1: return ("Cedimento", "Oltre il limite: ultima ripetizione non completata o fatta con aiuto")
        case 0: return ("RIR 0", "Al limite: nessuna ripetizione in più possibile")
        case 1: return ("RIR 1", "Ne avresti fatta ancora 1")
        case 2: return ("RIR 2", "Ne avresti fatte ancora 2")
        case 3: return ("RIR 3", "Ne avresti fatte ancora 3")
        case 4: return ("RIR 4", "Ne avresti fatte ancora 4")
        default: return ("RIR 5+", "Serie leggera: 5 o più ripetizioni in riserva")
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(IntensityTechnique.allCases) { t in
                        Button { technique = t } label: {
                            Text(t == .none ? "RIR" : t.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 32)
                                .background(technique == t ? (t == .none ? FitnessColors.accent : t.color) : Theme.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 16)
            if technique != .none {
                techniqueBody
            } else {
                rirBody
            }
        }
        .background(Theme.background)
        .onAppear {
            technique = set.technique
            pause = set.pauseSeconds ?? (set.technique == .myoReps ? 5 : 15)
            if (right ? set.failureRight : set.failure) { value = -1 }
            else if let rir = (right ? set.rirRight : set.rir) { value = min(rir, 5) }
            else if let target = set.targetRIR { value = target }
        }
    }

    private var techniqueBody: some View {
        VStack(spacing: 14) {
            Text(technique.title).font(.title2.bold()).foregroundStyle(technique.color)
            Text(technique.explanation)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Stepper("Pausa tra le parti: \(pause == 0 ? "nessuna" : "\(pause) s")", value: $pause, in: 0...120, step: 5)
                .padding(.horizontal)
            Text("Le ripetizioni delle mini-serie\(technique == .dropSet ? " e i pesi delle scalate" : "") li scrivi nella riga della serie. Una serie con tecnica pesa nel recupero muscolare più di una serie a cedimento.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer(minLength: 0)
            Button {
                set.technique = technique
                set.pauseSeconds = pause == 0 ? nil : pause
                set.rir = nil; set.failure = false; set.rirRight = nil; set.failureRight = false
                if set.extraReps.isEmpty {
                    set.extraReps = [0]
                    if technique == .dropSet { set.dropWeights = [((set.weight ?? 0) * 0.8 / 2.5).rounded() * 2.5] }
                }
                dismiss()
            } label: {
                Label("Fatto", systemImage: "checkmark")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.good, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private var rirBody: some View {
        VStack(spacing: 14) {
            VStack(spacing: 2) {
                Text("Ripetizioni in riserva").font(.headline)
                Text("Serie \(set.index + 1)\(sideName): \(set.label)").font(.caption).foregroundStyle(Theme.textSecondary)
                if let target = set.targetRIR {
                    Text("Obiettivo della scheda: \(rirLabel(target))")
                        .font(.caption)
                        .foregroundStyle(FitnessColors.accent)
                }
            }
            Text(value < 0 ? "F" : (value == 5 ? "5+" : "\(value)"))
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(value < 0 ? Color.red : Color.white)
            VStack(spacing: 4) {
                Text(label(value).0).font(.headline)
                Text(label(value).1)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)
            HStack(spacing: 6) {
                ForEach(values, id: \.self) { v in
                    Button {
                        value = v
                    } label: {
                        Text(v < 0 ? "Ced." : (v == 5 ? "5+" : "\(v)"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(value == v ? (v < 0 ? Color.red : FitnessColors.accent) : Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            HStack(spacing: 10) {
                Button("Rimuovi") {
                    store(rir: nil, failure: false)
                    dismiss()
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    if value < 0 {
                        store(rir: 0, failure: true)
                    } else {
                        store(rir: value, failure: false)
                    }
                    dismiss()
                } label: {
                    Label("Fatto", systemImage: "checkmark")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.good, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private var sideName: String {
        guard set.exercise?.unilateral == true else { return "" }
        return right ? " · lato destro" : " · lato sinistro"
    }

    private func store(rir: Int?, failure: Bool) {
        // un RIR toglie l'eventuale tecnica
        if set.technique != .none { set.technique = .none; set.extraReps = []; set.dropWeights = [] }
        if right {
            set.rirRight = rir
            set.failureRight = failure
        } else {
            set.rir = rir
            set.failure = failure
        }
    }
}

/// Trascina per riordinare gli esercizi di questa sessione.
struct ReorderSheet: View {
    @State var exercises: [LoggedExercise]
    let onDone: ([LoggedExercise]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(exercises) { ex in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name)
                        Text("\(ex.sets.count) serie").font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                .onMove { from, to in exercises.move(fromOffsets: from, toOffset: to) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Riordina gli esercizi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        onDone(exercises)
                        dismiss()
                    }
                }
            }
        }
    }
}

struct WorkoutSettingsSheet: View {
    @AppStorage(WorkoutPrefs.keepAwake) private var keepAwake = true
    @AppStorage(WorkoutPrefs.showRIR) private var showRIR = true
    @AppStorage(WorkoutPrefs.defaultRest) private var defaultRest = 90
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Timer di riposo predefinito", selection: $defaultRest) {
                        ForEach([0, 30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { s in
                            Text(s == 0 ? "Off" : restLabel(s)).tag(s)
                        }
                    }
                } footer: {
                    Text("Usato per gli esercizi che aggiungi durante l'allenamento. Quelli della routine usano il recupero impostato nella scheda.")
                }
                Section {
                    Toggle("Mantieni schermo acceso", isOn: $keepAwake)
                } footer: {
                    Text("Lo schermo non si spegne durante l'allenamento.")
                }
                Section {
                    Toggle("Monitoraggio RIR", isOn: $showRIR)
                } footer: {
                    Text("RIR = ripetizioni in riserva: quante ne avresti potute fare ancora. 0 = al limite, Cedimento = oltre il limite (ultima ripetizione non completata).")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Impostazioni di allenamento")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") { dismiss() }
                }
            }
        }
    }
}

/// A fine allenamento: tenere nella scheda sostituzioni e nuovo ordine?
struct RoutineChangesSheet: View {
    let session: WorkoutSession
    let onConfirm: (Set<UUID>, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var keepSwaps: Set<UUID> = []
    @State private var keepOrder = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Oggi hai cambiato qualcosa rispetto alla routine \"\(session.title)\". Vuoi che la prossima volta te lo riproponga così?")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                if !session.swappedExercises.isEmpty {
                    Section("Esercizi sostituiti") {
                        ForEach(session.swappedExercises) { ex in
                            Toggle(isOn: Binding(
                                get: { keepSwaps.contains(ex.id) },
                                set: { if $0 { keepSwaps.insert(ex.id) } else { keepSwaps.remove(ex.id) } }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ex.originalName).strikethrough().foregroundStyle(Theme.textSecondary)
                                    Text(ex.name)
                                }
                            }
                        }
                    }
                }
                if session.hasOrderChanges {
                    Section("Ordine degli esercizi") {
                        Toggle(isOn: $keepOrder) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tieni il nuovo ordine")
                                Text(session.plannedExercisesAsDone.enumerated().map { "\($0.offset + 1). \($0.element.name)" }.joined(separator: "\n"))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                Section {
                    Button("Aggiorna la routine e termina") {
                        onConfirm(keepSwaps, keepOrder && session.hasOrderChanges)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    Button("Mantieni la routine originale e termina") {
                        onConfirm([], false)
                        dismiss()
                    }
                } footer: {
                    Text("In ogni caso, nei Progressi vedrai segnati i giorni con esercizi sostituiti o fatti in un ordine diverso.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Aggiornare la routine?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Continua l'allenamento") { dismiss() }
                }
            }
            .onAppear { keepSwaps = Set(session.swappedExercises.map(\.id)) }
        }
    }
}

// MARK: - Riepilogo

/// Riepilogo a fine allenamento: confronto con la volta precedente.
struct WorkoutSummaryView: View {
    let session: WorkoutSession
    let previous: [String: [LoggedSet]]
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Allenamento completato").font(.largeTitle.bold())
                    Text(session.title).foregroundStyle(Theme.textSecondary)
                }
                HStack {
                    stat(formatDuration(session.duration), "durata")
                    stat("\(session.doneSets.count)", "serie")
                    stat("\(Int(session.volume))", "kg di volume")
                }
                .card()

                Text("Vedi se migliori").sectionTitle()
                ForEach(session.sortedExercises) { exercise in
                    NavigationLink {
                        ExerciseProgressView(key: exercise.exerciseKey, name: exercise.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(exercise.name).font(.headline).foregroundStyle(.white)
                                Spacer()
                                comparison(for: exercise)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            if exercise.isSwapped {
                                Text("Al posto di \(exercise.originalName)").font(.caption).foregroundStyle(Theme.warning)
                            }
                            if let change = session.orderChange(for: exercise) {
                                Text("Fatto per \(change.actual)° invece che per \(change.planned)°").font(.caption).foregroundStyle(Theme.warning)
                            }
                            Text(exercise.sortedSets.map(\.label).joined(separator: "  ·  "))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                            if let prev = previous[exercise.exerciseKey] {
                                Text("Volta scorsa: " + prev.map(\.label).joined(separator: "  ·  "))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
                            }
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .padding(.bottom, 80)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onClose) {
                Text("Fine")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .navigationTitle("Riepilogo")
        .navigationBarTitleDisplayMode(.inline)
        .renameSession(session)
    }

    @ViewBuilder private func comparison(for exercise: LoggedExercise) -> some View {
        let now = exercise.bestEstimated1RM
        let before = previous[exercise.exerciseKey]?.compactMap(\.estimated1RM).max()
        if let now, let before {
            let diff = now - before
            if abs(diff) < 0.5 {
                Label("uguale", systemImage: "equal").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            } else {
                Label("\(diff > 0 ? "+" : "−")\(formatKg(abs(diff)))", systemImage: diff > 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(diff > 0 ? Theme.good : Theme.warning)
            }
        } else if now != nil {
            Text("prima volta").font(.caption.weight(.semibold)).foregroundStyle(Theme.neutral)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold()).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


// MARK: - Parti della serie: tecnica di intensità e rep dopo pausa

struct SetExtrasEditor: View {
    @Bindable var set: LoggedSet
    private let pauses = [0, 3, 5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !set.breathReps.isEmpty {
                HStack(spacing: 6) {
                    Label("Dopo pausa", systemImage: "wind").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                    ForEach(set.breathReps.indices, id: \.self) { i in
                        repsField(get: { set.breathReps.indices.contains(i) ? set.breathReps[i] : 0 },
                                  set: { v in if set.breathReps.indices.contains(i) { set.breathReps[i] = v } })
                    }
                    smallButton("plus") { set.breathReps.append(1) }
                    if set.breathReps.count > 1 { smallButton("minus") { set.breathReps.removeLast() } }
                    pauseMenu
                }
            }
            switch set.technique {
            case .none:
                EmptyView()
            case .dropSet:
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        badge
                        pauseMenu
                    }
                    ForEach(set.extraReps.indices, id: \.self) { i in
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.right").font(.caption2).foregroundStyle(IntensityTechnique.dropSet.color)
                            TextField("kg", value: Binding(
                                get: { set.dropWeights.indices.contains(i) ? set.dropWeights[i] : nil },
                                set: { v in
                                    while set.dropWeights.count <= i { set.dropWeights.append(0) }
                                    set.dropWeights[i] = v ?? 0
                                }), format: .number)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .frame(width: 58, height: 30)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
                            Text("kg ×").font(.caption2).foregroundStyle(Theme.textSecondary)
                            repsField(get: { set.extraReps.indices.contains(i) ? set.extraReps[i] : 0 },
                                      set: { v in if set.extraReps.indices.contains(i) { set.extraReps[i] = v } })
                        }
                    }
                    HStack(spacing: 6) {
                        Button {
                            let last = set.dropWeights.last ?? set.weight ?? 0
                            set.dropWeights.append((last * 0.8 / 2.5).rounded() * 2.5)
                            set.extraReps.append(0)
                        } label: {
                            Label("Scalata", systemImage: "plus").font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        if set.extraReps.count > 1 {
                            smallButton("minus") {
                                set.extraReps.removeLast()
                                if set.dropWeights.count > set.extraReps.count { set.dropWeights.removeLast() }
                            }
                        }
                    }
                }
            default:
                HStack(spacing: 6) {
                    badge
                    ForEach(set.extraReps.indices, id: \.self) { i in
                        Text("+").font(.caption).foregroundStyle(Theme.textSecondary)
                        repsField(get: { set.extraReps.indices.contains(i) ? set.extraReps[i] : 0 },
                                  set: { v in if set.extraReps.indices.contains(i) { set.extraReps[i] = v } })
                    }
                    if set.technique != .partials || set.extraReps.isEmpty {
                        smallButton("plus") { set.extraReps.append(0) }
                    }
                    if set.extraReps.count > 1 { smallButton("minus") { set.extraReps.removeLast() } }
                    if set.technique != .partials { pauseMenu }
                }
            }
        }
        .font(.caption)
    }

    private var badge: some View {
        Text(set.technique.title)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(set.technique.color)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(set.technique.color.opacity(0.15), in: Capsule())
    }

    private var pauseMenu: some View {
        Menu {
            Picker("Pausa", selection: Binding(get: { set.pauseSeconds ?? 0 }, set: { set.pauseSeconds = $0 == 0 ? nil : $0 })) {
                ForEach(pauses, id: \.self) { p in Text(p == 0 ? "Nessuna pausa" : "\(p) s").tag(p) }
            }
        } label: {
            Label(set.pauseSeconds.map { "\($0)''" } ?? "pausa", systemImage: "timer")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func repsField(get: @escaping () -> Int, set setter: @escaping (Int) -> Void) -> some View {
        TextField("0", value: Binding<Int?>(get: { let v = get(); return v == 0 ? nil : v },
                                            set: { setter($0 ?? 0) }), format: .number)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .frame(width: 38, height: 30)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
    }

    private func smallButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .frame(width: 26, height: 26)
                .background(Theme.cardRaised, in: Circle())
        }
        .buttonStyle(.plain)
    }
}
