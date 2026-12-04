import SwiftUI
import Charts
import NinaCore

// The gallery's component sections: cards, rows, entry and sheet parts, the ring and meters,
// the pace gauge, the phase timeline and celebrations, charts. Made-up values (dates in 2030).

// MARK: - Cards

struct GalleryCards: View {
    var body: some View {
        NinaCard("Weight", symbol: "scalemass.fill", tint: NinaColor.body,
                 status: StatusPill(tone: .onTrack, text: "On track"),
                 info: NinaInfo("7-day average", "Your morning weights of the last 7 days, averaged. One salty dinner barely moves it."),
                 footer: "Header: symbol, title, status, one ⓘ. Footer: a note.") {
            MetricText(value: "67.1", unit: "kg")
            ValueRow(label: "Rate", value: "+0.11", unit: "kg a week", tone: .outside, status: "Slower than planned")
        }
        NinaCard("Weekly check-in", symbol: "checklist", value: "2 min", action: {}) {
            Text("A tappable card: one button, a chevron, no ⓘ.")
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
        }
        CardSection(title: "CardSection (kept)", symbol: "flame.fill", trailing: "avg 2,357") {
            Text("Same API, now on ninaCard() with the round-6 radius.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
        }
        GalleryCard("NutrientBar (kept) · empty in a card") {
            NutrientBar(nutrient: .protein, value: 96, target: 125)
            NutrientBar(nutrient: .sugar, value: 62, target: 50)
            HStack {
                Text("No tape yet")
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Measure") {}.ninaCardAction()
            }
        }
    }
}

// MARK: - Rows

struct GalleryRows: View {
    @State private var reminders = true

    var body: some View {
        GalleryCard("NinaRow · tile, emoji with ⊕, toggle, value with ⓘ") {
            NinaRow(icon: .tile("drop.fill", .water), title: "Water", subtitle: "Glass 250 ml", value: "1.25", unit: "l", accessory: .chevron)
            Divider()
            NinaRow(icon: .emoji("🥣"), title: "Usual breakfast", subtitle: "456 kcal · 3 foods", accessory: .add("Log Usual breakfast", {}))
            Divider()
            NinaRow(icon: .tile("bell.fill", .app), title: "Coach reminders", accessory: .toggle($reminders))
            Divider()
            NinaRow(icon: .symbol("flame.fill", NinaColor.accent), title: "Measured maintenance", value: "2,430", unit: "kcal",
                    accessory: .info(NinaInfo("Measured maintenance", "What you ate on average while your weight held, over the last four weeks.")))
        }
        GalleryCard("NinaFoodRow · ValueRow · ⓘ after a label") {
            NinaFoodRow("Banana", detail: "Banane · 1 medium (118 g)", value: "105") {
                CategoryBadge(category: .fruit, emoji: "🍌", size: 40)
            }
            NinaFoodRow("Rolled oats, whole grain", detail: "Haferflocken · 40 g", value: "150") {
                CategoryBadge(category: .cereals, size: 40)
            }
            ValueRow(label: "Since the phase start", value: "+1.4", unit: "kg", tone: .onTrack)
            Text("Protein meals")
                .font(NinaFont.row)
                .info("Protein meals", "Meals with at least 25 g of protein today.")
        }
    }
}

// MARK: - Entry and sheet parts

struct GalleryEntry: View {
    @State private var weight = "67.3"
    @State private var amount = "150"
    @State private var height: Double = 171
    @State private var kilograms: Double = 67.3

    var body: some View {
        GalleryCard("SheetHero · StepHeader") {
            SheetHero("Banana", subtitle: "Banane · Fruit") {
                CategoryBadge(category: .fruit, emoji: "🍌", size: 54)
            }
            StepHeader(index: 1, count: 4, title: "Waist",
                       info: NinaInfo("Waist", "Measured at the narrowest point, in the morning."))
        }
        GalleryCard("BigNumberEntry") {
            BigNumberEntry(text: $weight, unit: "kg", label: "Weight in kilograms", step: 0.1, placeholder: "74.6",
                           focusOnAppear: false, onSameAsLast: { weight = "67.3" }) { (delta: Double) in
                weight = NumberEntryText.stepped(weight, by: delta, fallback: 67.3, range: 25...300, decimals: 1)
            }
        }
        GalleryCard("InlineNumberField · AmountControl") {
            InlineNumberField(label: "Height", value: $height, unit: "cm", step: 1, range: 100...230)
            InlineNumberField(label: "Weight", value: $kilograms, unit: "kg", step: 0.1, range: 25...300, decimals: 1,
                              info: NinaInfo("Weight", "Your 7-day average is used when there is one."))
            HStack {
                Text("Oats")
                    .font(NinaFont.row)
                Spacer(minLength: NinaSpace.s)
                AmountControl(text: $amount, unit: "g", label: "Amount of oats", step: 10) { (delta: Double) in
                    amount = NumberEntryText.stepped(amount, by: delta, fallback: 150, range: 0...2000, decimals: 0)
                }
            }
        }
    }
}

// MARK: - Ring, meters and gauges

struct GalleryCoach: View {
    private var regular: [MacroMeter] {
        [MacroMeter(.protein, value: 96, target: 125), MacroMeter(.carbs, value: 155, target: 305),
         MacroMeter(.fat, value: 29, target: 72), MacroMeter(.fiber, value: 31, target: 30)]
    }

    private var compact: [MacroMeter] {
        [MacroMeter(.protein, value: 130, target: 125), MacroMeter(.sugar, value: 62, target: 50),
         MacroMeter(.sodium, value: 1600, target: 2400)]
    }

    private var impact: [MacroMeter] {
        [MacroMeter(.protein, value: 130, target: 125, added: 34), MacroMeter(.energy, value: 1508, target: 2400, added: 248)]
    }

    var body: some View {
        GalleryCard("ProgressRing · planned beads, on the way, over") {
            HStack(spacing: NinaSpace.l) {
                ring("planned", progress: 0.45, planned: 0.7)
                ring("eaten", progress: 0.82, planned: 0)
                ring("over", progress: 1.12, planned: 0)
            }
        }
        GalleryCard("MacroMeters · regular (fiber reached)") {
            MacroMeters(regular)
        }
        GalleryCard("compact (sugar over its limit) · row with the part just added") {
            MacroMeters(compact, style: .compact)
            MacroMeters(impact, style: .row)
        }
    }

    private func ring(_ name: String, progress: Double, planned: Double) -> some View {
        VStack(spacing: NinaSpace.xs) {
            ZStack {
                ProgressRing(progress: progress, lineWidth: 10, planned: planned)
                Text(Fmt.percent(progress))
                    .font(NinaFont.metricXS)
            }
            .frame(width: 84, height: 84)
            GalleryCaption(name)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Timeline, charts and celebrations

/// Made-up chart points.
struct GalleryPoint: Identifiable {
    let day: Int
    let average: Double
    let raw: Double
    let low: Double
    let high: Double
    var id: Int { day }

    /// Days from 1 Jan 2030.
    var date: Date { Date(timeIntervalSince1970: 1_893_456_000 + Double(day) * 86_400) }

    static let samples: [GalleryPoint] = (0..<21).map { (day: Int) -> GalleryPoint in
        let trend = 72.0 + Double(day) * 0.025
        let wobble = Double((day * 37) % 7) / 10 - 0.3
        return GalleryPoint(day: day, average: trend, raw: trend + wobble, low: 71.9 + Double(day) * 0.02, high: 72.3 + Double(day) * 0.035)
    }
}

/// Made-up calorie days, coloured by verdict.
struct GalleryBar: Identifiable {
    let name: String
    let kcal: Double
    let tone: NinaTone
    var id: String { name }

    static let samples: [GalleryBar] = [
        GalleryBar(name: "Mon", kcal: 2380, tone: .onTrack), GalleryBar(name: "Tue", kcal: 2710, tone: .outside),
        GalleryBar(name: "Wed", kcal: 2290, tone: .onTrack), GalleryBar(name: "Thu", kcal: 1960, tone: .under),
        GalleryBar(name: "Fri", kcal: 2450, tone: .onTrack), GalleryBar(name: "Sat", kcal: 2620, tone: .outside),
        GalleryBar(name: "Sun", kcal: 1180, tone: .neutral),
    ]
}

/// The pace gauge, the phase timeline and the celebrations.
struct GalleryGauges: View {
    private var phases: [PhaseTimeline.Phase] {
        [PhaseTimeline.Phase(id: "cut", title: "Cut", detail: "Jan 7 – Mar 10", start: 0, end: 0.3, stage: .done),
         PhaseTimeline.Phase(id: "gain", title: "Lean gain", detail: "Mar 11 – ~Jun 30", start: 0.3, end: 0.72, stage: .running(0.45)),
         PhaseTimeline.Phase(id: "hold", title: "Maintain", detail: "from ~Jul 1", start: 0.72, end: 1, stage: .planned)]
    }

    var body: some View {
        GalleryCard("PaceGauge · on track, slower, gathering, compact") {
            PaceGauge(rate: 0.21, corridor: 0.10...0.30, planned: 0.15...0.25, tone: .onTrack)
            PaceGauge(rate: 0.06, corridor: 0.10...0.30, planned: 0.15...0.25, tone: .outside)
            PaceGauge(rate: nil, corridor: 0.10...0.30, planned: 0.15...0.25, tone: .neutral)
            PaceGauge(rate: 0.21, corridor: 0.10...0.30, planned: 0.15...0.25, tone: .onTrack, style: .compact)
        }
        GalleryCard("PhaseTimeline") {
            PhaseTimeline(phases: phases, today: 0.49)
        }
        CelebrationCard("Week 4 done", detail: "From tomorrow: rest days 2,250 kcal")
    }
}

struct GalleryCharts: View {
    var body: some View {
        GalleryCard("Weight · corridor, 7-day average, mornings") {
            weightChart
            HStack(spacing: NinaSpace.m) {
                NinaChartLegendItem("7-day average", color: NinaColor.accent)
                NinaChartLegendItem("Morning", color: NinaChart.rawPoint, mark: .dot)
                NinaChartLegendItem("Plan", color: NinaChart.corridorFill, mark: .band)
            }
        }
        GalleryCard("Calories by verdict · callout · not enough data") {
            calorieChart
            HStack(alignment: .top, spacing: NinaSpace.m) {
                NinaChartCallout(title: "Tue 8 Jan", value: "2,710", unit: "kcal")
                NinaChartPlaceholder("3 more weigh-ins draw your trend", height: 64)
            }
        }
    }

    private var weightChart: some View {
        Chart {
            ForEach(GalleryPoint.samples) { (point: GalleryPoint) in
                AreaMark(x: .value("Day", point.date, unit: .day),
                         yStart: .value("Plan from", point.low), yEnd: .value("Plan to", point.high))
                    .foregroundStyle(NinaChart.corridorFill)
            }
            ForEach(GalleryPoint.samples) { (point: GalleryPoint) in
                PointMark(x: .value("Day", point.date, unit: .day), y: .value("Morning weight", point.raw))
                    .foregroundStyle(NinaChart.rawPoint)
                    .symbolSize(NinaChart.pointSize)
            }
            ForEach(GalleryPoint.samples) { (point: GalleryPoint) in
                LineMark(x: .value("Day", point.date, unit: .day), y: .value("7-day average", point.average),
                         series: .value("Line", "7-day average"))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(NinaColor.accent)
                    .lineStyle(NinaChart.line)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .ninaChartAxes()
        .frame(height: 140)
    }

    private var calorieChart: some View {
        Chart {
            ForEach(GalleryBar.samples) { (bar: GalleryBar) in
                BarMark(x: .value("Day", bar.name), y: .value("Energy", bar.kcal))
                    .foregroundStyle(NinaChart.verdictColor(bar.tone))
                    .cornerRadius(NinaChart.barCornerRadius)
            }
        }
        .ninaChartAxes(yValues: 3, xValues: 7)
        .frame(height: 120)
    }
}
