import SwiftUI
import BinisoftKit
import NinaCore

// The pages of the measure pager (a new tape session in `MeasureSheet`, one site per page): the
// site page with its outline drawing, the big first reading with ±0.1 buttons, more readings when
// they're wanted, and the live tape estimate on the last page. The sheet itself (state, the start
// page, Next/Skip/Done and saving) is in BodySheets+Measure.swift.

/// One site of a new tape session: where the tape goes (a small outline drawing and the
/// landmark), the first reading as one big number that shows last time's value until a reading
/// is typed, the change since then, and the 2nd and 3rd readings when they're wanted.
struct BodySheetSitePage: View {
    let state: BodySheetSiteState
    let title: String
    let hint: String
    let sites: [BodySite]
    let measured: Set<BodySite>
    /// "Morning, Before eating"
    let conditions: String
    /// The tape estimate (last page only).
    let estimate: BodySheetEstimateLine?
    @Binding var texts: [String]
    @Binding var formula: String
    var focus: FocusState<BodySheetMeasureFocus?>.Binding
    /// Opens the start page (conditions, time, note).
    let showStart: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.l) {
                header
                heading
                // Smaller at accessibility text sizes: the bigger text needs the room, so the
                // reading and "Same as Last Time" stay above Skip / Next.
                BodySheetFigure(site: state.site)
                    .frame(height: typeSize.isAccessibilitySize ? 96 : 150)
                readingCard
                if let estimate {
                    BodySheetEstimateCard(line: estimate, formula: $formula)
                }
            }
            .padding()
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .background(NinaColor.screen)
    }

    // MARK: Header

    /// "2 of 6" and the conditions, then one segment per site (filled once measured). At
    /// accessibility text sizes they stay on one line when the conditions fit ("Later in the
    /// day"), which keeps the reading card above Skip / Next; when they don't, the conditions go
    /// under "2 of 6" and wrap, so they're never cut.
    private var header: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    headerLine
                    headerStack
                }
            } else {
                headerLine
            }
            if sites.count > 1 {
                BodySheetPagerDots(sites: sites, current: state.site, measured: measured)
            }
        }
    }

    /// "2 of 6" on the left, the conditions on the right, on one line.
    private var headerLine: some View {
        HStack(spacing: NinaSpace.s) {
            if sites.count > 1 { position }
            Spacer(minLength: NinaSpace.s)
            conditionsButton
                .lineLimit(1)
        }
    }

    /// The conditions under "2 of 6", wrapping (large text, when they don't fit beside it).
    private var headerStack: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            if sites.count > 1 { position }
            conditionsButton
                .fixedSize(horizontal: false, vertical: true)
        }
        // One site (no "1 of 6", no dots): still at the leading edge, not centred.
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var position: some View {
        Text(positionText)
            .font(NinaFont.label)
            .foregroundStyle(.secondary)
    }

    private var conditionsButton: some View {
        Button(action: showStart) {
            Label(conditions, systemImage: "checklist")
                .font(NinaFont.note)
        }
        .ninaLink()
        .accessibilityLabel("Conditions: \(conditions)")
        .accessibilityHint("Shows the measuring guide, conditions, time and note.")
    }

    /// "2 of 6"
    private var positionText: String {
        let index = (sites.firstIndex(of: state.site) ?? 0) + 1
        return "\(index) of \(sites.count)"
    }

    private var heading: some View {
        VStack(spacing: NinaSpace.xs) {
            Text(title)
                .font(.title2.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(hint)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Readings

    private var readingCard: some View {
        VStack(spacing: NinaSpace.m) {
            BodySheetBigReading(text: field(0), site: state.site, title: title, previous: state.previous?.value,
                                focus: focus)
            changeRow
            if state.fieldCount > 1 {
                extraReadings
            }
            if let message = state.message {
                Label {
                    Text(message)
                } icon: {
                    if state.isInvalid {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                }
                .font(NinaFont.note)
                .foregroundStyle(state.isInvalid ? NinaColor.alertInk : Color.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .ninaCard()
    }

    /// "Last 84.2 cm · 7 Jan" (with "Same as Last Time" while empty), then "−0.3 cm since 7 Jan".
    private var changeRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.m) {
                previousLine
                sameAsLast
            }
            VStack(spacing: NinaSpace.xs) {
                previousLine
                sameAsLast
            }
        }
    }

    private var previousLine: some View {
        Text(state.previousText ?? "No earlier value yet.")
            .font(NinaFont.rowDetail)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var sameAsLast: some View {
        if let previous = state.previous, BodySheetReadings.isEmpty(texts, at: 0) {
            Button("Same as Last Time") {
                setText(BodySheetNumber.cm(previous.value), at: 0)
            }
            .font(.subheadline.weight(.semibold))
            .ninaLink()
        }
    }

    private var extraReadings: some View {
        HStack(spacing: NinaSpace.m) {
            ForEach(1..<state.fieldCount, id: \.self) { index in
                BodySheetExtraReading(text: field(index), index: index, site: state.site, title: title,
                                      fallback: state.values.first ?? state.previous?.value, focus: focus,
                                      about: index == 1 ? readingsInfo : nil)
            }
        }
    }

    /// Why there is more than one reading: a full set's two, or the weekly re-check.
    private var readingsInfo: BodyPageInfo {
        BodyPageInfo.readings(twoReadings: state.base >= 2)
    }

    private func field(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < texts.count ? texts[index] : "" },
            set: { value in setText(value, at: index) }
        )
    }

    private func setText(_ value: String, at index: Int) {
        var list = texts
        while list.count <= index { list.append("") }
        list[index] = value
        texts = list
    }
}

/// The first reading of a site as one big number – the look of `BigNumberEntry` (rounded digits
/// in `NinaFont.entry`, − / + 0.1 cm that repeat when held and play a tick, VoiceOver adjusts in
/// 0.1 cm steps), with the pager's own focus so Next moves the keypad along. Empty, it shows last
/// time's value in grey (the Mac: not while it has the keyboard); the buttons then step from it.
struct BodySheetBigReading: View {
    @Binding var text: String
    let site: BodySite
    let title: String
    let previous: Double?
    var focus: FocusState<BodySheetMeasureFocus?>.Binding

    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = NinaFont.entrySize

    var body: some View {
        HStack(spacing: NinaSpace.m) {
            NinaStepButton(.decrease, label: "Minus 0.1 centimeters") { step(-0.1) }
            number
                .frame(maxWidth: .infinity)
            NinaStepButton(.increase, label: "Plus 0.1 centimeters") { step(0.1) }
        }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
            // iPhone/iPad: the prompt only sizes the field; last time's value is drawn over it in
            // secondary (`placeholderOverlay`). A prompt's own style is reduced again on top of
            // the placeholder grey – `.tertiary` came out at about 1.1:1, all but invisible.
            TextField(title, text: $text, prompt: prompt)
                .focused(focus, equals: BodySheetMeasureFocus(site: site, index: 0))
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(NinaFont.entry(size))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                .fixedSize()
                .accessibilityLabel("\(title) in centimeters")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: step(0.1)
                    case .decrement: step(-0.1)
                    default: break
                    }
                }
                .overlay { placeholderOverlay }
            Text("cm")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }

    /// The field's prompt: clear on iPhone/iPad (`placeholderOverlay` draws it); the Mac draws a
    /// prompt in its own placeholder grey whatever its style, so there it is the prompt alone –
    /// with the overlay on top too, "32.6" was drawn twice, nearly black, like a typed value.
    /// While the Mac's field has the keyboard and is empty, its caret sat in the middle of the
    /// grey "32.6" ("32|.6"): then the prompt is blank, as wide as "32.6", so the field keeps
    /// its size. "Last 32.6 cm" under it still shows last time's value.
    private var prompt: Text {
        #if os(macOS)
        Text(isFocusedAndEmpty ? BodySheetBigReading.blank(placeholder) : placeholder)
        #else
        Text(placeholder).foregroundStyle(Color.clear)
        #endif
    }

    #if os(macOS)
    /// The Mac: this field has the keyboard and nothing is typed yet.
    private var isFocusedAndEmpty: Bool {
        text.isEmpty && focus.wrappedValue == BodySheetMeasureFocus(site: site, index: 0)
    }

    /// The same width in spaces: a figure space for each digit (the entry font's digits all have
    /// that width), a punctuation space for the decimal separator.
    private static func blank(_ value: String) -> String {
        let spaces: [Character] = value.map { (character: Character) -> Character in
            character.isNumber ? "\u{2007}" : "\u{2008}"
        }
        return String(spaces)
    }
    #endif

    /// Last time's value in grey you can read while the field is empty, where the prompt sits
    /// (same font, centred in the field the prompt sized); taps go through to the field. Not on
    /// the Mac (`prompt`).
    @ViewBuilder
    private var placeholderOverlay: some View {
        #if !os(macOS)
        if text.isEmpty {
            Text(placeholder)
                .font(NinaFont.entry(size))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        #endif
    }

    /// Last time's value, else zero with the decimal separator people type here ("0.0", "0,0").
    private var placeholder: String {
        guard let previous else { return BodySheetNumber.text(0) }
        return BodySheetNumber.cm(previous)
    }

    private func step(_ amount: Double) {
        text = BodySheetNumber.stepped(text, by: amount, fallback: previous, range: site.plausibleRange)
    }
}

/// The 2nd or 3rd reading of a site. VoiceOver adjusts it in 0.1 cm steps (from the first
/// reading while it is empty).
struct BodySheetExtraReading: View {
    @Binding var text: String
    let index: Int
    let site: BodySite
    let title: String
    let fallback: Double?
    var focus: FocusState<BodySheetMeasureFocus?>.Binding
    /// The ⓘ next to the title (on the 2nd reading only).
    var about: BodyPageInfo?

    var body: some View {
        VStack(spacing: 4) {
            caption
            field
        }
    }

    @ViewBuilder
    private var caption: some View {
        let heading = Text(BodySheetReadings.readingTitle(index))
            .font(NinaFont.label)
            .foregroundStyle(.secondary)
        if let about {
            heading.info(about)
        } else {
            heading
        }
    }

    private var field: some View {
        // iPhone/iPad: the prompt only sizes the field; "cm" is drawn over it in secondary while it
        // is empty (the system's placeholder grey was 1.7 : 1 on the inner panel), like the big
        // number. The Mac draws a prompt in its own grey whatever its style, so there the prompt
        // alone – with the overlay too, "cm" was drawn twice and read like a typed value.
        TextField(BodySheetReadings.readingTitle(index), text: $text, prompt: prompt)
            .focused(focus, equals: BodySheetMeasureFocus(site: site, index: index))
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .labelsHidden()
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            .font(NinaFont.metricL)
            .accessibilityLabel("\(title), reading \(index + 1)")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(0.1)
                case .decrement: step(-0.1)
                default: break
                }
            }
            #if !os(macOS)
            .overlay {
                if text.isEmpty {
                    Text("cm")
                        .font(NinaFont.metricL)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            #endif
            .padding(.vertical, NinaSpace.s)
            .frame(maxWidth: .infinity)
            .background(NinaColor.inner, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
    }

    /// "cm": clear on iPhone/iPad (the overlay draws it), the Mac's own placeholder grey there.
    private var prompt: Text {
        #if os(macOS)
        Text("cm")
        #else
        Text("cm").foregroundStyle(Color.clear)
        #endif
    }

    private func step(_ amount: Double) {
        text = BodySheetNumber.stepped(text, by: amount, fallback: fallback, range: site.plausibleRange)
    }
}

/// One segment per site (the check-in's step header): the body tint once it has a value, the
/// current one darker, the rest faint.
struct BodySheetPagerDots: View {
    let sites: [BodySite]
    let current: BodySite
    let measured: Set<BodySite>

    var body: some View {
        HStack(spacing: NinaSpace.xs) {
            ForEach(sites) { site in
                Capsule()
                    .fill(color(for: site))
                    .frame(height: site == current ? 6 : 4)
            }
        }
        .frame(height: 6)
        .animation(NinaMotion.snappy, value: current)
        .accessibilityHidden(true)
    }

    private func color(for site: BodySite) -> Color {
        if measured.contains(site) { return NinaColor.body }
        return site == current ? Color.primary.opacity(0.45) : Color.secondary.opacity(0.2)
    }
}

/// The live tape estimate of body fat on the last page (worked out, never saved).
struct BodySheetEstimateCard: View {
    let line: BodySheetEstimateLine
    @Binding var formula: String

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.s) {
            Text("Tape estimate")
                .font(NinaFont.label)
                .foregroundStyle(.secondary)
                .info(BodyPageInfo.tapeEstimate)
            content
            Text(line.footer)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ninaCard()
    }

    @ViewBuilder
    private var content: some View {
        switch line {
        case .value(let bodyFat):
            MetricText(value: Fmt.number(bodyFat, decimals: 1), unit: "% body fat", font: NinaFont.metricM, numericValue: bodyFat)
        case .needsHeight:
            Text("Add your height in Goals & Plan to see a body-fat estimate from your tape values.")
        case .needsFormula:
            Picker("Formula", selection: $formula) {
                Text("Choose").tag("")
                ForEach(NavyBodyFat.Formula.allCases) { option in
                    Text(option.title).tag(option.rawValue)
                }
            }
        case .needsSites(let missing):
            Text(BodySheetEstimateLine.sitesText(missing))
        case .implausible:
            Text("These values don't give a plausible estimate – a typo?")
        }
    }
}

// MARK: - Outline drawing

/// A simple front outline of a person with the spot of a site highlighted. It is drawn as in the
/// mirror you measure in: the right arm, thigh and calf are on the right.
struct BodySheetFigure: View {
    let site: BodySite

    var body: some View {
        ZStack {
            BodySheetOutline()
                .stroke(Color.secondary.opacity(0.6),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            BodySheetSpot(site: site)
                .stroke(NinaColor.body.opacity(0.25), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            BodySheetSpot(site: site)
                .stroke(NinaColor.body, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
        .aspectRatio(0.5, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Maps points of a 100 × 200 drawing into a rect.
struct BodySheetFigureScale {
    let rect: CGRect

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: rect.minX + x / 100 * rect.width, y: rect.minY + y / 200 * rect.height)
    }

    func box(_ x: CGFloat, _ y: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
        CGRect(origin: point(x, y), size: CGSize(width: width / 100 * rect.width, height: height / 200 * rect.height))
    }
}

/// The outline: head, torso and legs in one line, and the two arms.
struct BodySheetOutline: Shape {
    func path(in rect: CGRect) -> Path {
        BodySheetFigureDrawing.outline(in: rect)
    }
}

/// The highlighted spot of a site: a line across the outline at its height.
struct BodySheetSpot: Shape {
    let site: BodySite

    func path(in rect: CGRect) -> Path {
        BodySheetFigureDrawing.spot(site, in: rect)
    }
}

/// The paths of the outline drawing (plain functions, no view).
enum BodySheetFigureDrawing {
    static func outline(in rect: CGRect) -> Path {
        let scale = BodySheetFigureScale(rect: rect)
        var path = Path()
        path.addEllipse(in: scale.box(40, 2, width: 20, height: 20))
        addBody(to: &path, scale)
        addArm(to: &path, scale, mirrored: false)
        addArm(to: &path, scale, mirrored: true)
        return path
    }

    static func spot(_ site: BodySite, in rect: CGRect) -> Path {
        let scale = BodySheetFigureScale(rect: rect)
        let spot = line(for: site)
        var path = Path()
        path.move(to: scale.point(spot.from, spot.y))
        path.addLine(to: scale.point(spot.to, spot.y))
        return path
    }

    /// Where the line goes in the 100 × 200 drawing: its height and its left and right end.
    static func line(for site: BodySite) -> (y: CGFloat, from: CGFloat, to: CGFloat) {
        switch site {
        case .neck: return (27, 43, 57)
        case .chest: return (50, 27, 73)
        case .waistNarrow: return (63, 31, 69)
        case .waist: return (72, 32, 68)
        case .hip: return (93, 28, 72)
        case .arm: return (58, 70, 82)
        case .armLeft: return (58, 18, 30)
        case .armFlexed: return (54, 70, 82)
        case .thigh: return (122, 51, 69)
        case .thighLeft: return (122, 31, 49)
        case .calf: return (160, 51, 65)
        case .calfLeft: return (160, 35, 49)
        }
    }

    /// Down the right side from the neck to the right foot, up the inside legs, down to the left
    /// foot and up the left side to the neck.
    private static func addBody(to path: inout Path, _ scale: BodySheetFigureScale) {
        path.move(to: scale.point(55, 22))
        path.addLine(to: scale.point(55, 29))
        path.addQuadCurve(to: scale.point(72, 37), control: scale.point(70, 30))
        path.addLine(to: scale.point(71, 52))
        path.addQuadCurve(to: scale.point(66, 70), control: scale.point(66, 60))
        path.addQuadCurve(to: scale.point(70, 94), control: scale.point(71, 82))
        path.addLine(to: scale.point(66, 138))
        path.addLine(to: scale.point(61, 188))
        path.addLine(to: scale.point(64, 194))
        path.addLine(to: scale.point(52, 194))
        path.addLine(to: scale.point(52, 138))
        path.addLine(to: scale.point(50, 106))
        path.addLine(to: scale.point(48, 138))
        path.addLine(to: scale.point(48, 194))
        path.addLine(to: scale.point(36, 194))
        path.addLine(to: scale.point(39, 188))
        path.addLine(to: scale.point(34, 138))
        path.addLine(to: scale.point(30, 94))
        path.addQuadCurve(to: scale.point(34, 70), control: scale.point(29, 82))
        path.addQuadCurve(to: scale.point(29, 52), control: scale.point(34, 60))
        path.addLine(to: scale.point(28, 37))
        path.addQuadCurve(to: scale.point(45, 29), control: scale.point(30, 30))
        path.addLine(to: scale.point(45, 22))
    }

    /// An arm hanging from the shoulder (the right one, or mirrored the left one).
    private static func addArm(to path: inout Path, _ scale: BodySheetFigureScale, mirrored: Bool) {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            scale.point(mirrored ? 100 - x : x, y)
        }
        path.move(to: point(73, 38))
        path.addQuadCurve(to: point(83, 100), control: point(81, 62))
        path.addQuadCurve(to: point(77, 100), control: point(80, 104))
        path.addQuadCurve(to: point(71, 52), control: point(76, 70))
    }
}
