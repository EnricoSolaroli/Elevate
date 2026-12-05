import SwiftUI
import SwiftData

/// Nuova postazione: nome (obbligatorio), categoria (dall'attrezzo dell'esercizio), palestra, marca e nota.
struct NewStationSheet: View {
    let onSave: (Station) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    /// nil = nessuna categoria (attrezzo senza postazioni tipiche).
    @State private var category: StationCategory?
    @State private var name = ""
    @State private var gym = ""
    @State private var brand = ""
    @State private var note = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    init(category: StationCategory? = nil, onSave: @escaping (Station) -> Void) {
        _category = State(initialValue: category)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (es. Cavo 2)", text: $name)
                    TextField("Palestra", text: $gym)
                    TextField("Marca", text: $brand)
                    Picker("Tipo", selection: $category) {
                        Text("Nessuno").tag(StationCategory?.none)
                        ForEach(StationCategory.allCases) { Text($0.name).tag(StationCategory?.some($0)) }
                    }
                } footer: {
                    Text("Le sessioni si confrontano solo sulla stessa postazione: con cavi o macchine diverse lo stesso peso non vale la stessa fatica. Cavi, multipower, manubri e bilancieri si propongono in tutti gli esercizi dello stesso tipo; una macchina solo nel suo esercizio.")
                }
                Section("Nota") {
                    TextField("Es. carrucola doppia, regolazione 4", text: $note, axis: .vertical)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            // foglio alto (niente fittedFormSheet): quattro campi e la tastiera hanno bisogno di spazio
            .navigationTitle("Nuova postazione")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        let station = Station(name: trimmed)
                        station.gym = gym.trimmingCharacters(in: .whitespaces)
                        station.brand = brand.trimmingCharacters(in: .whitespaces)
                        station.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
                        station.categoryRaw = category?.rawValue ?? ""
                        context.insert(station)
                        // prima onSave, poi dismiss: chi apre il foglio prepara la domanda prima di onDismiss
                        onSave(station)
                        dismiss()
                    }
                    .disabled(trimmed.isEmpty)
                }
            }
        }
    }
}

/// Proposta di "Assegna alle sessioni passate" dopo la prima scelta di una postazione per un esercizio.
struct StationAssignOffer: Identifiable {
    let station: Station
    let past: [LoggedExercise]
    var id: UUID { station.id }
}
