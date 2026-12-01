import Foundation

// The plan is one synced text (`NinaProfile.coachPlan`). When two devices change it within the
// sync delay – the Mac edits the plan right after waking, before the iPhone's Apply has arrived –
// the later save wins and, for example, a check-in's +100 is gone while the check-in still says
// Applied. Nothing changes the plan by itself: Today shows a calm card ("Your +100 kcal didn't
// stick") with Apply Again, and only when it is certain the change is missing (`missingApplied`).

extension CheckInEngine {
    /// A saved check-in and when its record was last saved (`DayMark.modifiedAt`).
    public struct SavedCheckIn: Equatable, Sendable {
        public var snapshot: CheckInSnapshot
        public var savedAt: Date

        public init(snapshot: CheckInSnapshot, savedAt: Date) {
            self.snapshot = snapshot
            self.savedAt = savedAt
        }
    }

    /// An earlier version of the plan (`PlanHistory`): when it was replaced, and its text.
    public struct ReplacedPlan: Equatable, Sendable {
        public var replacedAt: Date
        public var encoded: String

        public init(replacedAt: Date, encoded: String) {
            self.replacedAt = replacedAt
            self.encoded = encoded
        }
    }

    /// The change of a check-in that the plan doesn't have.
    public struct MissingChange: Equatable, Sendable, Identifiable {
        /// The check-in (its day, phase, decision and Δ).
        public var checkIn: CheckInSnapshot
        /// kcal a day (`checkIn.deltaKcal`).
        public var delta: Double

        /// "2030-01-07+100": the check-in day and the change, for "Dismiss" on this device.
        public var id: String {
            let rounded = Int(delta.rounded())
            return "\(checkIn.day.rawValue)\(rounded >= 0 ? "+" : "")\(rounded)"
        }
    }

    /// A check-in record must be at least this old (seconds): what one device saved together
    /// (the plan and the check-in) has arrived everywhere by then.
    public static let missingChangeSettleTime: TimeInterval = 3_600
    /// Only a check-in from the last 14 days (the next check-in decides anew).
    public static let missingChangeDays = 14

    /// The applied change of the latest check-in that another device's plan save replaced; nil
    /// unless all of these hold, so the card never shows by mistake:
    /// - `today` has a running phase (not paused), and its latest check-in (by day, in the last
    ///   14 days) was applied or edited with a change of at least 1 kcal;
    /// - tomorrow is in the same phase, so the change applied from the day after the check-in
    ///   landed in it (a phase ended today got none) and Apply Again lands there too;
    /// - that check-in was saved at least an hour ago (`savedAt`), and the plan was saved later
    ///   than it (`planSavedAt`, the profile's change time): the plan as stored now is a newer
    ///   save, not the one that came with the check-in and is still on its way;
    /// - the phase has no targets from the check-in day on (the applied change starts the day
    ///   after it was applied; any other targets from then on are a newer decision);
    /// - the earlier versions (`replacedPlans`, asked only when the rest holds) say the change
    ///   wasn't taken out on purpose: none replaced since the check-in had such targets (an edit
    ///   or a restore on a device that had the change), and the plan as stored now isn't one
    ///   replaced before the check-in was saved (an earlier version restored – also within 10
    ///   minutes of the Apply, when the version list, which keeps at most one version every 10
    ///   minutes, skipped the plan with the change). A version's time is in whole seconds, so
    ///   "before" allows a second.
    public static func missingApplied(plan: CoachPlan, checkIns: [SavedCheckIn], today: DayKey, now: Date,
                                      planSavedAt: Date?, calendar: Calendar = .current,
                                      replacedPlans: () -> [ReplacedPlan] = { [] }) -> MissingChange? {
        guard let phase = plan.activePhase(on: today), !plan.isPaused(on: today),
              plan.activePhase(on: today.adding(days: 1, calendar: calendar))?.id == phase.id else { return nil }
        let earliest = today.adding(days: -missingChangeDays, calendar: calendar)
        let ofPhase = checkIns.filter { $0.snapshot.phaseID == phase.id && $0.snapshot.day <= today }
        guard let latest = ofPhase.max(by: { ($0.snapshot.day, $0.savedAt) < ($1.snapshot.day, $1.savedAt) }) else { return nil }
        let checkIn = latest.snapshot
        guard checkIn.day >= earliest, checkIn.decision == .applied || checkIn.decision == .edited,
              let delta = checkIn.deltaKcal, abs(delta) >= 1 else { return nil }
        guard now.timeIntervalSince(latest.savedAt) >= missingChangeSettleTime,
              let planSavedAt, planSavedAt.timeIntervalSince(latest.savedAt) >= 1 else { return nil }
        func hasTargetsFromCheckIn(_ phase: CoachPlan.Phase?) -> Bool {
            phase?.revisions.contains { $0.from >= checkIn.day } ?? false
        }
        guard !hasTargetsFromCheckIn(phase) else { return nil }
        for version in replacedPlans() {
            let earlier = CoachPlan(encoded: version.encoded)
            if version.replacedAt.timeIntervalSince(latest.savedAt) < 1, earlier == plan { return nil }
            if version.replacedAt >= latest.savedAt, hasTargetsFromCheckIn(earlier.phase(id: phase.id)) { return nil }
        }
        return MissingChange(checkIn: checkIn, delta: delta)
    }
}
