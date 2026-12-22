import SwiftUI
import NinaCore

// What Siri and Shortcuts show under their answer (`ShowsSnippetView`): the day's ring, on the
// widgets' forest. "Calories Left" and "Log Water" show the small Today face; "Log Food" what was
// just logged (up to four lines, "+2 more") next to a thin ring with the kcal left. Snippets
// can't be tapped; they follow Dynamic Type up to a size that still fits, and VoiceOver reads
// one sentence. The Siri & Shortcuts page in Settings shows both (`-DemoScreen siri`).

/// One view for every snippet (an intent's answers all need the same view type).
struct NinaIntentSnippet: View {
    let snapshot: TodaySnapshot
    /// "Lunch · 310 kcal"; nil: the day's face.
    var title: String? = nil
    /// What was logged; empty: the day's face.
    var rows: [String] = []

    var body: some View {
        Group {
            if let title, !rows.isEmpty {
                NinaLoggedSnippet(snapshot: snapshot, title: title, rows: rows)
            } else {
                NinaTodaySnippet(snapshot: snapshot)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// The small Today widget's face: kcal left in the ring, the day type, protein and water.
struct NinaTodaySnippet: View {
    let snapshot: TodaySnapshot

    static let side: CGFloat = 158

    var body: some View {
        HStack {
            TodayFace(snapshot: snapshot, family: .small, mode: .fullColor)
                .padding(NinaSpace.m)
                .frame(width: Self.side, height: Self.side)
                .background(WidgetFaceBackground())
                .clipShape(RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous))
                .faceSurface()
            Spacer(minLength: 0)
        }
        .padding(NinaSpace.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TodayFaceText(snapshot: snapshot).prefixedLeftLine)
    }
}

/// "Lunch · 310 kcal": what was logged, then the kcal left with a thin ring.
struct NinaLoggedSnippet: View {
    let snapshot: TodaySnapshot
    let title: String
    let rows: [String]

    /// Lines shown before "+N more".
    static let limit = 4

    private var text: TodayFaceText { TodayFaceText(snapshot: snapshot) }

    var body: some View {
        HStack(alignment: .center, spacing: NinaSpace.l) {
            VStack(alignment: .leading, spacing: NinaSpace.xs) {
                Text(title)
                    .font(NinaFont.cardTitle)
                    .foregroundStyle(ForestStyle.primary)
                ForEach(Array(rows.prefix(Self.limit).enumerated()), id: \.offset) { item in
                    Label(item.element, systemImage: "checkmark")
                        .font(NinaFont.rowDetail)
                        .foregroundStyle(ForestStyle.secondary)
                        .lineLimit(1)
                }
                if rows.count > Self.limit {
                    Text("+\(rows.count - Self.limit) more")
                        .font(NinaFont.note)
                        .foregroundStyle(ForestStyle.secondary)
                }
            }
            Spacer(minLength: 0)
            ring
        }
        .padding(NinaSpace.l)
        .background(WidgetFaceBackground())
        .clipShape(RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous))
        .faceSurface()
        .padding(NinaSpace.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var ring: some View {
        ZStack {
            ConcentricRings(snapshot, count: 1, lineShare: 0.09, gapColor: .clear)
            VStack(spacing: 0) {
                Text(text.amount)
                    .font(NinaFont.metricS)
                    .foregroundStyle(ForestStyle.primary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(text.word)
                    .font(NinaFont.micro)
                    .foregroundStyle(ForestStyle.secondary)
                    .lineLimit(1)
            }
            .padding(NinaSpace.m)
        }
        .frame(width: 96, height: 96)
    }

    /// "Lunch · 310 kcal: 2 eggs, Toast. 890 kcal left."
    private var spoken: String {
        "\(title): \(rows.joined(separator: ", ")). \(text.leftLine)."
    }
}
