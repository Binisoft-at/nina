import Foundation
import Testing
@testable import NinaCore

// The list of this device's automatic backups: newest first, where each one is, whether it is
// still there, and what deleting one does to the schedule. All dates and paths are made up.

private var utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// 2030-01-07 08:00 UTC plus `days` days and `hours` hours.
private func at(_ days: Double, hours: Double = 0) -> Date {
    Date(timeIntervalSince1970: 1_894_003_200 + days * 86_400 + hours * 3600)
}

private func made(_ name: String, day: Double, place: String = BackupAutoState.appFolder) -> BackupAutoState.Made {
    BackupAutoState.Made(name: name, place: place, created: at(day), records: 100)
}

private let own = "On My iPhone → Nina"
private let cloud = BackupAutoState.Folder(id: "/Cloud/com~apple~CloudDocs/Nina", title: "iCloud Drive → Nina", bookmark: Data([1]))

@Suite("Backup: the list of automatic backups")
struct BackupScheduleListTests {
    @Test func newestFirstWithTheirPlaces() {
        var state = BackupAutoState(folder: cloud)
        state.succeeded(made("Nina Backup 2030-01-07", day: 0), usedFallback: false)
        state.succeeded(made("Nina Backup 2030-01-14", day: 7, place: cloud.id), usedFallback: false)
        state.succeeded(made("Nina Backup 2030-01-21", day: 14, place: cloud.id), usedFallback: false)
        let scans = [
            BackupAutoState.appFolder: BackupFolderScan(names: ["Nina Backup 2030-01-07", "Inbox"], sizes: ["Nina Backup 2030-01-07": 2_400_000]),
            cloud.id: BackupFolderScan(names: ["Nina Backup 2030-01-14", "Nina Backup 2030-01-21"],
                                       sizes: ["Nina Backup 2030-01-21": 3_100_000]),
        ]
        let list = BackupSchedule.list(state, scans: scans, ownFolderTitle: own)
        #expect(list.map(\.backup.name) == ["Nina Backup 2030-01-21", "Nina Backup 2030-01-14", "Nina Backup 2030-01-07"])
        #expect(list.map(\.placeTitle) == ["iCloud Drive → Nina", "iCloud Drive → Nina", own])
        #expect(list.map(\.isNewest) == [true, false, false])
        #expect(list.map(\.bytes) == [3_100_000, nil, 2_400_000])
        let allThere = list.allSatisfy { $0.isThere }
        #expect(allThere)
        #expect(Set(list.map(\.id)).count == 3)
    }

    @Test func sameTimeIsSortedByName() {
        var state = BackupAutoState()
        state.succeeded(made("Nina Backup 2030-01-07", day: 0), usedFallback: false)
        state.succeeded(made("Nina Backup 2030-01-07 (2)", day: 0, place: "/Old"), usedFallback: false)
        let list = BackupSchedule.list(state, scans: [:], ownFolderTitle: own)
        #expect(list.map(\.backup.name) == ["Nina Backup 2030-01-07 (2)", "Nina Backup 2030-01-07"])
    }

    @Test func goneUnknownAndNotDownloaded() {
        var state = BackupAutoState(folder: cloud)
        state.succeeded(made("Nina Backup 2030-01-07", day: 0), usedFallback: false)
        state.succeeded(made("Nina Backup 2030-01-14", day: 7), usedFallback: false)
        state.succeeded(made("Nina Backup 2030-01-21", day: 14, place: cloud.id), usedFallback: false)
        // Nina's own folder lists only one of its two; the chosen folder couldn't be opened.
        let gone = BackupSchedule.list(state, scans: [BackupAutoState.appFolder: BackupFolderScan(names: ["nina backup 2030-01-14"])],
                                       ownFolderTitle: own)
        #expect(gone.map(\.presence) == [.unknown, .found, .missing])
        #expect(gone.map(\.isThere) == [false, true, false])
        // A folder iCloud Drive hasn't downloaded yet counts as there (its size isn't known).
        let cloudOnly = BackupSchedule.list(state, scans: [cloud.id: BackupFolderScan(names: [".Nina Backup 2030-01-21.icloud"])],
                                            ownFolderTitle: own)
        #expect(cloudOnly.first?.presence == .found)
        #expect(cloudOnly.first?.bytes == nil)
    }

    @Test func listedNames() {
        #expect(BackupSchedule.isListed("Nina Backup 2030-01-07", in: ["Nina Backup 2030-01-07"]))
        #expect(BackupSchedule.isListed("Nina Backup 2030-01-07", in: [".Nina Backup 2030-01-07.icloud"]))
        #expect(BackupSchedule.isListed("Nina Backup 2030-01-07", in: ["NINA BACKUP 2030-01-07"]))
        #expect(!BackupSchedule.isListed("Nina Backup 2030-01-07", in: ["Nina Backup 2030-01-07 (2)", "Nina Backup 2030-01-0"]))
        #expect(!BackupSchedule.isListed("Nina Backup 2030-01-07", in: []))
    }

    @Test func placeTitles() {
        let state = BackupAutoState(folder: cloud)
        #expect(BackupSchedule.placeTitle(of: BackupAutoState.appFolder, in: state, ownFolderTitle: own) == own)
        #expect(BackupSchedule.placeTitle(of: cloud.id, in: state, ownFolderTitle: own) == "iCloud Drive → Nina")
        // A folder that was chosen before: a title from its path.
        #expect(BackupSchedule.placeTitle(of: "/Volumes/USB/Nina", in: state, ownFolderTitle: own) == "USB → Nina")
    }

    @Test func deleteOnlyTheBackupItself() {
        let backup = made("Nina Backup 2030-01-07", day: 0)
        let same = NinaBackup.encode(NinaBackup.Manifest(app: "Nina", appVersion: "1.2.0", created: at(0), device: "iPhone",
                                                         counts: ["Food": 100], photos: 0))
        let later = NinaBackup.encode(NinaBackup.Manifest(app: "Nina", appVersion: "1.2.0", created: at(0, hours: 3), device: "iPhone",
                                                          counts: ["Food": 100], photos: 0))
        let files = ["manifest.json", "records.jsonl", "photos"]
        #expect(BackupSchedule.mayDelete(backup, manifestData: same, folderNames: files))
        // Saved by hand later under that name, or not a backup: it stays.
        #expect(!BackupSchedule.mayDelete(backup, manifestData: later, folderNames: files))
        #expect(!BackupSchedule.mayDelete(backup, manifestData: Data("holiday photos".utf8), folderNames: files))
        // The manifest isn't downloaded yet: a folder that lists one is a backup.
        #expect(BackupSchedule.mayDelete(backup, manifestData: nil, folderNames: [".manifest.json.icloud", ".records.jsonl.icloud"]))
        // No manifest at all: not a Nina backup.
        #expect(!BackupSchedule.mayDelete(backup, manifestData: nil, folderNames: ["holiday.jpg"]))
        #expect(!BackupSchedule.mayDelete(backup, manifestData: nil, folderNames: []))
        // Never anything outside the backups place.
        for name in ["", ".", "..", "../Documents", "Nina/Backup", "/"] {
            #expect(!BackupSchedule.isFolderName(name))
            #expect(!BackupSchedule.mayDelete(made(name, day: 0), manifestData: same, folderNames: files))
        }
        #expect(BackupSchedule.isFolderName("Nina Backup 2030-01-07 (2)"))
    }

    @Test func emptyList() {
        #expect(BackupSchedule.list(BackupAutoState(), scans: [:], ownFolderTitle: own).isEmpty)
    }

    @Test func deletingTheLatestMovesTheLastBackupBack() {
        var state = BackupAutoState()
        state.succeeded(made("A", day: 0), usedFallback: false)
        state.succeeded(made("B", day: 7), usedFallback: false)
        state.succeeded(made("C", day: 14), usedFallback: false)
        // An older one: the schedule doesn't change.
        state.removed(made("A", day: 0))
        #expect(state.made.map(\.name) == ["B", "C"])
        #expect(state.lastSuccess == at(14))
        // The latest one: the last backup is the newest one left.
        state.removed(made("C", day: 14))
        #expect(state.made.map(\.name) == ["B"])
        #expect(state.lastSuccess == at(7))
        #expect(BackupSchedule.isDue(state, now: at(15), calendar: utc))
        // None left: the next one is due once 6 hours have passed since the latest try.
        state.removed(made("B", day: 7))
        #expect(state.made.isEmpty)
        #expect(state.lastSuccess == nil)
        #expect(BackupSchedule.isDue(state, now: at(15), calendar: utc))
        #expect(BackupSchedule.status(state, now: at(15), calendar: utc) == "No automatic backup yet – the first one starts soon.")
    }

    @Test func deletingTodaysOnlyBackupWaitsSixHours() {
        var state = BackupAutoState()
        state.succeeded(made("A", day: 0), usedFallback: false)
        state.removed(made("A", day: 0))
        #expect(state.lastSuccess == nil)
        #expect(!BackupSchedule.isDue(state, now: at(0, hours: 2), calendar: utc))
        #expect(BackupSchedule.isDue(state, now: at(0, hours: 6), calendar: utc))
    }

    @Test func removingOneOfAnotherPlaceKeepsTheRest() {
        var state = BackupAutoState(folder: cloud)
        state.succeeded(made("Same", day: 0), usedFallback: false)
        state.succeeded(made("Same", day: 7, place: cloud.id), usedFallback: false)
        state.removed(made("Same", day: 7, place: cloud.id))
        #expect(state.made.map(\.place) == [BackupAutoState.appFolder])
        #expect(state.lastSuccess == at(0))
    }
}
