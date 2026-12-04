import Foundation

/// Which copy of the profile (goals, meals, plan, settings) a store keeps when it holds several:
/// a new device's default from before its first sync, or a backup restored on a device whose
/// synced profile hadn't arrived yet. Every device must decide the same way – if two devices each
/// kept a different copy and deleted the other, the deletes would meet in iCloud and the goals
/// would be gone everywhere.
///
/// - Different profiles (different uuids): the oldest wins (`createdAt`), so a fresh device's
///   default never overrides the synced one. Equal creation times: the smaller uuid.
/// - Copies of one profile (the same uuid – a restored backup next to the synced original): the
///   newest change wins (`modifiedAt`), so a restored copy never wins over the synced profile
///   that was changed after the backup. Equal change times: the copy whose values sort first.
/// - Copies that are equal in all of that (a restored backup of a profile unchanged since) are
///   twins: none of them is deleted – the next change to the profile makes it the newest, and the
///   others go then.
///
/// Times are compared to the millisecond: a backup keeps milliseconds, so a restored copy and the
/// original read the same on every device.
public enum ProfileMerge {
    /// One profile in the store, as the merge sees it.
    public struct Copy: Equatable, Sendable {
        public var uuid: UUID
        public var createdAt: Date
        public var modifiedAt: Date
        /// Every value of the copy in one text (the last tie-break; `NinaStore` joins its fields).
        public var content: String

        public init(uuid: UUID, createdAt: Date, modifiedAt: Date, content: String) {
            self.uuid = uuid
            self.createdAt = createdAt
            self.modifiedAt = modifiedAt
            self.content = content
        }
    }

    public struct Result: Equatable, Sendable {
        /// The copy to keep (an index into the copies given).
        public var keep: Int
        /// The copies to delete, in the order given.
        public var remove: [Int]

        public init(keep: Int, remove: [Int]) {
            self.keep = keep
            self.remove = remove
        }
    }

    /// The copy to keep and the ones to delete; nil without copies.
    public static func resolve(_ copies: [Copy]) -> Result? {
        guard !copies.isEmpty else { return nil }
        let indices = Array(copies.indices)
        // The profile: the oldest identity (its earliest creation time), ties by uuid.
        let created = Dictionary(grouping: indices, by: { copies[$0].uuid }).mapValues { group in
            group.map { millis(copies[$0].createdAt) }.min() ?? 0
        }
        guard let uuid = created.keys.min(by: { a, b in
            let (ca, cb) = (created[a] ?? 0, created[b] ?? 0)
            return ca != cb ? ca < cb : a.uuidString < b.uuidString
        }) else { return nil }
        // Its copy: the newest change, ties by content.
        let own = indices.filter { copies[$0].uuid == uuid }
        guard let keep = own.min(by: { ranksBefore(copies[$0], copies[$1]) }) else { return nil }
        let remove = indices.filter { index in
            guard index != keep else { return false }
            return !isTwin(copies[index], of: copies[keep])
        }
        return Result(keep: keep, remove: remove)
    }

    /// Within one profile's copies: newer change first, then the content that sorts first.
    static func ranksBefore(_ a: Copy, _ b: Copy) -> Bool {
        let (ma, mb) = (millis(a.modifiedAt), millis(b.modifiedAt))
        if ma != mb { return ma > mb }
        return a.content < b.content
    }

    /// The same profile, changed at the same time, with the same values.
    static func isTwin(_ a: Copy, of b: Copy) -> Bool {
        a.uuid == b.uuid && millis(a.modifiedAt) == millis(b.modifiedAt) && a.content == b.content
    }

    /// Milliseconds since 2001, to the nearest.
    static func millis(_ date: Date) -> Int64 {
        let value = (date.timeIntervalSinceReferenceDate * 1000).rounded()
        guard value.isFinite, abs(value) < 9e18 else { return 0 }
        return Int64(value)
    }
}
