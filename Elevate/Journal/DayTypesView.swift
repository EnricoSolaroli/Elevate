import SwiftUI
import SwiftData

/// Elenco dei tipi di giornata con il loro obiettivo calorico.
struct DayTypesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CalorieDayType.order) private var types: [CalorieDayType]
    @State private var editing: CalorieDayType?
    private var splitReader = MealSplitReader()
    private var goalsReader = GoalsReader()

    var body: some View {
        List {
            Section {
                Text("Ogni giorno prende l'obiettivo dal suo tipo: lo decide la routine che fai (o il riposo) nella scheda attiva, oppure lo scegli tu nella scheda Nutrizione.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .listRowBackground(Color.clear)
            }
            Section("Tipi di giornata") {
                if types.isEmpty {
                    Button("Crea esempi: Allenamento, Cardio, Riposo, Refeed") { createExamples() }
                }
                ForEach(types) { type in
                    Button {
                        editing = type
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(type.name).foregroundStyle(.white)
                                    if type.isDefault {
                                        Text("PREDEFINITO")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5)
                                            .background(Theme.brand, in: RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                                Text("C \(Int(type.carbsG)) g · P \(Int(type.proteinG)) g · G \(Int(type.fatG)) g")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Text("\(Int(type.kcal)) kcal").font(.headline).fontDesign(.monospaced).foregroundStyle(.white)
                        }
                    }
                }
                .onDelete { offsets in
                    // le quote dei pasti del tipo eliminato non servono più
                    var byType = splitReader.byType
                    for i in offsets {
                        byType[types[i].id.uuidString] = nil
                        context.delete(types[i])
                    }
                    try? context.save()
                    splitReader.save(general: splitReader.general, byType: byType)
                }
                Button {
                    let t = CalorieDayType.starting(from: goalsReader.goals, name: "Nuovo tipo",
                                                    order: (types.map(\.order).max() ?? -1) + 1)
                    context.insert(t)
                    try? context.save()
                    editing = t
                } label: {
                    Label("Aggiungi tipo", systemImage: "plus")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Tipi di giornata")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { type in
            DayTypeEditor(type: type, allTypes: types)
        }
    }

    private func createExamples() {
        // calorie in proporzione all'obiettivo fisso (nome, fattore, predefinito)
        let examples: [(String, Double, Bool)] = [("Allenamento", 1, true), ("Cardio", 0.9, false),
                                                  ("Riposo", 0.9, false), ("Refeed", 1.2, false)]
        for (i, e) in examples.enumerated() {
            let t = CalorieDayType.starting(from: goalsReader.goals, kcalFactor: e.1, name: e.0, order: i)
            t.isDefault = e.2
            context.insert(t)
        }
        try? context.save()
    }
}

struct DayTypeEditor: View {
    @Bindable var type: CalorieDayType
    let allTypes: [CalorieDayType]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    private var splitReader = MealSplitReader()
    private var goalsReader = GoalsReader()
    @State private var editingSplit = false

    init(type: CalorieDayType, allTypes: [CalorieDayType]) {
        self.type = type
        self.allTypes = allTypes
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (es. Allenamento, Cardio, Refeed)", text: $type.name)
                }
                Section {
                    row("Calorie", value: $type.kcal, unit: "kcal", step: 50)
                    row("Proteine", value: $type.proteinG, unit: "g", step: 5)
                    row("Grassi", value: $type.fatG, unit: "g", step: 5)
                    LabeledContent("Carboidrati") {
                        Text("\(Int(type.carbsG.rounded())) g").fontDesign(.monospaced)
                    }
                } header: {
                    Text("Obiettivo")
                } footer: {
                    Text("I carboidrati si calcolano da soli con le calorie che restano (proteine e carboidrati 4 kcal/g, grassi 9 kcal/g).")
                }
                Section {
                    Button {
                        editingSplit = true
                    } label: {
                        LabeledContent("Quote dei pasti",
                                       value: splitReader.byType[type.id.uuidString] == nil ? "Come l'obiettivo fisso" : "Proprie")
                    }
                } footer: {
                    Text("Quanta parte dell'obiettivo spetta a colazione, pranzo, cena e spuntini in questo tipo di giornata.")
                }
                Section {
                    Toggle("Predefinito", isOn: Binding(
                        get: { type.isDefault },
                        set: { on in
                            if on { for t in allTypes { t.isDefault = false } }
                            type.isDefault = on
                        }
                    ))
                } footer: {
                    Text("Usato nei giorni in cui né la scheda né tu indicate un tipo.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(type.name)
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .sheet(isPresented: $editingSplit) {
                MealSplitEditor(targets: MealSplitTarget.all(fixed: goalsReader.goals, types: allTypes),
                                selection: type.id.uuidString,
                                general: splitReader.general, byType: splitReader.byType) { general, byType in
                    splitReader.save(general: general, byType: byType)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fatto") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func row(_ label: String, value: Binding<Double>, unit: String, step: Double) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: value, format: .number.precision(.fractionLength(0)))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
                .fontDesign(.monospaced)
            Text(unit).foregroundStyle(Theme.textSecondary)
            Stepper(label, value: value, in: 0...6000, step: step).labelsHidden()
        }
    }
}

/// Menu per scegliere un tipo di giornata ("" = nessuno/automatico).
struct DayTypeMenu: View {
    let types: [CalorieDayType]
    @Binding var selection: String
    var emptyTitle = "Nessuno"

    var body: some View {
        Picker("Tipo di giornata", selection: $selection) {
            Text(emptyTitle).tag("")
            ForEach(types) { t in
                Text("\(t.name) · \(Int(t.kcal)) kcal").tag(t.id.uuidString)
            }
        }
    }
}
