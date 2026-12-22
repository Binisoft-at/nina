import SwiftUI
import BinisoftKit
import NinaCore

/// Where the markers' numbers come from: not a diagnosis, how they're worked out, and every
/// reference value with its source (EFSA's Dietary Reference Values, WHO guidelines) for the
/// person's sex and age. Pushed from All Markers, or a sheet of its own from the card's "Sources"
/// (`AppSheet.markerSources`, `MarkerSourcesSheet`).
struct MarkerSourcesView: View {
    let person: NutrientMarkers.Person

    var body: some View {
        List {
            Section {
                Label {
                    Text(NutrientMarkers.notADiagnosis)
                        .font(NinaFont.rowDetail)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "info.circle")
                        .foregroundStyle(NinaColor.accent)
                }
            }
            .ninaRowSurface()
            Section("How it works") {
                Text(NutrientMarkers.method)
                    .font(NinaFont.rowDetail)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .ninaRowSurface()
            Section {
                ForEach(NutrientMarkers.sources(person: person)) { source in
                    VStack(alignment: .leading, spacing: NinaSpace.xs) {
                        Text(source.id.title)
                            .font(NinaFont.row.weight(.medium))
                        Text(source.text)
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, NinaSpace.xxs)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Reference values")
            } footer: {
                Text(MarkerSourcesText.footer(person))
            }
            .ninaRowSurface()
            Section("Sources") {
                ForEach(MarkerSourcesText.documents, id: \.self) { document in
                    Text(document)
                        .font(NinaFont.note)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .ninaRowSurface()
        }
        .ninaListSurface()
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
        .navigationTitle("Sources")
        .inlineNavigationTitle()
    }
}

/// The card's "Sources" as a sheet: the person from the shared read, and Done.
struct MarkerSourcesSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var person = NutrientMarkers.Person()

    var body: some View {
        NavigationStack {
            MarkerSourcesView(person: person)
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
        .task(id: NutritionInsights.key(app)) {
            let loaded = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            person = loaded.person
        }
    }
}

enum MarkerSourcesText {
    /// Who the values are for, and which of them Nina picked.
    static func footer(_ person: NutrientMarkers.Person) -> String {
        var text: String
        switch person.sex {
        case .female: text = "Values for women"
        case .male: text = "Values for men"
        case .unspecified: text = "Values for adults"
        }
        if let age = person.age { text += " aged \(age)" }
        text += ", healthy – not during pregnancy or breastfeeding."
        if person.sex == .unspecified {
            text += " No sex is set in Goals, so where men's and women's values differ, Nina uses the lower one."
        }
        if person.weightKg == nil { text += " Protein needs a weigh-in." }
        return text + " Cholesterol and mono- and polyunsaturated fat have no reference value of this kind, so they aren't markers. "
            + "Vitamin A isn't either: food tables and EFSA count the vitamin A from vegetables differently, so the numbers wouldn't compare."
    }

    /// The documents behind the numbers.
    static let documents = [
        "EFSA (European Food Safety Authority): Dietary Reference Values for nutrients, Summary report (2017), and its scientific opinions on each nutrient (2010–2019).",
        "EFSA: Scientific opinion on the safety of caffeine (2015).",
        "WHO: Guideline – sodium intake for adults and children (2012).",
        "WHO: Guideline – sugars intake for adults and children (2015).",
        "WHO: Saturated fatty acid and trans-fatty acid intake for adults and children (2023).",
        "WHO Regional Office for Europe: No level of alcohol consumption is safe for our health (2023).",
        "DGE (German Nutrition Society): reference value for fiber (30 g a day).",
    ]
}
