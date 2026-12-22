import SwiftUI
import NinaCore

/// "🎾 Tennis in Health – Make today a tennis day? Your goal becomes 2,450 kcal." (round 7): a
/// finished Apple Health workout that fits another day type than today's, as a card of its own
/// under the summary card (it used to sit inside it). Only a tap changes the day – a day-type
/// mark with Undo; ✕ "Not Today" hides it for the day on this device. The same question is the
/// bottom bar's next thing (NextUp's day-type answer). Read live from Apple Health, never stored.
struct TodayWorkoutCard: View {
    let suggestion: WorkoutSuggestion

    @Environment(AppModel.self) private var app

    /// Today's workout that waits for an answer (today only, until "Not Today"); nil otherwise.
    @MainActor
    static func suggestion(app: AppModel, day: DayKey) -> WorkoutSuggestion? {
        guard day == app.today else { return nil }
        return app.health.bodyData.workoutSuggestion(settings: app.settings, day: day, dismissed: Set(app.coachDismissals.keys))
    }

    private var activity: String { HealthWorkouts.title(of: suggestion.activity) }

    /// "tennis day", "gym day" (a type already called "… day" stays as it is).
    private var dayName: String {
        let name = suggestion.typeName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if name.isEmpty { return "workout day" }
        return name.hasSuffix(" day") || name == "day" ? name : name + " day"
    }

    var body: some View {
        HStack(alignment: .top, spacing: NinaSpace.m) {
            Text(suggestion.emoji.isEmpty ? "🏃" : suggestion.emoji)
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text("\(activity) in Health")
                    .font(NinaFont.cardTitle)
                Text("Make today a \(dayName)? Your goal becomes \(Fmt.energy(suggestion.energy)).")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Make It a \(dayName.capitalized)") {
                    _ = app.setDayType(suggestion.typeID, on: suggestion.day)
                }
                .buttonStyle(.borderedProminent)
                .tint(NinaColor.actionFill)
                .controlSize(.small)
                .padding(.top, NinaSpace.xs)
                .accessibilityHint("Changes today's goal to \(Fmt.energy(suggestion.energy)). Undo is in the message.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                app.dismissCard(suggestion.key)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(NinaColor.inner, in: .circle)
                    .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .ninaPressable(plainOnMac: true)
            .padding(.top, -NinaSpace.s)
            .padding(.trailing, -NinaSpace.s)
            .accessibilityLabel("Not Today")
            .accessibilityHint("Hides this question for today")
        }
        .padding(NinaSpace.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(NinaColor.card, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
