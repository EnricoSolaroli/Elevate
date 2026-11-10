#if DEBUG
import Foundation
import SwiftData

/// Modalità dei test di interfaccia (argomento di avvio `-uiTesting`, solo nelle build DEBUG):
/// database in memoria, Salute finta, niente Watch. Non apre mai il database dell'App Group.
enum UITesting {
    static let isActive = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    static func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container: ModelContainer
        do {
            container = try ModelContainer(for: Food.self, FoodEntry.self, Exercise.self, Program.self, ProgramDay.self,
                                           PlannedExercise.self, WorkoutSession.self, LoggedExercise.self, LoggedSet.self,
                                           CalorieDayType.self, DayLog.self, Station.self,
                                           configurations: config)
        } catch {
            fatalError("Impossibile creare il database in memoria: \(error)")
        }
        // controllo: nessuna configurazione su disco, e in ogni caso nessuna dentro il contenitore dell'App Group
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppSettings.appGroup)?.standardizedFileURL.path
        for c in container.configurations {
            precondition(c.isStoredInMemoryOnly, "-uiTesting: il database deve stare in memoria")
            if let group { precondition(!c.url.standardizedFileURL.path.hasPrefix(group), "-uiTesting: database nell'App Group (\(c.url.path))") }
        }
        return container
    }
}
#endif
