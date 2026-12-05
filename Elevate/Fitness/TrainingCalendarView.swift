import SwiftUI
import SwiftData

/// Regole del calendario degli allenamenti, senza interfaccia.
enum TrainingCalendar {
    /// Sessioni di Elevate da mostrare a parte: quelle che non si sovrappongono a nessun allenamento di Salute
    /// del giorno (le altre si aprono dal dettaglio dell'allenamento di Salute, che mostra già le loro serie).
    static func sessionsWithoutWorkout(_ sessions: [WorkoutSession], workouts: [HealthWorkout]) -> [WorkoutSession] {
        sessions.filter { s in
            let end = s.endedAt ?? s.startedAt
            return !workouts.contains { $0.startDate < end && $0.endDate > s.startedAt }
        }
    }

    /// Giorni del mese (dal primo) in ordine.
    static func days(of month: Date, calendar: Calendar) -> [Date] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
    }

    /// Caselle vuote prima del primo del mese, con la settimana che inizia di lunedì.
    static func leadingBlanks(of month: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: month) + 5) % 7
    }
}

/// Calendario degli allenamenti: ogni giorno con il cerchio della striscia settimanale; tocca un giorno per vedere
/// cosa hai fatto e aprirne il dettaglio.
struct TrainingCalendarView: View {
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt)
    private var sessions: [WorkoutSession]
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var selected: Date = Calendar.current.startOfDay(for: .now)
    private var history: ScoreHistory { ScoreHistory.shared }
    private let cal = Calendar.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 10) {
                    HStack {
                        Text(month.formatted(.dateTime.month(.wide).year()).capitalized).font(.title2.bold())
                        Spacer()
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 40, height: 40) }
                            .accessibilityLabel("Mese precedente")
                        Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 40, height: 40) }
                            .disabled((cal.date(byAdding: .month, value: 1, to: month) ?? .now) > .now)
                            .accessibilityLabel("Mese successivo")
                    }
                    HStack {
                        ForEach(["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"], id: \.self) { d in
                            Text(d).font(.caption).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 8) {
                        ForEach(0..<TrainingCalendar.leadingBlanks(of: month, calendar: cal), id: \.self) { _ in
                            Color.clear.frame(height: 62)
                        }
                        ForEach(TrainingCalendar.days(of: month, calendar: cal), id: \.self) { day in cell(day) }
                    }
                    Text(monthSummary)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .card(padding: 12)

                dayDetail
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Calendario allenamenti")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func workouts(on day: Date) -> [HealthWorkout] { history.day(day)?.workouts ?? [] }
    private func sessions(on day: Date) -> [WorkoutSession] { sessions.filter { cal.isDate($0.startedAt, inSameDayAs: day) } }

    private var monthSummary: String {
        let days = TrainingCalendar.days(of: month, calendar: cal).filter { $0 <= .now }
        let active = days.filter { !workouts(on: $0).isEmpty || !sessions(on: $0).isEmpty }.count
        let elevate = days.reduce(0) { $0 + sessions(on: $1).count }
        return "\(active) \(active == 1 ? "giorno" : "giorni") con allenamenti · \(elevate) \(elevate == 1 ? "sessione" : "sessioni") di Elevate"
    }

    private func cell(_ day: Date) -> some View {
        let future = day > cal.startOfDay(for: .now)
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        let count = workouts(on: day).count + TrainingCalendar.sessionsWithoutWorkout(sessions(on: day), workouts: workouts(on: day)).count
        return Button {
            selected = cal.startOfDay(for: day)
        } label: {
            VStack(spacing: 4) {
                TrainingDayIcon(workouts: workouts(on: day), sessions: sessions(on: day), isFuture: future, size: 32)
                    .overlay(alignment: .topTrailing) {
                        if count > 1 {
                            Text("\(count)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(Theme.brand, in: Circle())
                                .offset(x: 6, y: -4)
                        }
                    }
                Text("\(cal.component(.day, from: day))")
                    .font(.numeric(12, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(future ? Theme.textSecondary.opacity(0.5) : (cal.isDateInToday(day) ? Theme.accent : .white))
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(isSelected ? Theme.brand.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(isSelected ? Theme.brand : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.formatted(.dateTime.day().month()))
    }

    @ViewBuilder private var dayDetail: some View {
        let ws = workouts(on: selected)
        let alone = TrainingCalendar.sessionsWithoutWorkout(sessions(on: selected), workouts: ws)
        VStack(alignment: .leading, spacing: 10) {
            Text(selected.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized).font(.headline)
            if ws.isEmpty && alone.isEmpty {
                Text(selected > cal.startOfDay(for: .now) ? "Giorno futuro." : "Nessun allenamento: giorno di riposo.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(ws) { w in
                NavigationLink { WorkoutDetailView(workout: w) } label: {
                    row(symbol: w.activityType.symbol, title: w.activityType.italianName,
                        detail: "\(w.startDate.formatted(date: .omitted, time: .shortened)) · \(formatDuration(w.duration)) · \(w.sourceName)")
                }
                .buttonStyle(.plain)
            }
            ForEach(alone) { s in
                NavigationLink { SessionDetailView(session: s) } label: {
                    row(symbol: "dumbbell.fill", title: s.title,
                        detail: "\(s.startedAt.formatted(date: .omitted, time: .shortened)) · \(s.doneSets.count) serie · \(Int(s.volume)) kg")
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private func row(symbol: String, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.blueLight)
                .frame(width: 34, height: 34)
                .background(Theme.border, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text(detail).font(.caption).fontDesign(.monospaced).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .contentShape(Rectangle())
    }

    /// Cambia mese; il giorno scelto segue: oggi se è in quel mese, altrimenti l'ultimo giorno passato del mese.
    private func shift(_ m: Int) {
        month = cal.date(byAdding: .month, value: m, to: month) ?? month
        let today = cal.startOfDay(for: .now)
        selected = TrainingCalendar.days(of: month, calendar: cal).last { $0 <= today } ?? month
    }
}
