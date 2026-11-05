import SwiftUI

/// Tutti i dettagli: sonno, cuore, attività, recupero.
struct BiologyView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    link("Sonno", "Fasi, durata, orari e regolarità", "bed.double.fill", Theme.sleep) { SleepView() }
                    link("Cuore", "Frequenza nel giorno, a riposo e HRV", "heart.fill", Theme.blueLight) { HeartView() }
                    link("Attività", "Passi, calorie, distanza, allenamenti", "figure.walk", Theme.strain) { ActivityView() }
                    link("Recupero", "Temperatura, respirazione, SpO₂", "waveform.path.ecg", Theme.recovery) { RecoveryView() }
                    link("Allenamenti", "Ogni allenamento: battito, zone, calorie, serie", "figure.strengthtraining.traditional", Theme.brand) { WorkoutsListView() }
                    link("Bilancio energetico", "Calorie assunte contro calorie bruciate", "flame.fill", Theme.text) { EnergyBalanceView() }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Biologia")
        }
    }

    private func link<Destination: View>(_ title: String, _ subtitle: String, _ icon: String, _ color: Color,
                                         @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(.white)
                    Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }
}
