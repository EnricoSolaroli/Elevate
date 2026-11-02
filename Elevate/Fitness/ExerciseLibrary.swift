import Foundation
import SwiftData

/// Libreria di partenza: esercizi comuni in palestra, nomi in italiano.
enum ExerciseLibrary {
    struct Seed {
        let name: String
        let variant: String
        let muscle: Muscle
        let secondary: [Muscle]
        let equipment: Equipment
        let unilateral: Bool
    }

    private static func s(_ name: String, _ variant: String, _ muscle: Muscle, _ secondary: [Muscle] = [],
                          _ equipment: Equipment, uni: Bool = false) -> Seed {
        Seed(name: name, variant: variant, muscle: muscle, secondary: secondary, equipment: equipment, unilateral: uni)
    }

    static let seeds: [Seed] = [
        // Petto
        s("Panca piana", "bilanciere", .chest, [.triceps, .frontDelt], .barbell),
        s("Panca piana", "manubri", .chest, [.triceps, .frontDelt], .dumbbell),
        s("Panca piana", "multipower", .chest, [.triceps, .frontDelt], .smith),
        s("Panca inclinata 30°", "bilanciere", .chest, [.frontDelt, .triceps], .barbell),
        s("Panca inclinata 30°", "manubri", .chest, [.frontDelt, .triceps], .dumbbell),
        s("Panca inclinata 30°", "multipower", .chest, [.frontDelt, .triceps], .smith),
        s("Panca inclinata 45°", "manubri", .chest, [.frontDelt, .triceps], .dumbbell),
        s("Panca declinata", "bilanciere", .chest, [.triceps], .barbell),
        s("Chest press", "macchina", .chest, [.triceps, .frontDelt], .machine),
        s("Chest press", "convergente", .chest, [.triceps, .frontDelt], .plateLoaded),
        s("Croci", "manubri panca piana", .chest, [.frontDelt], .dumbbell),
        s("Croci inclinate", "manubri", .chest, [.frontDelt], .dumbbell),
        s("Croci ai cavi", "cavo alto", .chest, [.frontDelt], .cable),
        s("Croci ai cavi", "cavo basso", .chest, [.frontDelt], .cable),
        s("Pectoral machine", "", .chest, [], .machine),
        s("Piegamenti", "", .chest, [.triceps, .frontDelt, .core], .bodyweight),
        s("Piegamenti", "inclinati", .chest, [.triceps], .bodyweight),
        s("Piegamenti", "declinati", .chest, [.frontDelt, .triceps], .bodyweight),
        s("Dip per il petto", "", .chest, [.triceps, .frontDelt], .dipBars),
        s("Pullover", "manubrio", .chest, [.lats], .dumbbell),

        // Schiena
        s("Trazioni", "presa prona", .lats, [.biceps], .pullupBar),
        s("Trazioni", "presa supina", .lats, [.biceps], .pullupBar),
        s("Trazioni", "presa neutra", .lats, [.biceps], .pullupBar),
        s("Trazioni", "assistite", .lats, [.biceps], .machine),
        s("Trazioni", "zavorrate", .lats, [.biceps], .pullupBar),
        s("Lat machine", "presa larga", .lats, [.biceps], .cable),
        s("Lat machine", "presa stretta", .lats, [.biceps], .cable),
        s("Lat machine", "presa inversa", .lats, [.biceps], .cable),
        s("Lat machine", "unilaterale", .lats, [.biceps], .cable, uni: true),
        s("Pulley", "presa stretta", .lats, [.biceps, .rearDelt], .cable),
        s("Pulley", "presa larga", .lats, [.rearDelt, .biceps], .cable),
        s("Rematore", "bilanciere", .lats, [.biceps, .rearDelt], .barbell),
        s("Rematore", "manubrio", .lats, [.biceps, .rearDelt], .dumbbell, uni: true),
        s("Rematore", "T-bar", .lats, [.biceps, .rearDelt], .plateLoaded),
        s("Rematore", "macchina", .lats, [.biceps, .rearDelt], .machine),
        s("Rematore", "panca inclinata manubri", .lats, [.rearDelt, .biceps], .dumbbell),
        s("Rematore australiano", "", .lats, [.biceps], .bodyweight),
        s("Pullover", "cavo", .lats, [], .cable),
        s("Stacco da terra", "bilanciere", .lowerBack, [.hamstrings, .glutes, .traps, .forearms], .barbell),
        s("Stacco da terra", "trap bar", .lats, [.quads, .glutes], .trapBar),
        s("Iperestensioni", "45°", .glutes, [.hamstrings, .lowerBack], .bodyweight),
        s("Iperestensioni", "zavorrate", .glutes, [.hamstrings, .lowerBack], .plate),
        s("Iperestensioni", "lombari", .lowerBack, [.glutes, .hamstrings], .bodyweight),
        s("Lower back", "macchina", .lowerBack, [.glutes], .machine),

        // Trapezi
        s("Scrollate", "bilanciere", .traps, [.forearms], .barbell),
        s("Scrollate", "bilanciere dietro", .traps, [.forearms], .barbell),
        s("Scrollate", "manubri", .traps, [.forearms], .dumbbell),
        s("Scrollate", "multipower", .traps, [.forearms], .smith),
        s("Scrollate", "macchina", .traps, [.forearms], .machine),
        s("Scrollate", "carico a dischi", .traps, [.forearms], .plateLoaded),
        s("Scrollate", "cavo", .traps, [.forearms], .cable),
        s("Scrollate", "trap bar", .traps, [.forearms], .trapBar),
        s("Scrollate", "kettlebell", .traps, [.forearms], .kettlebell),
        s("Scrollate", "panca inclinata manubri", .traps, [], .dumbbell),

        // Spalle
        s("Lento avanti", "bilanciere", .frontDelt, [.triceps, .sideDelt], .barbell),
        s("Lento avanti", "manubri", .frontDelt, [.triceps, .sideDelt], .dumbbell),
        s("Lento avanti", "multipower", .frontDelt, [.triceps], .smith),
        s("Military press", "in piedi", .frontDelt, [.triceps, .core], .barbell),
        s("Shoulder press", "macchina", .frontDelt, [.triceps, .sideDelt], .machine),
        s("Arnold press", "", .frontDelt, [.sideDelt, .triceps], .dumbbell),
        s("Alzate laterali", "manubri", .sideDelt, [], .dumbbell),
        s("Alzate laterali", "cavo", .sideDelt, [], .cable, uni: true),
        s("Alzate laterali", "macchina", .sideDelt, [], .machine),
        s("Alzate frontali", "manubri", .frontDelt, [], .dumbbell),
        s("Alzate frontali", "disco", .frontDelt, [], .plate),
        s("Alzate frontali", "cavo", .frontDelt, [], .cable),
        s("Alzate posteriori", "manubri", .rearDelt, [.lats], .dumbbell),
        s("Croci inverse", "macchina", .rearDelt, [.lats], .machine),
        s("Croci inverse", "cavi", .rearDelt, [.lats], .cable),
        s("Face pull", "cavo", .rearDelt, [.traps], .cable),
        s("Face pull", "elastico", .rearDelt, [.lats], .band),
        s("Tirate al mento", "bilanciere", .sideDelt, [.traps], .barbell),
        s("Tirate al mento", "cavo", .sideDelt, [.traps], .cable),

        // Bicipiti
        s("Curl", "bilanciere", .biceps, [.forearms], .barbell),
        s("Curl", "bilanciere EZ", .biceps, [.forearms], .ezBar),
        s("Curl", "manubri", .biceps, [.forearms], .dumbbell),
        s("Curl a martello", "manubri", .biceps, [.forearms], .dumbbell),
        s("Curl a martello", "corda al cavo", .biceps, [.forearms], .cable),
        s("Curl concentrato", "", .biceps, [], .dumbbell, uni: true),
        s("Curl", "panca inclinata", .biceps, [], .dumbbell),
        s("Curl", "cavo", .biceps, [], .cable),
        s("Curl alla panca Scott", "bilanciere EZ", .biceps, [], .ezBar),
        s("Curl alla panca Scott", "macchina", .biceps, [], .machine),
        s("Curl inverso", "bilanciere EZ", .forearms, [.biceps], .ezBar),
        s("Curl dei polsi", "bilanciere", .forearms, [], .barbell),

        // Tricipiti
        s("French press", "bilanciere EZ", .triceps, [], .ezBar),
        s("French press", "manubri", .triceps, [], .dumbbell),
        s("Push down", "corda", .triceps, [], .cable),
        s("Push down", "barra", .triceps, [], .cable),
        s("Estensioni sopra la testa", "manubrio", .triceps, [], .dumbbell),
        s("Estensioni sopra la testa", "cavo", .triceps, [], .cable),
        s("Kickback", "manubrio", .triceps, [], .dumbbell, uni: true),
        s("Dip", "parallele", .triceps, [.chest, .frontDelt], .dipBars),
        s("Dip", "tra panche", .triceps, [.chest], .bodyweight),
        s("Dip", "macchina", .triceps, [.chest], .machine),
        s("Panca presa stretta", "bilanciere", .triceps, [.chest], .barbell),

        // Gambe
        s("Squat", "bilanciere", .quads, [.glutes, .adductors, .core], .barbell),
        s("Front squat", "bilanciere", .quads, [.glutes, .core], .barbell),
        s("Squat", "multipower", .quads, [.glutes], .smith),
        s("Goblet squat", "manubrio", .quads, [.glutes], .dumbbell),
        s("Goblet squat", "kettlebell", .quads, [.glutes], .kettlebell),
        s("Hack squat", "", .quads, [.glutes], .machine),
        s("Pendulum squat", "", .quads, [.glutes], .machine),
        s("Leg press", "45°", .quads, [.glutes], .plateLoaded),
        s("Leg press", "orizzontale", .quads, [.glutes], .machine),
        s("Leg press", "piedi alti e larghi", .glutes, [.hamstrings, .adductors], .plateLoaded),
        s("Affondi", "manubri", .quads, [.glutes], .dumbbell, uni: true),
        s("Affondi", "bilanciere", .quads, [.glutes], .barbell, uni: true),
        s("Affondi camminati", "manubri", .quads, [.glutes], .dumbbell, uni: true),
        s("Affondi indietro", "manubri", .glutes, [.quads], .dumbbell, uni: true),
        s("Bulgarian split squat", "manubri", .quads, [.glutes], .dumbbell, uni: true),
        s("Step-up", "manubri", .quads, [.glutes], .dumbbell, uni: true),
        s("Leg extension", "", .quads, [], .machine),
        s("Leg curl", "sdraiato", .hamstrings, [], .machine),
        s("Leg curl", "seduto", .hamstrings, [], .machine),
        s("Leg curl", "in piedi", .hamstrings, [], .machine, uni: true),
        s("Stacco rumeno", "bilanciere", .hamstrings, [.glutes, .lowerBack], .barbell),
        s("Stacco rumeno", "manubri", .hamstrings, [.glutes, .lowerBack], .dumbbell),
        s("Stacco a gambe tese", "bilanciere", .hamstrings, [.glutes, .lowerBack], .barbell),
        s("Good morning", "bilanciere", .hamstrings, [.lowerBack, .glutes], .barbell),
        s("Nordic curl", "", .hamstrings, [], .bodyweight),
        s("Hip thrust", "bilanciere", .glutes, [.hamstrings], .barbell),
        s("Hip thrust", "macchina", .glutes, [.hamstrings], .machine),
        s("Glute bridge", "", .glutes, [.hamstrings], .bodyweight),
        s("Slanci", "cavo", .glutes, [.hamstrings], .cable, uni: true),
        s("Abductor machine", "", .glutes, [], .machine),
        s("Adductor machine", "", .adductors, [], .machine),
        s("Calf raise", "in piedi", .calves, [], .machine),
        s("Calf raise", "seduto", .calves, [], .machine),
        s("Calf raise", "leg press", .calves, [], .plateLoaded),
        s("Calf raise", "multipower", .calves, [], .smith),

        // Core
        s("Crunch", "", .core, [], .bodyweight),
        s("Crunch", "cavo", .core, [], .cable),
        s("Crunch", "macchina", .core, [], .machine),
        s("Plank", "", .core, [], .bodyweight),
        s("Plank laterale", "", .core, [], .bodyweight, uni: true),
        s("Russian twist", "", .core, [], .bodyweight),
        s("Leg raise", "alla sbarra", .core, [], .pullupBar),
        s("Leg raise", "a terra", .core, [], .bodyweight),
        s("Ginocchia al petto", "parallele", .core, [], .dipBars),
        s("Ab wheel", "", .core, [.lowerBack], .bodyweight),
        s("Pallof press", "cavo", .core, [], .cable, uni: true),
        s("Dead bug", "", .core, [], .bodyweight),
        s("Bird dog", "", .core, [.lowerBack], .bodyweight),
        s("Hollow hold", "", .core, [], .bodyweight),
        s("Mountain climber", "", .core, [.frontDelt, .quads], .bodyweight),

        // Altri esercizi comuni
        s("Panca declinata", "manubri", .chest, [.triceps], .dumbbell),
        s("Chest press", "inclinata macchina", .chest, [.frontDelt, .triceps], .machine),
        s("Chest press", "unilaterale", .chest, [.triceps], .machine, uni: true),
        s("Croci ai cavi", "cavo medio", .chest, [.frontDelt], .cable),
        s("Croci ai cavi", "panca inclinata", .chest, [.frontDelt], .cable),
        s("Croci ai cavi", "unilaterale", .chest, [], .cable, uni: true),
        s("Svend press", "disco", .chest, [.frontDelt], .plate),
        s("Piegamenti", "zavorrati", .chest, [.triceps, .frontDelt], .bodyweight),
        s("Lat machine", "presa neutra", .lats, [.biceps], .cable),
        s("Lat machine", "triangolo", .lats, [.biceps], .cable),
        s("Lat machine", "macchina convergente", .lats, [.biceps], .machine),
        s("Pulldown a braccia tese", "cavo", .lats, [], .cable),
        s("Pulldown a braccia tese", "corda", .lats, [], .cable),
        s("Pulley", "unilaterale", .lats, [.biceps], .cable, uni: true),
        s("Rematore", "Pendlay", .lats, [.biceps, .rearDelt, .lowerBack], .barbell),
        s("Rematore", "seal row", .lats, [.rearDelt, .biceps], .barbell),
        s("Rematore", "landmine", .lats, [.biceps], .barbell),
        s("Rematore", "multipower", .lats, [.biceps, .rearDelt], .smith),
        s("Rematore", "cavo unilaterale", .lats, [.biceps], .cable, uni: true),
        s("Rematore", "macchina unilaterale", .lats, [.biceps], .machine, uni: true),
        s("Low row", "macchina", .lats, [.biceps, .rearDelt], .machine),
        s("Low row", "carico a dischi", .lats, [.biceps, .rearDelt], .plateLoaded),
        s("High row", "carico a dischi", .lats, [.rearDelt, .biceps], .plateLoaded),
        s("Pullover", "macchina", .lats, [], .machine),
        s("Trazioni", "presa larga", .lats, [.biceps], .pullupBar),
        s("Stacco da terra", "sumo", .lowerBack, [.glutes, .adductors, .quads, .traps], .barbell),
        s("Rack pull", "bilanciere", .lowerBack, [.traps, .glutes], .barbell),
        s("Lento dietro", "bilanciere", .frontDelt, [.sideDelt, .triceps], .barbell),
        s("Shoulder press", "carico a dischi", .frontDelt, [.triceps, .sideDelt], .plateLoaded),
        s("Shoulder press", "manubri seduto", .frontDelt, [.triceps, .sideDelt], .dumbbell),
        s("Landmine press", "", .frontDelt, [.chest, .triceps], .barbell, uni: true),
        s("Alzate laterali", "seduto manubri", .sideDelt, [], .dumbbell),
        s("Alzate laterali", "panca inclinata", .sideDelt, [], .dumbbell, uni: true),
        s("Y-raise", "cavo", .sideDelt, [.traps], .cable),
        s("Alzate posteriori", "cavo", .rearDelt, [], .cable, uni: true),
        s("Alzate posteriori", "panca inclinata", .rearDelt, [.traps], .dumbbell),
        s("Curl", "bayesian cavo", .biceps, [], .cable, uni: true),
        s("Curl", "spider", .biceps, [], .ezBar),
        s("Curl", "drag", .biceps, [], .barbell),
        s("Curl", "macchina", .biceps, [], .machine),
        s("Curl", "barra al cavo", .biceps, [.forearms], .cable),
        s("Curl", "elastico", .biceps, [], .band),
        s("Curl Zottman", "manubri", .biceps, [.forearms], .dumbbell),
        s("Curl a martello", "panca inclinata", .biceps, [.forearms], .dumbbell),
        s("Push down", "unilaterale", .triceps, [], .cable, uni: true),
        s("Push down", "barra a V", .triceps, [], .cable),
        s("French press", "cavo", .triceps, [], .cable),
        s("French press", "manubri panca", .triceps, [], .dumbbell),
        s("Estensioni sopra la testa", "corda", .triceps, [], .cable),
        s("Estensioni tricipiti", "macchina", .triceps, [], .machine),
        s("JM press", "bilanciere", .triceps, [.chest], .barbell),
        s("Dip", "zavorrati", .triceps, [.chest, .frontDelt], .dipBars),
        s("Curl dei polsi", "inverso", .forearms, [], .barbell),
        s("Wrist roller", "", .forearms, [], .plate),
        s("Dead hang", "sbarra", .forearms, [.lats], .pullupBar),
        s("Belt squat", "", .quads, [.glutes], .plateLoaded),
        s("Sissy squat", "", .quads, [], .bodyweight),
        s("Bulgarian split squat", "multipower", .quads, [.glutes], .smith, uni: true),
        s("Affondi", "multipower", .quads, [.glutes], .smith, uni: true),
        s("Leg press", "unilaterale", .quads, [.glutes], .plateLoaded, uni: true),
        s("Leg press", "verticale", .quads, [.glutes], .plateLoaded),
        s("Hack squat", "inverso", .glutes, [.hamstrings, .quads], .machine),
        s("Leg extension", "unilaterale", .quads, [], .machine, uni: true),
        s("Leg curl", "seduto unilaterale", .hamstrings, [], .machine, uni: true),
        s("Stacco rumeno", "manubrio unilaterale", .hamstrings, [.glutes], .dumbbell, uni: true),
        s("Hip thrust", "multipower", .glutes, [.hamstrings], .smith),
        s("Glute kickback", "macchina", .glutes, [.hamstrings], .machine, uni: true),
        s("Abduzioni", "cavo", .glutes, [], .cable, uni: true),
        s("Pistol squat", "", .quads, [.glutes], .bodyweight, uni: true),
        s("Calf raise", "manubrio unilaterale", .calves, [], .dumbbell, uni: true),
        s("Calf raise", "hack squat", .calves, [], .machine),
        s("Tibialis raise", "", .calves, [], .bodyweight),
        s("Crunch inverso", "", .core, [], .bodyweight),
        s("Woodchopper", "cavo", .core, [], .cable, uni: true),
        s("Rotary torso", "macchina", .core, [], .machine),
        s("Side bend", "manubrio", .core, [], .dumbbell, uni: true),
        s("Ginocchia al petto", "alla sbarra", .core, [], .pullupBar),

        // Esercizi composti ("Corpo intero" solo dove non c'è un muscolo principale)
        s("Kettlebell swing", "", .glutes, [.hamstrings, .lowerBack, .core], .kettlebell),
        s("Thruster", "manubri", .quads, [.frontDelt, .glutes, .triceps], .dumbbell),
        s("Girata al petto", "bilanciere", .glutes, [.hamstrings, .lowerBack, .traps], .barbell),
        s("Farmer walk", "manubri", .forearms, [.traps, .core], .dumbbell),
        s("Burpees", "", .fullBody, [.chest, .quads], .bodyweight),
        s("Muscle-up", "sbarra", .lats, [.triceps, .biceps, .chest], .pullupBar),
    ]

    static func key(name: String, variant: String) -> String {
        let raw = variant.isEmpty ? name : "\(name) \(variant)"
        let folded = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "it_IT"))
        let slug = folded.map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
        return "lib:" + slug.split(separator: "-").joined(separator: "-")
    }

    /// Aggiunge alla libreria gli esercizi che mancano e aggiorna muscoli/attrezzi di quelli di base
    /// (gli esercizi creati da te non vengono toccati).
    @MainActor
    static func seedIfNeeded(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var byKey: [String: Exercise] = [:]
        for e in all { byKey[e.key] = e }
        var changed = false

        func apply(key k: String, name: String, variant: String, muscle: Muscle, secondary: [Muscle],
                   equipment: Equipment, unilateral: Bool, brand: String) {
            if let existing = byKey[k] {
                guard !existing.isCustom else { return }
                let sec = secondary.map(\.rawValue)
                if !existing.musclesEditedByUser {
                    if existing.muscleRaw != muscle.rawValue { existing.muscleRaw = muscle.rawValue; changed = true }
                    if existing.secondaryRaw != sec { existing.secondaryRaw = sec; changed = true }
                }
                if existing.equipmentRaw != equipment.rawValue { existing.equipmentRaw = equipment.rawValue; changed = true }
                if existing.brand != brand { existing.brand = brand; changed = true }
                return
            }
            let e = Exercise(key: k, name: name, variant: variant, muscle: muscle, secondary: secondary,
                             equipment: equipment, unilateral: unilateral, isCustom: false)
            e.brand = brand
            context.insert(e)
            byKey[k] = e
            changed = true
        }

        for seed in seeds {
            apply(key: key(name: seed.name, variant: seed.variant), name: seed.name, variant: seed.variant,
                  muscle: seed.muscle, secondary: seed.secondary, equipment: seed.equipment,
                  unilateral: seed.unilateral, brand: "")
        }
        for m in MachineCatalog.all {
            let variant = m.line.isEmpty ? m.brand : "\(m.brand) \(m.line)"
            apply(key: key(name: m.name, variant: variant), name: m.name, variant: variant,
                  muscle: m.muscle, secondary: m.secondary, equipment: m.equipment,
                  unilateral: m.unilateral, brand: m.brand)
        }
        // vecchio valore "Schiena" negli esercizi creati da te
        for e in all where e.isCustom && e.muscleRaw == "Schiena" {
            e.muscleRaw = Muscle.lats.rawValue
            changed = true
        }
        if changed { try? context.save() }
    }
}

/// Macchinari delle marche più diffuse (Technogym, Panatta, Hammer Strength, Nautilus, Impulse),
/// letti da MachineCatalog.json.
enum MachineCatalog {
    struct Machine: Decodable {
        let brand: String
        let line: String
        let name: String
        let muscleKey: String
        let secondaryKeys: [String]
        let equipmentKey: String
        let unilateral: Bool

        enum CodingKeys: String, CodingKey {
            case brand, line, name, unilateral
            case muscleKey = "muscle", secondaryKeys = "secondary", equipmentKey = "equipment"
        }

        var muscle: Muscle { MachineCatalog.muscle(muscleKey) ?? .fullBody }
        var secondary: [Muscle] { secondaryKeys.compactMap(MachineCatalog.muscle) }
        var equipment: Equipment {
            Equipment.allCases.first { String(describing: $0) == equipmentKey } ?? .machine
        }
    }

    static func muscle(_ key: String) -> Muscle? {
        Muscle.allCases.first { String(describing: $0) == key }
    }

    static let all: [Machine] = {
        guard let url = Bundle.main.url(forResource: "MachineCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Machine].self, from: data) else { return [] }
        return list
    }()
}
