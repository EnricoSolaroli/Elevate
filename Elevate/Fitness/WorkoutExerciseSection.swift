import SwiftUI
import SwiftData

/// Un esercizio della sessione in corso: intestazione, serie e "Aggiungi serie". Sono più righe della `List`
/// di `WorkoutSessionView` (la lista le appiattisce), così lo scorrimento per eliminare una serie resta com'era.
/// I fogli restano nella vista madre: qui si impostano solo i loro bersagli tramite binding.
struct WorkoutExerciseSection: View {
    let session: WorkoutSession
    let logged: LoggedExercise
    let exercise: Exercise?
    let planned: PlannedExercise?
    /// Serie fatte l'ultima volta nella stessa serie confrontabile.
    let previous: [LoggedSet]
    let showRIR: Bool
    var focus: FocusState<SetField?>.Binding

    @Binding var historyTarget: LoggedExercise?
    @Binding var musclesTarget: Exercise?
    @Binding var swapTarget: LoggedExercise?
    @Binding var restTarget: LoggedExercise?
    @Binding var noteTarget: LoggedExercise?
    @Binding var rirTarget: RIRTarget?
    @Binding var setNoteTarget: LoggedSet?
    @Binding var showReorder: Bool

    @Environment(\.modelContext) private var context
    /// Recupero condiviso con Watch e Live Activity.
    private var runtime: WorkoutRuntime { WorkoutRuntime.shared }

    var body: some View {
        let ex = exercise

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
        let prev = previous
        ForEach(logged.sortedSets) { set in
            SetRow(set: set,
                       previous: prev.first { $0.index == set.index },
                       defaultReps: set.targetMax ?? logged.repsMax,
                       showRIR: showRIR,
                       unilateral: logged.unilateral,
                       focus: focus,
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

    // MARK: Azioni

    private func startRest(for logged: LoggedExercise) {
        try? context.save()
        runtime.startRest(seconds: logged.restSeconds, exercise: logged.name)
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
