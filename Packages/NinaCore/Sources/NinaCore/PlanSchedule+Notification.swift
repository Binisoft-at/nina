import Foundation

extension PlanSchedule {
    /// What "Eaten" or "Skip" on a planned-meal notification acts on (ids). `named`: the entries
    /// the notification names, as they are now (trashed ones included); `day`: the entries of the
    /// notification's day, live and trashed.
    ///
    /// The named entries that are still live count. For a named entry in the trash – another
    /// device planned the same routine meal and the duplicate clean-up kept that copy, or a routine
    /// change planned it again – the live planned entries with its plan key on that day count
    /// instead. Empty: nothing of that meal is left to act on (Nina opens the day).
    public static func notificationTargets(named: [Item], day: [Item]) -> [String] {
        var result = named.filter { !$0.isTrashed }.map(\.id)
        let keys = Set(named.filter { $0.isTrashed && !$0.key.isEmpty }.map(\.key))
        guard !keys.isEmpty else { return result }
        var taken = Set(result)
        for item in day where !item.isTrashed && keys.contains(item.key) && item.status == EntryStatus.planned.rawValue {
            if taken.insert(item.id).inserted { result.append(item.id) }
        }
        return result
    }
}
