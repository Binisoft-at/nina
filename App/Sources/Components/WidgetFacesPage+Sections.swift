import SwiftUI
import NinaCore

// Round 7's sections of the widget gallery (`-DemoScreen widgets:coach`, `widgets:more`,
// `widgets:watch`): the Coach widget with its trend and checks, the Nutrient, Week and Quick Log
// widgets, and the watch face's complications. Each about one iPhone screen. Made-up demo numbers.

/// `widgets:coach`: the large Coach widget (trend, corridor, checks to tick) and the medium one.
struct WidgetGalleryCoach: View {
    let coach: CoachSnapshot.Shown

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Coach")
            WidgetFaceFrame("Coach · large", width: 364, height: 382) {
                CoachFace(shown: coach, family: .large)
            }
            WidgetFaceFrame("Coach · medium", width: 364, height: 170) {
                CoachFace(shown: coach, family: .medium)
            }
        }
    }
}

/// `widgets:more`: Nutrient and Week small, Week and Quick Log medium, Quick Log small.
struct WidgetGalleryMore: View {
    let today: TodaySnapshot
    let quick: QuickLogList
    /// The gallery's moment (`AppModel.now`: the demo's fixed time of day).
    let now: Date

    private var meal: MealSlot? {
        today.mealOfTheHour(at: now) ?? MealSlot.defaults.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Nutrient, Week and Quick Log")
            HStack(alignment: .top, spacing: NinaSpace.m) {
                WidgetFaceFrame("Nutrient · small", width: 170, height: 170) {
                    NutrientFace(snapshot: today, nutrient: .protein, family: .small)
                }
                WidgetFaceFrame("Week · small", width: 170, height: 170) {
                    WeekFace(snapshot: today, family: .small)
                }
            }
            WidgetFaceFrame("Week · medium", width: 364, height: 170) {
                WeekFace(snapshot: today, family: .medium)
            }
            WidgetFaceFrame("Quick Log · medium", width: 364, height: 170) {
                QuickLogFace(items: quick.defaultItems(count: QuickLogFace.capacity(.medium)), meal: meal, family: .medium)
            }
        }
    }
}

/// `widgets:watch`: the complications on a watch face (full colour on black; a dimmed face below).
struct WidgetGalleryWatch: View {
    let today: TodaySnapshot
    let coach: CoachSnapshot.Shown
    /// The gallery's moment (`AppModel.now`: the demo's fixed time of day).
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.m) {
            GalleryCaption("Watch face")
            VStack(alignment: .leading, spacing: NinaSpace.m) {
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Today", width: 60, height: 60, style: .watch) {
                        TodayFace(snapshot: today, family: .circular, date: now)
                    }
                    WidgetFaceFrame("Coach", width: 60, height: 60, style: .watch) {
                        CoachFace(shown: coach, family: .circular)
                    }
                    WidgetFaceFrame("Protein", width: 60, height: 60, style: .watch) {
                        NutrientFace(snapshot: today, nutrient: .protein, family: .circular)
                    }
                    WidgetFaceFrame("Log", width: 60, height: 60, style: .watch) {
                        WatchLogFace()
                    }
                }
                HStack(alignment: .top, spacing: NinaSpace.m) {
                    WidgetFaceFrame("Water", width: 60, height: 60, style: .watch) {
                        WatchWaterFace(snapshot: today)
                    }
                    WidgetFaceFrame("Dimmed", width: 60, height: 60, style: .watch) {
                        WatchWaterFace(snapshot: today, isDimmed: true)
                            .opacity(0.6)
                    }
                    WidgetFaceFrame("Fiber", width: 60, height: 60, style: .watch) {
                        NutrientFace(snapshot: today, nutrient: .fiber, family: .circular)
                    }
                }
                WidgetFaceFrame("Today · rectangular", width: 184, height: 74, style: .watch) {
                    TodayFace(snapshot: today, family: .rectangular, date: now)
                }
                WidgetFaceFrame("Coach · rectangular", width: 184, height: 74, style: .watch) {
                    CoachFace(shown: coach, family: .rectangular)
                }
                WidgetFaceFrame("Protein · rectangular", width: 184, height: 74, style: .watch) {
                    NutrientFace(snapshot: today, nutrient: .protein, family: .rectangular)
                }
                WidgetFaceFrame("Coach · inline", width: 184, height: 22, style: .watch, alignment: .leading) {
                    CoachFace(shown: coach, family: .inline)
                }
            }
            .padding(NinaSpace.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black, in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
            .environment(\.colorScheme, .dark)
        }
    }
}
