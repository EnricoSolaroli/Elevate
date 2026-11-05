import SwiftUI

// MARK: - Riepilogo

/// Riepilogo a fine allenamento: confronto con la volta precedente.
struct WorkoutSummaryView: View {
    let session: WorkoutSession
    let previous: [ComparisonSeries: [LoggedSet]]
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Allenamento completato").font(.largeTitle.bold())
                    Text(session.title).foregroundStyle(Theme.textSecondary)
                }
                HStack {
                    stat(formatDuration(session.duration), "durata")
                    stat("\(session.doneSets.count)", "serie")
                    stat("\(Int(session.volume))", "kg di volume")
                }
                .card()

                Text("Vedi se migliori").sectionTitle()
                ForEach(session.sortedExercises) { exercise in
                    NavigationLink {
                        ExerciseProgressView(key: exercise.exerciseKey, name: exercise.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(exercise.name).font(.headline).foregroundStyle(.white)
                                Spacer()
                                comparison(for: exercise)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            if exercise.isSwapped {
                                Text("Al posto di \(exercise.originalName)").font(.caption).foregroundStyle(Theme.warning)
                            }
                            if let change = session.orderChange(for: exercise) {
                                Text("Fatto per \(change.actual)° invece che per \(change.planned)°").font(.caption).foregroundStyle(Theme.warning)
                            }
                            Text(exercise.sortedSets.map(\.label).joined(separator: "  ·  "))
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                            if let prev = previous[exercise.series] {
                                Text("Volta scorsa: " + prev.map(\.label).joined(separator: "  ·  "))
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary.opacity(0.8))
                            }
                        }
                        .card()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .padding(.bottom, 80)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onClose) {
                Text("Fine")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(FitnessColors.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .navigationTitle("Riepilogo")
        .navigationBarTitleDisplayMode(.inline)
        .renameSession(session)
    }

    @ViewBuilder private func comparison(for exercise: LoggedExercise) -> some View {
        let now = exercise.bestEstimated1RM
        let before = previous[exercise.series]?.compactMap(\.estimated1RM).max()
        if let now, let before {
            let diff = now - before
            if abs(diff) < 0.5 {
                Label("uguale", systemImage: "equal").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            } else {
                Label("\(diff > 0 ? "+" : "−")\(formatKg(abs(diff)))", systemImage: diff > 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(diff > 0 ? Theme.good : Theme.warning)
            }
        } else if now != nil {
            Text("prima volta").font(.caption.weight(.semibold)).foregroundStyle(Theme.neutral)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold()).fontDesign(.monospaced)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
