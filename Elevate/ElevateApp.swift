import SwiftUI
import SwiftData

@main
struct ElevateApp: App {
    private let container: ModelContainer

    init() {
        #if DEBUG
        if UITesting.isActive {
            container = UITesting.makeContainer()
            DesignAppearance.apply()
            return
        }
        #endif
        let container: ModelContainer
        do {
            container = try ModelContainer(for: Food.self, FoodEntry.self, Exercise.self, Program.self, ProgramDay.self,
                                           PlannedExercise.self, WorkoutSession.self, LoggedExercise.self, LoggedSet.self,
                                           CalorieDayType.self, DayLog.self, Station.self)
        } catch {
            fatalError("Impossibile aprire il database: \(error)")
        }
        self.container = container
        WatchSync.shared.activate(container: container)
        DesignAppearance.apply()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // unico punto in cui si sceglie la fonte vera dei dati (Salute, con Google se attivo)
                .environment(\.health, Self.health)
        }
        .modelContainer(container)
    }

    private static var health: any HealthDataSource {
        #if DEBUG
        if UITesting.isActive { return MockHealth() }
        #endif
        return LiveHealth.source
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.health) private var health
    @Environment(\.scenePhase) private var scenePhase
    @State private var authorized = false
    @State private var errorMessage: String?
    @State private var tab: AppTab = .home

    var body: some View {
        Group {
            if authorized {
                TabView(selection: $tab) {
                    HomeView()
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .tag(AppTab.home)
                    DiaryView()
                        .tabItem { Label("Nutrizione", systemImage: "fork.knife") }
                        .tag(AppTab.nutrition)
                    FitnessView()
                        .tabItem { Label("Allenamento", systemImage: "dumbbell.fill") }
                        .tag(AppTab.fitness)
                    BiologyView()
                        .tabItem { Label("Biologia", systemImage: "heart.text.square") }
                        .tag(AppTab.biology)
                }
                .environment(\.selectTab, { tab = $0 })
                .onOpenURL { url in
                    // aperture dai widget: elevate://nutrition, elevate://home
                    tab = url.host == "nutrition" ? .nutrition : .home
                }
            } else {
                OnboardingView(errorMessage: errorMessage) {
                    await requestAccess()
                }
            }
        }
        .overlay(alignment: .top) { SyncPill() }
        .preferredColorScheme(.dark)
        .tint(Theme.brand)
        .task { await requestAccess() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && authorized {
                Diary.syncPending(context: context, health: health)
                Task { await health.removeDuplicateWorkouts(days: 14) }
                Task { await ScoreHistory.shared.refresh() }
            }
        }
    }

    private func requestAccess() async {
        do {
            try await health.requestAuthorization()
            authorized = true
            Diary.syncPending(context: context, health: health)
            await health.removeDuplicateWorkouts(days: 60)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct OnboardingView: View {
    let errorMessage: String?
    let onRequest: () async -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.accent)
            Text("Elevate")
                .font(.largeTitle.bold())
            Text("Legge i dati da Salute (iPhone, Apple Watch e gli altri dispositivi che ci scrivono) e te li mostra in un posto solo. Niente server: i dati restano sul telefono.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(Theme.warning)
            }
            Button("Consenti accesso a Salute") {
                Task { await onRequest() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}


/// Pillola in alto mentre Elevate legge i dati da Salute e ricalcola i punteggi.
struct SyncPill: View {
    private var history: ScoreHistory { ScoreHistory.shared }
    @State private var showDone = false

    var body: some View {
        Group {
            if history.loading {
                pill(done: false)
            } else if showDone {
                pill(done: true)
            }
        }
        .animation(.spring(duration: 0.35), value: history.loading)
        .animation(.spring(duration: 0.35), value: showDone)
        .onChange(of: history.loading) { _, loading in
            guard !loading else { showDone = false; return }
            showDone = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                showDone = false
            }
        }
    }

    private func pill(done: Bool) -> some View {
        HStack(spacing: 8) {
            if done {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good)
            } else {
                ProgressView().controlSize(.small).tint(.white)
            }
            Text(done ? "Sincronizzazione completata" : "Sincronizzazione con Salute…")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(done ? Theme.good : .white)
        }
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(done ? Theme.good.opacity(0.18) : Theme.cardRaised, in: Capsule())
        .overlay(Capsule().stroke(Theme.border))
        .padding(.top, 4)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityLabel(done ? "Sincronizzazione completata" : "Sincronizzazione con Salute in corso")
    }
}

