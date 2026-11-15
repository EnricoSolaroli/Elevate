import SwiftUI
import SwiftData
import HealthKit
import Charts

/// Tutti gli allenamenti di Salute (Watch, Fitbit/Google Health, Elevate…), toccabili.
struct WorkoutsListView: View {
    @Environment(\.health) private var health
    @State private var range: RangeOption = .month
    @State private var workouts: [HealthWorkout] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                RangePicker(selection: $range)
                if !workouts.isEmpty {
                    HStack {
                        stat("\(workouts.count)", "allenamenti")
                        stat(workouts.reduce(0) { $0 + $1.duration }.hoursMinutes, "tempo totale")
                        stat("\(Int(workouts.compactMap { $0.activeKcal }.reduce(0, +)).formatted())", "kcal attive")
                    }
                    .card()
                }
                Panel(title: "Allenamenti") {
                    if workouts.isEmpty {
                        EmptyState(text: loaded ? "Nessun allenamento nel periodo" : "Caricamento…")
                    } else {
                        ForEach(workouts, id: \.id) { workout in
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
                            if workout.id != workouts.last?.id { Divider() }
                        }
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Allenamenti")
        .refreshable { await load() }
        .task(id: range) { await load() }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.bold()).fontDesign(.monospaced)
            Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func load() async {
        workouts = ((try? await health.workouts(days: range.rawValue)) ?? []).filter { range.contains($0.startDate) }
        loaded = true
    }
}

/// Dettaglio di un allenamento: numeri, battito minuto per minuto, zone cardiache e serie (se registrato in Elevate).
struct WorkoutDetailView: View {
    @Environment(\.health) private var health
    let workout: HealthWorkout

    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]
    @Query private var library: [Exercise]
    @State private var heart: [IntradayPoint] = []
    @State private var loaded = false
    @AppStorage(AppSettings.maxHeartRate) private var customMaxHR: Double

    private var maxHR: Double {
        ScoreEngine.maxHeartRate(age: health.age(), custom: customMaxHR)
    }

    /// Da dove viene la frequenza massima, tra parentesi accanto al valore.
    private var maxHROrigin: String {
        if customMaxHR > 0 { return "impostata da te" }
        return health.age() == nil ? "età presunta \(ScoreEngine.assumedAge) anni" : "220 − età"
    }

    /// Sessione di Elevate che si sovrappone a questo allenamento.
    private var elevateSession: WorkoutSession? {
        sessions.first { s in
            let end = s.endedAt ?? s.startedAt
            let overlap = min(end, workout.endDate).timeIntervalSince(max(s.startedAt, workout.startDate))
            return overlap > 0.3 * min(end.timeIntervalSince(s.startedAt), workout.duration)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                statsGrid
                Panel(title: "Frequenza cardiaca", subtitle: "Media minuto per minuto · tocca il grafico per i valori") {
                    if heart.isEmpty {
                        EmptyState(text: loaded ? "Nessun battito registrato durante l'allenamento" : "Caricamento…")
                    } else {
                        IntradayChart(points: heart)
                    }
                }
                if !heart.isEmpty { zonesPanel }
                if let session = elevateSession { elevatePanel(session) }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(workout.activityType.italianName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            heart = (try? await health.heartRate(from: workout.startDate, to: workout.endDate, minutes: 1)) ?? []
            loaded = true
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: workout.activityType.symbol)
                .font(.title2)
                .foregroundStyle(Theme.blueLight)
                .frame(width: 52, height: 52)
                .panelBackground(radius: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.activityType.italianName).font(.title3.bold())
                Text(workout.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized)
                    .font(.subheadline)
                Text("\(workout.startDate.formatted(date: .omitted, time: .shortened)) – \(workout.endDate.formatted(date: .omitted, time: .shortened)) · \(workout.sourceName)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
        .card()
    }

    private var statsGrid: some View {
        let km = workout.distanceKm
        let avg: Double? = workout.averageBPM ?? heart.map(\.avg).mean
        let peak: Double? = workout.maxBPM ?? heart.map(\.high).max()
        var items: [(String, String, String)] = [
            ("Durata", workout.duration.hoursMinutes, "timer"),
            ("Calorie attive", workout.activeKcal.map { "\(Int($0)) kcal" } ?? "—", "flame.fill"),
            ("FC media", avg.map { "\(Int($0)) bpm" } ?? "—", "heart"),
            ("FC massima", peak.map { "\(Int($0)) bpm" } ?? "—", "heart.fill"),
        ]
        if let km, km > 0.05 {
            items.append(("Distanza", String(format: "%.2f km", km), "map"))
        }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(items.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 4) {
                    Label(items[i].0, systemImage: items[i].2)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(items[i].1).font(.title3.bold()).fontDesign(.monospaced)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14)
            }
        }
    }

    // MARK: Zone

    private struct Zone: Identifiable {
        let id: Int
        let name: String
        let range: String
        let minutes: Int
        let color: Color
    }

    private var zones: [Zone] {
        let bounds: [(Double, Double, String, Color)] = [
            (0.0, 0.6, "Zona 1 · Leggera", Theme.textSecondary),
            (0.6, 0.7, "Zona 2 · Base", Theme.brand),
            (0.7, 0.8, "Zona 3 · Aerobica", Theme.blueLight),
            (0.8, 0.9, "Zona 4 · Soglia", Theme.azure),
            (0.9, 9.0, "Zona 5 · Massimale", Theme.text),
        ]
        return bounds.enumerated().map { (i, b) -> Zone in
            let count = heart.filter { $0.avg / maxHR >= b.0 && $0.avg / maxHR < b.1 }.count
            let low = Int(b.0 * maxHR), high = Int(b.1 * maxHR)
            let text = i == 0 ? "< \(high) bpm" : (i == 4 ? "≥ \(low) bpm" : "\(low)–\(high) bpm")
            return Zone(id: i, name: b.2, range: text, minutes: count, color: b.3)
        }
    }

    private var zonesPanel: some View {
        let list = zones
        let top = max(list.map(\.minutes).max() ?? 1, 1)
        return Panel(title: "Zone cardiache", subtitle: "Minuti in ogni zona · FC massima \(Int(maxHR)) bpm (\(maxHROrigin))") {
            ForEach(list) { z in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(z.name).font(.subheadline)
                        Text(z.range).font(.caption).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("\(z.minutes) min").font(.subheadline.weight(.semibold)).fontDesign(.monospaced)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Theme.border)
                            Rectangle().fill(z.color).frame(width: geo.size.width * CGFloat(z.minutes) / CGFloat(top))
                        }
                    }
                    .frame(height: 8)
                }
            }
        }
    }

    private func elevatePanel(_ session: WorkoutSession) -> some View {
        let range = RangeOption.custom(from: session.startedAt, to: session.startedAt)
        let sets = MuscleRecoveryEngine.sets(sessions: [session], library: library, in: range)
        let totalSets = max(sets.values.reduce(0, +), 1)
        let load = session.doneSets.reduce(0.0) { $0 + 4 * $1.fatigueWeight }
        return Panel(title: "Registrato in Elevate", subtitle: session.title) {
            HStack {
                Text("\(session.doneSets.count) serie · \(Int(session.volume)) kg di volume · carico muscolare +\(Int(load.rounded()))")
                    .font(.subheadline)
                Spacer()
            }
            if !sets.isEmpty {
                Text("Distribuzione del carico muscolare").font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary).padding(.top, 4)
                ForEach(BodyPart.allCases.filter { (sets[$0] ?? 0) > 0 }.sorted { (sets[$0] ?? 0) > (sets[$1] ?? 0) }) { part in
                    HStack {
                        Image(systemName: part.icon).font(.caption).foregroundStyle(Theme.textSecondary).frame(width: 18)
                        Text(part.rawValue).font(.caption)
                        Spacer()
                        ProgressBar(fraction: (sets[part] ?? 0) / totalSets, color: Theme.good).frame(width: 80)
                        Text("\(Int(((sets[part] ?? 0) / totalSets * 100).rounded()))%").font(.caption).fontDesign(.monospaced).frame(width: 36, alignment: .trailing)
                    }
                }
            }
            ForEach(session.sortedExercises.prefix(8)) { ex in
                HStack {
                    Text(ex.name).font(.caption)
                    Spacer()
                    Text("\(ex.sets.filter(\.done).count) serie").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            NavigationLink {
                SessionDetailView(session: session)
            } label: {
                Label("Vedi tutte le serie", systemImage: "list.bullet")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .panelBackground(radius: 10)
            }
            .buttonStyle(.plain)
        }
    }
}
