import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// Build 85: Ask Nina fills in what foods lack (NinaCore `AIAssistant+Fill`, a preview's
// `food_fills`). Each food gets only the values it doesn't have – never one it has – and its notes
// name them on one "✦ Estimated by Nina" line. A built-in food gets them in its own version, the
// one "Customize…" makes (made here when it has none), so the catalog food carries them under its
// own id, without a copy. Saved meals and recipes that use the foods get their values as the food
// editor gives them (`updateUses`); past diary entries stay as they were logged. One Undo puts
// every food back exactly as it was (its values and notes) and removes an own version made here.
// Compiled into the app and the watch: Foundation and SwiftData only.

/// What filling in values changed (for its Undo).
struct FoodFillUndo {
    struct Change {
        let food: Food
        /// The own version of a built-in food was made for this fill: Undo removes it.
        let created: Bool
        let nutrients: String
        let notes: String
    }

    var changes: [Change] = []
    var uses = FoodUseUpdate()
    /// Values filled in, in all.
    var values = 0

    var isEmpty: Bool { changes.isEmpty }
}

extension NinaStore {
    /// Gives each food the values among `values` it lacks. Returns the foods as they are now (by
    /// their reference) with what Undo needs.
    func fillNutrients(_ fills: [(record: FoodRecord, values: NutrientValues)],
                       saveNow: Bool = true) -> (undo: FoodFillUndo, records: [String: FoodRecord]) {
        var undo = FoodFillUndo()
        var records: [String: FoodRecord] = [:]
        var changed: [Food] = []
        for fill in fills {
            let record = fill.record
            let own = record.recordID.flatMap { food($0) }
                ?? (record.ref.kind == .catalog ? overlay(catalogID: record.ref.rawValue) : nil)
            guard record.ref.kind == .food || record.ref.kind == .catalog else { continue }
            // An own food that is gone (or in Recently Deleted) is left alone; only a built-in food
            // gets an own version made.
            if let own, own.deletedAt != nil { continue }
            if own == nil, record.ref.kind != .catalog { continue }
            let target = own ?? personalize(record)
            var values = NutrientValues(encoded: target.nutrients)
            var added: [Nutrient] = []
            for nutrient in fill.values.known where values[nutrient] == nil {
                values[nutrient] = fill.values[nutrient]
                added.append(nutrient)
            }
            guard !added.isEmpty else {
                // Nothing was missing after all: an own version made just now goes again.
                if own == nil { context.delete(target) }
                continue
            }
            undo.changes.append(FoodFillUndo.Change(food: target, created: own == nil, nutrients: target.nutrients,
                                                    notes: target.notes))
            target.nutrients = values.encoded
            target.notes = AIAssistant.estimateNote(target.notes, adding: added)
            target.touch()
            undo.values += added.count
            changed.append(target)
            records[record.ref.rawValue] = target.record
        }
        undo.uses = updateUses(of: changed, saveNow: false)
        if saveNow { save() }
        return (undo, records)
    }

    /// Puts the foods back as they were, and the saved meals and recipes that use them.
    func undo(_ fill: FoodFillUndo, saveNow: Bool = true) {
        undo(fill.uses, saveNow: false)
        for change in fill.changes.reversed() {
            if change.created {
                context.delete(change.food)
                continue
            }
            change.food.nutrients = change.nutrients
            change.food.notes = change.notes
            change.food.touch()
        }
        if saveNow { save() }
    }
}
