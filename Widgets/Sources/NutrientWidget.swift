import WidgetKit
import SwiftUI
import AppIntents
import NinaCore

// The Nutrient widget (round 7): one nutrient the person picks – protein, fiber, sugar, salt … –
// against its goal, on the Home Screen, the Lock Screen and the watch face. It reads today's
// snapshot (the app writes every offered nutrient with its goal, `TodaySnapshot.nutrients`) and
// starts the next diary day at 0 on its own. The faces are in Shared/UI/WidgetFaces+Nutrient.swift.

/// The nutrients the widget offers (`WidgetNutrients.offered`), as its picker names them.
enum WidgetNutrientChoice: String, AppEnum {
    case protein, carbs, fat, fiber, sugar, saturatedFat, salt, caffeine, alcohol

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Nutrient"
    static let caseDisplayRepresentations: [WidgetNutrientChoice: DisplayRepresentation] = [
        .protein: "Protein",
        .carbs: "Carbs",
        .fat: "Fat",
        .fiber: "Fiber",
        .sugar: "Sugar",
        .saturatedFat: "Saturated Fat",
        .salt: "Salt",
        .caffeine: "Caffeine",
        .alcohol: "Alcohol",
    ]

    var nutrient: Nutrient {
        switch self {
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        case .fiber: .fiber
        case .sugar: .sugar
        case .saturatedFat: .saturatedFat
        case .salt: .sodium
        case .caffeine: .caffeine
        case .alcohol: .alcohol
        }
    }
}

/// The widget's setting: which nutrient it shows.
struct NutrientWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Nutrient"
    static let description: IntentDescription? = IntentDescription("Pick the nutrient the widget shows against your goal.")

    @Parameter(title: "Nutrient", default: .protein)
    var nutrient: WidgetNutrientChoice

    init() {}

    init(nutrient: WidgetNutrientChoice) {
        self.nutrient = nutrient
    }

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct NutrientEntry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot
    let nutrient: Nutrient
    /// Nothing written by the app yet.
    var isEmpty = false
}

struct NutrientProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NutrientEntry {
        NutrientEntry(date: Date(), snapshot: .placeholder, nutrient: .protein)
    }

    func snapshot(for configuration: NutrientWidgetIntent, in context: Context) async -> NutrientEntry {
        let now = Date()
        let nutrient = configuration.nutrient.nutrient
        guard !context.isPreview else { return NutrientEntry(date: now, snapshot: .placeholder, nutrient: nutrient) }
        let data = TodayWidgetData.read(now: now)
        return NutrientEntry(date: now, snapshot: data.snapshot.current(now: now), nutrient: nutrient, isEmpty: data.isEmpty)
    }

    /// The app reloads it with today's numbers; in between the next diary day starts at 0.
    func timeline(for configuration: NutrientWidgetIntent, in context: Context) async -> Timeline<NutrientEntry> {
        let now = Date()
        let nutrient = configuration.nutrient.nutrient
        let data = TodayWidgetData.read(now: now)
        let entries = data.snapshot.timeline(now: now).map { (point: TodaySnapshot.TimelinePoint) -> NutrientEntry in
            NutrientEntry(date: point.date, snapshot: point.snapshot, nutrient: nutrient, isEmpty: data.isEmpty)
        }
        return Timeline(entries: entries, policy: .after(data.snapshot.nextDayStart(after: now).addingTimeInterval(60)))
    }

    #if os(watchOS)
    /// The watch face's ready-made choices.
    func recommendations() -> [AppIntentRecommendation<NutrientWidgetIntent>] {
        [
            AppIntentRecommendation(intent: NutrientWidgetIntent(nutrient: .protein), description: "Protein"),
            AppIntentRecommendation(intent: NutrientWidgetIntent(nutrient: .fiber), description: "Fiber"),
            AppIntentRecommendation(intent: NutrientWidgetIntent(nutrient: .sugar), description: "Sugar"),
        ]
    }
    #endif
}

struct NutrientWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.nutrient, intent: NutrientWidgetIntent.self, provider: NutrientProvider()) { entry in
            NutrientWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    WidgetFaceBackground()
                }
        }
        .configurationDisplayName("Nutrient")
        .description("One nutrient against your goal – protein, fiber, sugar, salt and more.")
        .supportedFamilies(families)
    }

    private var families: [WidgetFamily] {
        #if os(watchOS)
        [.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner]
        #else
        [.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline]
        #endif
    }
}

struct NutrientWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: NutrientEntry

    var body: some View {
        #if os(watchOS)
        if family == .accessoryCorner {
            corner
                .widgetURL(WidgetFace.url("today"))
        } else {
            face
        }
        #else
        face
        #endif
    }

    private var face: some View {
        NutrientFace(snapshot: entry.snapshot, nutrient: entry.nutrient, family: WidgetFaceFamily(family),
                     mode: WidgetFaceMode(renderingMode), surface: showsBackground ? NinaColor.forest : nil, isEmpty: entry.isEmpty)
            .widgetURL(WidgetFace.url("today"))
    }

    #if os(watchOS)
    /// The watch's corner: "96 g" on the curve, the gauge along the edge.
    private var corner: some View {
        let text = NutrientFaceText(snapshot: entry.snapshot, nutrient: entry.nutrient)
        return Text("\(text.value) \(text.unit)")
            .widgetCurvesContent()
            .widgetLabel {
                cornerGauge(text)
            }
            .accessibilityLabel(text.spoken)
    }

    @ViewBuilder
    private func cornerGauge(_ text: NutrientFaceText) -> some View {
        let gauge = Gauge(value: text.gaugeValue) { Text(text.letters) }
        if renderingMode == .fullColor {
            gauge.tint(text.fill)
        } else {
            gauge.widgetAccentable()
        }
    }
    #endif
}
