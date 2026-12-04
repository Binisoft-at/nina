import Foundation

extension AIPackage {
    /// The package's three steps (round 6's timeline): 0 add photos and notes, 1 download, 2 import
    /// the answer. The current one is the first not done: step 1 is done once something is in the
    /// package, step 2 once all of it was sent – a photo added after sending goes back to step 2.
    public static func currentStep(items: [AIPackageItem]) -> Int {
        if items.isEmpty { return 0 }
        return items.contains { $0.sent == nil } ? 1 : 2
    }

    /// The header's note for a step that is ready: "3 photos and 1 note ready", "Sent".
    public static func stepNote(items: [AIPackageItem]) -> String? {
        switch currentStep(items: items) {
        case 1:
            let photos = items.filter(\.hasPhoto).count
            return "\(countText(photos: photos, notes: items.count - photos)) ready"
        case 2:
            return "Sent – now the answer"
        default:
            return nil
        }
    }
}
