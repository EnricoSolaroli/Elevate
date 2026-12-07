import SwiftUI

// Componenti del design "Strumento blu" (design/DESIGN.md). Solo aspetto: nessuno di questi legge dati,
// li ricevono già pronti. Ogni componente ha una Preview con i dati finti di MockHealth.

// MARK: - Numeri

extension Font {
    /// Numeri, etichette in maiuscolo e valori tecnici: monospaziato di sistema (SF Mono).
    static func numeric(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Controlli di sistema

enum DesignAppearance {
    /// Aspetto dei controlli UIKit che SwiftUI usa sotto (selettori segmentati): segmento attivo brand,
    /// etichette monospaziate. Si chiama una volta all'avvio.
    static func apply() {
        let segmented = UISegmentedControl.appearance()
        segmented.selectedSegmentTintColor = UIColor(Theme.brand)
        segmented.backgroundColor = UIColor(Theme.panel)
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white,
                                          .font: UIFont.monospacedSystemFont(ofSize: 12, weight: .semibold)], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: UIColor(Theme.textSecondary),
                                          .font: UIFont.monospacedSystemFont(ofSize: 12, weight: .medium)], for: .normal)
    }
}

// MARK: - Pannello

extension View {
    /// Pannello: fondo #12151B, bordo da 1 pt #232833, angoli 16 (12 per le tessere piccole).
    func panel(padding: CGFloat = 16, radius: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    /// Solo fondo e bordo del pannello, senza cambiare dimensioni o margini (pulsanti, righe, chip).
    func panelBackground(radius: CGFloat = 16) -> some View {
        self
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    /// Pannello con il bordo sinistro brand da 3 pt (coaching e messaggi in evidenza).
    func accentPanel(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .padding(.leading, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel)
            .overlay(alignment: .leading) { Rectangle().fill(Theme.brand).frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }
}

// MARK: - Pannello a più righe di una List

/// Un pannello diviso tra più righe di una `List` (per tenere lo scorrimento per eliminare sulle righe):
/// ogni riga disegna il suo pezzo come `listRowBackground`, con angoli e bordi solo dove servono.
struct PanelSegment: View {
    enum Part { case top, middle, bottom, whole }
    let part: Part
    /// Distanza dai bordi della riga (uguale al margine della lista).
    var inset: CGFloat = 16

    var body: some View {
        let r: CGFloat = 16
        let top: CGFloat = part == .top || part == .whole ? r : 0
        let bottom: CGFloat = part == .bottom || part == .whole ? r : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
        shape.fill(Theme.panel)
            .overlay(PanelOutline(part: part, radius: r).stroke(Theme.border, lineWidth: 1))
            .padding(.horizontal, inset)
            .padding(.top, part == .top || part == .whole ? 6 : 0)
            .padding(.bottom, part == .bottom || part == .whole ? 6 : 0)
    }
}

/// Bordo del pezzo di pannello: i lati, più l'alto o il basso con gli angoli solo alle estremità.
private struct PanelOutline: Shape {
    let part: PanelSegment.Part
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = radius
        let rect = rect.insetBy(dx: 0.5, dy: 0.5)
        var p = Path()
        let hasTop = part == .top || part == .whole
        let hasBottom = part == .bottom || part == .whole
        // lato sinistro (dal basso verso l'alto) e alto
        p.move(to: CGPoint(x: rect.minX, y: hasBottom ? rect.maxY - r : rect.maxY))
        if hasTop {
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        } else {
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        // lato destro (dall'alto verso il basso) e basso
        if hasBottom {
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        } else {
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        return p
    }
}

// MARK: - Etichetta di sezione

/// Maiuscolo, monospaziato, 11–12 pt, lettere spaziate, colore secondario.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text).sectionTitle()
    }
}

// MARK: - Anello punteggio

/// Anello di un punteggio: traccia #232833, arco nel colore del punteggio, numero monospaziato al centro.
/// `optimal` (0…100) disegna la corona esterna sottile brand dell'intervallo ottimale (sforzo).
struct ValueRing<Center: View>: View {
    /// 0…1; nil = nessun dato (solo traccia).
    let fraction: Double?
    var color: Color = Theme.blueLight
    var size: CGFloat = 58
    var lineWidth: CGFloat? = nil
    var optimal: ClosedRange<Double>? = nil
    @ViewBuilder var center: Center

    private var width: CGFloat { lineWidth ?? size * 0.12 }

    var body: some View {
        ZStack {
            Circle().stroke(Theme.border, lineWidth: width)
            if let fraction {
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if let optimal {
                Circle()
                    .trim(from: CGFloat(optimal.lowerBound / 100), to: CGFloat(optimal.upperBound / 100))
                    .stroke(Theme.brand, style: StrokeStyle(lineWidth: max(2, width / 3)))
                    .rotationEffect(.degrees(-90))
                    .padding(-width * 0.9)
            }
            center
        }
        .frame(width: size, height: size)
        .padding(optimal == nil ? 0 : width * 0.9)
    }
}

/// Numero monospaziato al centro di un anello ("—" senza dati).
struct RingNumber: View {
    let text: String?
    let size: CGFloat

    var body: some View {
        Text(text ?? "—")
            .font(.numeric(size * 0.27))
            .foregroundStyle(text == nil ? Theme.textSecondary : Theme.text)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, size * 0.14)
    }
}

extension ValueRing where Center == RingNumber {
    /// Anello con il numero al centro.
    init(fraction: Double?, text: String?, color: Color = Theme.blueLight, size: CGFloat = 58,
         lineWidth: CGFloat? = nil, optimal: ClosedRange<Double>? = nil) {
        self.init(fraction: fraction, color: color, size: size, lineWidth: lineWidth, optimal: optimal) {
            RingNumber(text: text, size: size)
        }
    }
}

// MARK: - Anello "strumento"

/// Versione grande dell'anello (timer di recupero): come `ValueRing`, con tacche ogni 10% su un cerchio esterno.
struct InstrumentRing<Center: View>: View {
    let fraction: Double
    var color: Color = Theme.blueLight
    var size: CGFloat = 74
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            ForEach(0..<10, id: \.self) { i in
                Rectangle()
                    .fill(Theme.tick)
                    .frame(width: 2, height: size * 0.06)
                    .offset(y: -size / 2 + size * 0.03)
                    .rotationEffect(.degrees(Double(i) * 36))
            }
            ValueRing(fraction: fraction, color: color, size: size * 0.78, lineWidth: size * 0.09) { center }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Barra lineare

/// Traccia #232833, riempimento bianco o brand, angoli quasi squadrati. Oltre 1 il riempimento diventa corallo
/// se `warnOver` (oltre l'obiettivo).
struct LinearBar: View {
    let fraction: Double
    var color: Color = Theme.text
    var height: CGFloat = 6
    var warnOver = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.border)
                Rectangle()
                    .fill(warnOver && fraction > 1.05 ? Theme.coral : color)
                    .frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
            .clipShape(RoundedRectangle(cornerRadius: 1.5))
        }
        .frame(height: height)
    }
}

// MARK: - Tessera valore

/// Giudizio sotto una tessera: "● norma" in grigio, "▲ più alta" / "▼ più bassa" nel colore dato.
struct Judgement {
    enum Mark { case normal, up, down }
    let mark: Mark
    let text: String
    var color: Color = Theme.textSecondary

    var symbol: String {
        switch mark {
        case .normal: return "●"
        case .up: return "▲"
        case .down: return "▼"
        }
    }
}

/// Etichetta maiuscola piccola, valore monospaziato grande, giudizio sotto.
struct ValueTile<Accessory: View>: View {
    let label: String
    let value: String?
    var unit: String? = nil
    var judgement: Judgement? = nil
    var valueSize: CGFloat = 17
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .textCase(.uppercase)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let value {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value).font(.numeric(valueSize)).foregroundStyle(Theme.text)
                    if let unit { Text(unit).font(.numeric(10, weight: .regular)).foregroundStyle(Theme.textSecondary) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            } else {
                Text("Nessun dato").font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            }
            if let judgement {
                Text("\(judgement.symbol) \(judgement.text)")
                    .font(.system(size: 10))
                    .foregroundStyle(judgement.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            accessory
        }
        .panel(padding: 10, radius: 12)
        .accessibilityElement(children: .combine)
    }
}

extension ValueTile where Accessory == EmptyView {
    init(label: String, value: String?, unit: String? = nil, judgement: Judgement? = nil, valueSize: CGFloat = 17) {
        self.init(label: label, value: value, unit: unit, judgement: judgement, valueSize: valueSize) { EmptyView() }
    }
}

// MARK: - Pillola

/// Pillola/chip: angoli 8; attiva = fondo brand e testo bianco, inattiva = bordo #232833 e testo secondario.
struct PillButton: View {
    let title: String
    var icon: String? = nil
    var active = false
    /// Più stretta, per far stare più pillole in una riga.
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { PillLabel(title: title, icon: icon, active: active, compact: compact) }
            .buttonStyle(.plain)
    }
}

/// Solo l'aspetto della pillola (per `Menu` e `NavigationLink`).
struct PillLabel: View {
    let title: String
    var icon: String? = nil
    var active = false
    var compact = false

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
            Text(title).textCase(.uppercase).font(.numeric(compact ? 11 : 12, weight: active ? .semibold : .medium))
        }
        .lineLimit(1)
        .foregroundStyle(active ? Color.white : Theme.textSecondary)
        .padding(.horizontal, compact ? 8 : 12)
        .frame(minHeight: 34)
        .background(active ? Theme.brand : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            if !active { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.border, lineWidth: 1) }
        }
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - Fogli alti quanto il contenuto

extension View {
    /// Foglio senza scorrimento (VStack): l'altezza è quella ideale del contenuto, misurata.
    func fittedSheet() -> some View { modifier(FittedSheet()) }

    /// Foglio con Form o List: l'altezza è quella del contenuto che scorre, barra del titolo compresa.
    /// Va messo sulla Form, dentro la NavigationStack. Prima di iOS 18 resta medio/grande.
    func fittedFormSheet() -> some View { modifier(FittedFormSheet()) }
}

private struct FittedSheet: ViewModifier {
    @State private var height: CGFloat = 300

    func body(content: Content) -> some View {
        content
            // senza fixedSize il contenuto prenderebbe tutta l'altezza offerta dal foglio e la misura non servirebbe
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .presentationDetents([.height(height)])
            .presentationBackground(Theme.background)
    }
}

private struct FittedFormSheet: ViewModifier {
    static let minimumHeight: CGFloat = 100
    @State private var height: CGFloat = 300

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content
                // l'altezza di un detent non comprende la zona sicura in basso (né la tastiera): si conta solo quella in alto
                .onScrollGeometryChange(for: CGFloat.self) { geo in
                    geo.contentSize.height + geo.contentInsets.top
                } action: { _, h in
                    // una misura quasi nulla (es. a metà presentazione) renderebbe il foglio invisibile ma
                    // bloccante, e con altezza zero la Form non ricalcola più: si tiene l'ultima buona
                    if h >= Self.minimumHeight { height = h }
                }
                .presentationDetents([.height(height)])
                .presentationBackground(Theme.background)
        } else {
            content.presentationDetents([.medium, .large])
        }
    }
}

// MARK: - Campo decimale

/// Lettura di un numero scritto a mano: accetta sia la virgola sia il punto ("22,5" o "22.5").
/// Niente separatore delle migliaia: per pesi e quantità non serve, e "1.000" diventerebbe ambiguo.
enum DecimalInput {
    /// nil se il testo è vuoto o non è un numero. "22," vale 22 (stai ancora scrivendo i decimali).
    static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    /// Testo mostrato per un valore: separatore decimale della lingua del telefono, senza migliaia.
    static func text(_ value: Double?) -> String {
        value.map { $0.formatted(.number.grouping(.never)) } ?? ""
    }
}

/// Campo per un numero con la virgola. A differenza di `TextField(value:format:)`, quello che scrivi
/// non viene riformattato mentre scrivi: con "22," la virgola resta lì e puoi aggiungere il 5.
/// Il valore si aggiorna a ogni tasto (vuoto → nil, testo non numerico → valore invariato).
struct DecimalField: View {
    let placeholder: String
    @Binding var value: Double?
    @State private var text: String

    init(_ placeholder: String, value: Binding<Double?>) {
        self.placeholder = placeholder
        _value = value
        _text = State(initialValue: DecimalInput.text(value.wrappedValue))
    }

    var body: some View {
        TextField(placeholder, text: Binding(
            get: { text },
            set: { newText in
                text = newText
                if newText.trimmingCharacters(in: .whitespaces).isEmpty {
                    value = nil
                } else if let parsed = DecimalInput.parse(newText) {
                    value = parsed
                }
            }))
            .keyboardType(.decimalPad)
            // valore cambiato da fuori (es. peso proposto dalla volta precedente): il testo si allinea.
            // Mentre scrivi testo e valore coincidono già, quindi il testo non viene mai riscritto.
            .onChange(of: value) { _, newValue in
                if DecimalInput.parse(text) != newValue { text = DecimalInput.text(newValue) }
            }
    }
}

// MARK: - Preview

#if DEBUG
/// Valori di MockHealth per le Preview dei componenti.
private struct MockSample {
    var steps: Double?
    var hrv: [DailyValue] = []
    var restingHR: Double?

    static func load() async -> MockSample {
        let mock = MockHealth()
        return MockSample(steps: await mock.total(.steps, on: .now),
                          hrv: (try? await mock.daily(.hrv, days: 30)) ?? [],
                          restingHR: (try? await mock.daily(.restingHR, days: 1))?.last?.value)
    }
}

/// Carica i valori finti e li passa al contenuto, su fondo scuro.
private struct WithMock<Content: View>: View {
    @ViewBuilder let content: (MockSample) -> Content
    @State private var sample = MockSample()

    var body: some View {
        content(sample)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .preferredColorScheme(.dark)
            .task { sample = await MockSample.load() }
    }
}

#Preview("Pannello") {
    WithMock { s in
        VStack(spacing: 12) {
            Text("Passi oggi: \(Int(s.steps ?? 0))").panel()
            Text("Recupero sopra la media: oggi puoi spingere.").accentPanel()
        }
    }
}

#Preview("Anello punteggio") {
    WithMock { s in
        HStack(spacing: 16) {
            ValueRing(fraction: 0.72, text: "72", color: Theme.recovery)
            ValueRing(fraction: 0.34, text: "34", color: Theme.strain, optimal: 40...62)
            ValueRing(fraction: (s.steps ?? 0) / 8_000, text: s.steps.map { "\(Int($0 / 80))%" }, color: Theme.brand)
            ValueRing(fraction: nil, text: nil)
        }
        .panel()
    }
}

#Preview("Anello con tacche") {
    WithMock { _ in
        InstrumentRing(fraction: 0.93) { Text("1:24").font(.numeric(14)) }.panel()
    }
}

#Preview("Barra lineare") {
    WithMock { s in
        VStack(spacing: 10) {
            LinearBar(fraction: (s.steps ?? 0) / 10_000)
            LinearBar(fraction: 0.64, color: Theme.blueLight)
            LinearBar(fraction: 1.2, color: Theme.brand, warnOver: true)
        }
        .panel()
    }
}

#Preview("Tessera valore") {
    WithMock { s in
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ValueTile(label: "VFC", value: s.hrv.last.map { "\(Int($0.value))" },
                      judgement: Judgement(mark: .up, text: "più alta", color: Theme.blueLight))
            ValueTile(label: "FC riposo", value: s.restingHR.map { "\(Int($0))" },
                      judgement: Judgement(mark: .normal, text: "norma"))
            ValueTile(label: "Temp.", value: nil)
        }
    }
}

#Preview("Pillola") {
    WithMock { _ in
        HStack {
            PillButton(title: "Cavo 2 ▾", active: true) {}
            PillButton(title: "Rec 1:30", icon: "timer") {}
            PillButton(title: "Nota") {}
        }
    }
}

#Preview("Pannello a più righe") {
    WithMock { s in
        List {
            Text("Panca piana").listRowBackground(PanelSegment(part: .top))
            Text("Passi oggi \(Int(s.steps ?? 0))").listRowBackground(PanelSegment(part: .middle))
            Text("+ Aggiungi serie").listRowBackground(PanelSegment(part: .bottom))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

#Preview("Etichetta di sezione") {
    WithMock { s in
        VStack(alignment: .leading) {
            SectionLabel(text: "Monitor della salute")
            SectionLabel(text: "Biomarcatori · \(s.hrv.count) giorni")
        }
    }
}
#Preview("Campo decimale") {
    @Previewable @State var kg: Double? = 22.5
    WithMock { _ in
        VStack(alignment: .leading) {
            DecimalField("0", value: $kg)
                .multilineTextAlignment(.center)
                .font(.numeric(15, weight: .regular))
                .frame(width: 58, height: 34)
                .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
            Text("valore: \(kg.map { String($0) } ?? "nil")").font(.caption)
        }
    }
}
#endif
