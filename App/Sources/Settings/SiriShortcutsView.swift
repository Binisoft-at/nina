import SwiftUI
import AppIntents
import BinisoftKit
import NinaCore

// Settings → Siri & Shortcuts (iPhone and iPad; the Mac Settings window's Siri tab;
// `-DemoScreen siri`): what to say to Siri in English and German, what Siri shows with its answer
// (the snippets of IntentSnippets.swift, from today's numbers), Nina's actions in the Shortcuts
// app, the controls and the Action button. The phrases are those of `NinaShortcuts` (Intents.swift)
// and AppShortcuts.strings; docs/SIRI.md has the same table.

struct SiriShortcutsView: View {
    /// A sheet of its own (the demo screen): a Done button.
    var showsDone = false

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @State private var tipVisible = true
    #endif

    /// A phrase: what it does, the English and the German way to say it.
    struct Phrase: Identifiable {
        let symbol: String
        let what: String
        let english: String
        let german: String
        var id: String { english }
    }

    /// What to say (one line per thing Siri does; Siri knows a few more ways for most).
    static let phrases: [Phrase] = [
        Phrase(symbol: "fork.knife", what: "Log food, like quick add",
               english: "Log food in Nina", german: "Essen in Nina eintragen"),
        Phrase(symbol: "takeoutbag.and.cup.and.straw", what: "A saved meal",
               english: "Log Overnight Oats in Nina", german: "Overnight Oats in Nina eintragen"),
        Phrase(symbol: "checkmark.circle.fill", what: "The planned meal, eaten",
               english: "Lunch eaten in Nina", german: "Mittagessen in Nina gegessen"),
        Phrase(symbol: "drop.fill", what: "A glass of water",
               english: "Log water in Nina", german: "Wasser in Nina eintragen"),
        Phrase(symbol: "flame", what: "What's left today",
               english: "Calories left in Nina", german: "Wie viele Kalorien habe ich noch in Nina"),
        Phrase(symbol: "scalemass", what: "Weigh in",
               english: "Log weight in Nina", german: "Gewicht in Nina eintragen"),
        Phrase(symbol: "calendar", what: "Today's day type",
               english: "Today is a Tennis day in Nina", german: "Heute ist ein Tennistag in Nina"),
        Phrase(symbol: "checkmark.circle", what: "Tick off a check",
               english: "Mark Creatine done in Nina", german: "Creatine in Nina abhaken"),
    ]

    var body: some View {
        Form {
            #if os(iOS)
            // Not in a demo run: the simulator shows the tip as an empty loading box (as
            // `NinaSiriTips` leaves its tips out of demo runs).
            if tipVisible, !app.launch.isDemo {
                Section {
                    SiriTipView(intent: LogFoodIntent(), isVisible: $tipVisible)
                }
                .ninaRowSurface()
            }
            #endif
            Section {
                ForEach(Self.phrases) { phrase in
                    SiriPhraseRow(phrase: phrase)
                }
            } header: {
                Text("Say it to Siri")
            } footer: {
                Text(Self.phrasesFooter)
            }
            .ninaRowSurface()
            Section {
                SiriSnippetPreview(snapshot: app.store.todaySnapshot())
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } header: {
                Text("What Siri shows")
            } footer: {
                Text("Siri answers in a sentence and shows today's ring – after Log Food also what was just logged.")
            }
            shortcutsSection
            Section {
                SiriPlainRow(symbol: "magnifyingglass", title: "Spotlight", text: Self.spotlightText)
                #if os(iOS)
                SiriPlainRow(symbol: "square.grid.2x2", title: "Quick actions",
                             text: "Touch and hold Nina's icon: Log Food, your usual of the hour, Add Water and Weigh In.")
                SiriPlainRow(symbol: "switch.2", title: "Controls and the Action button",
                             text: "Control Center → + → Add a Control → Nina: Log Food, Weigh In, Add Water. On an iPhone with an Action button: Settings → Action Button → Controls → Nina.")
                #endif
                SiriPlainRow(symbol: "hand.raised", title: "Handoff",
                             text: "The day you look at, or a quick add you're typing, continues on your other devices with the same Apple Account.")
            } header: {
                Text("Also")
            }
            .ninaRowSurface()
        }
        .formStyle(.grouped)
        .ninaListSurface()
        .navigationTitle("Siri & Shortcuts")
        .inlineNavigationTitle()
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                        .ninaConfirmTint()
                }
            }
        }
    }

    @ViewBuilder
    private var shortcutsSection: some View {
        Section {
            #if os(iOS)
            ShortcutsLink()
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            #endif
            // On the card per row: the Shortcuts link above sits on the page (clear).
            SiriPlainRow(symbol: "square.stack.3d.up", title: "Get My Day",
                         text: "For your own shortcuts: a day's kcal, goal, protein, carbs, fat, fiber, water and meals as values.")
                .ninaRowSurface()
        } header: {
            Text("Shortcuts")
        } footer: {
            Text(Self.shortcutsFooter)
        }
    }

    static let phrasesFooter = "Siri understands these in English and German, whichever language Siri speaks. Your own saved meals, meals, day types and checks work by their names; open Nina once after renaming one. When Nina is open, what Siri did shows with Undo."

    static let shortcutsFooter = "Every phrase is also an action in the Shortcuts app – search \u{201C}Nina\u{201D}. Log Water, Calories Left and Log Weight give their number to the next action."

    /// Where Spotlight is.
    static var spotlightText: String {
        #if os(macOS)
        return "Press ⌘-Space and type a food (\u{201C}Skyr\u{201D}): Return opens it in Nina, ready to log. Settings → General → Show Foods in Spotlight."
        #else
        return "Swipe down on the Home Screen and type a food (\u{201C}Skyr\u{201D}): a tap opens it in Nina, ready to log. Settings → Diary → Show Foods in Spotlight."
        #endif
    }
}

/// "Log food in Nina" with its German twin under it.
private struct SiriPhraseRow: View {
    let phrase: SiriShortcutsView.Phrase

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
            Image(systemName: phrase.symbol)
                .foregroundStyle(NinaColor.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text("\u{201C}\(phrase.english)\u{201D}")
                    .font(NinaFont.row)
                Text("\u{201C}\(phrase.german)\u{201D}")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                Text(phrase.what)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, NinaSpace.xxs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(phrase.what): \(phrase.english). In German: \(phrase.german).")
    }
}

/// A symbol, a title and a line.
private struct SiriPlainRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: NinaSpace.m) {
            Image(systemName: symbol)
                .foregroundStyle(NinaColor.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                Text(title)
                    .font(NinaFont.row)
                Text(text)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Both snippets from today's numbers: the day's face, and "Lunch · 310 kcal" as after Log Food.
private struct SiriSnippetPreview: View {
    let snapshot: TodaySnapshot

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 0) {
                NinaIntentSnippet(snapshot: snapshot)
                    .fixedSize()
                logged
            }
            VStack(alignment: .leading, spacing: 0) {
                NinaIntentSnippet(snapshot: snapshot)
                logged
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var logged: some View {
        NinaIntentSnippet(snapshot: snapshot, title: "Lunch · 310 kcal", rows: ["2 eggs", "Toast", "Coffee with milk"])
    }
}

// MARK: - The tip next to what you did by hand

/// A Siri tip for WP-B's places (Today's water, the log sheet, the weigh-in): "Add water faster –
/// say “Log water in Nina”". It shows after the thing was done three times by hand on this device
/// (`NinaSiriTips.record`), until closed. iPhone and iPad; nothing on the Mac.
struct NinaSiriTip: View {
    let kind: SiriTipRule.Kind
    @Environment(AppModel.self) private var app
    @State private var visible = false

    var body: some View {
        #if os(iOS)
        Group {
            if visible {
                tip
            }
        }
        .onAppear { visible = NinaSiriTips.shows(kind, app: app) }
        .onChange(of: visible) { _, now in
            if !now { NinaSiriTips.close(kind) }
        }
        #else
        EmptyView()
        #endif
    }

    #if os(iOS)
    @ViewBuilder
    private var tip: some View {
        switch kind {
        case .water: SiriTipView(intent: LogWaterIntent(), isVisible: $visible)
        case .food: SiriTipView(intent: LogFoodIntent(), isVisible: $visible)
        case .weighIn: SiriTipView(intent: LogWeightIntent(), isVisible: $visible)
        case .savedMeal: SiriTipView(intent: LogSavedMealIntent(), isVisible: $visible)
        }
    }
    #endif
}

/// The counts behind `NinaSiriTip` (this device's UserDefaults; `SiriTipRule`).
@MainActor
enum NinaSiriTips {
    /// The thing was done by hand once more (AppModel: water, a saved meal; WP-B/WP-G: food, the
    /// weigh-in).
    static func record(_ kind: SiriTipRule.Kind, app: AppModel) {
        guard !app.isSandbox, !app.launch.isDemo else { return }
        let defaults = UserDefaults.standard
        defaults.set(SiriTipRule.counted(defaults.integer(forKey: SiriTipRule.countKey(kind))), forKey: SiriTipRule.countKey(kind))
    }

    static func shows(_ kind: SiriTipRule.Kind, app: AppModel) -> Bool {
        guard !app.isSandbox, !app.launch.isDemo else { return false }
        let defaults = UserDefaults.standard
        return SiriTipRule.shows(count: defaults.integer(forKey: SiriTipRule.countKey(kind)),
                                 done: defaults.bool(forKey: SiriTipRule.doneKey(kind)))
    }

    /// Closed (or Siri was used for it): never again on this device.
    static func close(_ kind: SiriTipRule.Kind) {
        UserDefaults.standard.set(true, forKey: SiriTipRule.doneKey(kind))
    }
}
