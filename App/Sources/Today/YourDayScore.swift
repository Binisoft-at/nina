import SwiftUI
import BinisoftKit
import NinaCore

/// The nutrition score on Your day (round 10): one row on the card – its ring, "Nutrition score
/// 74 · Good" (today "Nutrition score 68 so far" with a dashed ring, or "Log a bit more to see
/// today's score") and the part with the most room – that opens the score's sheet; the same row as
/// a section of Your day's detail. A day without a score says why and never shows 0. Not on
/// Today's summary at the top (Today stays lean), and hidden with Settings → Show nutrition score
/// off. iPhone, iPad and Mac (the day column) alike; never on the watch.
struct YourDayScoreRow: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    @State private var loaded: Loaded?
    @ScaledMetric(relativeTo: .body) private var placeholderHeight: CGFloat = 44

    /// The day it was read for: after a change the row keeps the day's last score until the new
    /// one is there; another day starts from the placeholder.
    private struct Loaded {
        let day: DayKey
        let score: NutritionScore
    }

    var body: some View {
        if NutritionScoreData.isOn(app) {
            let key = NutritionScoreData.key(app, day: day)
            Group {
                if let loaded, loaded.day == day {
                    Button {
                        app.sheet = .nutritionScore(day: day)
                    } label: {
                        NutritionScoreRowView(row: NutritionScoreDisplay.row(loaded.score))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows every part of the score")
                } else {
                    // The row's height while it reads, so the card doesn't jump.
                    Color.clear
                        .frame(height: placeholderHeight)
                        .accessibilityHidden(true)
                }
            }
            .task(id: key) {
                let score = await NutritionScoreData.score(app, day: day)
                guard !Task.isCancelled else { return }
                loaded = Loaded(day: day, score: score)
            }
        }
    }
}

/// Your day's detail: the score as a section of its own (→ the score's sheet).
struct YourDayScoreSection: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    @State private var score: NutritionScore?

    var body: some View {
        if NutritionScoreData.isOn(app) {
            Section {
                if let score {
                    Button {
                        app.present(.nutritionScore(day: day))
                    } label: {
                        NutritionScoreRowView(row: NutritionScoreDisplay.row(score))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows every part of the score")
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            } header: {
                Text(NutritionScoreCopy.scoreName)
            }
            .ninaRowSurface()
            .task(id: NutritionScoreData.key(app, day: day)) {
                let next = await NutritionScoreData.score(app, day: day)
                guard !Task.isCancelled else { return }
                score = next
            }
        }
    }
}
