import Foundation
import NinaCore

// "My Foods": own foods, and own versions of built-in foods only when they change the food
// (`FoodRecord.isCustomized(from:)`). A copy made to hold a favourite, tags or the usual amount
// stays a built-in food.
extension FoodLibrary {
    /// One of "My Foods" (not meals or recipes).
    func isOwn(_ record: FoodRecord) -> Bool {
        guard record.recordID != nil, record.ref.kind != .recipe else { return false }
        guard record.ref.kind == .catalog, let shipped = catalog[record.ref] else { return true }
        return record.isCustomized(from: shipped)
    }
}
