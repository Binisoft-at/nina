import SwiftUI
import BinisoftKit
import NinaCore

// `-Demo -DemoScreen widgets`: every widget and complication face in frames of its real size, so
// CI screenshots show the widgets (they have no screenshots of their own). The faces are the
// same views the widget extensions draw (Shared/UI/WidgetFaces.swift), fed with the demo store's
// numbers – never written to the real widgets (`CoachWidgetFeed.input` only reads).

struct WidgetFacesPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @State private var today: TodaySnapshot = .placeholder
    @State private var coach: CoachSnapshot.Shown = CoachSnapshot.placeholderShown

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NinaSpace.xl) {
                    homeScreen
                    lockScreen
                    tinted
                }
                .padding(NinaSpace.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(NinaColor.screen)
            .navigationTitle("Widgets")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheetFrame(minWidth: 560, minHeight: 560)
        .task { load() }
    }

    /// Today's numbers and the coach from the store on screen (the demo's made-up day in CI).
    private func load() {
        let store = app.store
        let now = Date()
        today = store.todaySnapshot(activityBonus: 0, now: now)
        coach = CoachSnapshot(CoachWidgetFeed.input(store: store, health: [], now: now)).shown(at: now)
    }

    private var nextCheck: CoachSnapshot.Check? {
        coach.isSetUp && !coach.isPaused ? coach.openChecks.first : nil
    }

    // MARK: Sections

    private var homeScreen: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Home Screen")
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Today · small", width: 170, height: 170) {
                    TodayFace(snapshot: today, family: .small)
                }
                WidgetFaceFrame("Coach · small", width: 170, height: 170) {
                    CoachFace(shown: coach, family: .small)
                }
            }
            WidgetFaceFrame("Today · medium", width: 364, height: 170) {
                TodayFace(snapshot: today, family: .medium, nextCheck: nextCheck)
            }
            WidgetFaceFrame("Coach · medium", width: 364, height: 170) {
                CoachFace(shown: coach, family: .medium)
            }
        }
    }

    /// The Lock Screen (vibrant: white over the wallpaper) and the watch face (full colour on black).
    private var lockScreen: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Lock Screen and watch face")
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Circular", width: 76, height: 76, style: .accessory) {
                        TodayFace(snapshot: today, family: .circular, mode: .vibrant)
                    }
                    WidgetFaceFrame("Today · rectangular", width: 172, height: 76, style: .accessory) {
                        TodayFace(snapshot: today, family: .rectangular, mode: .vibrant)
                    }
                }
                WidgetFaceFrame("Coach · rectangular", width: 172, height: 76, style: .accessory) {
                    CoachFace(shown: coach, family: .rectangular, mode: .vibrant)
                }
                WidgetFaceFrame("Inline", width: 300, height: 24, style: .accessory) {
                    TodayFace(snapshot: today, family: .inline, mode: .vibrant)
                }
                WidgetFaceFrame("Coach · inline", width: 300, height: 24, style: .accessory) {
                    CoachFace(shown: coach, family: .inline, mode: .vibrant)
                }
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Watch · circular", width: 76, height: 76, style: .watch) {
                        TodayFace(snapshot: today, family: .circular)
                    }
                    WidgetFaceFrame("Watch · rectangular", width: 172, height: 76, style: .watch) {
                        TodayFace(snapshot: today, family: .rectangular)
                    }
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
                    TodayFace(snapshot: today, family: .small, mode: .accented)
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

/// One face at its size: a caption, the face with the system's content margins, the background it
/// gets there.
private struct WidgetFaceFrame<Face: View>: View {
    enum Style { case home, tinted, accessory, watch }

    let caption: String
    let width: CGFloat
    let height: CGFloat
    var style: Style = .home
    let face: () -> Face

    init(_ caption: String, width: CGFloat, height: CGFloat, style: Style = .home, @ViewBuilder face: @escaping () -> Face) {
        self.caption = caption
        self.width = width
        self.height = height
        self.style = style
        self.face = face
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            Text(caption)
                .font(NinaFont.micro)
                .foregroundStyle(style == .home || style == .tinted ? Color.secondary : Color.white.opacity(0.7))
            framed
        }
    }

    private var isHomeScreen: Bool { style == .home || style == .tinted }

    private var framed: some View {
        face()
            .padding(isHomeScreen ? NinaSpace.l : 0)
            .frame(width: width, height: height)
            .background { background }
            .clipShape(.rect(cornerRadius: isHomeScreen ? 22 : 0, style: .continuous))
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .home: WidgetFaceBackground()
        case .tinted: Color.black.opacity(0.78)
        case .accessory, .watch: Color.clear
        }
    }
}
