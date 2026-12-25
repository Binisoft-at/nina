import SwiftUI
import PhotosUI
import NinaCore
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// Round 10, the food camera's pages besides the camera and the cards (PhotoLogSheet.swift):
// choosing a photo where there is no camera (the Mac: also by dropping an image), the photo while
// it is read on the device or while Nina looks at it, and the messages – a Nina link's card (Open),
// a barcode nobody knows (a photo of its label), a code that isn't for food, setting up Ask Nina,
// nothing found, a request that failed. Every message has a way on (another photo, search).

/// No camera here (the Mac, a device without one): the Photos picker, and on the Mac a drop target.
struct PhotoLogPickerPage: View {
    @Binding var pickerItem: PhotosPickerItem?
    /// The line under the title: anything, or the label a barcode nobody knew is waiting for.
    var prompt: String = PhotoLogFlow.pickerHint
    let onDrop: (Data) -> Void

    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: NinaSpace.xl) {
            Spacer(minLength: 0)
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(NinaColor.accentInk)
                .accessibilityHidden(true)
            VStack(spacing: NinaSpace.s) {
                Text(PhotoLogFlow.title)
                    .font(NinaFont.cardTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(prompt)
                    .font(NinaFont.rowDetail)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                NinaButtonLabel("Choose a Photo", symbol: "photo.on.rectangle")
            }
            .ninaPrimaryAction()
            #if os(macOS)
            Text("Or drop a picture here.")
                .font(NinaFont.note)
                .foregroundStyle(.secondary)
            #endif
            Spacer(minLength: 0)
        }
        .padding(NinaSpace.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        .background {
            RoundedRectangle(cornerRadius: NinaRadius.card, style: .continuous)
                .strokeBorder(NinaColor.accent.opacity(isTargeted ? 0.9 : 0), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(NinaSpace.l)
        }
        // The same drop as the progress photos' tiles (files and image data).
        .dropDestination(for: BodyPhotoDropped.self, action: { items, _ in
            guard let first = items.first else { return false }
            onDrop(first.data)
            return true
        }, isTargeted: { targeted in
            isTargeted = targeted
        })
        #endif
    }
}

/// The photo while something happens to it: read on the device, looked up, or Nina looking at it.
struct PhotoLogWorkingPage: View {
    let photo: Data?
    let title: String
    let detail: String?
    let cancelTitle: String?
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: NinaSpace.l) {
            Spacer(minLength: 0)
            if let photo {
                PhotoLogPicture(data: photo)
                    .frame(maxWidth: 320, maxHeight: 320)
            }
            HStack(spacing: NinaSpace.s) {
                ProgressView()
                Text(title)
                    .font(NinaFont.row.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            if let detail {
                Text(detail)
                    .font(NinaFont.note)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let cancelTitle {
                Button(cancelTitle, role: .cancel, action: onCancel)
                    .ninaLink()
            }
            Spacer(minLength: 0)
        }
        .padding(NinaSpace.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A photo from data (the camera's still, a picked photo), rounded.
struct PhotoLogPicture: View {
    let data: Data

    var body: some View {
        if let image {
            image
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: NinaRadius.card, style: .continuous))
                .accessibilityLabel("Your photo")
        }
    }

    private var image: Image? {
        #if os(iOS)
        return UIImage(data: data).map { Image(uiImage: $0) }
        #elseif os(macOS)
        return NSImage(data: data).map { Image(nsImage: $0) }
        #else
        return nil
        #endif
    }
}

/// A message with a way on: a Nina link's card, a barcode nobody knows, a code that isn't for food,
/// Ask Nina to set up, a failed request, search.
struct PhotoLogMessagePage: View {
    let title: String
    let message: String
    let symbol: String
    let primary: NinaEmptyAction?
    let secondary: NinaEmptyAction?
    let more: [NinaEmptyAction]

    init(_ title: String, message: String, symbol: String, primary: NinaEmptyAction? = nil,
         secondary: NinaEmptyAction? = nil, more: [NinaEmptyAction] = []) {
        self.title = title
        self.message = message
        self.symbol = symbol
        self.primary = primary
        self.secondary = secondary
        self.more = more
    }

    var body: some View {
        ScrollView {
            VStack(spacing: NinaSpace.m) {
                NinaEmptyState(title, message: message, art: .symbol(symbol), primary: primary, secondary: secondary)
                ForEach(Array(more.enumerated()), id: \.offset) { _, action in
                    if let symbol = action.symbol {
                        Button(action.title, systemImage: symbol, action: action.action)
                            .ninaLink()
                    } else {
                        Button(action.title, action: action.action)
                            .ninaLink()
                    }
                }
            }
            .padding(.vertical, NinaSpace.xxl)
            .frame(maxWidth: .infinity)
        }
    }
}
