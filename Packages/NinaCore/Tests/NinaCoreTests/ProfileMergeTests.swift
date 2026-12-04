import Foundation
import Testing
@testable import NinaCore

@Suite("Duplicate profiles: every device keeps the same one")
struct ProfileMergeTests {
    let created = Date(timeIntervalSinceReferenceDate: 900_000_000.123)
    let original = UUID(uuidString: "6F1B2C3D-0000-4000-8000-000000000001")!
    let other = UUID(uuidString: "0A1B2C3D-0000-4000-8000-000000000002")!

    private func copy(_ uuid: UUID, created: Date, modified: Date, content: String = "goals") -> ProfileMerge.Copy {
        ProfileMerge.Copy(uuid: uuid, createdAt: created, modifiedAt: modified, content: content)
    }

    @Test func theOldestProfileWinsOverANewDevicesDefault() {
        let synced = copy(original, created: created, modified: created.addingTimeInterval(100))
        let fresh = copy(other, created: created.addingTimeInterval(86_400 * 30), modified: created.addingTimeInterval(86_400 * 30 + 5))
        #expect(ProfileMerge.resolve([fresh, synced]) == ProfileMerge.Result(keep: 1, remove: [0]))
        #expect(ProfileMerge.resolve([synced, fresh]) == ProfileMerge.Result(keep: 0, remove: [1]))
    }

    @Test func aRestoredCopyNeverWinsOverTheNewerSyncedProfile() {
        // The backup was made, then the goals changed on another device; the backup is restored
        // on a new iPad before the synced profile arrived. Same uuid, same creation date.
        let backupTime = created.addingTimeInterval(86_400)
        let restored = copy(original, created: Date(timeIntervalSinceReferenceDate: 900_000_000.123), modified: backupTime, content: "old goals")
        let synced = copy(original, created: created, modified: backupTime.addingTimeInterval(3600), content: "new goals")
        // Whatever order the store fetches them in, on every device.
        #expect(ProfileMerge.resolve([restored, synced]) == ProfileMerge.Result(keep: 1, remove: [0]))
        #expect(ProfileMerge.resolve([synced, restored]) == ProfileMerge.Result(keep: 0, remove: [1]))
    }

    @Test func millisecondsDecideNotTheirFractions() {
        // The original keeps microseconds on its own device; the backup kept milliseconds.
        let restored = copy(original, created: created, modified: Date(timeIntervalSinceReferenceDate: 900_100_000.456))
        let synced = copy(original, created: created, modified: Date(timeIntervalSinceReferenceDate: 900_100_000.4561))
        // Same values, changed in the same millisecond: twins, neither is deleted.
        #expect(ProfileMerge.resolve([restored, synced])?.remove == [])
        #expect(ProfileMerge.resolve([synced, restored])?.remove == [])
    }

    @Test func twinsAreKeptUntilTheNextChange() {
        let a = copy(original, created: created, modified: created)
        let b = copy(original, created: created, modified: created)
        #expect(ProfileMerge.resolve([a, b]) == ProfileMerge.Result(keep: 0, remove: []))
        // One of them is changed: on every device that one stays.
        let changed = copy(original, created: created, modified: created.addingTimeInterval(60), content: "edited")
        #expect(ProfileMerge.resolve([a, changed]) == ProfileMerge.Result(keep: 1, remove: [0]))
        #expect(ProfileMerge.resolve([changed, a]) == ProfileMerge.Result(keep: 0, remove: [1]))
    }

    @Test func aTieInTimeIsBrokenTheSameWayEverywhere() {
        let a = copy(original, created: created, modified: created, content: "b-values")
        let b = copy(original, created: created, modified: created, content: "a-values")
        #expect(ProfileMerge.resolve([a, b]) == ProfileMerge.Result(keep: 1, remove: [0]))
        #expect(ProfileMerge.resolve([b, a]) == ProfileMerge.Result(keep: 0, remove: [1]))
        let x = copy(original, created: created, modified: created)
        let y = copy(other, created: created, modified: created)
        // Two profiles created in the same millisecond: the smaller uuid.
        #expect(ProfileMerge.resolve([x, y]) == ProfileMerge.Result(keep: 1, remove: [0]))
        #expect(ProfileMerge.resolve([y, x]) == ProfileMerge.Result(keep: 0, remove: [1]))
    }

    @Test func everyCopyOfALosingProfileGoes() {
        let keep = copy(original, created: created, modified: created)
        let newer1 = copy(other, created: created.addingTimeInterval(10), modified: created.addingTimeInterval(10))
        let newer2 = copy(other, created: created.addingTimeInterval(10), modified: created.addingTimeInterval(10))
        #expect(ProfileMerge.resolve([newer1, keep, newer2]) == ProfileMerge.Result(keep: 1, remove: [0, 2]))
        #expect(ProfileMerge.resolve([]) == nil)
        #expect(ProfileMerge.resolve([keep]) == ProfileMerge.Result(keep: 0, remove: []))
    }
}
