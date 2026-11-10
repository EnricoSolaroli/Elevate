import SwiftUI
import SwiftData

/// Nuova postazione: nome (obbligatorio), palestra, marca e nota.
struct NewStationSheet: View {
    let onSave: (Station) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var gym = ""
    @State private var brand = ""
    @State private var note = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nome (es. Cavo 2)", text: $name)
                    TextField("Palestra", text: $gym)
                    TextField("Marca", text: $brand)
                } footer: {
                    Text("Le sessioni si confrontano solo sulla stessa postazione: con cavi o macchine diverse lo stesso peso non vale la stessa fatica.")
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
