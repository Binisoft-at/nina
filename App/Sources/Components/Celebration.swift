import SwiftUI
import NinaCore

// Celebrations (round 6, §5.11): earned, rare, quiet. At most one per kind per day
// (`CelebrationMemory`), never for a calorie number alone, no confetti, no sound; with Reduce
// Motion the same words without animation. Everything is computed from existing data – the
// memory of what was shown is device-only.
//
//     CelebrationCard("Week 4 done", detail: "From tomorrow: rest days 2,250 kcal")   // check-in applied
//     AllDonePill()                                       // all of today's checks done
//     if CelebrationMemory.shouldShow(.yesterdayOnTrack, on: today) { …; CelebrationMemory.markShown(.yesterdayOnTrack, on: today) }

/// The celebration card: the forest background, a lime ring that draws itself to 100 % (1 s),
/// the title and what changes next. A `.success` haptic when it appears.
struct CelebrationCard: View {
    let title: String
    let detail: String?
    let symbol: String

    @State private var drawn: Double = 0
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ title: String, detail: String? = nil, symbol: String = "checkmark") {
        self.title = title
        self.detail = detail
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: NinaSpace.l) {
            ring
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.white)
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(NinaSpace.xl)
        .background(NinaColor.forestGradient, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .sensoryFeedback(NinaHaptic.success, trigger: appeared)
        .onAppear(perform: start)
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(NinaColor.lime.opacity(0.25), lineWidth: 7)
            Circle()
                .trim(from: 0, to: drawn)
                .stroke(NinaColor.lime, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .foregroundStyle(NinaColor.lime)
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }

    private func start() {
        appeared = true
        if reduceMotion {
            drawn = 1
        } else {
            withAnimation(NinaMotion.celebrate) { drawn = 1 }
        }
    }
}

/// "All done today ✓": the checks row collapses into this one pill once every check is done.
/// `celebrates`: bounce and the `.success` haptic when it appears (pass true only right after the
/// last tick, not every time Today opens).
struct AllDonePill: View {
    let text: String
    let celebrates: Bool

    @State private var bounce = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String = "All done today", celebrates: Bool = true) {
        self.text = text
        self.celebrates = celebrates
    }

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: "checkmark.circle.fill")
                .symbolEffect(.bounce, value: bounce)
            Text(text)
        }
        .font(NinaFont.pill)
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14)
        .padding(.vertical, NinaSpace.pillVertical)
        .frame(minHeight: NinaSpace.pillMinHeight)
        .background(NinaColor.actionFill, in: .capsule)
        .symbolEffectsRemoved(reduceMotion)
        .sensoryFeedback(NinaHaptic.success, trigger: bounce)
        .accessibilityElement(children: .combine)
        .onAppear {
            if celebrates { bounce += 1 }
        }
    }
}

/// The kinds of celebration (§5.11).
enum CelebrationKind: String, CaseIterable, Sendable {
    case allChecksDone, yesterdayOnTrack, weighInStreak, checkInApplied, phaseComplete, restDayKept
}

/// Which celebrations this device showed today: at most one per kind per day. Device-only
/// (UserDefaults), never synced – the celebrations themselves come from existing data.
enum CelebrationMemory {
    static let key = "nina.celebrations.shown"

    static func shouldShow(_ kind: CelebrationKind, on day: DayKey, defaults: UserDefaults = .standard) -> Bool {
        let shown = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        return shown[kind.rawValue] != day.rawValue
    }

    static func markShown(_ kind: CelebrationKind, on day: DayKey, defaults: UserDefaults = .standard) {
        var shown = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        shown[kind.rawValue] = day.rawValue
        defaults.set(shown, forKey: key)
    }
}
