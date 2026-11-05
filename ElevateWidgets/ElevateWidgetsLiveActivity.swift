import ActivityKit
import WidgetKit
import SwiftUI

// ATTENZIONE: deve essere identica alla struttura nell'app iPhone (Live/WorkoutLive.swift).
struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var exercise: String
        var detail: String
        var restEnd: Date?
        var setsDone: Int
        var volume: Int
    }

    var title: String
    var startedAt: Date
}

/// Brand "Strumento blu" (#2B59FF).
private let accent = Color(red: 0x2B / 255, green: 0x59 / 255, blue: 1)

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.title, systemImage: "dumbbell.fill")
                        .font(.caption)
                        .foregroundStyle(accent)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(context: context)
                        .font(.title3.weight(.bold))
                        .fontDesign(.monospaced)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exercise).font(.headline).lineLimit(1)
                        Text(context.state.detail).font(.caption).foregroundStyle(.secondary)
                        Text("\(context.state.setsDone) serie · \(context.state.volume) kg")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: isResting(context) ? "timer" : "dumbbell.fill")
                    .foregroundStyle(accent)
            } compactTrailing: {
                TimerText(context: context)
                    .fontDesign(.monospaced)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: isResting(context) ? "timer" : "dumbbell.fill")
                    .foregroundStyle(accent)
            }
            .keylineTint(accent)
        }
    }
}

private func isResting(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> Bool {
    guard let end = context.state.restEnd else { return false }
    return end > .now
}

/// Conto alla rovescia del recupero, altrimenti durata dell'allenamento.
private struct TimerText: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        if let end = context.state.restEnd, end > .now {
            Text(timerInterval: Date.now...end, countsDown: true)
                .foregroundStyle(accent)
        } else {
            Text(context.attributes.startedAt, style: .timer)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Label(context.attributes.title, systemImage: "dumbbell.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                Text(context.state.exercise)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(context.state.detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                Text("\(context.state.setsDone) serie · \(context.state.volume) kg")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(isResting(context) ? "Recupero" : "Durata")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.6))
                TimerText(context: context)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
        }
        .padding(16)
    }
}
