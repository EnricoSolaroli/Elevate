import SwiftUI

// MARK: - Riga serie

struct SetRow: View {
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
                                previous: previous?.previousText(),
                                weight: $set.weight, reps: $set.reps, half: set.halfRep,
                                weightField: .weight(set.id), repsField: .reps(set.id),
                                weightPlaceholder: kgPlaceholder(previous?.weight),
                                repsPlaceholder: repsPlaceholder(previous?.reps),
                                side: false)
                        sideRow(tag: "DX",
                                previous: previous?.previousText(right: true),
                                weight: $set.weightRight, reps: $set.repsRight, half: set.halfRepRight,
                                weightField: .weightRight(set.id), repsField: .repsRight(set.id),
                                weightPlaceholder: set.weight.map { kgText($0) } ?? kgPlaceholder(previous?.weightRight ?? previous?.weight),
                                repsPlaceholder: set.reps.map(String.init) ?? repsPlaceholder(previous?.repsRight ?? previous?.reps),
                                side: true)
                    }
                } else {
                    sideRow(tag: nil,
                            previous: previous?.previousText(),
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
                .font(.numeric(15, weight: .regular))
                .foregroundStyle(set.done ? Theme.textSecondary : Theme.blueLight)
                .frame(width: 30, height: 32, alignment: .leading)
                .overlay(alignment: .topTrailing) {
                    if !set.note.isEmpty {
                        Circle().fill(FitnessColors.accent).frame(width: 6, height: 6).offset(x: 2, y: -2)
                    }
                }
        }
        .frame(width: 38, alignment: .leading)
        .accessibilityLabel("Opzioni serie \(set.index + 1)")
    }

    private func sideRow(tag: String?, previous: PreviousSetText?, weight: Binding<Double?>, reps: Binding<Int?>, half: Bool,
                         weightField: SetField, repsField: SetField,
                         weightPlaceholder: String, repsPlaceholder: String, side: Bool? = nil) -> some View {
        HStack(spacing: 6) {
            previousColumn(previous, tag: tag)
            TextField(weightPlaceholder, value: weight, format: .number)
                .keyboardType(.decimalPad)
                .focused(focus, equals: weightField)
                .multilineTextAlignment(.center)
                .font(.numeric(15, weight: .regular))
                .frame(width: 58, height: 34)
                .background(fieldBackground(weightField))
            TextField(repsPlaceholder, value: reps, format: .number)
                .keyboardType(.numberPad)
                .focused(focus, equals: repsField)
                .multilineTextAlignment(.center)
                .font(.numeric(15, weight: .regular))
                .frame(width: 58, height: 34)
                .background(fieldBackground(repsField))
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
                    Text("F").font(.numeric(15)).foregroundStyle(Theme.coral)
                } else if let rir = value {
                    Text("\(rir)").font(.numeric(15, weight: .regular)).foregroundStyle(Theme.text)
                } else if let target = set.targetRIR {
                    Text(target < 0 ? "F" : "\(target)")
                        .font(.numeric(15, weight: .regular))
                        .foregroundStyle(Theme.textSecondary.opacity(0.6))
                } else {
                    Text("–").foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 40, height: 34)
            .contentShape(Rectangle())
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
            CheckBox(done: done)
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
            CheckBox(done: set.done)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.done ? "Serie \(set.index + 1) fatta" : "Segna serie \(set.index + 1) come fatta")
    }

    /// Campo scuro con bordo; blu chiaro mentre ci stai scrivendo.
    private func fieldBackground(_ field: SetField) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Theme.background)
            .strokeBorder(focus.wrappedValue == field ? Theme.blueLight : Theme.border, lineWidth: 1)
    }

    private func kgText(_ kg: Double) -> String {
        formatKg(kg).replacingOccurrences(of: " kg", with: "")
    }

    private func kgPlaceholder(_ kg: Double?) -> String {
        kg.map { kgText($0) } ?? "0"
    }

    /// Colonna PREC: "80 × 12" e sotto, più piccolo, "RIR 1" / "Ced." / tecnica (se c'erano).
    /// Negli unilaterali il lato (SX/DX) sta sulla seconda riga, così il peso ha tutta la larghezza.
    private func previousColumn(_ previous: PreviousSetText?, tag: String?) -> some View {
        let main = previous?.main ?? "-"
        return VStack(alignment: .leading, spacing: 1) {
            // senza spazi attorno a × solo se non ci sta, poi rimpicciolisce
            ViewThatFits(in: .horizontal) {
                Text(main)
                Text(main.replacingOccurrences(of: " × ", with: "×"))
                    .minimumScaleFactor(0.6)
            }
            .font(.numeric(13, weight: .regular))
            if tag != nil || previous?.effort != nil {
                HStack(spacing: 4) {
                    if let tag {
                        Text(tag).font(.system(size: 9, weight: .bold))
                    }
                    if let effort = previous?.effort {
                        Text(effort).font(.numeric(10, weight: .regular))
                    }
                }
            }
        }
        .foregroundStyle(Theme.textSecondary)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                                .background(Theme.background, in: RoundedRectangle(cornerRadius: 6))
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
            .background(set.technique.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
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
            .background(Theme.background, in: RoundedRectangle(cornerRadius: 6))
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

/// Spunta della serie: brand piena se fatta, bordo grigio se no.
private struct CheckBox: View {
    let done: Bool

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(done ? Color.white : Color.clear)
            .frame(width: 36, height: 36)
            .background(done ? Theme.brand : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if !done { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.textSecondary, lineWidth: 1) }
            }
            .frame(width: 40, height: 36)
    }
}
