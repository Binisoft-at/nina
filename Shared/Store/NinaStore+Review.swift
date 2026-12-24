import Foundation
import NinaCore

// Round 10, review before adding (docs/AI.md → "Review before adding"): the entry changes a confirmed
// review makes go through the store like every other change, inside the review's one batch – none
// of them saves on its own (`AskNinaApply.apply` saves once), so Add and its Undo stay one step each.

extension NinaStore {
    /// A planned entry eaten with the amount set in a review: its values scale with the amount (as
    /// `update(_:amount:)` does). Returns what it was, for Undo; nil – nothing changed – when the amount
    /// is the same or can't be compared (another base unit, nothing to scale).
    func resizeForReview(_ entry: LogEntry, to amount: AmountText) -> (amount: AmountText, nutrients: String)? {
        let total = entry.totalAmount
        guard amount.total > 0, total > 0, amount.baseUnit == entry.base, abs(amount.total - total) > 1e-6 else { return nil }
        let before = (amount: entry.amount, nutrients: entry.nutrients)
        setReviewAmount(entry, amount: amount, nutrients: entry.values.scaled(by: amount.total / total).encoded)
        return before
    }

    /// Undo of `resizeForReview`: the amount and values exactly as they were (saved with the Undo).
    func restoreReviewAmount(_ entry: LogEntry, amount: AmountText, nutrients: String) {
        setReviewAmount(entry, amount: amount, nutrients: nutrients)
    }

    /// Values typed in a review for this one entry (the food stays as it is); saved with the batch.
    func setReviewNutrients(_ entry: LogEntry, _ values: NutrientValues) {
        entry.nutrients = values.encoded
    }

    private func setReviewAmount(_ entry: LogEntry, amount: AmountText, nutrients: String) {
        entry.nutrients = nutrients
        entry.quantity = amount.quantity
        entry.unitLabel = amount.unitLabel
        entry.unitAmount = amount.unitAmount
        entry.baseUnit = amount.baseUnit.rawValue
    }
}
