import SwiftUI
import SwiftData

// MARK: - Fogli

/// Tre tipi di nota: fissata all'esercizio, fissata alla routine, solo questo allenamento.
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
            .fittedFormSheet()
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
        .fittedSheet()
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
                                .background(technique == t ? (t == .none ? FitnessColors.accent : t.color.opacity(0.35)) : Theme.panel, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
        .fittedSheet()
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
            if technique.hasPause {
                Stepper("Pausa tra le parti: \(pause == 0 ? "nessuna" : "\(pause) s")", value: $pause, in: 0...120, step: 5)
                    .padding(.horizontal)
            }
            Text("Le ripetizioni delle mini-serie\(technique == .dropSet ? " e i pesi delle scalate" : "") li scrivi nella riga della serie. Una serie con tecnica pesa nel recupero muscolare più di una serie a cedimento.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Spacer(minLength: 0)
            Button {
                set.technique = technique
                // drop set e parziali non hanno pausa: il valore eventualmente salvato resta com'è
                if technique.hasPause { set.pauseSeconds = pause == 0 ? nil : pause }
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
            Text(value < 0 ? "Ced." : (value == 5 ? "5+" : "\(value)"))
                .font(.system(size: 56, weight: .bold, design: .monospaced))
                .foregroundStyle(value < 0 ? Theme.coral : Theme.text)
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
                            .background(value == v ? (v < 0 ? Theme.coral : FitnessColors.accent) : Theme.panel, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                .panelBackground(radius: 12)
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
    @AppStorage(AppSettings.keepAwake) private var keepAwake: Bool
    @AppStorage(AppSettings.showRIR) private var showRIR: Bool
    @AppStorage(AppSettings.defaultRest) private var defaultRest: Int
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
            .fittedFormSheet()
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

/// A fine allenamento: quali modifiche tenere nella routine. Un interruttore per modifica, un solo pulsante per terminare.
struct RoutineChangesSheet: View {
    let session: WorkoutSession
    let onConfirm: (Set<UUID>, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    /// Tutte accese all'inizio: se l'hai cambiata in palestra, di solito la vuoi ritrovare.
    @State private var keepSwaps: Set<UUID> = []
    @State private var keepOrder = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !session.swappedExercises.isEmpty {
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
                    if session.hasOrderChanges {
                        Toggle(isOn: $keepOrder) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Nuovo ordine")
                                Text(session.plannedExercisesAsDone.enumerated().map { "\($0.offset + 1). \($0.element.name)" }.joined(separator: "\n"))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                } header: {
                    Text("Hai cambiato la routine \"\(session.title)\". Accendi quello che vuoi ritrovare la prossima volta.")
                        .textCase(nil)
                } footer: {
                    Text("Acceso: la prossima volta la routine parte così. Spento: vale solo per oggi. In ogni caso, nei Progressi i giorni con esercizi sostituiti o in un ordine diverso restano segnati.")
                }
                Section {
                    Button {
                        onConfirm(keepSwaps, keepOrder && session.hasOrderChanges)
                        dismiss()
                    } label: {
                        Text("Termina allenamento")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                    }
                    .listRowBackground(Theme.brand)
                }
                Section {
                    Button {
                        dismiss()
                    } label: {
                        Text("Torna all'allenamento").frame(maxWidth: .infinity)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .fittedFormSheet()
            .navigationTitle("Modifiche alla routine")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { keepSwaps = Set(session.swappedExercises.map(\.id)) }
        }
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
            .fittedFormSheet()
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
