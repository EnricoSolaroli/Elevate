import SwiftUI
import SwiftData

@main
struct ElevateApp: App {
    private let container: ModelContainer

    init() {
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
                // unico punto in cui si sceglie l'implementazione vera dei dati di Salute
                .environment(\.health, HealthService.shared)
        }
        .modelContainer(container)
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
                // la barra di sistema è nascosta: al suo posto la barra "Strumento blu" (ElevateTabBar)
                TabView(selection: $tab) {
                    HomeView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.home)
                    DiaryView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.nutrition)
                    FitnessView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.fitness)
                    BiologyView()
                        .toolbar(.hidden, for: .tabBar)
                        .tag(AppTab.biology)
                }
                // spazio per la barra in fondo a ogni schermata; la barra resta ferma anche con la tastiera aperta
                .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: ElevateTabBar.height) }
                .overlay(alignment: .bottom) {
                    ElevateTabBar(selection: $tab).ignoresSafeArea(.keyboard)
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
            Text("Legge i dati da Salute (Fitbit tramite Google Health e Apple) e te li mostra in un posto solo. Niente server: i dati restano sul telefono.")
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


/// Barra in basso: pannello con angoli 14, 4 schede con le icone di sempre, scheda attiva su fondo brand.
struct ElevateTabBar: View {
    @Binding var selection: AppTab
    /// Spazio che la barra occupa in fondo alle schermate.
    static let height: CGFloat = 64

    private let tabs: [(AppTab, String, String)] = [
        (.home, "Home", "house.fill"),
        (.nutrition, "Nutrizione", "fork.knife"),
        (.fitness, "Allenamento", "dumbbell.fill"),
        (.biology, "Biologia", "heart.text.square"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.0) { tab, title, icon in
                let active = selection == tab
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: 16, weight: .semibold)).frame(height: 20)
                        Text(title).textCase(.uppercase).font(.numeric(9, weight: active ? .semibold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(active ? Color.white : Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(active ? Theme.brand : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}
