import SwiftUI
import BinisoftKit
import NinaCore

// `-Demo -DemoScreen widgets`: every widget and complication face in frames of its real size, so
// CI screenshots show the widgets (they have no screenshots of their own); `widgets:<section>`
// shows one section (`WidgetGallerySection`, each about one iPhone screen). The faces are the
// same views the widget extensions draw (Shared/UI/WidgetFaces*.swift), fed with the demo store's
// numbers – never written to the real widgets (`CoachWidgetFeed.input` and `quickLogList` only
// read). Round 7's sections (coach, more, watch) are in WidgetFacesPage+Sections.swift.

/// A screen of the widget gallery: "widgets:<rawValue>".
enum WidgetGallerySection: String, CaseIterable, Sendable {
    case home, actions, large, coach, more, water, lock, tinted, clear, watch

    var title: String {
        switch self {
        case .home: "Home Screen"
        case .actions: "One Tap"
        case .large: "Your Day"
        case .coach: "Coach"
        case .more: "Nutrient, Week, Quick Log"
        case .water: "Water"
        case .lock: "Lock Screen"
        case .tinted: "Tinted"
        case .clear: "StandBy and Glass"
        case .watch: "Watch Face"
        }
    }
}

struct WidgetFacesPage: View {
    /// The one section shown; nil: every section.
    var section: WidgetGallerySection? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @State private var today: TodaySnapshot = .placeholder
    @State private var coach: CoachSnapshot.Shown = CoachSnapshot.placeholderShown
    @State private var quick: QuickLogList = .placeholder

    init(section: WidgetGallerySection? = nil) {
        self.section = section
    }

    /// The demo's fixed time of day (`AppModel.now`), so the meal of the hour and the action line
    /// don't change with the time the CI Mac runs.
    private var now: Date { app.now }

    private var sections: [WidgetGallerySection] {
        section.map { [$0] } ?? WidgetGallerySection.allCases
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NinaSpace.xl) {
                    ForEach(sections, id: \.self) { (item: WidgetGallerySection) in
                        sectionView(item)
                    }
                }
                // The buttons on the faces would run the widgets' intents: here they only show.
                .allowsHitTesting(false)
                .padding(NinaSpace.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(NinaColor.screen)
            .navigationTitle(section?.title ?? "Widgets")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .ninaConfirmTint()
                }
            }
        }
        .sheetFrame(minWidth: 560, minHeight: 560)
        .task { load() }
    }

    /// Today's numbers, the coach and the Quick Log list from the store on screen (the demo's
    /// made-up day in CI).
    private func load() {
        let store = app.store
        let now = self.now
        today = store.todaySnapshot(activityBonus: 0, now: now)
        coach = CoachSnapshot(CoachWidgetFeed.input(store: store, health: [], now: now)).shown(at: now)
        let list = store.quickLogList(now: now)
        quick = list.items.isEmpty ? .placeholder : list
    }

    @ViewBuilder
    private func sectionView(_ item: WidgetGallerySection) -> some View {
        switch item {
        case .home: homeScreen
        case .actions: actions
        case .large: large
        case .coach: WidgetGalleryCoach(coach: coach)
        case .more: WidgetGalleryMore(today: today, quick: quick, now: now)
        case .water: water
        case .lock: lockScreen
        case .tinted: tinted
        case .clear: withoutBackground
        case .watch: WidgetGalleryWatch(today: today, coach: coach, now: now)
        }
    }

    private var nextCheck: CoachSnapshot.Check? {
        coach.isSetUp && !coach.isPaused ? coach.openChecks.first : nil
    }

    // MARK: The action line's states (made from the demo's day)

    /// The meal of the hour with its usual as the next thing (⊕).
    private var usualDay: TodaySnapshot {
        var day = today
        let meal = today.mealOfTheHour(at: now)?.id ?? "breakfast"
        let name = today.mealSlot(meal)?.name ?? "Breakfast"
        let item = today.quick?.first { $0.meal == meal }
            ?? TodaySnapshot.QuickItem(id: "recipe:00000000-0000-0000-0000-000000000001", name: "Usual \(name.lowercased())", emoji: "🥣",
                                       energy: 456, meal: meal, isSavedMeal: true, link: WidgetFace.url("today").absoluteString)
        day.loggedMeals = (today.loggedMeals ?? []).filter { $0 != meal }
        day.next = TodaySnapshot.Next(kind: "logUsual", title: "\(name) – your usual",
                                      subtitle: "\(item.name) · \(Fmt.energy(item.energy))", symbol: "plus.circle", emoji: item.emoji,
                                      meal: meal, link: item.link, target: item.id, energy: item.energy, name: item.name)
        return day
    }

    /// Planned food at dinner to confirm (✓).
    private var plannedDay: TodaySnapshot {
        var day = today
        let dinner = today.mealSlot("dinner")
        day.next = TodaySnapshot.Next(kind: "confirmPlanned", title: "Eaten as planned?",
                                      subtitle: "\(dinner?.name ?? "Dinner") · Pasta · \(Fmt.energy(620))", symbol: "checkmark.circle",
                                      emoji: dinner?.emoji, meal: "dinner", link: WidgetFace.url("today").absoluteString,
                                      target: "planned-dinner", energy: 620, name: "Pasta")
        return day
    }

    /// Undo right after a food was logged from the widget.
    private var undoOffer: WidgetUndoOffer {
        WidgetUndoOffer(actionID: UUID(), text: "Added Usual breakfast · \(Fmt.energy(456))", until: now.addingTimeInterval(120))
    }

    // MARK: Sections

    private var homeScreen: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Home Screen")
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Today · small", width: 170, height: 170) {
                    TodayFace(snapshot: today, family: .small, date: now)
                }
                WidgetFaceFrame("Coach · small", width: 170, height: 170) {
                    CoachFace(shown: coach, family: .small)
                }
            }
            WidgetFaceFrame("Today · medium", width: 364, height: 170) {
                TodayFace(snapshot: today, family: .medium, nextCheck: nextCheck, date: now)
            }
            WidgetFaceFrame("Coach · medium", width: 364, height: 170) {
                CoachFace(shown: coach, family: .medium)
            }
        }
    }

    /// The medium widget's action line: a usual to log, planned food to confirm, Undo, empty.
    private var actions: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("One tap from the widget")
            WidgetFaceFrame("Today · medium · usual", width: 364, height: 170) {
                TodayFace(snapshot: usualDay, family: .medium, date: now)
            }
            WidgetFaceFrame("Today · medium · planned", width: 364, height: 170) {
                TodayFace(snapshot: plannedDay, family: .medium, date: now)
            }
            WidgetFaceFrame("Today · medium · undo", width: 364, height: 170) {
                TodayFace(snapshot: today, family: .medium, undo: undoOffer, date: now)
            }
            WidgetFaceFrame("Today · small · before the first launch", width: 170, height: 170) {
                TodayFace(snapshot: .placeholder, family: .small, date: now, isEmpty: true)
            }
        }
    }

    /// "Your day": the large widget.
    private var large: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Your day")
            WidgetFaceFrame("Today · large", width: 364, height: 382) {
                TodayFace(snapshot: today, family: .large, nextCheck: nextCheck, date: now)
            }
        }
    }

    /// The Water widget: small with − and +, the Lock Screen gauge.
    private var water: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Water")
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Water · small", width: 170, height: 170) {
                    WaterFace(snapshot: today, family: .small)
                }
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Water · circular", width: 76, height: 76, style: .watch) {
                        WaterFace(snapshot: today, family: .circular, mode: .vibrant)
                    }
                }
                .padding(NinaSpace.m)
                .background(LinearGradient(colors: [NinaColor.forestDeep, Color.black], startPoint: .top, endPoint: .bottom),
                            in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
            }
        }
    }

    /// StandBy (black, no background, bigger) and iOS 26's clear glass (no forest behind).
    private var withoutBackground: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("StandBy and clear glass")
            WidgetFaceFrame("StandBy", width: 324, height: 324, style: .standBy) {
                TodayFace(snapshot: today, family: .small, date: now, surface: nil)
                    .frame(width: 138, height: 138)
                    .scaleEffect(1.9)
                    .frame(width: 292, height: 292)
            }
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Today · small · clear", width: 170, height: 170, style: .clearGlass) {
                    TodayFace(snapshot: today, family: .small, date: now, surface: nil)
                }
                WidgetFaceFrame("Water · small · clear", width: 170, height: 170, style: .clearGlass) {
                    WaterFace(snapshot: today, family: .small, surface: nil)
                }
            }
        }
    }

    /// The Lock Screen (vibrant: white over the wallpaper); the watch face has its own section.
    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Lock Screen")
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Circular", width: 76, height: 76, style: .accessory) {
                        TodayFace(snapshot: today, family: .circular, mode: .vibrant, date: now)
                    }
                    WidgetFaceFrame("Today · rectangular", width: 172, height: 76, style: .accessory) {
                        TodayFace(snapshot: today, family: .rectangular, mode: .vibrant, date: now)
                    }
                }
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Coach", width: 76, height: 76, style: .accessory) {
                        CoachFace(shown: coach, family: .circular, mode: .vibrant)
                    }
                    WidgetFaceFrame("Coach · rectangular", width: 172, height: 76, style: .accessory) {
                        CoachFace(shown: coach, family: .rectangular, mode: .vibrant)
                    }
                }
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Protein", width: 76, height: 76, style: .accessory) {
                        NutrientFace(snapshot: today, nutrient: .protein, family: .circular, mode: .vibrant)
                    }
                    WidgetFaceFrame("Sugar · rectangular", width: 172, height: 76, style: .accessory) {
                        NutrientFace(snapshot: today, nutrient: .sugar, family: .rectangular, mode: .vibrant)
                    }
                }
                WidgetFaceFrame("Inline", width: 300, height: 24, style: .accessory, alignment: .leading) {
                    TodayFace(snapshot: today, family: .inline, mode: .vibrant, date: now)
                }
                WidgetFaceFrame("Coach · inline", width: 300, height: 24, style: .accessory, alignment: .leading) {
                    CoachFace(shown: coach, family: .inline, mode: .vibrant)
                }
            }
            .padding(NinaSpace.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [NinaColor.forestDeep, Color.black], startPoint: .top, endPoint: .bottom),
                        in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
        }
    }

    /// The tinted Home Screen (accented): symbols instead of emoji, no colour. An approximation –
    /// the app can't tint like the system does.
    private var tinted: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Tinted Home Screen")
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Today · small · tinted", width: 170, height: 170, style: .tinted) {
                    TodayFace(snapshot: today, family: .small, mode: .accented, date: now)
                }
                WidgetFaceFrame("Coach · small · tinted", width: 170, height: 170, style: .tinted) {
                    CoachFace(shown: coach, family: .small, mode: .accented)
                }
            }
            WidgetFaceFrame("Coach · medium · tinted", width: 364, height: 170, style: .tinted) {
                CoachFace(shown: coach, family: .medium, mode: .accented)
            }
        }
    }
}

/// One face at its size: a caption (no wider than the face, so a long one never widens its
/// column), the face with the system's content margins, the background it gets there. `alignment`:
/// where a face smaller than its frame sits (an inline face starts at the leading edge).
struct WidgetFaceFrame<Face: View>: View {
    enum Style { case home, tinted, accessory, watch, standBy, clearGlass }

    let caption: String
    let width: CGFloat
    let height: CGFloat
    var style: Style = .home
    var alignment: Alignment = .center
    let face: () -> Face

    init(_ caption: String, width: CGFloat, height: CGFloat, style: Style = .home, alignment: Alignment = .center,
         @ViewBuilder face: @escaping () -> Face) {
        self.caption = caption
        self.width = width
        self.height = height
        self.style = style
        self.alignment = alignment
        self.face = face
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text(caption)
                .font(NinaFont.micro)
                .foregroundStyle(style == .accessory || style == .watch ? Color.white.opacity(0.7) : Color.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: width, alignment: .leading)
            framed
        }
    }

    private var isHomeScreen: Bool { style == .home || style == .tinted || style == .standBy || style == .clearGlass }

    private var framed: some View {
        face()
            .padding(isHomeScreen ? NinaSpace.l : 0)
            .frame(width: width, height: height, alignment: alignment)
            .background { background }
            .clipShape(.rect(cornerRadius: isHomeScreen ? 22 : 0, style: .continuous))
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .home: WidgetFaceBackground()
        case .tinted: Color.black.opacity(0.78)
        case .accessory, .watch: Color.clear
        case .standBy: Color.black
        case .clearGlass:
            // A wallpaper under frosted glass: the face draws no forest of its own.
            ZStack {
                LinearGradient(colors: [NinaColor.water, NinaColor.accent, NinaColor.forestDeep], startPoint: .topLeading,
                               endPoint: .bottomTrailing)
                Rectangle().fill(.ultraThinMaterial)
            }
        }
    }
}
