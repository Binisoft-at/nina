import SwiftUI
import BinisoftKit
import NinaCore

// The tour in chapters (round 6). The kit's coach card (`TourCoachCard`) shows every step as
// before; Nina's own card takes its place where a chapter can be chosen: on Basics' welcome step
// (Basics, the Coach or everything) and at a chapter's end (the next chapter, or Done), and at the
// accessibility text sizes `TourStepCard` (the kit card's look, with room for its title and
// buttons). The chapters and runs are NinaCore's (`NinaTour.run`, NinaTour+Chapters.swift); this modifier is the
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
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The practice page's height: the large-text card keeps its instructions to part of it.
    @State private var pageHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                coachCard
            }
            // The whole page (with the card), so the limit doesn't change with the card's height.
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                pageHeight = height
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
            } else if typeSize.isAccessibilitySize {
                // The kit's card holds its title to one line and its buttons beside the progress
                // bar ("Tell Nina wh…", "Co…"): Nina's own card wraps the title and gives the
                // buttons their own line.
                TourStepCard(
                    symbol: step.symbol,
                    title: step.title,
                    instructions: step.instructions,
                    index: progress.index,
                    count: progress.steps.count,
                    isMet: progress.isMet,
                    primaryTitle: progress.primaryTitle,
                    primaryIsProminent: progress.primaryIsProminent,
                    maxInstructionsHeight: pageHeight > 0 ? pageHeight * 0.35 : nil,
                    onBack: progress.isFirst ? nil : { goBack() },
                    onNext: { advance() },
                    onClose: onClose
                )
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
            instructions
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

    /// The instructions in full. At the accessibility sizes, where the card is short of height
    /// (over the practice page's two-row log bar), they scroll inside the card where they don't
    /// fit, so the buttons below keep their two lines (a chapter over its step count) instead of
    /// being cut; only text that really goes on fades its last line. The other sizes keep the
    /// plain text: there the scrolling one was picked at exactly the text's height.
    @ViewBuilder
    private var instructions: some View {
        if typeSize.isAccessibilitySize {
            TourScrollingInstructions(text: step.instructions, index: index)
        } else {
            instructionsText
        }
    }

    private var instructionsText: some View {
        Text(step.instructions)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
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
                .fixedSize(horizontal: false, vertical: true)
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

    /// The labels keep their full height (two lines at the accessibility sizes, where a card short
    /// of room takes it from the instructions, which scroll), never cut to one line ("The Coach…").
    private var startChoices: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Button(action: onContinue) {
                NinaButtonLabel(withSteps("Start with \(NinaTour.basics.title)", NinaTour.basics.id), symbol: "play.fill")
                    .fixedSize(horizontal: false, vertical: true)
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
            NinaButtonLabel(withSteps(title, id), symbol: symbol)
                .fixedSize(horizontal: false, vertical: true)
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
                    .fixedSize(horizontal: false, vertical: true)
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

    /// "The Coach · 21 steps"; at the accessibility sizes (two centred lines) the count goes on its
    /// own line, so no line ends with a lone "·".
    private func withSteps(_ title: String, _ chapterID: String) -> String {
        typeSize.isAccessibilitySize ? "\(title)\n\(steps(chapterID))" : "\(title) · \(steps(chapterID))"
    }

    /// "9 steps".
    private func steps(_ chapterID: String) -> String {
        let count = NinaTour.stepCount(chapter: chapterID)
        return count == 1 ? "1 step" : "\(count) steps"
    }
}

/// Offers the instructions at most `limit` of height and takes only what they take
/// (`.frame(maxHeight:)` would grow to the limit whenever the card is offered more).
private struct TourInstructionsLimit: Layout {
    let limit: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(limited(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }

    private func limited(_ proposal: ProposedViewSize) -> ProposedViewSize {
        guard let limit else { return proposal }
        return ProposedViewSize(width: proposal.width, height: min(proposal.height ?? limit, limit))
    }
}

/// The instructions on the large-text cards (`TourChapterCard`, `TourStepCard`): the plain text
/// where it fits, else scrolling inside the card. Only text that really goes on fades its last
/// line (so a cut sentence looks unfinished) and gets room under it to scroll clear of the fade.
/// The scrolling one is also picked when the card offers a hair less than the text's height
/// (rounding); then nothing is out of sight, and it draws like the plain text, without the fade
/// on a last line that is all there.
private struct TourScrollingInstructions: View {
    let text: String
    /// The step: each one starts at the top.
    let index: Int

    /// The fade under instructions that scroll: about one line of the text.
    @ScaledMetric(relativeTo: .subheadline) private var fadeHeight: CGFloat = NinaSpace.l
    /// The text's own height and the scroll view's. Neither changes with the room under the text,
    /// so showing or hiding the fade can't flip the answer back.
    @State private var textHeight: CGFloat = 0
    @State private var boxHeight: CGFloat = 0

    /// More than a point of the text is out of sight.
    private var overflows: Bool { textHeight > boxHeight + 1 }

    var body: some View {
        ViewThatFits(in: .vertical) {
            plainText
            ScrollView {
                plainText
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        textHeight = height
                    }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                boxHeight = height
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.visible)
            // The last line fades out, so a cut sentence looks unfinished; at the end the text
            // scrolls clear of the fade.
            .contentMargins(.bottom, overflows ? fadeHeight : 0, for: .scrollContent)
            .mask {
                VStack(spacing: 0) {
                    Rectangle()
                    LinearGradient(colors: [Color.black, Color.black.opacity(overflows ? 0 : 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: fadeHeight)
                }
            }
            // Shows that the text goes on; each step starts at the top.
            .scrollIndicatorsFlash(onAppear: true)
            .id(index)
        }
    }

    private var plainText: some View {
        Text(text)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The kit's step card (`TourCoachCard`) at the accessibility text sizes: the same glass, symbol,
/// "Step 8 of 41", fold and ✕, with the title under them on as many lines as it needs, and the
/// progress bar over Back and the main button so "Continue" is never cut. The main button goes
/// above Back where the two don't fit side by side.
struct TourStepCard: View {
    let symbol: String
    let title: String
    let instructions: String
    let index: Int
    let count: Int
    let isMet: Bool
    let primaryTitle: String
    let primaryIsProminent: Bool
    /// The most the instructions may take (part of the page): longer ones scroll inside the card,
    /// so the card never fills the screen and keeps its gap under the navigation bar.
    var maxInstructionsHeight: CGFloat? = nil
    let onBack: (() -> Void)?
    let onNext: () -> Void
    let onClose: () -> Void

    @State private var isFolded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            header
            if !isFolded {
                TourInstructionsLimit(limit: maxInstructionsHeight) {
                    TourScrollingInstructions(text: instructions, index: index)
                }
                .transition(.opacity)
                ProgressView(value: Double(index + 1), total: Double(max(count, 1)))
                    .accessibilityLabel("Step \(index + 1) of \(count)")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: NinaSpace.m) {
                        backButton
                        Spacer(minLength: 0)
                        primaryButton
                    }
                    VStack(alignment: .leading, spacing: NinaSpace.s) {
                        primaryButton
                        backButton
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, NinaSpace.m)
        .floatingGlass(cornerRadius: 22)
        .padding(.horizontal, NinaSpace.m)
        .padding(.top, 6)
        .padding(.bottom, NinaSpace.xs)
        .sensoryFeedback(NinaHaptic.success, trigger: isMet) { _, new in new }
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: index)
    }

    /// The symbol, fold and ✕ on top, the title under them across the card's whole width (as
    /// `TourChapterCard`'s buddy header). VoiceOver reads the title first, then the buttons.
    private var header: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            HStack(spacing: 10) {
                Image(systemName: isMet ? "checkmark.circle.fill" : symbol)
                    .font(.title2)
                    .foregroundStyle(NinaColor.accent)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                Spacer(minLength: NinaSpace.xs)
                Button {
                    NinaMotion.animate(NinaMotion.snappy, reduceMotion: reduceMotion) { isFolded.toggle() }
                } label: {
                    Image(systemName: isFolded ? "chevron.down" : "chevron.up")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isFolded ? "Show Instructions" : "Hide Instructions")
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Close Tour")
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(isMet ? "Nice, that's it!" : title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Step \(index + 1) of \(count)")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilitySortPriority(1)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var backButton: some View {
        if let onBack {
            Button("Back", action: onBack)
                .buttonStyle(.borderless)
        }
    }

    /// Continue, Next or Done (prominent); Skip in the plain glass while the step is still to do.
    @ViewBuilder
    private var primaryButton: some View {
        if primaryIsProminent {
            Button(action: onNext) {
                Text(primaryTitle)
                    .fixedSize()
                    .frame(minWidth: 64)
            }
            .buttonStyle(.glassProminent)
            .tint(NinaColor.actionFill)
        } else {
            // Skipping is fine, but doing the step is the main path.
            Button(action: onNext) {
                Text(primaryTitle)
                    .fixedSize()
                    .frame(minWidth: 52)
            }
            .buttonStyle(.glass)
        }
    }
}
