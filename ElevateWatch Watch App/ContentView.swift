import SwiftUI

/// Palette "Strumento blu" (design/DESIGN.md), gli stessi valori di Theme nell'app.
private enum WatchColors {
    static let brand = Color(red: 0x2B / 255, green: 0x59 / 255, blue: 1)
    static let blueLight = Color(red: 0x6E / 255, green: 0x8F / 255, blue: 1)
    static let coral = Color(red: 1, green: 0x7A / 255, blue: 0x59 / 255)
    static let border = Color(red: 0x23 / 255, green: 0x28 / 255, blue: 0x33 / 255)
}

struct ContentView: View {
    private var store: WatchStore { WatchStore.shared }

    var body: some View {
        NavigationStack {
            if store.workout != nil {
                WorkoutPager()
            } else {
                IdleView()
            }
        }
        .overlay {
            if let end = store.workout?.restEnd {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    if end > ctx.date {
                        RestOverlay(end: end, total: store.workout?.restTotal ?? 90)
                    }
                }
            }
        }
    }
}

// MARK: - Nessun allenamento

struct IdleView: View {
    private var store: WatchStore { WatchStore.shared }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "dumbbell.fill")
                .font(.title)
                .foregroundStyle(WatchColors.blueLight)
            Text("Elevate").font(.headline)
            Text("Avvia una routine sull'iPhone: comparirà qui.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Label(store.reachable ? "iPhone collegato" : "iPhone non raggiungibile",
                  systemImage: store.reachable ? "iphone" : "iphone.slash")
                .font(.caption2)
                .foregroundStyle(store.reachable ? WatchColors.blueLight : WatchColors.coral)
        }
        .padding()
    }
}

// MARK: - Pagine dell'allenamento

struct WorkoutPager: View {
    @State private var page = 0

    var body: some View {
        TabView(selection: $page) {
            CurrentSetView()
                .tag(0)
            ExerciseListView(onPick: { page = 0 })
                .tag(1)
            WorkoutStatsView()
                .tag(2)
        }
        .tabViewStyle(.verticalPage)
    }
}

/// Serie da fare: carico e ripetizioni con la Digital Crown, poi ✓.
struct CurrentSetView: View {
    private var store: WatchStore { WatchStore.shared }

    enum Field { case weight, reps }

    @State private var weight: Double = 0
    @State private var reps: Double = 8
    @State private var rir: Int? = nil
    @State private var failure = false
    @State private var loadedSetID: UUID?
    @FocusState private var focus: Field?

    var body: some View {
        if let exercise = store.currentExercise {
            if let set = store.currentSet {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(exercise.name)
                            .font(.headline)
                            .foregroundStyle(WatchColors.blueLight)
                            .lineLimit(2)
                        HStack {
                            Text("Serie \(set.index + 1)/\(exercise.sets.count)")
                            if let target = set.target { Text("· \(target) rip.") }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        if let previous = set.previous {
                            Text("Prima: \(previous)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            valueBox(title: "KG", value: formatted(weight), field: .weight,
                                     binding: $weight, range: 0...500, step: 0.5, sensitivity: .medium)
                            valueBox(title: exercise.unilateral ? "RIP/LATO" : "RIP", value: "\(Int(reps))", field: .reps,
                                     binding: $reps, range: 0...100, step: 1, sensitivity: .low)
                        }

                        rirRow(set)

                        Button {
                            store.complete(set, weight: weight, reps: Int(reps), rir: rir, failure: failure)
                        } label: {
                            Label("Fatto", systemImage: "checkmark")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .tint(WatchColors.brand)
                        .buttonStyle(.borderedProminent)
                    }
                }
                .onAppear { load(set) }
                .onChange(of: set.id) { _, _ in load(set) }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").font(.largeTitle).foregroundStyle(WatchColors.brand)
                    Text("Tutte le serie fatte").font(.headline)
                    Text("Scorri per gli esercizi o per terminare.")
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text("Nessun esercizio. Aggiungilo dall'iPhone.")
                .font(.footnote)
                .multilineTextAlignment(.center)
        }
    }

    private func valueBox(title: String, value: String, field: Field, binding: Binding<Double>,
                          range: ClosedRange<Double>, step: Double, sensitivity: DigitalCrownRotationalSensitivity) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .monospaced))
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(focus == field ? WatchColors.brand.opacity(0.35) : WatchColors.border,
                    in: RoundedRectangle(cornerRadius: 10))
        .focusable(true)
        .digitalCrownRotation(binding, from: range.lowerBound, through: range.upperBound, by: step,
                              sensitivity: sensitivity, isContinuous: false, isHapticFeedbackEnabled: true)
        .focused($focus, equals: field)
        .onTapGesture { focus = field }
    }

    /// -2 = nessuno, -1 = cedimento, 0…5
    private var rirSelection: Binding<Int> {
        Binding(
            get: { failure ? -1 : (rir ?? -2) },
            set: { value in
                switch value {
                case -2: rir = nil; failure = false
                case -1: rir = 0; failure = true
                default: rir = value; failure = false
                }
            }
        )
    }

    private func rirRow(_ set: WatchSetDTO) -> some View {
        Picker(selection: rirSelection) {
            Text("Nessuno").tag(-2)
            ForEach(0...5, id: \.self) { v in
                Text("RIR \(v)").tag(v)
            }
            Text("Cedimento").tag(-1)
        } label: {
            HStack {
                Text("RIR")
                Spacer()
                if let target = set.targetRIR {
                    Text("obiettivo \(target < 0 ? "ced." : "\(target)")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .pickerStyle(.navigationLink)
        .font(.caption)
    }

    private func load(_ set: WatchSetDTO) {
        guard loadedSetID != set.id else { return }
        loadedSetID = set.id
        weight = set.weight ?? set.previousWeight ?? weight
        reps = Double(set.reps ?? set.previousReps ?? Int(reps))
        rir = set.rir
        failure = set.failure
        focus = .weight
    }

    private func formatted(_ kg: Double) -> String {
        kg.rounded() == kg ? "\(Int(kg))" : String(format: "%.1f", kg)
    }
}

/// Tutti gli esercizi: tocca per sceglierne un altro (es. panca occupata).
struct ExerciseListView: View {
    let onPick: () -> Void
    private var store: WatchStore { WatchStore.shared }

    var body: some View {
        List {
            ForEach(store.workout?.exercises ?? []) { ex in
                NavigationLink {
                    ExerciseSetsView(exerciseID: ex.id, onPick: onPick)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name).font(.footnote.weight(.semibold)).lineLimit(2)
                        let done = ex.sets.filter(\.done).count
                        Text("\(done)/\(ex.sets.count) serie")
                            .font(.caption2)
                            .foregroundStyle(done == ex.sets.count ? WatchColors.blueLight : .secondary)
                    }
                }
            }
        }
        .navigationTitle("Esercizi")
    }
}

struct ExerciseSetsView: View {
    let exerciseID: UUID
    let onPick: () -> Void
    private var store: WatchStore { WatchStore.shared }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let ex = store.workout?.exercises.first(where: { $0.id == exerciseID }) {
            List {
                Button {
                    store.focusedExerciseID = ex.id
                    dismiss()
                    onPick()
                } label: {
                    Label("Fai questo ora", systemImage: "play.fill")
                }
                .tint(WatchColors.brand)
                ForEach(ex.sets) { set in
                    Button {
                        if set.done { store.uncomplete(set) }
                    } label: {
                        HStack {
                            Text("\(set.index + 1)").foregroundStyle(.secondary)
                            Text(set.done
                                 ? "\(set.weight.map { $0.rounded() == $0 ? "\(Int($0))" : String(format: "%.1f", $0) } ?? "–") kg × \(set.reps ?? 0)"
                                 : (set.target.map { "\($0) rip." } ?? "da fare"))
                            Spacer()
                            Image(systemName: set.done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(set.done ? WatchColors.brand : .secondary)
                        }
                        .font(.footnote)
                    }
                }
            }
            .navigationTitle(ex.name)
        }
    }
}

/// Tempo, battito, calorie e fine allenamento.
struct WorkoutStatsView: View {
    private var store: WatchStore { WatchStore.shared }
    @State private var confirmFinish = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let workout = store.workout {
                    Text(workout.title).font(.headline)
                    Text(workout.startedAt, style: .timer)
                        .font(.system(size: 30, weight: .bold, design: .monospaced))
                        .foregroundStyle(WatchColors.blueLight)
                }
                HStack {
                    Image(systemName: "heart.fill").foregroundStyle(WatchColors.blueLight)
                    Text(store.heartRate.map { "\(Int($0)) bpm" } ?? "— bpm")
                        .font(.title3.weight(.semibold))
                        .fontDesign(.monospaced)
                }
                Text("\(Int(store.activeCalories)) kcal attive · \(store.doneSets) serie")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !store.tracking {
                    Text("Frequenza cardiaca non attiva: consenti l'accesso a Salute sul Watch.")
                        .font(.caption2)
                        .foregroundStyle(WatchColors.coral)
                }
                Button(role: .destructive) {
                    confirmFinish = true
                } label: {
                    Label("Termina", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .padding(.top, 4)
            }
        }
        .confirmationDialog("Terminare l'allenamento?", isPresented: $confirmFinish) {
            Button("Termina e salva") { store.finishWorkout() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Per aggiornare la scheda con sostituzioni o nuovo ordine, termina dall'iPhone.")
        }
    }
}

/// Recupero a schermo intero.
struct RestOverlay: View {
    let end: Date
    let total: Int
    private var store: WatchStore { WatchStore.shared }

    var body: some View {
        VStack(spacing: 6) {
            Text("Recupero").font(.caption).foregroundStyle(.secondary)
            Text(timerInterval: Date.now...end, countsDown: true)
                .font(.system(size: 44, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
            ProgressView(timerInterval: end.addingTimeInterval(-Double(max(total, 1)))...end, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(WatchColors.brand)
            if let next = store.currentExercise, let set = store.currentSet {
                Text("Poi: \(next.name) · serie \(set.index + 1)")
                    .font(.caption2)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("−15") { store.addRest(-15) }
                Button("+15") { store.addRest(15) }
            }
            Button("Salta") { store.skipRest() }
                .tint(WatchColors.brand)
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}
