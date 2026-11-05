import SwiftUI

// MARK: - Calendario dei punteggi

/// Un mese di anelli: ogni giorno il suo punteggio, colorato per livello. Tocca un giorno per aprirlo.
struct ScoreCalendarView: View {
    let kind: ScoreKind
    @Binding var selected: Date
    @Environment(\.dismiss) private var dismiss
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    private var history: ScoreHistory { ScoreHistory.shared }
    private let cal = Calendar.current

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).year()).capitalized)
                        .font(.title2.bold())
                    Spacer()
                    Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                    Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                        .disabled(cal.date(byAdding: .month, value: 1, to: month)! > .now)
                }
                .padding(.horizontal)
                HStack {
                    ForEach(["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"], id: \.self) { d in
                        Text(d).font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal)
                Divider().overlay(Theme.separator)
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 14) {
                        ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 72) }
                        ForEach(daysInMonth, id: \.self) { day in
                            dayCell(day)
                        }
                    }
                    .padding()
                    legend
                }
                HStack {
                    Button("Oggi") {
                        month = cal.dateInterval(of: .month, for: .now)?.start ?? .now
                        selected = cal.startOfDay(for: .now)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } }
            }
            .task { await history.refresh() }
        }
        .presentationDetents([.large])
    }

    private var daysInMonth: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private var leadingBlanks: Int { (cal.component(.weekday, from: month) + 5) % 7 }

    private func shift(_ m: Int) { month = cal.date(byAdding: .month, value: m, to: month) ?? month }

    private func dayCell(_ day: Date) -> some View {
        let future = day > cal.startOfDay(for: .now)
        let value = history.day(day).flatMap { kind.value(in: $0) }
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        return Button {
            selected = cal.startOfDay(for: day)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().stroke(Theme.border, lineWidth: 4)
                    if let value {
                        Circle()
                            .trim(from: 0, to: CGFloat(value / 100))
                            .stroke(kind.levelColor(value), style: StrokeStyle(lineWidth: 4, lineCap: .butt))
                            .rotationEffect(.degrees(-90))
                    }
                }
                .frame(width: 30, height: 30)
                Text("\(cal.component(.day, from: day))")
                    .font(.numeric(13, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(future ? Theme.textSecondary.opacity(0.5) : (cal.isDateInToday(day) ? Theme.accent : .white))
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(isSelected ? Theme.brand.opacity(0.25) : Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isSelected ? Theme.brand : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel("\(day.formatted(.dateTime.day().month())) \(value.map { "\(Int($0))%" } ?? "nessun dato")")
    }

    private var legend: some View {
        let items: [(String, Double)]
        switch kind {
        case .recovery: items = [("Basso", 20), ("Medio", 50), ("Alto", 80)]
        case .strain: items = [("Leggero", 20), ("Moderato", 55), ("Alto", 80)]
        case .sleep: items = [("Scarso", 40), ("Discreto", 70), ("Ottimo", 90)]
        case .stress: items = [("Ridotto", 10), ("Moderato", 35), ("Elevato", 70)]
        }
        return HStack(spacing: 16) {
            ForEach(items, id: \.0) { item in
                HStack(spacing: 5) {
                    Circle().fill(kind.levelColor(item.1)).frame(width: 8, height: 8)
                    Text(item.0).font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .padding(.bottom)
    }
}

// MARK: - Intestazione con data e calendario

struct ScoreDateHeader: View {
    let kind: ScoreKind
    @Binding var selected: Date
    @State private var showCalendar = false

    var body: some View {
        Button {
            showCalendar = true
        } label: {
            HStack(spacing: 6) {
                Text(label)
                Image(systemName: "chevron.down").font(.caption.weight(.bold))
            }
            .font(.subheadline)
            .foregroundStyle(Theme.textSecondary)
        }
        .sheet(isPresented: $showCalendar) {
            ScoreCalendarView(kind: kind, selected: $selected)
        }
    }

    private var label: String {
        let cal = Calendar.current
        if cal.isDateInToday(selected) { return "Oggi, \(selected.formatted(.dateTime.day().month(.wide)))" }
        if cal.isDateInYesterday(selected) { return "Ieri, \(selected.formatted(.dateTime.day().month(.wide)))" }
        return selected.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized
    }
}

// MARK: - Calendario della Home (tre anelli per giorno)

/// Ogni giorno con tre anelli concentrici: sforzo (esterno), recupero, sonno (interno). Tocca un giorno per aprirlo in Home.
struct HomeCalendarView: View {
    @Binding var selected: Date
    @Environment(\.dismiss) private var dismiss
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    private var history: ScoreHistory { ScoreHistory.shared }
    private let cal = Calendar.current

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).year()).capitalized).font(.title2.bold())
                    Spacer()
                    Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                    Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                        .disabled(cal.date(byAdding: .month, value: 1, to: month)! > .now)
                }
                .padding(.horizontal)
                HStack {
                    ForEach(["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"], id: \.self) { d in
                        Text(d).font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal)
                Divider().overlay(Theme.separator)
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 14) {
                        ForEach(0..<((cal.component(.weekday, from: month) + 5) % 7), id: \.self) { _ in Color.clear.frame(height: 72) }
                        ForEach(daysInMonth, id: \.self) { day in cell(day) }
                    }
                    .padding()
                    HStack(spacing: 16) {
                        legend("Sforzo", ScoreKind.strain.color)
                        legend("Recupero", ScoreKind.recovery.color)
                        legend("Sonno", ScoreKind.sleep.color)
                    }
                    .padding(.bottom)
                }
                HStack {
                    Button("Oggi") {
                        selected = cal.startOfDay(for: .now)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
                .padding()
            }
            .background(Theme.background)
            .navigationTitle("Scegli un giorno")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Chiudi") { dismiss() } } }
            .onAppear { month = cal.dateInterval(of: .month, for: selected)?.start ?? month }
        }
        .presentationDetents([.large])
    }

    private var daysInMonth: [Date] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    private func shift(_ m: Int) { month = cal.date(byAdding: .month, value: m, to: month) ?? month }

    private func cell(_ day: Date) -> some View {
        let future = day > cal.startOfDay(for: .now)
        let d = history.day(day)
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        return Button {
            selected = cal.startOfDay(for: day)
            dismiss()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    ring(d?.strain?.value, ScoreKind.strain.color, size: 34)
                    ring(d?.recovery?.value, ScoreKind.recovery.color, size: 24)
                    ring(d?.sleep?.value, ScoreKind.sleep.color, size: 14)
                }
                .frame(width: 34, height: 34)
                Text("\(cal.component(.day, from: day))")
                    .font(.numeric(13, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(future ? Theme.textSecondary.opacity(0.5) : (cal.isDateInToday(day) ? Theme.accent : .white))
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(isSelected ? Theme.brand.opacity(0.25) : Theme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isSelected ? Theme.brand : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.formatted(.dateTime.day().month()))
    }

    private func ring(_ value: Double?, _ color: Color, size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: 3)
            if let value {
                Circle().trim(from: 0, to: CGFloat(value / 100))
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }
}
