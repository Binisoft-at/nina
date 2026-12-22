import SwiftUI
import BinisoftKit
import NinaCore

// The tour in chapters (round 6). The kit's coach card (`TourCoachCard`) shows every step as
// before; Nina's own card takes its place where a chapter can be chosen: on Basics' welcome step
// (Basics, the Coach or everything) and at a chapter's end (the next chapter, or Done). The
// chapters and runs are NinaCore's (`NinaTour.run`, NinaTour+Chapters.swift); this modifier is the
// kit's `tourCoach` with a run that can change to another chapter on the way.

/// What Nina's chapter card offers on a step.
enum TourChapterOffer {
    /// Basics' welcome step: go on with Basics, or take the coach or everything instead.
    case start
    /// A chapter's last step: the next chapter, or Done.
    case next(NinaTourChapter)

    static func offer(for step: TourStep<NinaTourSnapshot>, in run: NinaTourRun) -> TourChapterOffer? {
        if step.id == NinaTour.catalog.welcome.id, run.offersChapters { return .start }
        if let chapterID = run.chapterID, step.id == run.steps.last?.id, let next = NinaTour.chapter(after: chapterID) {
            return .next(next)
        }
        return nil
    }
}

/// Runs the tour on the practice page: the kit's coach card for each step (it ticks itself off
/// when the page shows the step was done, then moves on), Nina's chapter card where a chapter can
/// be picked. Put it inside the page's NavigationStack, like the kit's `tourCoach`.
struct NinaTourCoach: ViewModifier {
    /// The run the tour opened with.
    let start: NinaTourRun
    let snapshot: NinaTourSnapshot
    /// The person's buddy presence: Nina greets on the welcome step unless it is quiet.
    var presence: BuddyPresence = .quiet
    let onClose: () -> Void

    @State private var run: NinaTourRun?
    @State private var progress: TourProgress<NinaTourSnapshot>?
    @State private var latest: NinaTourSnapshot?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                coachCard
            }
            .onAppear {
                if progress == nil {
                    run = start
                    progress = TourProgress(steps: start.steps, start: snapshot, startAt: start.startAt)
                }
                latest = snapshot
            }
            .onChange(of: snapshot) { _, newValue in
                observe(newValue)
            }
    }

    @ViewBuilder
    private var coachCard: some View {
        if let progress, let run, let step = progress.step {
            if let offer = TourChapterOffer.offer(for: step, in: run) {
                TourChapterCard(step: step, index: progress.index, count: progress.steps.count, offer: offer,
                                presence: presence,
                                onBack: progress.isFirst ? nil : { goBack() },
                                onContinue: { advance() },
                                onChapter: { (id: String) in open(id) },
                                onClose: onClose)
            } else {
                TourCoachCard(
                    symbol: step.symbol,
                    title: step.title,
                    instructions: step.instructions,
                    index: progress.index,
                    count: progress.steps.count,
                    isMet: progress.isMet,
                    primaryTitle: progress.primaryTitle,
                    primaryIsProminent: progress.primaryIsProminent,
                    onBack: progress.isFirst ? nil : { goBack() },
                    onNext: { advance() },
                    onClose: onClose
                )
            }
        }
    }

    /// Every change of the practice page: a step that ticked off moves on by itself after a moment.
    private func observe(_ newValue: NinaTourSnapshot) {
        latest = newValue
        guard var current = progress else { return }
        guard current.observe(newValue) else { return }
        animate { progress = current }
        let index = current.index
        let chapter = run?.chapterID
        // Give the "Nice, that's it!" a moment, then move on by itself.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            if progress?.index == index, progress?.isMet == true, run?.chapterID == chapter { advance() }
        }
    }

    private func advance() {
        guard var current = progress else { return }
        if current.next(at: latest ?? snapshot) {
            animate { progress = current }
        } else {
            onClose()
        }
    }

    private func goBack() {
        guard var current = progress else { return }
        current.back(at: latest ?? snapshot)
        animate { progress = current }
    }

    /// Another chapter from the card: its steps from the start – after the welcome step that was
    /// just read, when the chapter begins with it (everything).
    private func open(_ chapterID: String) {
        let steps = NinaTour.steps(chapter: chapterID)
        var startAt: String?
        if steps.first?.id == progress?.step?.id, steps.count > 1 { startAt = steps[1].id }
        let next = NinaTourRun(chapterID: chapterID, steps: steps, startAt: startAt)
        AppLog.info("Tour chapter \(chapterID) (\(steps.count) steps)", category: "tour")
        animate {
            run = next
            progress = TourProgress(steps: next.steps, start: latest ?? snapshot, startAt: startAt)
        }
    }

    private func animate(_ change: () -> Void) {
        NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) { change() }
    }
}

/// The coach card where a chapter can be picked – the kit card's look (floating glass, the step's
/// symbol, title and "Step 1 of 9", ✕), with the choices as buttons: on the welcome step "Start with
/// Basics" (prominent) and the other chapters; at a chapter's end "Continue with The Coach" and Done.
/// On the welcome step Nina herself stands above the title (64 pt, full presence 96) in place of
/// the symbol; quiet and the accessibility text sizes keep the symbol.
struct TourChapterCard: View {
    let step: TourStep<NinaTourSnapshot>
    let index: Int
    let count: Int
    let offer: TourChapterOffer
    var presence: BuddyPresence = .quiet
    let onBack: (() -> Void)?
    let onContinue: () -> Void
    let onChapter: (String) -> Void
    let onClose: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    /// Compact in an iPhone held sideways: the card is a fixed inset with little height to spare.
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            if greetsWithBuddy {
                buddyHeader
            } else {
                header
            }
            Text(step.instructions)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            choices
                .padding(.top, NinaSpace.xs)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, NinaSpace.m)
        .floatingGlass(cornerRadius: 22)
        .padding(.horizontal, NinaSpace.m)
        .padding(.top, 6)
        .padding(.bottom, NinaSpace.xs)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: step.symbol)
                .font(.title2)
                .foregroundStyle(NinaColor.accent)
                .frame(width: 30)
                .accessibilityHidden(true)
            titleBlock
            Spacer(minLength: NinaSpace.xs)
            closeButton
        }
    }

    /// The welcome step with the buddy shown: Nina (decorative) and ✕ on top, the title under her.
    /// VoiceOver still reads the title first, then ✕ (as in the plain header).
    private var buddyHeader: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            HStack(alignment: .top, spacing: NinaSpace.xs) {
                NinaBuddyAvatar(size: presence == .full ? 96 : 64, state: .encouraging)
                Spacer(minLength: NinaSpace.xs)
                closeButton
            }
            titleBlock
                .accessibilityElement(children: .combine)
                .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
    }

    /// Nina greets on Basics' welcome step (not quiet, not at the accessibility text sizes or on
    /// an iPhone held sideways, where the card already fills much of the screen).
    private var greetsWithBuddy: Bool {
        guard case .start = offer else { return false }
        #if os(iOS)
        if verticalSizeClass == .compact { return false }
        #endif
        return presence.showsFigure && !typeSize.isAccessibilitySize
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(step.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Step \(index + 1) of \(count)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Close Tour")
    }

    @ViewBuilder
    private var choices: some View {
        switch offer {
        case .start:
            startChoices
        case .next(let chapter):
            nextChoices(chapter)
        }
    }

    // MARK: The welcome step

    private var startChoices: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Button(action: onContinue) {
                NinaButtonLabel("Start with \(NinaTour.basics.title) · \(steps(NinaTour.basics.id))", symbol: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(NinaColor.actionFill)
            .accessibilityHint(NinaTour.basics.summary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: NinaSpace.s) { otherChapters }
                VStack(alignment: .leading, spacing: NinaSpace.s) { otherChapters }
            }
        }
    }

    @ViewBuilder
    private var otherChapters: some View {
        chapterButton(NinaTour.coach.id, title: NinaTour.coach.title, symbol: NinaTour.coach.symbol, hint: NinaTour.coach.summary)
        chapterButton(NinaTour.everything, title: "Everything", symbol: "list.bullet", hint: "All three chapters in a row")
    }

    private func chapterButton(_ id: String, title: String, symbol: String, hint: String) -> some View {
        Button {
            onChapter(id)
        } label: {
            NinaButtonLabel("\(title) · \(steps(id))", symbol: symbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(NinaColor.accentInk)
        .accessibilityHint(hint)
    }

    // MARK: A chapter's end

    private func nextChoices(_ chapter: NinaTourChapter) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Button {
                onChapter(chapter.id)
            } label: {
                NinaButtonLabel("Continue with \(chapter.title)", symbol: chapter.symbol)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(NinaColor.actionFill)
            .accessibilityHint("\(chapter.summary), \(steps(chapter.id))")
            HStack(spacing: NinaSpace.m) {
                if let onBack {
                    Button("Back", action: onBack)
                        .buttonStyle(.borderless)
                }
                Spacer(minLength: 0)
                Button("Done", action: onClose)
                    .buttonStyle(.bordered)
            }
        }
    }

    /// "9 steps".
    private func steps(_ chapterID: String) -> String {
        let count = NinaTour.stepCount(chapter: chapterID)
        return count == 1 ? "1 step" : "\(count) steps"
    }
}
