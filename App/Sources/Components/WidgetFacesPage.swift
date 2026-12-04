import SwiftUI
import BinisoftKit

// `-Demo -DemoScreen widgets`: a page that renders every widget face in frames, so CI
// screenshots show the widgets (they have no screenshots of their own). A placeholder until the
// faces move into Shared/UI/WidgetFaces.swift (round 6, group G5 – which owns this file from
// then on): replace the frames' content with the faces for each family and the demo snapshot.

struct WidgetFacesPage: View {
    @Environment(\.dismiss) private var dismiss

    /// The families and their sizes in points on a 6.3-inch iPhone.
    private let frames: [(name: String, width: CGFloat, height: CGFloat)] = [
        ("Today · small", 170, 170), ("Today · medium", 364, 170),
        ("Coach · small", 170, 170), ("Coach · medium", 364, 170),
        ("Lock Screen · circular", 76, 76), ("Lock Screen · rectangular", 172, 76),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NinaSpace.l) {
                    ForEach(frames.indices, id: \.self) { (index: Int) in
                        placeholder(frames[index].name, width: frames[index].width, height: frames[index].height)
                    }
                }
                .padding(NinaSpace.l)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(NinaColor.screen)
            .navigationTitle("Widgets")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheetFrame(minWidth: 560, minHeight: 560)
    }

    private func placeholder(_ name: String, width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: NinaSpace.xs) {
            GalleryCaption(name)
            RoundedRectangle(cornerRadius: min(22, height / 3), style: .continuous)
                .fill(NinaColor.forestGradient)
                .frame(width: width, height: height)
                .overlay {
                    Text("Widget face")
                        .font(NinaFont.note)
                        .foregroundStyle(Color.white.opacity(0.85))
                }
        }
    }
}
