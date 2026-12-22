import SwiftUI
import NinaCore

// The pace state's tone in the app's colours (round 7): NinaCore `PaceSymbol` gives the one
// symbol, label and tone of "In range", "Slower than planned" … for every surface; this maps its
// tone to `NinaTone`. Compiled into the app, the watch and both widget extensions (Shared/UI).

extension NinaTone {
    /// The tone of a pace state (`PaceSymbol.tone`).
    init(_ tone: PaceSymbol.Tone) {
        switch tone {
        case .onTrack: self = .onTrack
        case .outside: self = .outside
        case .alert: self = .alert
        case .neutral: self = .neutral
        case .body: self = .body
        }
    }
}

extension PaceSymbol {
    /// Its tone in the app's colours.
    var ninaTone: NinaTone { NinaTone(tone) }
}
