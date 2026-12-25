import SwiftUI
import BinisoftKit
import NinaCore

// Round 10: Today's log field at the bottom (iPhone, iPad, Mac). One glass panel: what is known for
// the text (`LogFieldPanel`: recent foods, strong hits with ⊕, "Add 3", Nina, Ask Nina, Log Food) and
// where it goes ("To 🥐 Breakfast · Today ⌄") while typing, the field ("What did you eat?") with 📷,
// 🎙 and 💧 beside it, or the send button once there is text. On iPhone and iPad the bar's other
// states sit right above it – a toast with Undo, Nina working, Nina's review and "Show" – in
// `TodayAccessory(statusOnly:)`, the tab bar's own accessory on the other tabs; on the Mac Today's
// own toasts float above it (`TodayLogBarHost`).
//
// iOS keeps it in a `safeAreaBar`, so it rides on the keyboard; a scroll or Esc puts the keyboard
// away. The log sheet keeps its own field (a meal card's +, ⌘N, links).

/// Today's log field (`TodayLogBarHost` puts it under the day).
struct TodayLogBar: View {
    /// 🎙 "Talk to Nina" (C2, `AppModel.startCall(reason:)`; iPhone and iPad only).
    static let showsCall = true
    /// P2's photo log (until then the stand-in scans a barcode); never on the Mac.
    static let showsCamera = true

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    /// Compact: an iPhone on its side – little room above the keyboard.
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @FocusState private var focused: Bool
    /// Bumps the drop's bounce.
    @State private var waterTaps = 0

    private var field: TodayLogField { TodayLogField.current(app) }

    var body: some View {
        let field = self.field
        // No spacing: the status row brings its own gap while it shows (`TodayAccessoryStatusChrome`).
        VStack(alignment: .leading, spacing: 0) {
            #if os(iOS)
            TodayAccessory(statusOnly: true)
            #endif
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                if showsPanel {
                    panel
                        .transition(AnyTransition.opacity.combined(with: .move(edge: .bottom)))
                }
                fieldRow
            }
            .padding(NinaSpace.s)
            .ninaGlass(in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        }
        .frame(maxWidth: TodayLogBar.maxWidth)
        .padding(.horizontal, NinaSpace.l)
        .padding(.bottom, NinaSpace.xs)
        .frame(maxWidth: .infinity)
        .onChange(of: rowLimit, initial: true) { _, limit in
            field.rowLimit = limit
        }
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: showsPanel)
        .animation(NinaMotion.pick(NinaMotion.snappy, reduceMotion: reduceMotion), value: field.panel)
        .task(id: field.key(app)) {
            // A short pause while typing, so each letter doesn't search on its own.
            if !field.text.isEmpty {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled else { return }
            }
            field.update(app)
        }
        .task {
            // A fresh start: "Start with the log field" (once per launch; the practice page's field
            // never takes it).
            if !TodayLogBar.launchChecked, !app.isSandbox {
                TodayLogBar.launchChecked = true
                app.startLogFieldIfAsked(.launch)
            }
            // Asked for before the bar was there (the demo, a quick return).
            guard field.wantsFocus else { return }
            await Task.yield()
            focused = true
        }
        .onChange(of: field.focusRequest) { _, _ in focused = true }
        .onChange(of: field.blurRequest) { _, _ in focused = false }
        .onChange(of: focused) { _, isOn in
            field.isFocused = isOn
            if isOn { field.wantsFocus = false } else { field.highlight = nil }
        }
    }

    /// The bar's widest: a readable line on iPad and the Mac.
    static let maxWidth: CGFloat = 640

    /// The launch's "Start with the log field" was looked at.
    @MainActor static var launchChecked = false

    /// Food rows above the field: fewer at the accessibility sizes and on an iPhone on its side,
    /// so the panel and the field fit above the keyboard (`LogFieldPanel.limit`).
    private var rowLimit: Int {
        #if os(iOS)
        let isShort = verticalSizeClass == .compact
        #else
        let isShort = false
        #endif
        return LogFieldPanel.limit(isAccessibilitySize: typeSize.isAccessibilitySize, isShort: isShort)
    }

    /// The suggestions show while the field has the focus (the demo: always) and there is something.
    private var showsPanel: Bool {
        let field = self.field
        guard focused || field.showsPanelUnfocused else { return false }
        return !field.panel.rows.isEmpty || field.route == .wait || !field.text.isEmpty
    }

    // MARK: The panel

    private var panel: some View {
        let field = self.field
        let rows = field.panel.rows
        return VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            destinationLine
            if let title = field.panel.title {
                Text(title)
                    .font(NinaFont.label)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, NinaSpace.s)
                    .padding(.top, NinaSpace.xs)
                    .accessibilityAddTraits(.isHeader)
            }
            if field.route == .wait {
                HStack(spacing: NinaSpace.s) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Getting the foods ready\u{2026}")
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                }
                .padding(NinaSpace.s)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                rowView(row, index: index)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggestions")
    }

    /// "To 🥐 Breakfast · Today ⌄", and under it what Return will do only where no row says it
    /// (`barHint`).
    private var destinationLine: some View {
        let field = self.field
        let target = field.destination(app)
        let status = field.status(app)
        let dayText = Fmt.dayTitle(target.day, today: app.today)
        let phrase = app.destination(target.day, target.meal, status)
        return VStack(alignment: .leading, spacing: 0) {
            MealTargetMenu(meal: mealBinding(target), meals: app.settings.meals, word: status == .planned ? "For" : "To",
                           dayText: dayText, spoken: "Log \(phrase), \(dayText.lowercased())") {
                EmptyView()
            }
            if let hint = barHint {
                Text(hint)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, NinaSpace.s)
    }

    /// The meal menu: a meal picked here holds whatever the words say (until it is logged).
    private func mealBinding(_ target: LogTarget) -> Binding<String> {
        Binding<String>(
            get: { target.meal },
            set: { (value: String) in
                let field = self.field
                field.pickedMeal = value
                field.update(app)
            }
        )
    }

    /// The line under the destination, as in Log Food's composer (`FoodSearchView.composerHint`):
    /// none while a row is marked ↵, as that row says what Return does – "Add 2 · 2 × Egg, raw +
    /// White toast bread · 210 kcal ↵" (not "Return adds both"), "Add 2 · … · 1 not in Nina yet ↵",
    /// "🍌 Banana ↵", "Ask Nina ↵", Nina's row, and "Open in Log Food · Not in Nina yet – create it
    /// there ↵" – and it follows ↑ / ↓, which the route doesn't. None while the foods load either:
    /// the line with the spinner says it. Every panel marks a row today, so the line is there only
    /// for a route that doesn't.
    private var barHint: String? {
        let field = self.field
        guard field.returnRow == nil, field.route != .wait else { return nil }
        return field.route.hint(topName: hintName)
    }

    /// The name in the hint: the top food, or the text Nina gets.
    private var hintName: String? {
        let field = self.field
        if case .nina = field.route { return field.query }
        guard let row = field.returnRow, let record = field.record(row, app: app) else { return nil }
        return record.displayName(app.language)
    }

    @ViewBuilder
    private func rowView(_ row: LogFieldPanel.Row, index: Int) -> some View {
        let field = self.field
        let isReturn = field.returnRow == row
        let isHighlighted = field.highlight == index
        Group {
            switch row {
            case .food:
                if let record = field.record(row, app: app) {
                    foodRow(record, row: row, isReturn: isReturn)
                }
            case .addAll(let count):
                actionRow(row, symbol: "checkmark.circle.fill", title: count > 1 ? "Add \(count)" : "Add",
                          detail: linesDetail, isReturn: isReturn, isNina: false)
            case .addFound(let found, let missing):
                actionRow(row, symbol: "checkmark.circle.fill", title: found > 1 ? "Add \(found)" : "Add",
                          detail: "\(linesDetail) \u{00B7} \(missing) not in Nina yet", isReturn: isReturn, isNina: false)
            case .nina:
                actionRow(row, symbol: "sparkles", title: "Let Nina log it", detail: ninaDetail, isReturn: isReturn,
                          isNina: true)
            case .ask:
                actionRow(row, symbol: "sparkles", title: "Ask Nina", detail: field.text, isReturn: isReturn, isNina: true)
            case .open:
                actionRow(row, symbol: "magnifyingglass", title: "Open in Log Food", detail: openDetail, isReturn: isReturn,
                          isNina: false, chevron: true)
            }
        }
        .background {
            if isHighlighted {
                Color.clear
                    .ninaTinted(NinaColor.accent, in: RoundedRectangle(cornerRadius: NinaRadius.inner, style: .continuous))
            }
        }
    }

    /// "🍌 Banana  1 medium · 105 kcal  ↵ ⊕": ⊕ logs its usual amount where the bar says.
    private func foodRow(_ record: FoodRecord, row: LogFieldPanel.Row, isReturn: Bool) -> some View {
        let amount = record.initialAmount(language: app.language)
        let energy = record.nutrients(forAmount: amount.total).energy
        let name = record.displayName(app.language)
        let detail = "\(Fmt.amount(amount)) \u{00B7} \(Fmt.energy(energy))"
        return HStack(spacing: NinaSpace.s) {
            FoodBadge(record: record, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(NinaFont.row)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                Text(detail)
                    .font(NinaFont.note)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: NinaSpace.xs)
            if isReturn { returnMark(isNina: false) }
            // The toast above the field plays the success haptic (`TodayAccessory`).
            RowAddButton("Add \(name)") {
                field.perform(row, app: app)
            }
        }
        .padding(.leading, NinaSpace.s)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name), \(detail)")
        .accessibilityAction(named: "Add") {
            field.perform(row, app: app)
        }
    }

    /// One action as a whole row: "✓ Add 2 · 2 × Egg, raw + White toast bread · 210 kcal ↵".
    private func actionRow(_ row: LogFieldPanel.Row, symbol: String, title: String, detail: String?, isReturn: Bool,
                           isNina: Bool, chevron: Bool = false) -> some View {
        Button {
            field.perform(row, app: app)
        } label: {
            HStack(spacing: NinaSpace.s) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isNina ? NinaColor.accentInk : NinaColor.accent)
                    .frame(width: 32, height: 32)
                    .background {
                        if isNina {
                            Color.clear.ninaTinted(NinaColor.accent, in: Circle())
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(isNina ? NinaColor.accentInk : Color.primary)
                    if let detail, !detail.isEmpty {
                        // At the accessibility sizes a little smaller before it is cut ("2 × Egg,
                        // raw + White toast bread · 210 kcal" was a few letters too long for two lines).
                        Text(detail)
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                            .minimumScaleFactor(typeSize.isAccessibilitySize ? 0.82 : 1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: NinaSpace.xs)
                if isReturn { returnMark(isNina: isNina) }
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, NinaSpace.s)
            .frame(maxWidth: .infinity, minHeight: NinaSpace.hitTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
    }

    /// ↵ next to what Return does.
    private func returnMark(isNina: Bool) -> some View {
        Image(systemName: "return")
            .font(NinaFont.note.weight(.bold))
            .foregroundStyle(isNina ? NinaColor.accentInk : NinaColor.accent)
            .accessibilityHidden(true)
    }

    /// "2 × Egg, raw + White toast bread · 210 kcal": the foods joined with "+" (a catalog name has
    /// commas of its own), a count of portions ("2 eggs", "2 slices") in front of its food.
    private var linesDetail: String {
        let field = self.field
        let names = field.resolvedLines.map { (match: QuickMatch) -> String in
            let name = match.food?.displayName(app.language) ?? match.item.original
            guard let count = TodayLogBar.portionCount(match) else { return name }
            return "\(DisplayNumber.plain(count, decimals: 1)) \u{00D7} \(name)"
        }
        return "\(names.joined(separator: " + ")) \u{00B7} \(Fmt.energy(field.foundEnergy))"
    }

    /// How many portions the line logs, when that is a count other than one: "2 eggs", "2 slices",
    /// "2 Gulasch". Read from what is logged, not from the number typed – "chicken 200" is 200 g
    /// and "0,5 Bier" or "1/4 Wein" a volume (no portion), and a guessed amount says so elsewhere.
    private static func portionCount(_ match: QuickMatch) -> Double? {
        guard let food = match.food, let amount = match.amount, !amount.isGuess else { return nil }
        guard amount.serving != nil || food.unit == .serving else { return nil }
        let count = amount.count
        guard count.isFinite, count > 0, count != 1 else { return nil }
        return count
    }

    /// "“Kürbiskernstangerl” · you see it before it’s added".
    /// Round 10: with Settings → AI → Review before adding off, Nina's foods go in at once (with Undo).
    private var ninaDetail: String {
        let text = field.query
        let how = app.settings.synced.aiReview ? "you see it before it\u{2019}s added" : "added at once, with Undo"
        guard !text.isEmpty else { return how.prefix(1).uppercased() + how.dropFirst() }
        return "\u{201C}\(text)\u{201D} \u{00B7} \(how)"
    }

    private var openDetail: String {
        switch field.route {
        case .create: return "Not in Nina yet \u{2013} create it there"
        default: return "All results and portions"
        }
    }

    // MARK: The field

    /// The field with 📷 🎙 💧 beside it (the send button once there is text). At the accessibility
    /// sizes the tools get a row of their own under the field, so the prompt has the bar's whole
    /// width (beside them it was cut to "What did y…"); while the field has the focus they step
    /// aside, so the room above the keyboard stays with the suggestions.
    @ViewBuilder
    private var fieldRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .trailing, spacing: NinaSpace.xs) {
                HStack(alignment: .center, spacing: NinaSpace.xs) {
                    fieldBox
                    if !field.text.isEmpty {
                        sendButton
                    }
                }
                if field.text.isEmpty, !focused {
                    HStack(alignment: .center, spacing: NinaSpace.xs) {
                        tools
                    }
                }
            }
        } else {
            HStack(alignment: .center, spacing: NinaSpace.xs) {
                fieldBox
                if field.text.isEmpty {
                    tools
                } else {
                    sendButton
                }
            }
        }
    }

    /// The text field on its card-coloured capsule, with ⓧ once there is text.
    private var fieldBox: some View {
        let field = self.field
        @Bindable var bindable = field
        return HStack(spacing: 0) {
            TextField("Log food", text: $bindable.text, prompt: Text(placeholder).foregroundStyle(Color.clear))
                .textFieldStyle(.plain)
                .font(NinaFont.row)
                .focused($focused)
                .submitLabel(.send)
                .onSubmit { field.submit(app) }
                .onKeyPress(.escape) {
                    focused = false
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    field.moveHighlight(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    field.moveHighlight(by: 1)
                    return .handled
                }
                .overlay(alignment: .leading) { placeholderOverlay }
                .padding(.vertical, NinaSpace.s + 3)
                .padding(.leading, NinaSpace.m)
                .padding(.trailing, field.text.isEmpty ? NinaSpace.m : 0)
                .accessibilityLabel("Log food")
                .accessibilityHint(fieldHint)
            if !field.text.isEmpty {
                Button {
                    field.clear()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear")
            }
        }
        .frame(minHeight: NinaSpace.hitTarget)
        // A capsule at every height (a fixed radius made a rounded box of the taller field at the
        // accessibility sizes).
        .background(NinaColor.card, in: .capsule)
    }

    /// "What did you eat?" on today ("Log food…" where it doesn't fit); another day names it
    /// ("Yesterday's Breakfast – what did you eat?", then "Log yesterday's Breakfast…",
    /// "Yesterday's Breakfast…", "Yesterday · Breakfast" where it doesn't fit – the bar shares its
    /// row with 📷 🎙 💧). Drawn over the clear prompt in `NinaColor.placeholder`.
    @ViewBuilder
    private var placeholderOverlay: some View {
        if field.text.isEmpty {
            let target = field.destination(app)
            let meals = app.settings.meals
            Group {
                if target.day == app.today {
                    ViewThatFits(in: .horizontal) {
                        Text(placeholder)
                        Text("Log food\u{2026}")
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        Text(target.barPrompt(today: app.today, meals: meals))
                        Text(target.barMedium(today: app.today, meals: meals))
                        Text(target.barCompact(today: app.today, meals: meals))
                        Text(target.barShort(today: app.today, meals: meals))
                    }
                }
            }
            .font(NinaFont.row)
            .foregroundStyle(NinaColor.placeholder)
            .lineLimit(1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The field's prompt (VoiceOver reads it).
    private var placeholder: String {
        let target = field.destination(app)
        guard target.day != app.today else { return "What did you eat?" }
        return target.barPrompt(today: app.today, meals: app.settings.meals)
    }

    /// "To yesterday's Breakfast".
    private var fieldHint: String {
        let field = self.field
        let target = field.destination(app)
        let phrase = app.destination(target.day, target.meal, field.status(app))
        return phrase.prefix(1).uppercased() + phrase.dropFirst()
    }

    /// 📷 (iPhone and iPad), 🎙 (once the call is there) and 💧 (not on a day ahead).
    @ViewBuilder
    private var tools: some View {
        let target = field.destination(app)
        #if os(iOS)
        if TodayLogBar.showsCamera {
            NinaIconButton("Photo of your meal", symbol: "camera") {
                focused = false
                app.openPhotoLog(day: target.day, meal: target.meal)
            }
        }
        if TodayLogBar.showsCall {
            NinaIconButton("Talk to Nina", symbol: "mic") {
                focused = false
                app.startCall(reason: nil)
            }
        }
        #endif
        if target.day <= app.today {
            Button {
                waterTaps += 1
                app.addWater(app.settings.waterGlass, day: target.day)
            } label: {
                Image(systemName: "drop.fill")
                    .foregroundStyle(NinaColor.water)
                    .symbolEffect(.bounce, value: waterTaps)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(minWidth: NinaSpace.hitTarget, minHeight: NinaSpace.hitTarget)
                    .contentShape(.rect)
            }
            .ninaPressable(plainOnMac: true)
            .accessibilityLabel("Add a glass of water")
            .help("Add a glass of water")
        }
    }

    /// ↑ to log, ✓ for a meal, ✦ for Nina, magnifier for Log Food – white on `actionFill` (the
    /// panel is the glass); a spinner while the foods are still on their way.
    private var sendButton: some View {
        let field = self.field
        let route = field.route
        let isOff = route == OmniRoute.none
        let symbol: String = {
            if case .create = route { return "magnifyingglass" }
            return route.symbol
        }()
        return Button {
            field.submit(app)
        } label: {
            ZStack {
                Circle()
                    .fill(NinaColor.actionFill)
                if route == .wait || field.isSending {
                    ProgressView()
                        .tint(Color.white)
                } else {
                    Image(systemName: symbol)
                        .font(NinaFont.row.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
            .opacity(isOff ? 0.4 : 1)
            .contentShape(.circle)
        }
        .ninaPressable()
        .disabled(isOff)
        .accessibilityLabel(sendTitle(route))
    }

    private func sendTitle(_ route: OmniRoute) -> String {
        if case .create = route { return "Open in Log Food" }
        return route.title
    }
}

// MARK: - Where it sits

extension TodayLogBar {
    /// The tab bar leaves its accessory out on Today (`tabViewBottomAccessory(isEnabled:)`, iOS 26.1 –
    /// the app's iOS minimum since 1.9.0), where this field takes its place; the Mac has no tab bar.
    static var replacesAccessory: Bool { true }

    /// The field belongs under Today – and the tour's practice page (`PracticeLogBar`, iPhone and
    /// iPad) – but not while the day is selecting entries (iPhone: the toolbar takes the bottom).
    /// The Mac's practice page has no field, so its day keeps the first-meal tip there.
    @MainActor
    static func isShown(_ app: AppModel) -> Bool {
        #if os(macOS)
        if app.isSandbox { return false }
        #endif
        return replacesAccessory && !app.todaySelecting
    }

    /// The field is on screen in front: Today is the tab (the Mac: the sidebar's Today), no sheet,
    /// no tour. Then it shows the toasts (iPhone and iPad) and may take the focus by itself.
    @MainActor
    static func isUp(_ app: AppModel) -> Bool {
        guard isShown(app), app.sheet == nil, app.tour == nil else { return false }
        #if os(macOS)
        return (app.sidebar ?? .today) == .today
        #else
        return app.tab == .today
        #endif
    }
}

/// Puts Today's log field under the day: a `safeAreaBar` on iOS (it rides on the keyboard), a
/// `safeAreaInset` on the Mac – a footer with the bar's own background and a hairline on top across
/// the day, as the Mac's other footers have (no half-hidden row or lone "Stop" beside the field),
/// with Today's toasts right above it, centred in the detail column (the window's host centred them
/// on the whole window, sidebar included; `AppChrome` stays silent meanwhile).
struct TodayLogBarHost: ViewModifier {
    @Environment(AppModel.self) private var app
    #if os(macOS)
    /// The footer's height, measured where it is drawn (the toasts sit above it).
    @State private var footerHeight: CGFloat = 0
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .safeAreaBar(edge: .bottom) {
                if TodayLogBar.isShown(app) {
                    TodayLogBar()
                }
            }
        #else
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if TodayLogBar.isShown(app) {
                    VStack(spacing: 0) {
                        // The footer's edge: scrolled rows end at a line, not cut through their text.
                        Divider()
                        TodayLogBar()
                            .padding(.top, TodayLogBarHost.macTopGap)
                    }
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        footerHeight = height
                    }
                }
            }
            .toasts(macToasts, bottomPadding: macToastInset)
        #endif
    }

    #if os(macOS)
    /// Air between the footer's top edge and the field's panel.
    private static let macTopGap: CGFloat = NinaSpace.s

    /// Today's toasts while the field is up and the main window is key; else another host shows them.
    private var macToasts: ToastCenter {
        guard TodayLogBar.isUp(app), !MacWindowState.shared.settingsIsKey else { return ToastCenter.silent }
        return app.toasts
    }

    /// 8 pt above the footer (it grows with the field's suggestions); the window's own inset at least.
    /// While the footer isn't there the toasts are another host's (`macToasts`).
    private var macToastInset: CGFloat {
        max(NinaToastInset.window, footerHeight + NinaSpace.s)
    }
    #endif
}

#if os(iOS)
/// The tab bar's accessory (the round-9 bar, `TodayAccessory`) on every tab but Today, where the
/// log field takes its place.
struct TodayAccessoryHost: ViewModifier {
    let app: AppModel

    func body(content: Content) -> some View {
        content
            .tabViewBottomAccessory(isEnabled: app.tab != .today) {
                TodayAccessory()
            }
    }
}

/// `TodayAccessory(statusOnly:)` above the log field: its own glass capsule while it shows something
/// (`shows`), nothing at all otherwise. The view keeps its identity either way (no branch on
/// `shows`), so the toast's haptic and announcement fire when a toast arrives.
struct TodayAccessoryStatusChrome: ViewModifier {
    /// The status row above the log field (constant per view).
    let isOn: Bool
    /// A toast or one of Nina's states is there.
    let shows: Bool

    func body(content: Content) -> some View {
        if isOn {
            content
                .frame(minHeight: shows ? NinaSpace.hitTarget + NinaSpace.xs : 0)
                .glassEffect(shows ? Glass.regular : Glass.identity, in: Capsule())
                .padding(.bottom, shows ? NinaSpace.s : 0)
        } else {
            content
        }
    }
}
#endif
