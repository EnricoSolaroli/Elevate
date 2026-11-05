import SwiftUI

/// Colori di Elevate, design "Strumento blu" (design/DESIGN.md): fondo quasi nero, pannelli con bordo
/// sottile, una sola famiglia di blu. I punteggi si distinguono per luminosità, non per tinta; il corallo
/// è riservato agli avvisi.
enum Theme {
    // MARK: Palette (i valori di DESIGN.md)

    /// Fondo di tutte le schermate.
    static let background = Color(hex: 0x0A0C10)
    /// Schede, righe, barra in basso.
    static let panel = Color(hex: 0x12151B)
    /// Bordi da 1 pt, tracce di anelli e barre.
    static let border = Color(hex: 0x232833)
    /// Tacche degli anelli, fascia "normale" dei grafici.
    static let tick = Color(hex: 0x3A4150)
    /// Testo principale.
    static let text = Color(hex: 0xEEF1F6)
    /// Etichette, unità, dati di contorno.
    static let textSecondary = Color(hex: 0x8D95A3)
    /// Azioni: pulsanti, scheda attiva, serie fatte, postazione, intervallo ottimale.
    static let brand = Color(hex: 0x2B59FF)
    /// Recupero, valori "meglio del solito", accenti di testo.
    static let blueLight = Color(hex: 0x6E8FFF)
    /// Sonno.
    static let azure = Color(hex: 0xA9BCFF)
    /// Solo avvisi: oltre l'obiettivo, regressioni.
    static let coral = Color(hex: 0xFF7A59)

    // MARK: Ruoli (nomi usati nelle schermate)

    static let card = panel
    static let cardRaised = border
    static let separator = border
    /// Accento del testo e dei grafici.
    static let accent = blueLight

    static let strain = Color.white
    static let recovery = blueLight
    static let sleep = azure
    static let stress = blueLight

    /// Meglio del solito / nella direzione giusta.
    static let good = blueLight
    static let warning = coral
    /// Diverso dal solito, senza un giudizio.
    static let neutral = azure
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    /// Scheda standard: pannello con bordo (vedi `panel(padding:radius:)`).
    func card(padding: CGFloat = 16) -> some View {
        panel(padding: padding)
    }

    /// Titolo di sezione: etichetta maiuscola monospaziata (vedi `SectionLabel`).
    func sectionTitle() -> some View {
        self
            .textCase(.uppercase)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .tracking(1)
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .padding(.horizontal, 4)
    }
}
