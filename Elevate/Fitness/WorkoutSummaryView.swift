import SwiftUI
import SwiftData

// MARK: - Riepilogo

/// Riepilogo a fine allenamento: confronto con la volta precedente.
struct WorkoutSummaryView: View {
    let session: WorkoutSession
    let previous: [ComparisonSeries: [LoggedSet]]
    let onClose: () -> Void
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }) private var ended: [WorkoutSession]
    @Query private var stations: [Station]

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
                            if let station = stationName(exercise) {
                                Text(station).textCase(.uppercase).font(.numeric(11, weight: .regular)).foregroundStyle(Theme.blueLight)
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
        if exercise.excludeFromComparison {
            Text("non confrontato").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        } else {
            let trend = Progression.trend(now: exercise.bestEstimated1RM,
                                          before: previous[exercise.series]?.compactMap(\.estimated1RM).max(),
                                          history: Progression.estimated1RMHistory(of: exercise.series, in: ended))
            TrendLabel(trend: trend, onStation: !exercise.stationID.isEmpty)
        }
    }

    private func stationName(_ exercise: LoggedExercise) -> String? {
        stations.first { $0.id.uuidString == exercise.stationID }?.name
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.bold()).fontDesign(.monospaced)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Freccia del confronto con la volta prima (Progression.trend): su in blu chiaro, un calo isolato in grigio,
/// la regressione ripetuta in corallo.
struct TrendLabel: View {
    let trend: Progression.Trend?
    var onStation = false

    var body: some View {
        switch trend {
        case nil:
            EmptyView()
        case .first?:
            Text(onStation ? "prima volta qui" : "prima volta").font(.caption.weight(.semibold)).foregroundStyle(Theme.neutral)
        case .same?:
            Label("uguale", systemImage: "equal").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
        case .up(let d)?:
            arrow("+\(formatKg(d))", "arrow.up.right", Theme.good)
        case .dip(let d)?:
            arrow("−\(formatKg(d))", "arrow.down.right", Theme.textSecondary)
        case .regression(let d)?:
            arrow("−\(formatKg(d))", "arrow.down.right", Theme.coral)
                .accessibilityHint("Regressione: seconda sessione di fila sotto il tuo livello")
        }
    }

    private func arrow(_ text: String, _ icon: String, _ color: Color) -> some View {
        Label(text, systemImage: icon).font(.numeric(12, weight: .semibold)).foregroundStyle(color)
    }
}
