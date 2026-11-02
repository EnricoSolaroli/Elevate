import SwiftUI
import SwiftData

/// Colore d'accento della sezione Fitness.
enum FitnessColors {
    static let accent = Theme.accent
}

/// Pillola selezionabile (filtri, muscoli, recupero…).
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.black : Color.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(selected ? FitnessColors.accent : Theme.cardRaised, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Libreria esercizi: cerca, filtra per muscolo e attrezzo, preferiti, crea.
struct ExercisePickerView: View {
    var title: String = "Aggiungi esercizio"
    let onPick: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    enum Scope: Hashable {
        case all, favorites, recent
        case group(MuscleGroup)
    }

    @State private var search = ""
    @State private var scope: Scope = .all
    @State private var equipment: Equipment?
    /// nil = tutte le marche, "" = solo esercizi generici.
    @State private var brand: String?
    @State private var musclesTarget: Exercise?
    @State private var showCreate = false

    private var brands: [String] {
        Array(Set(exercises.map(\.brand).filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Exercise] {
        var list = exercises
        switch scope {
        case .all: break
        case .favorites: list = list.filter(\.isFavorite)
        case .recent:
            list = list.filter { $0.lastUsed != nil }
                .sorted { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        case .group(let g): list = list.filter { $0.muscle.group == g }
        }
        if let equipment { list = list.filter { $0.equipment == equipment } }
        if let brand { list = list.filter { $0.brand == brand } }
        let needle = BaseFoodDatabase.normalize(search.trimmingCharacters(in: .whitespaces))
        if !needle.isEmpty {
            list = list.filter {
                BaseFoodDatabase.normalize($0.fullName + " " + $0.muscleRaw + " " + $0.equipmentRaw).contains(needle)
            }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                        TextField("Cerca esercizi", text: $search)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button {
                        showCreate = true
                    } label: {
                        Label("Crea", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "Tutti", selected: scope == .all) { scope = .all }
                        Chip(title: "Preferiti", selected: scope == .favorites) { scope = .favorites }
                        Chip(title: "Recenti", selected: scope == .recent) { scope = .recent }
                        ForEach(MuscleGroup.allCases) { g in
                            Chip(title: g.rawValue, selected: scope == .group(g)) { scope = .group(g) }
                        }
                    }
                    .padding(.horizontal)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "Qualsiasi attrezzatura", selected: equipment == nil) { equipment = nil }
                        ForEach(Equipment.allCases) { e in
                            Chip(title: e.rawValue, selected: equipment == e) { equipment = e }
                        }
                    }
                    .padding(.horizontal)
                }

                if !brands.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip(title: "Tutte le marche", selected: brand == nil) { brand = nil }
                            Chip(title: "Generici", selected: brand == "") { brand = "" }
                            ForEach(brands, id: \.self) { b in
                                Chip(title: b, selected: brand == b) { brand = b }
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                let list = filtered
                List {
                    Section {
                        if list.isEmpty {
                            Text("Nessun risultato — crealo con \"Crea\".")
                                .foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(list) { exercise in
                            HStack {
                                Button {
                                    exercise.lastUsed = .now
                                    onPick(exercise)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(exercise.fullName).foregroundStyle(.white)
                                        Text(exercise.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(exercise.hasUnknownMuscle ? .orange : Theme.textSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Button {
                                    exercise.isFavorite.toggle()
                                } label: {
                                    Image(systemName: exercise.isFavorite ? "star.fill" : "star")
                                        .foregroundStyle(exercise.isFavorite ? Color.yellow : Theme.textSecondary)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(exercise.isFavorite ? "Togli dai preferiti" : "Aggiungi ai preferiti")
                            }
                            .listRowBackground(Theme.background)
                            .contextMenu {
                                Button { musclesTarget = exercise } label: {
                                    Label("Modifica muscoli", systemImage: "figure.strengthtraining.traditional")
                                }
                            }
                        }
                    } header: {
                        Text("Esercizi \(list.count)")
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .padding(.top, 8)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
            }
            .sheet(item: $musclesTarget) { ex in ExerciseMusclesEditor(exercise: ex) }
            .sheet(isPresented: $showCreate) {
                CustomExerciseView { created in
                    onPick(created)
                    dismiss()
                }
            }
        }
    }
}

/// Esercizio personalizzato.
struct CustomExerciseView: View {
    let onCreated: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var variant = ""
    @State private var muscle: Muscle = .chest
    @State private var secondary: Set<Muscle> = []
    @State private var equipment: Equipment = .dumbbell
    @State private var unilateral = false
    @State private var note = ""

    private let grid = [GridItem(.adaptive(minimum: 120), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Funziona anche offline, senza wearable.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)

                    field("Nome esercizio", text: $name, prompt: "es. Panca inclinata 15°")
                    field("Variante", text: $variant, prompt: "es. manubri, presa stretta…")

                    Text("Gruppo muscolare").font(.headline)
                    LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                        ForEach(Muscle.allCases) { m in
                            Chip(title: m.rawValue, selected: muscle == m) {
                                muscle = m
                                secondary.remove(m)
                            }
                        }
                    }

                    Text("Secondari").font(.headline)
                    LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                        ForEach(Muscle.allCases.filter { $0 != muscle }) { m in
                            Chip(title: m.rawValue, selected: secondary.contains(m)) {
                                if secondary.contains(m) { secondary.remove(m) } else { secondary.insert(m) }
                            }
                        }
                    }

                    Text("Attrezzatura").font(.headline)
                    LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                        ForEach(Equipment.allCases) { e in
                            Chip(title: e.rawValue, selected: equipment == e) { equipment = e }
                        }
                    }

                    Picker("Esecuzione", selection: $unilateral) {
                        Text("Bilaterale").tag(false)
                        Text("Unilaterale").tag(true)
                    }
                    .pickerStyle(.segmented)

                    field("Note", text: $note, prompt: "es. altezza della panca, tempo di discesa")
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Esercizio personalizzato")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            TextField(prompt, text: text)
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func save() {
        let exercise = Exercise(
            key: "custom:\(UUID().uuidString)",
            name: name.trimmingCharacters(in: .whitespaces),
            variant: variant.trimmingCharacters(in: .whitespaces),
            muscle: muscle,
            secondary: Array(secondary),
            equipment: equipment,
            unilateral: unilateral,
            isCustom: true
        )
        exercise.note = note
        exercise.lastUsed = .now
        context.insert(exercise)
        try? context.save()
        onCreated(exercise)
        dismiss()
    }
}

/// Configurazione di un esercizio nel programma (serie, ripetizioni, recupero, RIR).
struct PlannedExerciseEditor: View {
    @Bindable var planned: PlannedExercise
    let dayName: String
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var allExercises: [Exercise]
    @State private var showPicker = false
    @State private var customRest = false

    private var exercise: Exercise? { allExercises.first { $0.key == planned.exerciseKey } }
    private let restOptions = [60, 90, 120, 180, 240, 300]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(exercise?.fullName ?? "Esercizio").font(.title2.bold())
                            if let exercise {
                                Text(exercise.subtitle).font(.caption)
                                    .foregroundStyle(exercise.hasUnknownMuscle ? .orange : Theme.textSecondary)
                            }
                        }
                        Spacer()
                        Button("Cambia") { showPicker = true }
                            .font(.subheadline.weight(.semibold))
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        Text("Serie e ripetizioni").font(.headline).padding(.bottom, 6)
                        stepperRow("Serie", value: Binding(
                            get: { planned.sets },
                            set: { planned.sets = $0; planned.normalizeSets() }
                        ), range: 1...12)
                        Divider().overlay(Theme.separator)
                        Toggle(isOn: Binding(
                            get: { planned.perSetEnabled },
                            set: { on in
                                if on {
                                    // parte dai valori generali
                                    planned.setRepsMin = Array(repeating: planned.repsMin, count: planned.sets)
                                    planned.setRepsMax = Array(repeating: planned.repsMax, count: planned.sets)
                                    planned.setRIR = Array(repeating: planned.rir ?? -2, count: planned.sets)
                                }
                                planned.perSetEnabled = on
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Diverse per ogni serie")
                                Text("Range di ripetizioni e RIR serie per serie (es. piramidale).")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .padding(.vertical, 10)
                        Divider().overlay(Theme.separator)

                        if planned.perSetEnabled {
                            perSetRows
                        } else {
                            RepRangeRow(title: "Ripetizioni", minValue: $planned.repsMin, maxValue: $planned.repsMax)
                                .padding(.vertical, 8)
                            Divider().overlay(Theme.separator)
                            HStack {
                                Text("RIR")
                                Spacer()
                                RIRMenu(value: Binding(
                                    get: { planned.rir ?? -2 },
                                    set: { planned.rir = $0 == -2 ? nil : $0 }
                                ))
                            }
                            .padding(.vertical, 8)
                        }
                        Divider().overlay(Theme.separator)
                        Toggle(isOn: $planned.unilateral) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unilaterale · un lato alla volta")
                                Text("Ripetizioni contate per lato.").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .padding(.vertical, 10)
                        Text("RIR = ripetizioni in riserva, quante te ne restano prima di non farcela più. Cedimento = vai oltre RIR 0.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Tecniche di intensità").font(.headline)
                        ForEach(0..<max(planned.sets, 1), id: \.self) { i in
                            HStack {
                                Text("Serie \(i + 1)")
                                Spacer()
                                Picker("Tecnica serie \(i + 1)", selection: Binding(
                                    get: { planned.technique(for: i) },
                                    set: { t in
                                        var list = planned.setTechnique
                                        while list.count < planned.sets { list.append("") }
                                        list[i] = t.rawValue
                                        planned.setTechnique = Array(list.prefix(planned.sets))
                                    })) {
                                    ForEach(IntensityTechnique.allCases) { t in Text(t.title).tag(t) }
                                }
                                .pickerStyle(.menu)
                                .tint(planned.technique(for: i) == .none ? Theme.textSecondary : planned.technique(for: i).color)
                            }
                            if i < planned.sets - 1 { Divider().overlay(Theme.separator) }
                        }
                        Text("Durante l'allenamento la serie compare già impostata con la tecnica: segni le mini-serie o le scalate e il tempo di pausa.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Recupero tra le serie").font(.headline)
                            Spacer()
                            Text(restLabel(planned.restSeconds)).font(.headline).monospacedDigit()
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                            ForEach(restOptions, id: \.self) { s in
                                Chip(title: restLabel(s), selected: planned.restSeconds == s && !customRest) {
                                    customRest = false
                                    planned.restSeconds = s
                                }
                            }
                            Chip(title: "Altro…", selected: customRest || !restOptions.contains(planned.restSeconds)) {
                                customRest = true
                            }
                        }
                        if customRest || !restOptions.contains(planned.restSeconds) {
                            Stepper("\(restLabel(planned.restSeconds))", value: $planned.restSeconds, in: 15...600, step: 15)
                        }
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Nota della routine").font(.headline)
                        TextField("Es. altezza della panca, tempo di discesa", text: $planned.note, axis: .vertical)
                            .lineLimit(2...4)
                        Text("Compare ogni volta che fai questo esercizio in questa routine.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .card()

                    Button(role: .destructive) {
                        onRemove()
                        dismiss()
                    } label: {
                        Text("Rimuovi da \(dayName)").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
                .padding()
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        if planned.perSetEnabled { planned.normalizeSets() }
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView(title: "Cambia esercizio") { newExercise in
                    planned.exerciseKey = newExercise.key
                    planned.unilateral = newExercise.unilateral
                }
            }
            .onAppear { if planned.perSetEnabled { planned.normalizeSets() } }
        }
    }

    @ViewBuilder private var perSetRows: some View {
        ForEach(0..<planned.sets, id: \.self) { i in
            if i < planned.setRepsMin.count && i < planned.setRepsMax.count && i < planned.setRIR.count {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Serie \(i + 1)").font(.subheadline.weight(.semibold))
                        Spacer()
                        RIRMenu(value: Binding(
                            get: { planned.setRIR[i] },
                            set: { planned.setRIR[i] = $0 }
                        ))
                    }
                    RepRangeRow(title: "Ripetizioni",
                                minValue: Binding(get: { planned.setRepsMin[i] }, set: { planned.setRepsMin[i] = $0 }),
                                maxValue: Binding(get: { planned.setRepsMax[i] }, set: { planned.setRepsMax[i] = $0 }))
                }
                .padding(.vertical, 8)
                if i < planned.sets - 1 { Divider().overlay(Theme.separator) }
            }
        }
    }

    private func stepperRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)").font(.headline).monospacedDigit()
            }
        }
        .padding(.vertical, 8)
    }
}

/// "da 8 a 12" con due piccoli contatori; il minimo non supera mai il massimo.
struct RepRangeRow: View {
    let title: String
    @Binding var minValue: Int
    @Binding var maxValue: Int

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer()
            Text("da").font(.caption).foregroundStyle(Theme.textSecondary)
            counter(Binding(get: { minValue }, set: { minValue = $0; if maxValue < $0 { maxValue = $0 } }))
            Text("a").font(.caption).foregroundStyle(Theme.textSecondary)
            counter(Binding(get: { maxValue }, set: { maxValue = $0; if minValue > $0 { minValue = $0 } }))
        }
    }

    private func counter(_ value: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Button { value.wrappedValue = max(1, value.wrappedValue - 1) } label: {
                Image(systemName: "minus").frame(width: 28, height: 28)
            }
            .buttonStyle(.bordered)
            Text("\(value.wrappedValue)")
                .font(.headline)
                .monospacedDigit()
                .frame(minWidth: 26)
            Button { value.wrappedValue = min(50, value.wrappedValue + 1) } label: {
                Image(systemName: "plus").frame(width: 28, height: 28)
            }
            .buttonStyle(.bordered)
        }
    }
}

/// Scelta del RIR obiettivo: nessuno, 0–5 oppure cedimento.
struct RIRMenu: View {
    /// -2 = nessuno, -1 = cedimento, 0…5.
    @Binding var value: Int

    var body: some View {
        Menu {
            Button("Nessuno") { value = -2 }
            ForEach(0...5, id: \.self) { v in
                Button("RIR \(v)") { value = v }
            }
            Button("Cedimento") { value = -1 }
        } label: {
            HStack(spacing: 4) {
                Text(value == -2 ? "RIR —" : rirLabel(value))
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(value == -1 ? Color.red : (value == -2 ? Theme.textSecondary : FitnessColors.accent))
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(Theme.cardRaised, in: Capsule())
        }
    }
}


// MARK: - Modifica dei muscoli di un esercizio

/// Cambia muscolo principale e secondari (es. iperestensioni per glutei e femorali).
/// La scelta resta tua: la libreria non la sovrascrive più.
struct ExerciseMusclesEditor: View {
    @Bindable var exercise: Exercise
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var primary: Muscle = .chest
    @State private var secondary: Set<Muscle> = []
    private let grid = [GridItem(.adaptive(minimum: 110), spacing: 8)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(exercise.fullName).font(.title3.bold())
                    Text("Il muscolo principale conta per intero nel volume e nel recupero muscolare, i secondari per metà. Vale anche per gli allenamenti già fatti.")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                    Text("Principale").font(.headline)
                    LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                        ForEach(Muscle.allCases) { m in
                            Chip(title: m.rawValue, selected: primary == m) {
                                primary = m
                                secondary.remove(m)
                            }
                        }
                    }
                    Text("Secondari").font(.headline)
                    LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                        ForEach(Muscle.allCases.filter { $0 != primary }) { m in
                            Chip(title: m.rawValue, selected: secondary.contains(m)) {
                                if secondary.contains(m) { secondary.remove(m) } else { secondary.insert(m) }
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Muscoli")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        exercise.muscleRaw = primary.rawValue
                        exercise.secondaryRaw = Muscle.allCases.filter { secondary.contains($0) }.map(\.rawValue)
                        exercise.musclesEditedByUser = true
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear {
                primary = exercise.muscle
                secondary = Set(exercise.secondary)
            }
        }
    }
}
