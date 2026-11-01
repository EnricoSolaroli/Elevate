import SwiftUI
import HealthKit

struct ActivityView: View {
    @Environment(\.health) private var health
    @AppStorage(AppSettings.stepGoal) private var stepGoal: Double
    @State private var range: RangeOption = .month
    @State private var steps: [DailyValue] = []
    @State private var energy: [DailyValue] = []
    @State private var distance: [DailyValue] = []
    @State private var workouts: [HKWorkout] = []

    var body: some View {
            ScrollView {
                VStack(spacing: 12) {
                    RangePicker(selection: $range)

                    Panel(title: "Passi", subtitle: goalSummary) {
                        if steps.isEmpty { EmptyState() } else {
                            TrendChart(metric: .steps, values: steps, goal: stepGoal)
                            StatsRow(metric: .steps, values: steps)
                        }
                        Stepper("Obiettivo: \(Int(stepGoal).formatted())", value: $stepGoal, in: 2000...30000, step: 500)
                            .font(.footnote)
                    }

                    Panel(title: "Calorie attive") {
                        if energy.isEmpty { EmptyState() } else {
                            TrendChart(metric: .activeEnergy, values: energy, height: 160)
                            StatsRow(metric: .activeEnergy, values: energy)
                        }
                    }

                    Panel(title: "Distanza a piedi e di corsa") {
                        if distance.isEmpty { EmptyState() } else {
                            TrendChart(metric: .distance, values: distance, height: 160)
                            StatsRow(metric: .distance, values: distance)
                        }
                    }

                    Panel(title: "Allenamenti", subtitle: workouts.isEmpty ? nil : "\(workouts.count) nel periodo") {
                        if workouts.isEmpty {
                            EmptyState(text: "Nessun allenamento nel periodo")
                        } else {
                            ForEach(workouts, id: \.uuid) { workout in
                                NavigationLink {
                                    WorkoutDetailView(workout: workout)
                                } label: {
                                    HStack {
                                        WorkoutRow(workout: workout)
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                if workout.uuid != workouts.last?.uuid { Divider() }
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Attività")
            .refreshable { await load() }
            .task(id: range) { await load() }
    }

    private var goalSummary: String? {
        guard !steps.isEmpty else { return nil }
        let hit = steps.filter { $0.value >= stepGoal }.count
        return "Obiettivo raggiunto \(hit) giorni su \(steps.count)"
    }

    private func load() async {
        let s = health
        let days = range.rawValue
        async let st = s.daily(.steps, days: days)
        async let e = s.daily(.activeEnergy, days: days)
        async let d = s.daily(.distance, days: days)
        async let w = s.workouts(days: days)
        steps = ((try? await st) ?? []).filter { range.contains($0.date) }
        energy = ((try? await e) ?? []).filter { range.contains($0.date) }
        distance = ((try? await d) ?? []).filter { range.contains($0.date) }
        workouts = ((try? await w) ?? []).filter { range.contains($0.startDate) }
    }
}

struct WorkoutRow: View {
    let workout: HKWorkout

    var body: some View {
        let type = workout.workoutActivityType
        let kcal = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
        let bpm = workout.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        let km = workout.totalDistance?.doubleValue(for: .meterUnit(with: .kilo))

        HStack(spacing: 12) {
            Image(systemName: type.symbol)
                .font(.title3)
                .foregroundStyle(.green)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(type.italianName).font(.subheadline.weight(.semibold))
                Text(workout.startDate.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(workout.duration.hoursMinutes)
                    .font(.subheadline.monospacedDigit())
                Text([
                    km.flatMap { $0 > 0.05 ? String(format: "%.1f km", $0) : nil },
                    kcal.map { "\(Int($0)) kcal" },
                    bpm.map { "\(Int($0)) bpm" }
                ].compactMap { $0 }.joined(separator: " · "))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }
}

#if DEBUG
#Preview("Con dati") {
    NavigationStack { ActivityView() }
        .environment(\.health, MockHealth())
        .preferredColorScheme(.dark)
}

#Preview("Senza dati") {
    NavigationStack { ActivityView() }
        .environment(\.health, MockHealth(.empty))
        .preferredColorScheme(.dark)
}
#endif
