import SwiftUI
import NinaCore
#if os(iOS) || os(watchOS)
import WidgetKit
#endif

// The widget and complication faces (round 6): plain views that take the family, the rendering
// mode and the snapshot as parameters. The widget extensions (Widgets/Sources) put them in their
// timelines; the app draws them in frames for `-Demo -DemoScreen widgets` (WidgetFacesPage), so CI
// screenshots show every face. No WidgetKit type in a parameter, so the Mac app compiles them too
// (Shared/UI is in every target); `faceAccentable()` is WidgetKit's `widgetAccentable()` where it
// exists. The Coach faces are in WidgetFaces+Coach.swift.

/// Which face: the Home Screen sizes and the Lock Screen / watch face families.
enum WidgetFaceFamily: String, CaseIterable, Sendable {
    case small, medium, large, circular, rectangular, inline

    /// Lock Screen and watch face families: no background of their own.
    var isAccessory: Bool { self == .circular || self == .rectangular || self == .inline }
}

/// How the system draws a face: full colour (Home Screen, colour watch faces), accented (tinted
/// Home Screen and watch faces: the accentable parts in one tint, the rest white) or vibrant (the
/// Lock Screen: monochrome over the wallpaper). Outside full colour, emoji become SF Symbols (the
/// system would draw them grey) and colour carries nothing.
enum WidgetFaceMode: String, CaseIterable, Sendable {
    case fullColor, accented, vibrant

    var isFullColor: Bool { self == .fullColor }
}

enum WidgetFace {
    /// The Today widget's kind (`TodayWidget`): the app reloads it when the coach's next open
    /// check changes (CoachWidgetFeed). All kinds: NinaCore `WidgetKinds`.
    static let todayKind = WidgetKinds.today
    /// The Water widget's kind (`WaterWidget`).
    static let waterKind = WidgetKinds.water

    /// A nina:// link: "add", "today", "weigh". Not "water" for a tap that should only open Nina:
    /// nina://water adds a glass in the app (with Undo).
    static func url(_ path: String) -> URL {
        URL(string: "\(AppInfo.urlScheme)://\(path)") ?? URL(string: "\(AppInfo.urlScheme)://today")!
    }

    /// The link of a coach snapshot's tap target (nina://check/creatine opens Nina and ticks it).
    static func url(_ link: CoachSnapshot.Link) -> URL {
        URL(string: link.url(scheme: AppInfo.urlScheme)) ?? url("today")
    }
}

/// Colours on Nina's forest brand surface (Home Screen widgets, the watch pages): white words,
/// lime for the brand, a state's colour only in its symbol – the word next to it stays white.
/// White at 78 % keeps 4.5 : 1 on forest for secondary text (the system's secondary doesn't).
enum ForestStyle {
    static let primary = Color.white
    static let secondary = Color.white.opacity(0.78)
    /// An empty ring or bar track on forest.
    static let track = Color.white.opacity(0.14)
    /// A tile or capsule on forest.
    static let fill = Color.white.opacity(0.14)
    /// The brand colour on forest: lime (5.67 : 1).
    static var brand: Color { NinaColor.lime }

    /// A state's symbol colour on forest.
    static func symbol(_ tone: NinaTone) -> Color {
        switch tone {
        case .onTrack: NinaColor.lime
        case .outside: NinaColor.outside
        case .under: NinaColor.under
        case .alert: NinaColor.alert
        case .body: NinaColor.body
        case .neutral: ForestStyle.secondary
        }
    }
}

extension View {
    /// WidgetKit's `widgetAccentable()`: in an accented face this part takes the tint. Nothing
    /// in the app (the Mac has no widgets).
    @ViewBuilder
    func faceAccentable(_ isAccentable: Bool = true) -> some View {
        #if os(iOS) || os(watchOS)
        widgetAccentable(isAccentable)
        #else
        self
        #endif
    }

    /// The face's text colours: dark appearance (white words, the dark values of Nina's colours,
    /// which are made for dark surfaces like forest and the Lock Screen).
    func faceSurface() -> some View {
        environment(\.colorScheme, .dark)
    }
}

/// The background of a Home Screen face: the forest gradient (the system takes it away on the
/// Lock Screen, on watch faces and in tinted modes).
struct WidgetFaceBackground: View {
    var body: some View {
        NinaColor.forestGradient
    }
}

// MARK: - Today

/// The numbers a Today face shows, from the snapshot.
struct TodayFaceText {
    let snapshot: TodaySnapshot

    var remaining: Double { snapshot.remaining }
    var isOver: Bool { remaining < 0 }
    /// "1,240" left or "120" over – the word next to it says which.
    var amount: String { Fmt.number(abs(remaining).rounded(), decimals: 0) }
    /// "+120" when over (faces without the word).
    var signed: String { isOver ? "+" + amount : amount }
    /// "kcal left" / "kcal over" (Nina always shows kcal).
    var word: String { isOver ? "kcal over" : "kcal left" }
    /// "1,240 kcal left".
    var leftLine: String { "\(amount) \(word)" }
    /// "🏋️ 1,240 kcal left" (without a day type no emoji).
    var prefixedLeftLine: String { snapshot.dayTypePrefix + leftLine }
    /// The day type's emoji; nil without one.
    var emoji: String? {
        guard let emoji = snapshot.dayTypeEmoji, !emoji.isEmpty else { return nil }
        return emoji
    }
    /// The day type's symbol; nil without a day type.
    var daySymbol: String? { DayTypeSymbol.symbol(emoji: snapshot.dayTypeEmoji, name: snapshot.dayTypeName) }
    /// The symbol for faces that always show one: the day type's, else a fork and knife.
    var symbol: String { daySymbol ?? DayTypeSymbol.food }
    /// "P 82/140 · C 130 · F 41".
    var focusLine: String { snapshot.focusLine { Fmt.number($0) } }
    var fraction: Double { snapshot.fraction }

    /// The priorities as meters (energy and water left out: the ring and the water line show them).
    func meters(limit: Int) -> [MacroMeter] {
        snapshot.focusValues(limit: limit).map { (item: TodaySnapshot.FocusValue) -> MacroMeter in
            MacroMeter(item.nutrient, value: item.value, target: item.goal)
        }
    }

    /// VoiceOver: "1,240 kilocalories left of 2,100".
    var spoken: String {
        "\(amount) kilocalories \(isOver ? "over" : "left") of \(Fmt.number(snapshot.energyGoal.rounded(), decimals: 0))"
    }
}

/// Today's numbers: the calorie ring with what's left, the priorities, water and the next thing
/// to do. `nextCheck`: the coach's next open check; `weighIn`: the coach's weigh-in is open (nil:
/// unknown); `undo`: the Undo of a food just logged from a widget; `date`: the moment shown (the
/// meal of the hour); `surface`: what the face sits on (forest, nil without a background: StandBy,
/// clear glass); `isEmpty`: the app hasn't written anything yet.
struct TodayFace: View {
    let snapshot: TodaySnapshot
    let family: WidgetFaceFamily
    var mode: WidgetFaceMode = .fullColor
    var nextCheck: CoachSnapshot.Check? = nil
    var weighIn: Bool? = nil
    var undo: WidgetUndoOffer? = nil
    var date: Date = Date()
    var surface: Color? = NinaColor.forest
    var isEmpty: Bool = false

    init(snapshot: TodaySnapshot, family: WidgetFaceFamily, mode: WidgetFaceMode = .fullColor,
         nextCheck: CoachSnapshot.Check? = nil, weighIn: Bool? = nil, undo: WidgetUndoOffer? = nil, date: Date = Date(),
         surface: Color? = NinaColor.forest, isEmpty: Bool = false) {
        self.snapshot = snapshot
        self.family = family
        self.mode = mode
        self.nextCheck = nextCheck
        self.weighIn = weighIn
        self.undo = undo
        self.date = date
        self.surface = surface
        self.isEmpty = isEmpty
    }

    private var text: TodayFaceText { TodayFaceText(snapshot: snapshot) }

    var body: some View {
        face
            .faceSurface()
    }

    @ViewBuilder
    private var face: some View {
        if isEmpty {
            TodayEmptyFace(family: family, mode: mode)
        } else {
            switch family {
            case .small:
                TodaySmallFace(text: text, mode: mode, surface: surface)
            case .medium:
                TodayMediumFace(text: text, mode: mode, surface: surface, capsule: capsule, addURL: addURL)
            case .large:
                TodayLargeFace(snapshot: snapshot, mode: mode, surface: surface, nextCheck: nextCheck, undo: undo, date: date)
            case .circular:
                TodayCircularFace(text: text, mode: mode)
            case .rectangular:
                TodayRectangularFace(text: text, mode: mode, surface: surface)
            case .inline:
                TodayInlineFace(text: text, mode: mode)
            }
        }
    }

    /// The action line at `date`.
    private var capsule: WidgetCapsule {
        WidgetCapsule.at(date, snapshot: snapshot, undo: undo, weighIn: weighIn, nextCheck: nextCheck)
    }

    /// Log Food on the meal of the hour.
    private var addURL: URL {
        WidgetFace.ninaURL(snapshot.addLink(at: date))
    }
}

/// Before the app wrote anything: "Open Nina to start today".
private struct TodayEmptyFace: View {
    let family: WidgetFaceFamily
    let mode: WidgetFaceMode

    var body: some View {
        switch family {
        case .inline:
            Label("Open Nina", systemImage: DayTypeSymbol.food)
        case .circular:
            ZStack {
                AccessoryWidgetBackdrop()
                Image(systemName: DayTypeSymbol.food)
                    .font(.title3.weight(.semibold))
                    .faceAccentable()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Open Nina to start today")
        case .rectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("Nina", systemImage: DayTypeSymbol.food)
                    .font(.headline)
                    .faceAccentable()
                Text("Open Nina to start today.")
                    .font(.caption)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Image(systemName: DayTypeSymbol.food)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.brand : Color.primary)
                    .faceAccentable()
                Spacer(minLength: 0)
                Text("Open Nina to start today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text("Your calories, water and next meal show up here.")
                    .font(.caption)
                    .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// The round backdrop of a circular Lock Screen face (WidgetKit's `AccessoryWidgetBackground`
/// where it exists).
struct AccessoryWidgetBackdrop: View {
    var body: some View {
        #if os(iOS) || os(watchOS)
        AccessoryWidgetBackground()
        #else
        Circle().fill(Color.primary.opacity(0.15))
        #endif
    }
}

/// The calorie ring (the icon's gradient) with the number in its centre, as on Today. Planned
/// food shows as beads ahead of the arc (full colour only). `surface`: the ring's track and the
/// over lap's gap are drawn on it; nil leaves them out (StandBy, clear glass).
struct TodayFaceRing: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode
    let diameter: CGFloat
    var surface: Color? = NinaColor.forest
    var showsPlanned: Bool = true

    init(text: TodayFaceText, mode: WidgetFaceMode, diameter: CGFloat, surface: Color? = NinaColor.forest,
         showsPlanned: Bool = true) {
        self.text = text
        self.mode = mode
        self.diameter = diameter
        self.surface = surface
        self.showsPlanned = showsPlanned
    }

    /// (eaten + planned) / goal, for the beads; 0 without planned food or outside full colour.
    private var planned: Double {
        let snapshot = text.snapshot
        guard showsPlanned, mode.isFullColor, let more = snapshot.plannedEnergy, more > 0, snapshot.energyGoal > 0 else { return 0 }
        return (max(0, snapshot.energy) + more) / snapshot.energyGoal
    }

    var body: some View {
        ZStack {
            if mode.isFullColor, surface != nil {
                Circle()
                    .stroke(ForestStyle.track, lineWidth: diameter * 0.1)
            }
            ProgressRing(progress: text.fraction, lineWidth: diameter * 0.1, planned: planned,
                         gapColor: mode.isFullColor ? (surface ?? Color.clear) : Color.clear)
                .faceAccentable()
            centre
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
    }

    private var centre: some View {
        VStack(spacing: 0) {
            dayMark
            Text(text.amount)
                .font(NinaFont.hero(diameter * 0.27))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: abs(text.remaining)))
                .faceInvalidatable()
            Text(text.word)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, diameter * 0.14)
    }

    /// The day type above the number: its emoji in colour, its symbol in tinted modes.
    @ViewBuilder
    private var dayMark: some View {
        if mode.isFullColor, let emoji = text.emoji {
            Text(emoji)
                .font(.caption)
        } else if let symbol = text.daySymbol {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
                .faceAccentable()
        }
    }
}

/// "Protein          82 /140 g" over a 4 pt bar.
struct WidgetMeterLine: View {
    let meter: MacroMeter
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: NinaSpace.xs) {
                Text(meter.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                Spacer(minLength: NinaSpace.xs)
                WidgetMeterValue(meter: meter, mode: mode)
            }
            MeterBar(fraction: meter.fraction, fill: mode.isFullColor ? meter.barColor : Color.primary, height: 4)
                .faceAccentable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spoken)
    }
}

/// One column of the medium face: a dot and the name, the value, a 4 pt bar.
struct WidgetMeterColumn: View {
    let meter: MacroMeter
    let mode: WidgetFaceMode

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            HStack(spacing: NinaSpace.xs) {
                Circle()
                    .fill(mode.isFullColor ? meter.fill : Color.primary)
                    .frame(width: 6, height: 6)
                Text(meter.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(mode.isFullColor ? ForestStyle.secondary : Color.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            WidgetMeterValue(meter: meter, mode: mode)
            MeterBar(fraction: meter.fraction, fill: mode.isFullColor ? meter.barColor : Color.primary, height: 4)
                .faceAccentable()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(meter.spoken)
    }
}

/// "82 /140 g", "34 +12 g" past a limit.
struct WidgetMeterValue: View {
    let meter: MacroMeter
    let mode: WidgetFaceMode

    private var tail: String {
        if meter.isOverLimit, let over = meter.overText { return " " + over }
        return " " + meter.targetText
    }

    private var tailColor: Color {
        if meter.isOverLimit, mode.isFullColor { return NinaColor.outside }
        return mode.isFullColor ? ForestStyle.secondary : Color.secondary
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(meter.valueText)
                .font(.system(.subheadline, design: .rounded, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.primary)
            Text(tail)
                .font(.caption2.weight(.medium))
                .foregroundStyle(tailColor)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// Home Screen, small: the ring and the first priority.
private struct TodaySmallFace: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode
    let surface: Color?

    var body: some View {
        VStack(spacing: NinaSpace.s) {
            TodayFaceRing(text: text, mode: mode, diameter: 96, surface: surface)
            if let meter = text.meters(limit: 1).first {
                WidgetMeterLine(meter: meter, mode: mode)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Home Screen, medium: the ring; three priorities; the action line (the next thing with its
/// one-tap button, a check to tick, Undo); water with + and Log Food.
private struct TodayMediumFace: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode
    let surface: Color?
    let capsule: WidgetCapsule
    let addURL: URL

    var body: some View {
        HStack(spacing: NinaSpace.l) {
            TodayFaceRing(text: text, mode: mode, diameter: 104, surface: surface)
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                meters
                Spacer(minLength: 0)
                TodayActionCapsule(capsule: capsule, snapshot: text.snapshot, mode: mode)
                TodayWaterRow(snapshot: text.snapshot, mode: mode, addURL: addURL)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var meters: some View {
        HStack(alignment: .top, spacing: NinaSpace.s) {
            ForEach(text.meters(limit: 3)) { (meter: MacroMeter) in
                WidgetMeterColumn(meter: meter, mode: mode)
            }
        }
    }
}

/// Lock Screen and watch face, circular: the ring as a gauge, the day type's symbol, the number.
private struct TodayCircularFace: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode

    var body: some View {
        gauge
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private var gauge: some View {
        let base = Gauge(value: min(max(text.fraction, 0), 1)) {
            Image(systemName: text.symbol)
        } currentValueLabel: {
            Text(text.signed)
                .minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircular)
        if mode.isFullColor {
            base.tint(Gradient(colors: NinaColor.ringColors))
        } else {
            base.faceAccentable()
        }
    }
}

/// Lock Screen and watch face, rectangular: the rings (energy and protein) with the day type's
/// symbol inside, "890 kcal left", the priorities and the next planned meal. Text only where the
/// rings don't fit; on a dimmed watch face (always on) the rings show a track only.
private struct TodayRectangularFace: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode
    let surface: Color?

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.s) {
                rings
                // An ideal width of its own: ViewThatFits measures the ideal size, and the lines'
                // full text would never leave room for the rings (they shrink to fit instead).
                // The rings carry the day type's symbol, so the headline has no emoji here.
                lines(prefixed: false)
                    .frame(minWidth: 100, idealWidth: 100, maxWidth: .infinity, alignment: .leading)
            }
            lines(prefixed: mode.isFullColor)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([text.spoken, text.focusLine, text.snapshot.nextPlanned].compactMap { $0 }.joined(separator: ". "))
    }

    private var rings: some View {
        ZStack {
            if isLuminanceReduced {
                Circle()
                    .stroke(Color.primary.opacity(0.3), lineWidth: 5)
                    .padding(2.5)
            } else {
                ConcentricRings(text.snapshot, count: 2, lineShare: 0.125, spacingShare: 0.25,
                                gapColor: mode.isFullColor ? (surface ?? Color.clear) : Color.clear,
                                showsPlanned: mode.isFullColor)
                    .faceAccentable()
            }
            Image(systemName: text.symbol)
                .font(.system(size: 9, weight: .bold))
                .faceAccentable()
        }
        .frame(width: 40, height: 40)
    }

    /// `prefixed`: the day type's emoji before "890 kcal left" – only where no rings show it.
    private func lines(prefixed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(prefixed ? text.prefixedLeftLine : text.leftLine)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.numericText(value: abs(text.remaining)))
                .faceAccentable()
            Text(text.focusLine)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let next = text.snapshot.nextPlanned {
                Text(next)
                    .font(.caption2)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lock Screen and watch face, inline: "🎾 1,140 kcal left" (the symbol on the Lock Screen).
private struct TodayInlineFace: View {
    let text: TodayFaceText
    let mode: WidgetFaceMode

    var body: some View {
        if !mode.isFullColor, let symbol = text.daySymbol {
            Label(text.leftLine, systemImage: symbol)
        } else {
            Text(text.prefixedLeftLine)
        }
    }
}
