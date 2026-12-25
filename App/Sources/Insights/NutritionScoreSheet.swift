import SwiftUI
import BinisoftKit
import NinaCore

/// The nutrition score of one day (`AppSheet.nutritionScore`, `nina://score`; round 10): the big
/// number with its band and whether it's final or so far, the week, the part with the most room,
/// then the three groups – "Your plan", "Food quality", "This week's foods" – each part with its
/// points of the maximum, what was measured, a tip and an ⓘ with the line for all points and the
/// source. Parts left out say why ("Not judged"), alcohol shows what it took off, and the footer
/// says what the score is built on and that it is not a medical instrument. A day without a score
/// says why, never 0; too little logged offers "Add What's Missing". What it shows is NinaCore's
/// `NutritionScoreDisplay`. The ‹ › in the toolbar step through the days up to today.
struct NutritionScoreSheet: View {
    /// The day it opened on.
    let day: DayKey

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var shownDay: DayKey?
    @State private var loaded: Loaded?

    private struct Loaded {
        let day: DayKey
        let score: NutritionScore
        let week: NutritionWeek
    }

    init(day: DayKey) {
        self.day = day
    }

    private var current: DayKey { shownDay ?? day }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(NutritionScoreCopy.sheetTitle)
                .inlineNavigationTitle()
                .toolbar { toolbar }
        }
        .task(id: NutritionScoreData.key(app, day: current)) {
            let day = current
            let next = await NutritionScoreData.dayAndWeek(app, day: day)
            guard !Task.isCancelled else { return }
            loaded = Loaded(day: day, score: next.score, week: next.week)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
                #if os(macOS)
                .keyboardShortcut(.cancelAction)
                #endif
                .ninaConfirmTint()
        }
        ToolbarItemGroup(placement: .navigation) {
            Button {
                step(-1)
            } label: {
                Label("Day Before", systemImage: "chevron.left")
            }
            .disabled(current <= app.today.adding(days: -NutritionScoreSheet.daysBack, calendar: app.store.calendar))
            .accessibilityHint("Shows the score of the day before")
            Button {
                step(1)
            } label: {
                Label("Next Day", systemImage: "chevron.right")
            }
            .disabled(current >= app.today)
            .accessibilityHint("Shows the score of the next day")
        }
    }

    /// The sheet steps back as far as Ask Nina reads (90 days).
    static let daysBack = 90

    private func step(_ days: Int) {
        let next = current.adding(days: days, calendar: app.store.calendar)
        guard next <= app.today else { return }
        shownDay = next
    }

    @ViewBuilder
    private var content: some View {
        if !NutritionScoreData.isOn(app) {
            NinaEmptyState("Nutrition score is off",
                           message: "Settings → Show nutrition score turns it on again, on all your devices.",
                           art: .symbol("gauge.with.needle"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        } else if let loaded, loaded.day == current {
            list(loaded)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        }
    }

    private func list(_ loaded: Loaded) -> some View {
        let score = loaded.score
        let sections = NutritionScoreDisplay.sections(score)
        let day = loaded.day
        // "Add What's Missing" only where Log Food can log (30 days back at most).
        let onLog: (() -> Void)? = NutritionScoreDisplay.canLog(on: day, today: app.today, calendar: app.store.calendar)
            ? { logMissing(day) } : nil
        return List {
            Section {
                NutritionScoreHeaderView(header: NutritionScoreDisplay.header(score),
                                         dayTitle: Fmt.dayTitle(day, today: app.today),
                                         weekLine: weekLine(loaded),
                                         onLog: onLog)
            }
            .ninaRowSurface()
            ForEach(sections) { section in
                groupSection(section)
            }
            if let alcohol = NutritionScoreDisplay.alcohol(score) {
                Section {
                    NutritionScoreAlcoholRowView(alcohol: alcohol)
                }
                .ninaRowSurface()
            }
            if sections.isEmpty {
                Section(NutritionScoreCopy.howItWorks) {
                    // Without the sources: the footer right under it names them.
                    Text(NutritionScoreCopy.howItWorksText)
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .ninaRowSurface()
            }
            Section {
                EmptyView()
            } footer: {
                // No extra .secondary: the footer is already drawn secondary,
                // and a second one made it too faint to read.
                Text(NutritionScoreCopy.footer)
                    .font(NinaFont.note)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .ninaListSurface()
    }

    private func groupSection(_ section: NutritionScoreDisplay.Section) -> some View {
        Section {
            if let note = section.note {
                Text(note)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(section.rows) { row in
                NutritionScorePartRowView(row: row)
            }
            if let footer = section.footer {
                Label(footer, systemImage: "flag.checkered")
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack(alignment: .firstTextBaseline) {
                Text(section.title)
                Spacer(minLength: NinaSpace.s)
                if let points = section.points {
                    Text(points)
                        .monospacedDigit()
                        .accessibilityLabel("\(points) points")
                }
            }
        }
        .ninaRowSurface()
    }

    /// The day's week, once it has days: "Week score 72 · Good · 5 of 7 days scored".
    private func weekLine(_ loaded: Loaded) -> String? {
        guard loaded.week.days > 0 || loaded.week.scoredDays > 0 else { return nil }
        return NutritionScoreCopy.weekLine(loaded.week)
    }

    /// "Add What's Missing": Today on that day, and Log Food for it once the sheet has closed – the
    /// log sheet as a screen showing that day opens it (`LogEntryPoint.shown`: the day, the meal
    /// that fits), through `openComposer` like every other way in.
    private func logMissing(_ day: DayKey) {
        app.show(day: day)
        app.openComposer(.shown(day: day))
    }
}
