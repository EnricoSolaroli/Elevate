import SwiftUI
import HealthKit

enum SleepStage: Int, CaseIterable, Identifiable {
    case awake, rem, core, deep, unspecified

    var id: Int { rawValue }

    init?(_ value: HKCategoryValueSleepAnalysis) {
        switch value {
        case .awake: self = .awake
        case .asleepREM: self = .rem
        case .asleepCore: self = .core
        case .asleepDeep: self = .deep
        case .asleepUnspecified: self = .unspecified
        case .inBed: return nil
        @unknown default: return nil
        }
    }

    var label: String {
        switch self {
        case .awake: return "Sveglio"
        case .rem: return "REM"
        case .core: return "Leggero"
        case .deep: return "Profondo"
        case .unspecified: return "Sonno"
        }
    }

    var color: Color {
        switch self {
        // dal sonno più profondo (blu scuro) alla veglia (bianco)
        case .awake: return Theme.text
        case .rem: return Theme.azure
        case .core: return Theme.blueLight
        case .deep: return Theme.brand
        case .unspecified: return Theme.tick
        }
    }

    var isAsleep: Bool { self != .awake }
    var isStaged: Bool { self == .rem || self == .core || self == .deep }
}

struct SleepSegment: Identifiable {
    let id = UUID()
    let start: Date
    let end: Date
    let stage: SleepStage
    var duration: TimeInterval { end.timeIntervalSince(start) }
}

struct StageTotal: Identifiable {
    let stage: SleepStage
    let duration: TimeInterval
    var fraction: Double = 0
    var id: Int { stage.rawValue }
}

/// Una notte di sonno, identificata dal giorno del risveglio.
struct SleepNight: Identifiable {
    let date: Date
    let segments: [SleepSegment]
    let source: String

    var id: Date { date }
    var start: Date { segments.map(\.start).min() ?? date }
    var end: Date { segments.map(\.end).max() ?? date }

    func total(_ stage: SleepStage) -> TimeInterval {
        segments.filter { $0.stage == stage }.reduce(0) { $0 + $1.duration }
    }

    var asleep: TimeInterval {
        segments.filter { $0.stage.isAsleep }.reduce(0) { $0 + $1.duration }
    }

    var hasStages: Bool { segments.contains { $0.stage.isStaged } }

    var stagesPresent: [SleepStage] {
        SleepStage.allCases.filter { total($0) > 0 }
    }

    var stageTotals: [StageTotal] {
        let all = SleepStage.allCases
            .map { StageTotal(stage: $0, duration: total($0)) }
            .filter { $0.duration > 0 }
        let sum = all.reduce(0) { $0 + $1.duration }
        return all.map { item in
            var t = item
            t.fraction = sum > 0 ? item.duration / sum : 0
            return t
        }
    }

    /// Minuti dalle 18:00 del giorno prima (per il grafico degli orari).
    func minutesFromEvening(_ d: Date) -> Double {
        let reference = date.addingTimeInterval(-6 * 3600)
        return d.timeIntervalSince(reference) / 60
    }
}

/// Converte "minuti dalle 18:00" in un orario leggibile.
func clockLabel(fromEveningMinutes m: Double) -> String {
    let total = (Int(m.rounded()) + 18 * 60) % (24 * 60)
    let positive = total < 0 ? total + 24 * 60 : total
    return String(format: "%02d:%02d", positive / 60, positive % 60)
}
