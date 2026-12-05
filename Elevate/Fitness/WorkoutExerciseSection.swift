import SwiftUI
import SwiftData

/// Un esercizio della sessione in corso: intestazione, serie e "Aggiungi serie". Sono più righe della `List`
/// di `WorkoutSessionView` (la lista le appiattisce), così lo scorrimento per eliminare una serie resta com'era.
/// I fogli restano nella vista madre: qui si impostano solo i loro bersagli tramite binding.
struct WorkoutExerciseSection: View {
    let session: WorkoutSession
    let logged: LoggedExercise
    /// Posizione nella sessione (da 1) e numero di esercizi, per "04/06".
    let position: Int
    let count: Int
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
    /// "SUPERSET 1/2" se l'esercizio fa parte di un superset.
    var supersetLabel: String? = nil
    /// Dopo una serie fatta: true = parte il recupero (fuori dai superset sempre).
    var restsAfterSet: () -> Bool = { true }
    /// Unisci al successivo / togli dal superset (nil = voce non disponibile).
    var onLinkNext: (() -> Void)? = nil
    var onUnlink: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Query private var stations: [Station]
    @State private var showNewStation = false
    @State private var assignOffer: StationAssignOffer?
    /// Domanda preparata mentre il foglio della nuova postazione è aperto: si mostra in onDismiss.
    @State private var pendingOffer: StationAssignOffer?
    /// Recupero condiviso con Watch e Live Activity.
    private var runtime: WorkoutRuntime { WorkoutRuntime.shared }

    var body: some View {
        let ex = exercise

        // intestazione
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Button {
                    historyTarget = logged
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(String(format: "%02d/%02d", position, count))
                                .foregroundStyle(Theme.textSecondary)
                            if let supersetLabel {
                                Text(supersetLabel).foregroundStyle(Theme.brand)
                            }
                        }
                        .font(.numeric(11, weight: .regular))
                        Text(logged.name)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                    }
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
                    Toggle(isOn: Binding(get: { logged.excludeFromComparison }, set: { value in
                        logged.excludeFromComparison = value
                        try? context.save()
                    })) {
                        Label("Non confrontare", systemImage: "equal.slash")
                    }
                    if let ex {
                        Button { musclesTarget = ex } label: {
                            Label("Modifica muscoli", systemImage: "figure.strengthtraining.traditional")
                        }
                    }
                    Divider()
                    if let onLinkNext {
                        Button(action: onLinkNext) { Label("Superset con il successivo", systemImage: "link") }
                    }
                    if let onUnlink {
                        Button(action: onUnlink) { Label("Togli dal superset", systemImage: "minus.circle") }
                    }
                    Button { showReorder = true } label: { Label("Riordina gli esercizi", systemImage: "arrow.up.arrow.down") }
                    Button { swapTarget = logged } label: { Label("Sostituisci esercizio", systemImage: "arrow.triangle.2.circlepath") }
                    Button(role: .destructive) { remove(logged) } label: { Label("Rimuovi esercizio", systemImage: "xmark") }
                } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Opzioni \(logged.name)")
            }

            if logged.excludeFromComparison {
                Label("Non confrontato: fuori da precedente, frecce e grafico", systemImage: "equal.slash")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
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
                stationMenu
                PillButton(title: "Rec \(logged.restSeconds > 0 ? restLabel(logged.restSeconds) : "--")") {
                    restTarget = logged
                }
                .accessibilityLabel("Recupero: \(logged.restSeconds > 0 ? restLabel(logged.restSeconds) : "nessuno")")
                PillButton(title: "Nota") { noteTarget = logged }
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
                Text("#").frame(width: 38, alignment: .leading)
                Text(station.map { "PREC·\(Stations.shortName($0.name))" } ?? "PREC").frame(maxWidth: .infinity, alignment: .leading)
                Text(logged.perSideLoad && !logged.unilateral ? "KG/LATO" : "KG").frame(width: 58)
                Text("RIP").frame(width: 58)
                if showRIR { Text("RIR").frame(width: 40) }
                Text("").frame(width: 40)
            }
            .font(.numeric(11, weight: .regular))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            if station != nil && previous.isEmpty {
                Text("Prima volta su questa postazione")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.top, 20)
        .sheet(isPresented: $showNewStation, onDismiss: {
            // un solo foglio/dialogo alla volta: la domanda parte quando il foglio è chiuso del tutto
            assignOffer = pendingOffer
            pendingOffer = nil
        }) {
            NewStationSheet(category: exercise.flatMap { StationCategory(equipment: $0.equipment) }) {
                choose($0, afterSheet: true)
            }
        }
        .confirmationDialog(assignOffer.map { "Assegnare \($0.station.name) alle sessioni passate?" } ?? "",
                            isPresented: Binding(get: { assignOffer != nil }, set: { if !$0 { assignOffer = nil } }),
                            titleVisibility: .visible, presenting: assignOffer) { offer in
            Button("Assegna a \(offer.past.count) \(offer.past.count == 1 ? "sessione" : "sessioni")") {
                Stations.assign(offer.station, to: offer.past)
                try? context.save()
            }
            Button("No, solo da oggi", role: .cancel) {}
        } message: { offer in
            Text("\(offer.past.count) \(offer.past.count == 1 ? "sessione" : "sessioni") di \(logged.name) senza postazione passeranno a \(offer.station.name), così il confronto resta continuo. Se no, la storia senza postazione resta a parte.")
        }
        .listRowBackground(PanelSegment(part: .top))
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 4, trailing: 28))

        // serie (scorri a sinistra per eliminare)
        let prev = previous
        ForEach(logged.sortedSets) { set in
            SetRow(set: set,
                       previous: Progression.previousSet(for: set.index, in: prev),
                       previousNote: Progression.previousNote(for: set.index, in: prev),
                       defaultReps: set.targetMax ?? logged.repsMax,
                       showRIR: showRIR,
                       unilateral: logged.unilateral,
                       focus: focus,
                       onRIR: { right in rirTarget = RIRTarget(loggedSet: set, right: right) },
                       onNote: { setNoteTarget = set },
                       onCompleted: {
                           // nel superset si passa all'esercizio dopo: il recupero parte a fine giro
                           if restsAfterSet() { startRest(for: logged) } else { try? context.save() }
                       })
                .listRowBackground(PanelSegment(part: .middle))
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 3, leading: 28, bottom: 3, trailing: 28))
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
            Text("+ Aggiungi serie")
                .textCase(.uppercase)
                .font(.numeric(12, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 38)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .listRowBackground(PanelSegment(part: .bottom))
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 28, bottom: 20, trailing: 28))
    }

    private func noteLine(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: Postazione

    private var station: Station? {
        logged.stationID.isEmpty ? nil : stations.first { $0.id.uuidString == logged.stationID }
    }

    private var stationMenu: some View {
        let category = exercise.flatMap { StationCategory(equipment: $0.equipment) }
        let suggested = Stations.suggested(for: logged.exerciseKey, category: category, in: stations)
        return Menu {
            ForEach(suggested.forExercise) { s in stationButton(s) }
            if !suggested.others.isEmpty {
                Section("Altre postazioni · \(category?.name.lowercased() ?? "")") {
                    ForEach(suggested.others) { s in stationButton(s) }
                }
            }
            Button {
                choose(nil)
            } label: {
                Label("Nessuna postazione", systemImage: station == nil ? "checkmark" : "minus")
            }
            Divider()
            Button { showNewStation = true } label: { Label("Nuova postazione…", systemImage: "plus") }
        } label: {
            PillLabel(title: "\(station?.name ?? "Postazione") ▾", active: station != nil)
        }
        .accessibilityLabel("Postazione: \(station?.name ?? "nessuna")")
    }

    private func stationButton(_ s: Station) -> some View {
        Button {
            choose(s)
        } label: {
            if s.id.uuidString == logged.stationID { Label(s.name, systemImage: "checkmark") } else { Text(s.name) }
        }
    }

    /// Sceglie la postazione; la prima volta per questo esercizio propone di assegnarla alle sessioni passate.
    private func choose(_ s: Station?, afterSheet: Bool = false) {
        let firstTime = exercise?.lastStationID.isEmpty ?? true
        Stations.choose(s, for: logged, exercise: exercise)
        try? context.save()
        guard let s, firstTime else { return }
        let ended = (try? context.fetch(FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.endedAt != nil }))) ?? []
        let past = Stations.pastWithoutStation(key: logged.exerciseKey, excluding: session.id, in: ended)
        guard !past.isEmpty else { return }
        let offer = StationAssignOffer(station: s, past: past)
        if afterSheet {
            pendingOffer = offer
        } else {
            assignOffer = offer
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
            // anche la tecnica prevista, già impostata come quando la serie arriva dalla scheda
            set.targetTechniqueRaw = last.targetTechniqueRaw
            set.techniqueRaw = last.targetTechniqueRaw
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
