import SwiftUI
import SwiftData

/// Crea un alimento a mano dai valori dell'etichetta (per 100 g).
struct CustomFoodView: View {
    let barcode: String?
    let onCreated: (Food) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var brand = ""
    @State private var kcal: Double?
    @State private var carbs: Double?
    @State private var protein: Double?
    @State private var fat: Double?
    @State private var sugars: Double?
    @State private var fiber: Double?
    @State private var saturatedFat: Double?
    @State private var salt: Double?
    @State private var servingGrams: Double?
    @State private var servingName = ""
    @State private var micros: [Micro: Double] = [:]

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && kcal != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Alimento") {
                    TextField("Nome (es. Yogurt greco 0%)", text: $name)
                    TextField("Marca (facoltativa)", text: $brand)
                    if let barcode {
                        LabeledContent("Codice a barre", value: barcode)
                    }
                }
                Section {
                    numberField("Energia (kcal)", $kcal)
                    numberField("Carboidrati (g)", $carbs)
                    numberField("di cui zuccheri (g)", $sugars)
                    numberField("Proteine (g)", $protein)
                    numberField("Grassi (g)", $fat)
                    numberField("di cui saturi (g)", $saturatedFat)
                    numberField("Fibre (g)", $fiber)
                    numberField("Sale (g)", $salt)
                } header: {
                    Text("Valori per 100 g / 100 ml")
                } footer: {
                    Text("Copiali dalla tabella nutrizionale dell'etichetta.")
                }
                Section {
                    DisclosureGroup("Vitamine e minerali (facoltativi)") {
                        ForEach(Micro.allCases) { m in
                            numberField("\(m.title) (\(m.unit))", Binding(
                                get: { micros[m] },
                                set: { micros[m] = $0 }
                            ))
                        }
                    }
                } footer: {
                    Text("Per 100 g. Compila solo quelli indicati in etichetta.")
                }
                Section("Porzione (facoltativa)") {
                    numberField("Grammi per porzione", $servingGrams)
                    TextField("Nome porzione (es. 1 vasetto)", text: $servingName)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Crea alimento")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") { save() }
                        .disabled(!canSave)
                }
            }
        }
    }

    private func numberField(_ label: String, _ value: Binding<Double?>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("–", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
        }
    }

    private func save() {
        let per100 = Nutrients(kcal: kcal ?? 0, carbs: carbs ?? 0, protein: protein ?? 0, fat: fat ?? 0,
                               fiber: fiber, sugars: sugars, saturatedFat: saturatedFat, salt: salt,
                               micros: micros)
        let key = barcode.map { "off:\($0)" } ?? "custom:\(UUID().uuidString)"
        let food = Food(key: key,
                        name: name.trimmingCharacters(in: .whitespaces),
                        brand: brand.trimmingCharacters(in: .whitespaces),
                        barcode: barcode,
                        per100: per100,
                        servingGrams: servingGrams,
                        servingName: servingName.isEmpty ? nil : servingName)
        context.insert(food)
        try? context.save()
        onCreated(food)
        dismiss()
    }
}
