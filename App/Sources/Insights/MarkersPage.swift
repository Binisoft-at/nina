import SwiftUI
import BinisoftKit
import NinaCore

/// "All markers": every nutrient marker by group (protein, fiber & water; less is better;
/// minerals; vitamins), each with its value, status, bar and one-line explanation; a marker opens
/// its numbers (`MarkerDetailView`), "Sources" the reference values (`MarkerSourcesView`).
/// Shown as a sheet (`AppSheet.markers`), opened on one marker when the card's row was tapped.
struct MarkersPage: View {
    /// The marker to open first; nil starts on the list.
    let focus: NutrientMarkers.MarkerID?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var insights: NutritionInsights?
    @State private var path: [MarkersRoute] = []
    @State private var openedFocus = false

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationTitle("Nutrient Markers")
                .inlineNavigationTitle()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            #if os(macOS)
                            .keyboardShortcut(.cancelAction)
                            #endif
                            .ninaConfirmTint()
                    }
                    ToolbarItem(placement: .primaryAction) {
                        // A button on the path, not a NavigationLink: links in a toolbar don't
                        // push reliably on every platform.
                        Button {
                            path.append(.sources)
                        } label: {
                            Label("Sources", systemImage: "books.vertical.fill")
                        }
                    }
                }
                .navigationDestination(for: MarkersRoute.self) { route in
                    destination(route)
                }
        }
        .task(id: NutritionInsights.key(app)) {
            let loaded = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            insights = loaded
            if !openedFocus, let focus {
                openedFocus = true
                path = [.marker(focus)]
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        if let insights {
            List {
                Section {
                    Text(MarkersPageText.intro(insights))
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .ninaRowSurface()
                ForEach(NutrientMarkers.Group.allCases) { group in
                    Section(group.title) {
                        ForEach(insights.markers.filter { $0.group == group }) { marker in
                            NavigationLink(value: MarkersRoute.marker(marker.id)) {
                                MarkerRow(marker: marker, showsExplanation: true)
                                    .padding(.vertical, NinaSpace.xs)
                            }
                        }
                    }
                    .ninaRowSurface()
                }
                Section {
                    Text(NutrientMarkers.notADiagnosis)
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .ninaRowSurface()
            }
            .ninaListSurface()
            #if os(iOS)
            .listStyle(.insetGrouped)
            #else
            .listStyle(.inset)
            #endif
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ninaListSurface()
        }
    }

    @ViewBuilder
    private func destination(_ route: MarkersRoute) -> some View {
        switch route {
        case .marker(let id):
            if let marker = insights?.marker(id) {
                MarkerDetailView(marker: marker)
            } else {
                ProgressView()
            }
        case .sources:
            MarkerSourcesView(person: insights?.person ?? NutrientMarkers.Person())
        }
    }
}

enum MarkersRoute: Hashable {
    case marker(NutrientMarkers.MarkerID)
    case sources
}

/// One marker's numbers: the 7-day and 4-week averages, the day so far, how much of the food
/// listed the nutrient, the reference with its source and what helps.
struct MarkerDetailView: View {
    let marker: NutrientMarkers.Marker

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: NinaSpace.m) {
                    MarkerRow(marker: marker)
                    // Without enough data the row already says why.
                    if marker.status != .notEnoughData {
                        Text(marker.explanation)
                            .font(NinaFont.rowDetail)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, NinaSpace.xs)
            }
            .ninaRowSurface()
            Section {
                averageRow(.week, marker.week)
                averageRow(.month, marker.month)
                if let today = marker.today {
                    ValueRow(label: "Today so far", value: NutrientMarkers.numberText(today), unit: unitText,
                             tone: marker.todayStatus == .high ? .outside : nil,
                             status: marker.todayStatus == .high ? "Over" : nil)
                }
            } header: {
                Text("Your numbers")
            } footer: {
                Text(MarkersPageText.coverageNote(marker))
            }
            .ninaRowSurface()
            Section {
                if !marker.rangeText.isEmpty {
                    ValueRow(label: "Reference", value: marker.rangeText)
                }
                if !marker.reference.note.isEmpty {
                    // Notes can be long ("the lower value (women before menopause: 16 mg)"): they
                    // wrap instead of a one-line metric value.
                    VStack(alignment: .leading, spacing: NinaSpace.xxs) {
                        Text("Applies to")
                            .font(NinaFont.row)
                        Text(marker.reference.note)
                            .font(NinaFont.rowDetail)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let target = marker.personalTarget {
                    ValueRow(label: "Your goal", value: NutrientMarkers.amountText(target, .grams))
                }
                if let perKilogram = marker.perKilogram {
                    ValueRow(label: "Per kg of body weight", value: NutrientMarkers.numberText(perKilogram), unit: "g")
                }
                Text(marker.reference.detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text("Reference · \(marker.source)")
            } footer: {
                Text(NutrientMarkers.notADiagnosis)
            }
            .ninaRowSurface()
            if marker.status.isOut {
                Section("What helps") {
                    Text(NutrientMarkers.advice(marker.id))
                        .font(NinaFont.rowDetail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .ninaRowSurface()
            }
        }
        .ninaListSurface()
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .navigationTitle(marker.name)
        .inlineNavigationTitle()
    }

    private var unitText: String {
        marker.unit == .percentOfEnergy ? "% of calories" : marker.unit.symbol
    }

    private func averageRow(_ window: NutrientMarkers.Window, _ average: NutrientMarkers.Average) -> some View {
        let enough = average.status != .notEnoughData
        let value = average.value.map(NutrientMarkers.numberText) ?? "–"
        return ValueRow(label: window.title, value: enough ? value : "–", unit: enough ? unitText : nil,
                        tone: average.status.tone, status: average.status.title)
    }
}

/// The page's texts.
enum MarkersPageText {
    /// "Averages of your last 7 finished days (to Monday, 9 March) …"
    static func intro(_ insights: NutritionInsights) -> String {
        let known = insights.known.count
        let total = insights.markers.count
        let intro = "Averages of your last 7 finished days, against reference values for healthy adults. "
        switch total - known {
        case ...0:
            return intro + "All \(total) markers have enough data."
        case 1:
            return intro + "\(known) of \(total) markers \(known == 1 ? "has" : "have") enough data; "
                + "the other one needs more logged days or foods that list it."
        default:
            return intro + "\(known) of \(total) markers \(known == 1 ? "has" : "have") enough data; "
                + "the others need more logged days or foods that list them."
        }
    }

    /// "85 % of your calories in these days came from foods with a fiber value."
    static func coverageNote(_ marker: NutrientMarkers.Marker) -> String {
        if marker.id == .water {
            return "Water counts what you logged as water plus the water in food, on the days with water logged."
        }
        let percent = Fmt.percent(marker.average.coverage)
        let title = marker.id.nutrient.title
        let name = title.prefix(1).lowercased() + title.dropFirst()
        return "\(percent) of your calories in the \(marker.basis == .week ? "7 days" : "4 weeks") came from foods that list "
            + "\(name). A marker needs 60 % and 4 logged days."
    }
}
