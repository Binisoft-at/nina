import SwiftUI
import NinaCore

// The screens the Today and Coach pages open: the day types, the weigh-in and the weekly tape
// with the Digital Crown (0.1 kg or 0.1 cm per detent, big rounded digits on a body-tinted
// background), and the Undo bar every page shows after a write.

/// Numbers in the person's locale with fixed decimals ("74.6", "74,6").
enum WatchNumber {
    static func fixed(_ value: Double, _ decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)))
    }
}

/// "✓ Creatine done  [Undo]" or "✓ Added Skyr · 180 kcal  [Undo]" for a few seconds after a write,
/// floating at the bottom of the page. Never on the double tap: an Undo is always a deliberate tap.
struct WatchUndoBar: View {
    let undo: WatchUndo

    @Environment(WatchModel.self) private var model

    var body: some View {
        HStack(spacing: NinaSpace.xs + 2) {
            Image(systemName: undo.symbol)
                .foregroundStyle(ForestStyle.brand)
            Text(undo.message)
                .foregroundStyle(ForestStyle.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: NinaSpace.xxs)
            Button {
                model.performUndo()
            } label: {
                Text("Undo")
                    .fontWeight(.semibold)
                    .foregroundStyle(NinaColor.forestDeep)
                    .padding(.horizontal, NinaSpace.m - 2)
                    .padding(.vertical, NinaSpace.xs + 2)
                    .background(ForestStyle.brand, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Undo")
        }
        .font(.caption2)
        .padding(.leading, NinaSpace.m - 2)
        .padding(.trailing, NinaSpace.xs)
        .padding(.vertical, NinaSpace.xs)
        .ninaGlass(in: Capsule())
    }
}

// MARK: - Day types

/// Every day type with the day's kcal and the flexible count; "Back to Schedule" for a day set by
/// hand. Picking writes the day-type mark like the phone's chip menu.
struct WatchDayTypeList: View {
    let day: DayKey
    let chip: CoachBoard.Chip

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                ForEach(chip.options) { option in
                    Button {
                        pick(option)
                    } label: {
                        WatchDayTypeRow(option: option, detail: detail(option))
                    }
                }
            } footer: {
                Text(chip.isManual ? "Picked by hand for this day." : "From your schedule.")
            }
            if chip.isManual {
                Section {
                    Button {
                        model.setDayType(nil, on: day)
                        dismiss()
                    } label: {
                        Label("Back to Schedule", systemImage: "calendar.badge.clock")
                    }
                }
            }
        }
        .navigationTitle("Day Type")
        .containerBackground(WatchStyle.background, for: .navigation)
    }

    private func detail(_ option: CoachBoard.ChipOption) -> String {
        WatchCoach.optionDetail(option) { Fmt.energy($0) }
    }

    private func pick(_ option: CoachBoard.ChipOption) {
        if !option.isSelected { model.setDayType(option.id, on: day) }
        dismiss()
    }
}

private struct WatchDayTypeRow: View {
    let option: CoachBoard.ChipOption
    let detail: String

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text([option.emoji, option.name].filter { !$0.isEmpty }.joined(separator: " "))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(ForestStyle.secondary)
            }
            Spacer(minLength: 4)
            if option.isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(ForestStyle.brand)
            }
        }
        .accessibilityAddTraits(option.isSelected ? .isSelected : [])
    }
}

// MARK: - Weigh-in

/// The weight with the Digital Crown, 0.1 kg per detent from the last weight typed in Nina; Save
/// logs it now (Undo at the bottom of the Coach page). A weight far from the 7-day average says so first.
struct WatchWeighInView: View {
    let latest: Double?
    let reference: Double?

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kilograms: Double
    /// The Crown turns the number right away (it would scroll the page otherwise).
    @FocusState private var numberFocused: Bool

    init(start: Double, latest: Double?, reference: Double?) {
        self.latest = latest
        self.reference = reference
        _kilograms = State(initialValue: start)
    }

    private var range: ClosedRange<Double> { WeightSignal.plausibleRange }
    private var value: Double { WatchCoach.snapped(kilograms, in: range) }

    /// Scrolls at large text sizes; Save sits in the bottom bar (a double tap saves too).
    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.xs) {
                number
                hint
            }
            .padding(.horizontal, NinaSpace.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle("Weigh In")
        .containerBackground(WatchStyle.bodyBackground, for: .navigation)
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(action: save) {
                    Label("Save", systemImage: "checkmark")
                }
                .tint(NinaColor.actionFill)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Save")
            }
        }
        .onAppear { numberFocused = true }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs + 1) {
            Text(WatchNumber.fixed(value, 1))
                .font(NinaFont.entry(42))
                .foregroundStyle(ForestStyle.primary)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: value))
            Text("kg")
                .font(.headline)
                .foregroundStyle(ForestStyle.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, NinaSpace.xs)
        .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .privacySensitive()
        .focusable()
        .focused($numberFocused)
        .digitalCrownRotation($kilograms, from: range.lowerBound, through: range.upperBound, by: WatchCoach.step,
                              sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weight")
        .accessibilityValue(Fmt.kilograms(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: kilograms = WatchCoach.stepped(kilograms, by: 1, in: range)
            case .decrement: kilograms = WatchCoach.stepped(kilograms, by: -1, in: range)
            default: break
            }
        }
    }

    /// "Last 74.2 kg", or how far it is from the 7-day average when that looks like a typo.
    private var hint: some View {
        let sanity = WeightSignal.sanity(value, reference: reference)
        var text = latest.map { "Last \(Fmt.kilograms($0))" } ?? "Turn the Crown"
        var isWarning = false
        if case .typo(let average) = sanity {
            text = "\(Fmt.kilograms(abs(value - average))) from your 7-day average – sure?"
            isWarning = true
        }
        return Text(text)
            .font(.caption2)
            .foregroundStyle(isWarning ? NinaColor.outside : ForestStyle.secondary)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .privacySensitive()
    }

    private func save() {
        model.logWeight(value)
        dismiss()
    }
}

// MARK: - Weekly tape

/// The weekly tape sites one at a time with the Digital Crown, 0.1 cm per detent from the site's
/// last reading. Save keeps the value (one record for the session, conditions set automatically)
/// and moves to the next site; Skip moves on without one.
struct WatchMeasureView: View {
    let records: [BodyTapeRecord]
    let day: DayKey

    @Environment(WatchModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var flow: WatchCoach.TapeFlow
    @State private var centimeters: Double
    /// The session's record once the first site is saved.
    @State private var record: BodyMeasurement?
    @State private var started: Date?

    init(sites: [BodySite], records: [BodyTapeRecord], day: DayKey) {
        let flow = WatchCoach.TapeFlow(sites: sites)
        self.records = records
        self.day = day
        _flow = State(initialValue: flow)
        _centimeters = State(initialValue: WatchMeasureView.start(flow.current, records: records, day: day))
    }

    static func start(_ site: BodySite?, records: [BodyTapeRecord], day: DayKey) -> Double {
        guard let site else { return 0 }
        return WatchCoach.startGirth(site, previous: WatchCoach.previousGirth(site, in: records, onOrBefore: day)?.value)
    }

    var body: some View {
        Group {
            if let site = flow.current {
                WatchMeasurePage(site: site, centimeters: $centimeters, previous: previous(site), day: day,
                                 hasNext: flow.next != nil, save: save, skip: skip)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(ForestStyle.brand)
            }
        }
        .navigationTitle(flow.progress ?? "Measure")
        .containerBackground(WatchStyle.bodyBackground, for: .navigation)
    }

    private func previous(_ site: BodySite) -> GirthReading? {
        WatchCoach.previousGirth(site, in: records, onOrBefore: day)
    }

    private func save() {
        guard flow.current != nil else { return }
        flow.save(centimeters)
        let time = started ?? Date()
        started = time
        record = model.saveTape(flow.values, into: record, message: flow.savedText ?? "Measurements saved", time: time)
        moveOn()
    }

    private func skip() {
        flow.skip()
        moveOn()
    }

    private func moveOn() {
        if let next = flow.current {
            centimeters = WatchMeasureView.start(next, records: records, day: day)
        } else {
            dismiss()
        }
    }
}

/// One site: its name, the value with the Crown, the change since last time (or a nudge), Save
/// and Skip.
private struct WatchMeasurePage: View {
    let site: BodySite
    @Binding var centimeters: Double
    let previous: GirthReading?
    let day: DayKey
    let hasNext: Bool
    let save: () -> Void
    let skip: () -> Void

    /// The Crown turns the number right away (it would scroll the page otherwise).
    @FocusState private var numberFocused: Bool

    private var range: ClosedRange<Double> { site.plausibleRange }
    private var value: Double { WatchCoach.snapped(centimeters, in: range) }

    /// Scrolls at large text sizes; Skip and Save sit in the bottom bar (a double tap saves).
    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.xs - 1) {
                Text(site.hasSides && !site.isLeft ? "\(site.title) (right)" : site.title)
                    .font(.headline)
                    .foregroundStyle(ForestStyle.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                number
                note
            }
            .padding(.horizontal, NinaSpace.xs)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                if hasNext {
                    Button(action: skip) {
                        Label("Skip", systemImage: "forward")
                    }
                    .accessibilityLabel("Skip")
                }
                Spacer()
                Button(action: save) {
                    Label("Save", systemImage: "checkmark")
                }
                .tint(NinaColor.actionFill)
                .handGestureShortcut(.primaryAction)
                .accessibilityLabel("Save")
            }
        }
        .onAppear { numberFocused = true }
        .onChange(of: site) { _, _ in numberFocused = true }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xxs + 1) {
            Text(WatchNumber.fixed(value, 1))
                .font(NinaFont.entry(40))
                .foregroundStyle(ForestStyle.primary)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: value))
            Text("cm")
                .font(.headline)
                .foregroundStyle(ForestStyle.secondary)
        }
        .frame(maxWidth: .infinity)
        .background(WatchStyle.fill, in: .rect(cornerRadius: NinaRadius.inner, style: .continuous))
        .privacySensitive()
        .focusable()
        .focused($numberFocused)
        .digitalCrownRotation($centimeters, from: range.lowerBound, through: range.upperBound, by: WatchCoach.step,
                              sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(site.title)
        .accessibilityValue("\(WatchNumber.fixed(value, 1)) cm")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: centimeters = WatchCoach.stepped(centimeters, by: 1, in: range)
            case .decrement: centimeters = WatchCoach.stepped(centimeters, by: -1, in: range)
            default: break
            }
        }
    }

    /// "−0.3 cm since 7 Jan", or a nudge when it moved a lot.
    private var note: some View {
        var text = "First reading"
        var isWarning = false
        if let previous {
            let date = Fmt.shortDay(previous.day)
            switch WatchCoach.girthNote(value, previous: previous, on: day) {
            case .jump:
                text = "Over 3 cm from \(date) – same spot?"
                isWarning = true
            case .recheck:
                text = "Over 1 cm from last time – measure again to be sure"
                isWarning = true
            case .ok:
                text = "\(WatchCoach.signed(value - previous.value, 1, number: WatchNumber.fixed)) cm since \(date)"
            }
        }
        return Text(text)
            .font(.caption2)
            .foregroundStyle(isWarning ? NinaColor.outside : ForestStyle.secondary)
            .multilineTextAlignment(.center)
            .lineLimit(3)
    }
}
