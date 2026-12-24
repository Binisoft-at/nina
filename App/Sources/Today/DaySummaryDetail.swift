import SwiftUI
import BinisoftKit
import NinaCore

/// The "Your day" detail (`AppSheet.daySummary`): the verdict, Ask Nina's evening summary and
/// "Ask Nina about this day" (with AI on), calories against the day's goal with the day type,
/// protein, planned meals eaten, checks done, what the week so far means for the plan, health
/// notes from the markers and one tip for the next day ("Today" on yesterday's detail).
struct DaySummaryDetailView: View {
    let day: DayKey

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var loaded: YourDayLoaded?

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(YourDayText.pageTitle)
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            #if os(macOS)
                            .keyboardShortcut(.cancelAction)
                            #endif
                            .ninaConfirmTint()
                    }
                }
        }
        .task(id: DaySummaryData.viewKey(app, day: day)) {
            let next = await DaySummaryData.loadForView(app: app, day: day)
            guard !Task.isCancelled else { return }
            loaded = next
            if let facts = next.facts, let fingerprint = next.fingerprint {
                AIDayNotes.current(app).dayLoaded(app: app, facts: facts, fingerprint: fingerprint)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let loaded {
            let summary = loaded.summary
            List {
                heroSection(summary)
                if app.asksNina {
                    YourDayNoteSection(day: day, loaded: loaded)
                }
                daySection(summary)
                // Round 10: the day's nutrition score (YourDayScore.swift).
                YourDayScoreSection(day: day)
                if let effect = summary.planEffect {
                    weekSection(effect)
                }
                if !summary.notes.isEmpty {
                    notesSection(summary.notes)
                }
                Section(nextDayTitle) {
                    Label {
                        Text(summary.tip)
                            .font(NinaFont.rowDetail)
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(NinaColor.accent)
                    }
                }
                .ninaRowSurface()
                Section {
                    Button {
                        app.present(.dayNutrition(day))
                    } label: {
                        Label("All Nutrients of the Day", systemImage: "list.bullet")
                    }
                    .ninaLink()
                    Button {
                        app.present(.markers(nil))
                    } label: {
                        Label("Nutrient Markers", systemImage: "gauge.with.dots.needle.67percent")
                    }
                    .ninaLink()
                }
                .ninaRowSurface()
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
            .ninaListSurface()
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        }
    }

    /// The tip's header: "Today" on yesterday's detail, whose tip says "today" (`Input.nextDayIsToday`).
    private var nextDayTitle: String {
        day.adding(days: 1, calendar: app.store.calendar) == app.today ? "Today" : "Tomorrow"
    }

    private func heroSection(_ summary: DaySummary.Summary) -> some View {
        Section {
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    summary.pill
                    Spacer(minLength: NinaSpace.s)
                    Text(Fmt.dayTitle(day, today: app.today))
                        .font(NinaFont.label)
                        .foregroundStyle(.secondary)
                }
                Text(summary.headline)
                    .font(NinaFont.metricS)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, NinaSpace.xs)
            .accessibilityElement(children: .combine)
        }
        .ninaRowSurface()
    }

    @ViewBuilder
    private func daySection(_ summary: DaySummary.Summary) -> some View {
        Section {
            ValueRow(label: summary.dayType.isEmpty ? "Calories" : "Calories · \(summary.dayType) day",
                     value: "\(Fmt.number(summary.energy.eaten)) / \(Fmt.number(summary.energy.goal))", unit: "kcal",
                     tone: energyTone(summary))
            if summary.protein.goal > 0 {
                ValueRow(label: "Protein", value: "\(Fmt.number(summary.protein.eaten)) / \(Fmt.number(summary.protein.goal))",
                         unit: "g", tone: summary.protein.share >= Adherence.proteinShare ? .onTrack : nil)
            }
            if summary.plannedTotal > 0 {
                ValueRow(label: "Planned meals eaten", value: "\(summary.plannedEaten) of \(summary.plannedTotal)")
            }
            if summary.checksDue > 0 {
                ValueRow(label: "Checks done", value: "\(summary.checksDone) of \(summary.checksDue)",
                         tone: summary.checksDone >= summary.checksDue ? .onTrack : nil)
            }
        } header: {
            Text("The day")
        }
        .ninaRowSurface()
    }

    private func energyTone(_ summary: DaySummary.Summary) -> NinaTone? {
        switch summary.verdict {
        case .onPlan: return NinaTone.onTrack
        case .offPlan: return NinaTone.outside
        case .close, .notEnoughLogged: return nil
        }
    }

    private func weekSection(_ effect: DaySummary.PlanEffect) -> some View {
        Section {
            Text(effect.text)
                .font(NinaFont.rowDetail)
                .fixedSize(horizontal: false, vertical: true)
            ValueRow(label: "Average a day", value: Fmt.number(effect.averageEnergy), unit: "kcal")
            ValueRow(label: "Goal a day", value: Fmt.number(effect.averageGoal), unit: "kcal")
            if let expected = effect.expectedRate {
                ValueRow(label: "At this pace", value: DisplayNumber.signed(expected, decimals: 1), unit: "kg a week")
            }
        } header: {
            Text("This week")
        } footer: {
            Text(effect.days == 1 ? "From 1 logged day this week." : "From \(effect.days) logged days this week.")
        }
        .ninaRowSurface()
    }

    private func notesSection(_ notes: [DaySummary.Note]) -> some View {
        Section {
            ForEach(notes) { note in
                Label {
                    Text(note.text)
                        .font(NinaFont.rowDetail)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: note.isHigh ? "arrow.up.right" : "arrow.down.right")
                        .foregroundStyle(NinaColor.outsideInk)
                }
            }
            #if os(macOS)
            // The Mac's list cuts a section footer to one line: the disclaimer is a row there.
            Text(NutrientMarkers.notADiagnosis)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        } header: {
            Text("Health notes")
        } footer: {
            #if !os(macOS)
            Text(NutrientMarkers.notADiagnosis)
            #endif
        }
        .ninaRowSurface()
    }
}
