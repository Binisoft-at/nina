import SwiftUI
import BinisoftKit
import NinaCore

/// Insights' "Nutrient markers" card: the six markers that matter most right now (the ones out
/// of range first, NinaCore `NutrientMarkers.top`), each with its 7-day average, a status and a
/// bar against its reference value. "All Markers" opens every marker; "Sources" where the numbers
/// come from. Reference values for healthy adults, from the food log – never a diagnosis.
struct MarkersCard: View {
    @Environment(AppModel.self) private var app
    @State private var insights: NutritionInsights?

    var body: some View {
        NinaCard("Nutrient markers", symbol: "gauge.with.dots.needle.67percent",
                 info: NinaInfo("Nutrient markers", MarkersText.info),
                 footer: MarkersText.footer) {
            if let insights {
                content(insights)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .task(id: NutritionInsights.key(app)) {
            let loaded = await NutritionInsights.load(app: app)
            guard !Task.isCancelled else { return }
            insights = loaded
        }
    }

    @ViewBuilder
    private func content(_ insights: NutritionInsights) -> some View {
        let top = insights.top
        if top.isEmpty {
            Text(MarkersText.empty)
                .font(NinaFont.rowDetail)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: NinaSpace.m) {
                ForEach(top) { marker in
                    Button {
                        app.sheet = .markers(marker.id)
                    } label: {
                        MarkerRow(marker: marker)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the numbers behind it")
                }
                if insights.hiddenOutOfRange > 0 {
                    Text(MarkersText.more(insights.hiddenOutOfRange))
                        .font(NinaFont.note)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        links
    }

    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: NinaSpace.l) {
                allButton
                sourcesButton
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: NinaSpace.s) {
                allButton
                sourcesButton
            }
        }
        .padding(.top, NinaSpace.xxs)
    }

    private var allButton: some View {
        Button {
            app.sheet = .markers(nil)
        } label: {
            Label("All Markers", systemImage: "list.bullet")
        }
        .ninaLink()
    }

    private var sourcesButton: some View {
        Button {
            app.sheet = .markerSources
        } label: {
            Label("Sources", systemImage: "books.vertical.fill")
        }
        .ninaLink()
    }
}

/// One marker: name and status pill, the value a day and the reference, the range bar.
struct MarkerRow: View {
    let marker: NutrientMarkers.Marker
    /// Shows the one-line explanation under the bar (the All Markers page).
    var showsExplanation = false

    var body: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs + 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: NinaSpace.s) {
                    title
                    Spacer(minLength: NinaSpace.s)
                    marker.status.pill
                }
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    title
                    marker.status.pill
                }
            }
            if marker.status != .notEnoughData {
                MarkerRangeBar(marker: marker)
            }
            if showsExplanation || marker.status == .notEnoughData {
                Text(marker.explanation)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(marker.spokenText)
        // The label already carries the explanation without enough data.
        .accessibilityValue(showsExplanation && marker.status != .notEnoughData ? marker.explanation : "")
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: NinaSpace.xxs) {
            Text(marker.name)
                .font(NinaFont.row.weight(.medium))
            Text(detail)
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "18 g a day · aim for at least 25 g" (the 4-week average says so).
    private var detail: String {
        var parts = [marker.perDayText]
        let range = marker.rangeText
        if !range.isEmpty, marker.status != .notEnoughData { parts.append(range) }
        if marker.basis == .month, marker.status != .notEnoughData { parts.append("4 weeks") }
        return parts.joined(separator: " · ")
    }
}

/// The marker's bar: the good zone tinted (from the minimum on, or up to the limit), the reference
/// as a line, the value as a dot. Information markers show the dot alone. Grows with the text.
struct MarkerRangeBar: View {
    let marker: NutrientMarkers.Marker
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 8
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let scale = marker.scale
        GeometryReader { proxy in
            bar(scale, width: proxy.size.width)
        }
        .frame(height: knob)
        .accessibilityHidden(true)
        .ninaAnimation(NinaMotion.fill, value: scale.position ?? 0)
    }

    /// The dot's size and the line's height: a little taller than the bar.
    private var knob: CGFloat { height + 6 }

    /// The bar `height` tall, the line and the dot `knob` tall, all in plain CGFloat math.
    private func bar(_ scale: NutrientMarkers.Scale, width: CGFloat) -> some View {
        let bandStart = CGFloat(scale.bandStart)
        let bandWidth = CGFloat(scale.bandEnd - scale.bandStart)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(NinaColor.neutral.opacity(0.16))
                .frame(height: height)
            if bandWidth > 0 {
                Capsule()
                    .fill(NinaColor.accent.opacity(NinaColor.tintOpacity(scheme) * 2))
                    .frame(width: max(height, width * bandWidth), height: height)
                    .offset(x: width * bandStart)
            }
            if let line = scale.line {
                Rectangle()
                    .fill(Color.primary.opacity(0.45))
                    .frame(width: 2, height: knob)
                    .offset(x: lineOffset(CGFloat(line), width: width))
            }
            if let position = scale.position {
                Circle()
                    .fill(dotColor)
                    .overlay(Circle().strokeBorder(NinaColor.card, lineWidth: 2))
                    .frame(width: knob, height: knob)
                    .offset(x: dotOffset(CGFloat(position), width: width))
            }
        }
        .frame(width: width, height: knob, alignment: .leading)
    }

    private func lineOffset(_ fraction: CGFloat, width: CGFloat) -> CGFloat {
        min(width - 2, max(0, width * fraction - 1))
    }

    private func dotOffset(_ fraction: CGFloat, width: CGFloat) -> CGFloat {
        min(width - knob, max(0, width * fraction - knob / 2))
    }

    private var dotColor: Color {
        marker.status.isOut ? NinaColor.outside : (marker.status == .inRange ? NinaColor.accent : marker.color)
    }
}

/// The markers' fixed texts.
enum MarkersText {
    static let footer = "Reference values for healthy adults, from your food log – not a diagnosis."

    /// Under the rows when more markers are out of range than the card shows.
    static func more(_ count: Int) -> String {
        count == 1 ? "1 more outside its range – in All Markers." : "\(count) more outside their range – in All Markers."
    }

    static let empty = "Log at least 4 days with foods that list their nutrients – most foods in Nina's library do – "
        + "and your markers show up here."

    static var info: String {
        "Your average of the last 7 finished days for each nutrient, against a reference value for healthy adults "
            + "(EFSA and WHO). Foods that don't list a nutrient count as unknown, so a marker needs 4 logged days and "
            + "most of your calories from foods with a value for it. " + NutrientMarkers.notADiagnosis
    }
}
