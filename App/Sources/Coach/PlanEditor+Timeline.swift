import Foundation
import NinaCore

/// The plan's phases for `PhaseTimeline` (My Plan and the phase review): where each sits on the
/// bar comes from NinaCore (`PlanTimeline`), the names and dates are put into words here
/// ("Lean gain", "11 Mar – ~30 Jun", "from ~1 Jul"). Foundation and NinaCore only.
@MainActor
enum PlanEditorTimeline {
    /// The bar's phases and where today is (0…1).
    struct Content {
        let phases: [PhaseTimeline.Phase]
        let today: Double
    }

    /// nil without phases.
    static func content(plan: CoachPlan, today: DayKey, calendar: Calendar = .current) -> Content? {
        guard let layout = PlanTimeline.layout(plan, today: today, calendar: calendar) else { return nil }
        let phases = layout.segments.compactMap { (segment: PlanTimeline.Segment) -> PhaseTimeline.Phase? in
            guard let phase = plan.phase(id: segment.id) else { return nil }
            return PhaseTimeline.Phase(id: segment.id, title: PlanEditorData.phaseName(phase),
                                       detail: dates(phase, segment: segment, calendar: calendar),
                                       start: segment.start, end: segment.end, stage: stage(segment.stage))
        }
        guard !phases.isEmpty else { return nil }
        return Content(phases: phases, today: layout.today)
    }

    static func stage(_ stage: PlanTimeline.Stage) -> PhaseTimeline.Stage {
        switch stage {
        case .done: .done
        case .running(let progress): .running(progress)
        case .planned: .planned
        }
    }

    /// "11 Mar – ~30 Jun", "from ~1 Jul" (an open end), "~1 Jul – 30 Sep"; dates the phase doesn't
    /// have itself are left out ("from 1 Jul").
    static func dates(_ phase: CoachPlan.Phase, segment: PlanTimeline.Segment, calendar: Calendar = .current) -> String {
        let start = (phase.startApprox ? "~" : "") + Fmt.shortDay(segment.from, calendar: calendar)
        guard let end = phase.end else { return "from " + start }
        return start + " – " + (phase.endApprox ? "~" : "") + Fmt.shortDay(end, calendar: calendar)
    }
}
