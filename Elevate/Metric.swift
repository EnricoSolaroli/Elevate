import SwiftUI
import HealthKit

/// Tutte le metriche numeriche lette da Salute, con unità, formattazione e colori.
enum Metric: String, CaseIterable, Identifiable {
    case steps, activeEnergy, distance
    case restingHR, hrv, heartRate
    case respiratoryRate, oxygen, wristTemp, bodyTemp
    case bodyMass, bodyFat, leanMass, vo2Max

    var id: String { rawValue }

    var identifier: HKQuantityTypeIdentifier {
        switch self {
        case .steps: return .stepCount
        case .activeEnergy: return .activeEnergyBurned
        case .distance: return .distanceWalkingRunning
        case .restingHR: return .restingHeartRate
        case .hrv: return .heartRateVariabilitySDNN
        case .heartRate: return .heartRate
        case .respiratoryRate: return .respiratoryRate
        case .oxygen: return .oxygenSaturation
        case .wristTemp: return .appleSleepingWristTemperature
        case .bodyTemp: return .bodyTemperature
        case .bodyMass: return .bodyMass
        case .bodyFat: return .bodyFatPercentage
        case .leanMass: return .leanBodyMass
        case .vo2Max: return .vo2Max
        }
    }

    var type: HKQuantityType { HKQuantityType(identifier) }

    var unit: HKUnit {
        switch self {
        case .steps: return HKUnit.count()
        case .activeEnergy: return HKUnit.kilocalorie()
        case .distance: return HKUnit.meterUnit(with: .kilo)
        case .restingHR, .heartRate, .respiratoryRate: return HKUnit.count().unitDivided(by: HKUnit.minute())
        case .hrv: return HKUnit.secondUnit(with: .milli)
        case .oxygen: return HKUnit.percent()
        case .wristTemp, .bodyTemp: return HKUnit.degreeCelsius()
        case .bodyMass, .leanMass: return HKUnit.gramUnit(with: .kilo)
        case .bodyFat: return HKUnit.percent()
        case .vo2Max: return HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: HKUnit.minute()))
        }
    }

    /// Unità scritta sull'asse dei grafici (come la mostrano i valori, es. SpO₂ in %).
    var axisUnit: String {
        switch self {
        case .steps: return "passi"
        case .activeEnergy: return "kcal"
        case .distance: return "km"
        case .restingHR, .heartRate: return "bpm"
        case .hrv: return "ms"
        case .respiratoryRate: return "atti/min"
        case .oxygen, .bodyFat: return "%"
        case .wristTemp, .bodyTemp: return "°C"
        case .bodyMass, .leanMass: return "kg"
        case .vo2Max: return "ml/kg/min"
        }
    }

    /// Le metriche cumulative si sommano nel giorno, le altre si mediano.
    var isCumulative: Bool {
        switch self {
        case .steps, .activeEnergy, .distance: return true
        default: return false
        }
    }

    /// Per la temperatura conta lo scostamento dalla tua media, non il valore assoluto.
    var showsDeviation: Bool { self == .wristTemp || self == .bodyTemp }

    var title: String {
        switch self {
        case .steps: return "Passi"
        case .activeEnergy: return "Calorie attive"
        case .distance: return "Distanza"
        case .restingHR: return "FC a riposo"
        case .hrv: return "HRV"
        case .heartRate: return "Frequenza cardiaca"
        case .respiratoryRate: return "Respirazione"
        case .oxygen: return "SpO₂"
        case .wristTemp: return "Temp. polso"
        case .bodyTemp: return "Temperatura"
        case .bodyMass: return "Peso"
        case .bodyFat: return "Grasso corporeo"
        case .leanMass: return "Massa magra"
        case .vo2Max: return "VO₂ max"
        }
    }

    var icon: String {
        switch self {
        case .steps: return "figure.walk"
        case .activeEnergy: return "flame"
        case .distance: return "map"
        case .restingHR: return "heart"
        case .hrv: return "waveform.path.ecg"
        case .heartRate: return "heart.fill"
        case .respiratoryRate: return "lungs"
        case .oxygen: return "drop"
        case .wristTemp, .bodyTemp: return "thermometer.medium"
        case .bodyMass: return "scalemass"
        case .bodyFat: return "percent"
        case .leanMass: return "figure.strengthtraining.traditional"
        case .vo2Max: return "lungs.fill"
        }
    }

    var color: Color {
        switch self {
        // famiglia del blu (design "Strumento blu"): attività in brand/bianco, cuore e recupero in blu
        // chiaro, respiro e temperatura in azzurro, corpo in bianco
        case .steps: return Theme.brand
        case .activeEnergy: return Theme.text
        case .distance: return Theme.azure
        case .restingHR, .heartRate: return Theme.blueLight
        case .hrv: return Theme.blueLight
        case .respiratoryRate: return Theme.azure
        case .oxygen: return Theme.blueLight
        case .wristTemp, .bodyTemp: return Theme.azure
        case .bodyMass, .bodyFat, .leanMass: return Theme.text
        case .vo2Max: return Theme.blueLight
        }
    }

    /// true = più alto è meglio, false = più basso è meglio, nil = neutro.
    var higherIsBetter: Bool? {
        switch self {
        case .steps, .activeEnergy, .distance, .hrv, .oxygen, .leanMass, .vo2Max: return true
        case .restingHR, .bodyFat: return false
        default: return nil
        }
    }

    /// Variazione sotto la quale consideriamo il dato "invariato".
    var negligible: Double {
        switch self {
        case .steps: return 300
        case .activeEnergy: return 30
        case .distance: return 0.3
        case .restingHR, .heartRate: return 1
        case .hrv: return 2
        case .respiratoryRate: return 0.3
        case .oxygen: return 0.005
        case .wristTemp, .bodyTemp: return 0.1
        case .bodyMass, .leanMass: return 0.3
        case .bodyFat: return 0.003
        case .vo2Max: return 0.5
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .steps: return Int(v.rounded()).formatted()
        case .activeEnergy: return "\(Int(v.rounded())) kcal"
        case .distance: return String(format: "%.1f km", v)
        case .restingHR, .heartRate: return "\(Int(v.rounded())) bpm"
        case .hrv: return "\(Int(v.rounded())) ms"
        case .respiratoryRate: return String(format: "%.1f/min", v)
        case .oxygen: return String(format: "%.1f%%", v * 100)
        case .wristTemp, .bodyTemp: return String(format: "%.2f °C", v)
        case .bodyMass, .leanMass: return String(format: "%.1f kg", v)
        case .bodyFat: return String(format: "%.1f%%", v * 100)
        case .vo2Max: return String(format: "%.1f", v)
        }
    }

    func formatDelta(_ d: Double) -> String {
        (d >= 0 ? "+" : "−") + format(abs(d))
    }

    /// Valore da disegnare nei grafici (la SpO₂ in percentuale).
    func plotted(_ v: Double) -> Double { (self == .oxygen || self == .bodyFat) ? v * 100 : v }
}

struct DailyValue: Identifiable, Hashable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct IntradayPoint: Identifiable {
    let date: Date
    let avg: Double
    let low: Double
    let high: Double
    var id: Date { date }
}

/// Passi di un giorno: totale unito (come Salute) e passi di ogni singola fonte.
struct StepBreakdown {
    var merged: Double = 0
    var bySource: [(name: String, steps: Double)] = []
}

/// Confronto dell'ultimo valore con la media dei giorni precedenti.
struct Baseline {
    let latest: DailyValue
    let mean: Double
    let sd: Double?

    init?(_ values: [DailyValue]) {
        guard let last = values.last else { return nil }
        let previous = values.dropLast().map(\.value)
        guard previous.count >= 3, let m = previous.mean else { return nil }
        latest = last
        mean = m
        sd = previous.stdDev
    }

    var delta: Double { latest.value - mean }

    var zScore: Double? {
        guard let sd, sd > 0 else { return nil }
        return delta / sd
    }
}

extension Array where Element == Double {
    var mean: Double? { isEmpty ? nil : reduce(0, +) / Double(count) }

    var stdDev: Double? {
        guard count > 1, let m = mean else { return nil }
        let variance = map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(count - 1)
        return variance.squareRoot()
    }
}

extension TimeInterval {
    /// 7h 05m
    var hoursMinutes: String {
        let minutes = Int((self / 60).rounded())
        return "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m"
    }
}
