import SwiftUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

// Images dropped on a pose: a file from Finder or Files, a photo dragged out of Photos, an image
// from another app. The Photos card opens the photo session with it; the session takes it like a
// photo chosen with "Choose Photo" (`BodyPhotoSessionSheet.use`: turned upright, downscaled,
// saved without location or camera details, its day kept until the time is changed). Nothing is
// saved before the session's Save, which has Undo.

/// An image dropped on a pose tile, read in full (the session downscales it).
struct BodyPhotoDropped: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        // Files (Finder, Files, Photos on the Mac) – read while the system still holds the file.
        FileRepresentation(importedContentType: .image) { (received: ReceivedTransferredFile) in
            try BodyPhotoDropped(data: Data(contentsOf: received.file))
        }
        // Image data without a file (an image dragged out of another app).
        DataRepresentation(importedContentType: .image) { (data: Data) in
            BodyPhotoDropped(data: data)
        }
    }
}

/// Takes image drops on a pose tile, outlined in the accent colour while an image is over it.
private struct BodyPhotoDropTarget: ViewModifier {
    let cornerRadius: CGFloat
    /// Gets the first dropped image; false when it isn't taken (the drop then springs back).
    let action: (Data) -> Bool
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(NinaColor.accent, lineWidth: 3)
                    .opacity(isTargeted ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .dropDestination(for: BodyPhotoDropped.self, action: { items, _ in
                guard let first = items.first else { return false }
                return action(first.data)
            }, isTargeted: { targeted in
                isTargeted = targeted
            })
    }
}

extension View {
    /// A pose tile that takes a dropped image (the first one, if several are dropped).
    func bodyPhotoDrop(cornerRadius: CGFloat, perform action: @escaping (Data) -> Bool) -> some View {
        modifier(BodyPhotoDropTarget(cornerRadius: cornerRadius, action: action))
    }
}
