import SwiftUI
import SwiftData

let weekdayShort = ["LUN", "MAR", "MER", "GIO", "VEN", "SAB", "DOM"]
let weekdayLong = ["Lunedì", "Martedì", "Mercoledì", "Giovedì", "Venerdì", "Sabato", "Domenica"]

func dayColor(_ order: Int) -> Color {
    let palette: [Color] = [Theme.brand, Theme.blueLight, Theme.azure, Theme.text, Theme.textSecondary, Theme.tick]
    return palette[abs(order) % palette.count]
}

/// Editor del programma: allenamenti con i loro esercizi + calendario.
struct ProgramEditorView: View {
    @Bindable var program: Program
    let isNew: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var exercises: [Exercise]
    @Query private var programs: [Program]
    @Query(sort: \CalorieDayType.order) private var dayTypes: [CalorieDayType]

    enum Tab: String, CaseIterable { case exercises = "Esercizi", calendar = "Calendario" }

    @State private var tab: Tab = .exercises
    @State private var editingDay: ProgramDay?
    @State private var addingTo: ProgramDay?
    @State private var editingPlanned: PlannedExercise?
    @State private var showNewDay = false
    @State private var confirmLeave = false
    @State private var confirmDelete = false
    @State private var saved = false

    private func exercise(_ key: String) -> Exercise? { exercises.first { $0.key == key } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Nome del programma", text: $program.name)
                            .font(.largeTitle.bold())
                        Text("\(program.days.count) allenamenti · \(program.durationLabel) · dal \(program.startDate.formatted(.dateTime.day().month()))")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Picker("Sezione", selection: $tab) {
                        ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if tab == .exercises {
                        exercisesTab
                    } else {
                        calendarTab
                    }
                }
                .padding()
                .padding(.bottom, 90)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { bottomBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        if isNew && !saved { confirmLeave = true } else {
                            try? context.save()
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Elimina programma", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog("Programma non salvato", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Salva") { saveAndClose(activate: false) }
                Button("Scarta", role: .destructive) { deleteAndClose() }
                Button("Continua a modificare", role: .cancel) {}
            } message: {
                Text("Se esci ora, quello che hai costruito va perso.")
            }
            .confirmationDialog("Eliminare il programma?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Elimina", role: .destructive) { deleteAndClose() }
            } message: {
                Text("Gli allenamenti già fatti restano nel logbook.")
            }
            .sheet(isPresented: $showNewDay) {
                DayInfoSheet(title: "Nuovo allenamento", name: "", focus: "", note: "", dayTypeID: "", dayTypes: dayTypes) { name, focus, note, typeID in
                    addDay(name: name, focus: focus, note: note, dayTypeID: typeID)
                }
            }
            .sheet(item: $editingDay) { day in
                DayInfoSheet(title: "Nome, focus e nota", name: day.name, focus: day.focus, note: day.note,
                             dayTypeID: day.dayTypeID, dayTypes: dayTypes) { name, focus, note, typeID in
                    day.name = name
                    day.focus = focus
                    day.note = note
                    day.dayTypeID = typeID
                    try? context.save()
                }
            }
            .sheet(item: $addingTo) { day in
                ExercisePickerView { picked in
                    let planned = PlannedExercise(exercise: picked, order: (day.exercises.map(\.order).max() ?? -1) + 1)
                    day.exercises.append(planned)
                    try? context.save()
                    Task {
                        try? await Task.sleep(for: .milliseconds(600))
                        editingPlanned = planned
                    }
                }
            }
            .sheet(item: $editingPlanned) { planned in
                PlannedExerciseEditor(planned: planned, dayName: planned.day?.name ?? "") {
                    if let day = planned.day {
                        day.exercises.removeAll { $0.id == planned.id }
                    }
                    context.delete(planned)
                    try? context.save()
                }
            }
        }
    }

    // MARK: Esercizi

    @ViewBuilder private var exercisesTab: some View {
        if program.days.isEmpty {
            Text("Crea il primo allenamento (es. \"Push\", \"Gambe\", \"Full body A\") e aggiungici gli esercizi.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .card()
        }
        ForEach(program.sortedDays) { day in
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Circle().fill(dayColor(day.order)).frame(width: 10, height: 10).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.name).font(.title3.weight(.semibold))
                        Text(scheduleLabel(for: day)).font(.caption).foregroundStyle(Theme.textSecondary)
                        if !day.focus.isEmpty {
                            Text(day.focus).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        if let type = dayTypes.first(where: { $0.id.uuidString == day.dayTypeID }) {
                            Label("\(type.name) · \(Int(type.kcal)) kcal", systemImage: "flame")
                                .font(.caption)
                                .foregroundStyle(NutritionColors.calories)
                        }
                    }
                    Spacer()
                    Menu {
                        Button("Nome, focus e nota") { editingDay = day }
                        Button("Elimina allenamento", role: .destructive) { deleteDay(day) }
                    } label: {
                        Image(systemName: "ellipsis")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Opzioni \(day.name)")
                }

                let list = day.sortedExercises
                let groups = Supersets.effective(list.map(\.supersetGroup))
                ForEach(Array(list.enumerated()), id: \.element.id) { i, planned in
                    let inSuperset = !groups[i].isEmpty
                    if inSuperset, i == 0 || groups[i - 1] != groups[i] {
                        Text("SUPERSET")
                            .font(.caption2.weight(.semibold))
                            .fontDesign(.monospaced)
                            .foregroundStyle(Theme.brand)
                    }
                    Button {
                        editingPlanned = planned
                    } label: {
                        HStack {
                            // barra a sinistra: questo esercizio si fa a giro con i vicini
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(inSuperset ? Theme.brand : .clear)
                                .frame(width: 3)
                            Text(exercise(planned.exerciseKey)?.fullName ?? "Esercizio")
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Text(planned.summary)
                                .font(.caption)
                                .fontDesign(.monospaced)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if i + 1 < list.count, !inSuperset || groups[i] != groups[i + 1] {
                            Button("Superset con il successivo", systemImage: "link") {
                                applySupersets(Supersets.link(groups, at: i), to: list)
                            }
                        }
                        if inSuperset {
                            Button("Togli dal superset", systemImage: "minus.circle") {
                                applySupersets(Supersets.unlink(groups, at: i), to: list)
                            }
                        }
                    }
                    Divider().overlay(Theme.separator)
                }

                Button {
                    addingTo = day
                } label: {
                    Label("Aggiungi esercizio a \(day.name)", systemImage: "plus")
                        .font(.subheadline)
                }
                .foregroundStyle(FitnessColors.accent)
            }
            .card()
        }

        Button {
            showNewDay = true
        } label: {
            Label("Nuovo allenamento", systemImage: "plus.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .panelBackground(radius: 16)
        }
        .buttonStyle(.plain)
        .foregroundStyle(FitnessColors.accent)
    }

    /// Scrive i gruppi nuovi negli esercizi (solo quelli cambiati).
    private func applySupersets(_ groups: [String], to list: [PlannedExercise]) {
        for (planned, group) in zip(list, groups) where planned.supersetGroup != group {
            planned.supersetGroup = group
        }
        try? context.save()
    }

    private func scheduleLabel(for day: ProgramDay) -> String {
        let id = day.id.uuidString
        switch program.mode {
        case .weekly:
            let names = program.weekPlan.enumerated().filter { $0.element == id }.map { weekdayLong[$0.offset] }
            return names.isEmpty ? "Non ancora in calendario" : names.joined(separator: ", ")
        case .cycle:
            let positions = program.cycle.enumerated().filter { $0.element == id }.map { "\($0.offset + 1)" }
            return positions.isEmpty ? "Non ancora nel ciclo" : "Giorno \(positions.joined(separator: ", ")) del ciclo"
        }
    }

    // MARK: Calendario

    @ViewBuilder private var calendarTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Come si ripete").font(.headline)
            Picker("Ripetizione", selection: Binding(get: { program.mode }, set: { program.mode = $0 })) {
                Text("Ogni settimana").tag(ScheduleMode.weekly)
                Text("Ciclo di giorni").tag(ScheduleMode.cycle)
            }
            .pickerStyle(.segmented)
            Text(program.mode == .weekly
                 ? "Ogni settimana gli stessi giorni."
                 : "Gli allenamenti si susseguono in ordine, con i riposi che decidi tu, indipendentemente dal giorno della settimana.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .card()

        if program.mode == .weekly {
            VStack(alignment: .leading, spacing: 8) {
                Text("La settimana").font(.headline)
                ForEach(0..<7, id: \.self) { i in
                    HStack(spacing: 12) {
                        Text(weekdayShort[i])
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isToday(weekdayIndex: i) ? FitnessColors.accent : Theme.textSecondary)
                            .frame(width: 36, alignment: .leading)
                        Menu {
                            ForEach(program.sortedDays) { day in
                                Button(day.name) { program.weekPlan[i] = day.id.uuidString }
                            }
                            Button("Riposo") { program.weekPlan[i] = "" }
                        } label: {
                            slot(program.day(id: program.weekPlan[i]))
                        }
                    }
                }
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Il ciclo").font(.headline)
                if program.cycle.isEmpty {
                    Text("Aggiungi allenamenti e riposi nell'ordine in cui li fai.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(Array(program.cycle.enumerated()), id: \.offset) { index, id in
                    HStack(spacing: 12) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 36, alignment: .leading)
                        slot(program.day(id: id))
                        Button {
                            program.cycle.remove(at: index)
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary)
                        }
                        .accessibilityLabel("Rimuovi giorno \(index + 1)")
                    }
                }
                HStack {
                    Menu {
                        ForEach(program.sortedDays) { day in
                            Button(day.name) { program.cycle.append(day.id.uuidString) }
                        }
                    } label: {
                        Label("Allenamento", systemImage: "plus")
                    }
                    .disabled(program.days.isEmpty)
                    Spacer()
                    Button {
                        program.cycle.append("")
                    } label: {
                        Label("Riposo", systemImage: "plus")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitnessColors.accent)
                .padding(.top, 4)
            }
            .card()
        }

        if !dayTypes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Calorie nei giorni di riposo").font(.headline)
                DayTypeMenu(types: dayTypes, selection: $program.restDayTypeID, emptyTitle: "Predefinito")
                    .pickerStyle(.menu)
                Text("Ogni routine ha il suo tipo di giornata (Nome, focus e nota). Qui scegli quello dei giorni senza allenamento.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .card()
        }

        VStack(alignment: .leading, spacing: 12) {
            Text("Durata").font(.headline)
            DatePicker("Inizio", selection: Binding(
                get: { program.startDate },
                set: { program.startDate = Calendar.current.startOfDay(for: $0) }
            ), displayedComponents: .date)
            Toggle("Senza scadenza", isOn: $program.isIndefinite)
            if program.isIndefinite {
                Text("Il programma si ripete finché non lo cambi o lo disattivi.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Stepper("\(program.weeks) settimane", value: $program.weeks, in: 1...52)
                Text("Fino al \(program.endDate.formatted(.dateTime.weekday(.abbreviated).day().month()))")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .card()

        summary
    }

    private func isToday(weekdayIndex i: Int) -> Bool {
        let weekday = Calendar.current.component(.weekday, from: .now)
        return (weekday + 5) % 7 == i
    }

    private func slot(_ day: ProgramDay?) -> some View {
        HStack {
            if let day {
                Circle().fill(dayColor(day.order)).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(day.name).foregroundStyle(.white)
                    Text("\(day.exercises.count) esercizi · \(day.totalSets) serie")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Text("Riposo").foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: day == nil ? "moon" : "chevron.up.chevron.down")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 50)
        .frame(maxWidth: .infinity)
        .panelBackground(radius: 12)
    }

    // MARK: Riepilogo

    private var summary: some View {
        let perMuscle = setsPerMuscleGroup()
        let maxSets = max(perMuscle.map(\.1).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Riepilogo").font(.headline)
            HStack {
                stat("\(program.days.count)", "allenamenti")
                stat("\(Set(program.days.flatMap { $0.exercises.map(\.exerciseKey) }).count)", "esercizi")
                stat("\(program.weeklySets)", "serie a settimana")
            }
            ForEach(perMuscle, id: \.0) { group, sets in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(group.rawValue).font(.subheadline)
                        Spacer()
                        Text("\(sets)").font(.subheadline.weight(.semibold)).fontDesign(.monospaced)
                    }
                    ProgressBar(fraction: Double(sets) / Double(maxSets), color: group.color)
                }
            }
        }
        .card()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.bold()).fontDesign(.monospaced)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Serie settimanali per gruppo muscolare (muscolo principale).
    private func setsPerMuscleGroup() -> [(MuscleGroup, Int)] {
        let scheduled: [ProgramDay]
        var factor = 1.0
        switch program.mode {
        case .weekly:
            scheduled = program.weekPlan.compactMap { program.day(id: $0) }
        case .cycle:
            scheduled = program.cycle.compactMap { program.day(id: $0) }
            factor = program.cycle.isEmpty ? 0 : 7 / Double(program.cycle.count)
        }
        var counts: [MuscleGroup: Double] = [:]
        for day in scheduled {
            for planned in day.exercises {
                guard let group = exercise(planned.exerciseKey)?.muscle.group else { continue }
                counts[group, default: 0] += Double(planned.sets) * factor
            }
        }
        return MuscleGroup.allCases.compactMap { g in
            guard let c = counts[g], c > 0 else { return nil }
            return (g, Int(c.rounded()))
        }
    }

    // MARK: Azioni

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button("Salva senza attivare") { saveAndClose(activate: false) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
            Button {
                saveAndClose(activate: true)
            } label: {
                Text(program.isActive ? "Salva" : "Attiva programma")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func addDay(name: String, focus: String, note: String, dayTypeID: String) {
        let order = (program.days.map(\.order).max() ?? -1) + 1
        let day = ProgramDay(name: name.isEmpty ? "Allenamento \(order + 1)" : name, focus: focus, note: note, order: order)
        day.dayTypeID = dayTypeID
        program.days.append(day)
        // nel calendario settimanale lo mette nel primo giorno libero
        if program.mode == .weekly, let free = program.weekPlan.firstIndex(of: "") {
            program.weekPlan[free] = day.id.uuidString
        } else if program.mode == .cycle {
            program.cycle.append(day.id.uuidString)
        }
        try? context.save()
    }

    private func deleteDay(_ day: ProgramDay) {
        let id = day.id.uuidString
        program.weekPlan = program.weekPlan.map { $0 == id ? "" : $0 }
        program.cycle.removeAll { $0 == id }
        program.days.removeAll { $0.id == day.id }
        context.delete(day)
        try? context.save()
    }

    private func saveAndClose(activate: Bool) {
        if program.name.trimmingCharacters(in: .whitespaces).isEmpty { program.name = "Il mio programma" }
        if activate {
            for p in programs where p.id != program.id { p.isActive = false }
            program.isActive = true
        }
        saved = true
        try? context.save()
        dismiss()
    }

    private func deleteAndClose() {
        context.delete(program)
        try? context.save()
        dismiss()
    }
}

/// Nome, focus e nota di un allenamento.
struct DayInfoSheet: View {
    let title: String
    @State var name: String
    @State var focus: String
    @State var note: String
    @State var dayTypeID: String
    let dayTypes: [CalorieDayType]
    let onSave: (String, String, String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nome (es. Push, Gambe, Full body A)", text: $name)
                TextField("Focus (es. centro schiena)", text: $focus)
                TextField("Nota allenamento", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                if !dayTypes.isEmpty {
                    Section {
                        DayTypeMenu(types: dayTypes, selection: $dayTypeID, emptyTitle: "Predefinito")
                    } footer: {
                        Text("Obiettivo calorico dei giorni in cui fai questo allenamento.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        onSave(name.trimmingCharacters(in: .whitespaces), focus, note, dayTypeID)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
