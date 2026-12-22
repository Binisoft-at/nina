#if os(iOS)
import WidgetKit
import SwiftUI
import AppIntents
import NinaCore

// The Daily Check control (round 7): one of the plan's daily checks – creatine, vitamin D – as a
// toggle in Control Center, on the Lock Screen or the Action button. The person picks the check
// when adding the control; it shows today's state from the coach's snapshot (`coach.json`, with
// the ticks that wait for the app) and ticks it without opening Nina (`NinaControlCheckIntent`,
// Shared/Store/WidgetLists.swift). The next diary day starts open again.

/// A daily check of the plan, as the control's picker lists it.
struct WidgetCheckEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Daily Check"
    static let defaultQuery = WidgetCheckQuery()

    let id: String
    let name: String
    let emoji: String
    /// "3–5 g"; empty without a dose.
    let dose: String

    var displayRepresentation: DisplayRepresentation {
        let title = [emoji, name].filter { !$0.isEmpty }.joined(separator: " ")
        guard !dose.isEmpty else { return DisplayRepresentation(title: "\(title)") }
        return DisplayRepresentation(title: "\(title)", subtitle: "\(dose)")
    }

    init(_ check: CoachSnapshot.Check) {
        id = check.id
        name = check.name
        emoji = check.emoji
        dose = check.dose
    }
}

/// The plan's checks from the coach's snapshot (the app writes it; nothing to pick before).
struct WidgetCheckQuery: EntityQuery {
    func entities(for identifiers: [WidgetCheckEntity.ID]) async throws -> [WidgetCheckEntity] {
        checks().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WidgetCheckEntity] {
        checks()
    }

    private func checks() -> [WidgetCheckEntity] {
        (WidgetBridge.readCoach()?.controlChecks ?? []).map { WidgetCheckEntity($0) }
    }
}

/// The control's setting: which check it ticks.
struct CheckControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Daily Check"
    static let description: IntentDescription? = IntentDescription("Pick the daily check of your plan this control ticks.")

    @Parameter(title: "Check")
    var check: WidgetCheckEntity?

    init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}

/// What the control shows: the check's name and today's state.
struct CheckControlValue: Sendable {
    /// The check's id; empty before one is picked (or once the plan dropped it).
    let id: String
    let title: String
    let isOn: Bool
}

struct CheckControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: CheckControlConfiguration) -> CheckControlValue {
        CheckControlValue(id: configuration.check?.id ?? "", title: configuration.check?.name ?? "Daily Check", isOn: false)
    }

    func currentValue(configuration: CheckControlConfiguration) async throws -> CheckControlValue {
        guard let picked = configuration.check else {
            return CheckControlValue(id: "", title: "Pick a check", isOn: false)
        }
        let now = Date()
        guard let coach = WidgetBridge.readCoach(),
              let check = coach.controlCheck(id: picked.id, at: now, pending: WidgetBridge.pendingActions(now: now)) else {
            // Not in the plan (any more): open Nina to see the plan's checks.
            return CheckControlValue(id: "", title: picked.name, isOn: false)
        }
        return CheckControlValue(id: check.id, title: check.name, isOn: check.state == .done)
    }
}

/// "💊 Creatine ○ / ✓": one of the plan's daily checks, ticked from Control Center.
struct NinaCheckControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: WidgetKinds.checkControl, provider: CheckControlProvider()) { (value: CheckControlValue) in
            ControlWidgetToggle(value.title, isOn: value.isOn, action: NinaControlCheckIntent(checkID: value.id)) { (isOn: Bool) in
                Label(isOn ? "Done" : "Open", systemImage: isOn ? "checkmark.circle.fill" : "circle")
            }
        }
        .displayName("Daily Check")
        .description("Ticks one of your plan's daily checks – creatine, vitamin D – without opening Nina.")
        .promptsForUserConfiguration()
    }
}
#endif
