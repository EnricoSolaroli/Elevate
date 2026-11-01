import SwiftUI

/// Colori di Elevate: fondo scuro, schede antracite, blu del logo come accento.
enum Theme {
    static let background = Color(hex: 0x0B0C0E)
    static let card = Color(hex: 0x16181C)
    static let cardRaised = Color(hex: 0x1F2228)
    static let separator = Color.white.opacity(0.08)
    static let textSecondary = Color(hex: 0xA3A8B1)

    static let brand = Color(hex: 0x2B59FF)
    static let accent = Color(hex: 0x4D7BFF)

    static let strain = Color(hex: 0xFF9F43)
    static let recovery = Color(hex: 0x3EE6A8)
    static let sleep = Color(hex: 0x9A8CFF)

    static let good = Color(hex: 0x3EE6A8)
    static let warning = Color(hex: 0xFF9F43)
    static let neutral = Color(hex: 0x6FA0FF)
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
    /// Scheda arrotondata standard.
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// Titolo di sezione come in Bevel.
    func sectionTitle() -> some View {
        self
            .font(.title3.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
    }
}
