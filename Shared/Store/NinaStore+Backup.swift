#if !os(watchOS)
import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// "Back Up Everything" and "Restore from Backup" (NinaBackup in NinaCore): every synced model as
// backup records and back. Every stored attribute travels, with the uuid and the dates, so a
// restored record is the same record (links, plan keys and day marks stay intact). Apple Health
// values aren't in here: Nina never stores them, and the device-only Health ledger isn't a model.
// iPhone, iPad and Mac only (the watch has no photos and no backup). Writing, reading what Nina has
// and adding a restore's records run off the main thread on contexts of their own; the photos'
// JPEGs go a few at a time, so a year of photos is never in memory at once.

extension NinaStore {
    // MARK: Restoring

    /// After the records are in (`NinaBackupRestorer`): the backup's goals & plan are added when
    /// Nina has none, and replace Nina's with `useBackupProfile`. One save, which also refreshes
    /// the widgets and tells the app.
    func finishRestore(_ plan: BackupRestorePlan, useBackupProfile: Bool, added: BackupRestoreAdded) -> BackupRestoreUndo {
        var undo = BackupRestoreUndo(added: added)
        if let backup = plan.profile {
            if plan.profileState == .new, profile() == nil {
                let profile = NinaProfile()
                profile.apply(backup: backup, keepIdentity: false)
                context.insert(profile)
                undo.insertedProfile = profile
            } else if plan.profileState == .differs, useBackupProfile, let profile = profile() {
                undo.profileBefore = SettingsImportUndo.Profile(profile)
                profile.apply(backup: backup, keepIdentity: true)
                profile.modifiedAt = Date()
            }
        }
        save()
        AppLog.info("Backup restored: \(added.count) records added, \(added.missingPhotos) photos missing"
                    + (added.problem.map { ", stopped: \($0)" } ?? ""), category: "backup")
        return undo
    }

    /// Puts back what a restore did: the added records go to Recently Deleted (records that came
    /// from the backup's Recently Deleted stay there), the added day marks are deleted, and the
    /// goals & plan get their values back. Only the restore's own copies: a record iCloud brought
    /// with the same uuid meanwhile stays.
    func undo(_ restore: BackupRestoreUndo) {
        let now = Date()
        let added = restore.added
        for (type, ids) in added.live {
            for record in restoredCopies(type, ids, of: added) { record.moveToTrash(now: now) }
        }
        for mark in Self.ownCopies(fetch(added.marks) { chunk in #Predicate<DayMark> { chunk.contains($0.uuid) } }, of: added) {
            context.delete(mark)
        }
        if let profile = restore.insertedProfile { context.delete(profile) }
        if let before = restore.profileBefore, let profile = profile() {
            before.write(to: profile)
            profile.modifiedAt = now
        }
        save()
    }

    /// The restore's copies of these records (`ownCopies`).
    private func restoredCopies(_ type: BackupType, _ ids: [UUID], of added: BackupRestoreAdded) -> [any SoftDeletable] {
        switch type {
        case .food: return Self.ownCopies(fetch(ids) { chunk in #Predicate<Food> { chunk.contains($0.uuid) } }, of: added)
        case .recipe: return Self.ownCopies(fetch(ids) { chunk in #Predicate<Recipe> { chunk.contains($0.uuid) } }, of: added)
        case .entry: return Self.ownCopies(fetch(ids) { chunk in #Predicate<LogEntry> { chunk.contains($0.uuid) } }, of: added)
        case .water: return Self.ownCopies(fetch(ids) { chunk in #Predicate<WaterLog> { chunk.contains($0.uuid) } }, of: added)
        case .weight: return Self.ownCopies(fetch(ids) { chunk in #Predicate<WeightEntry> { chunk.contains($0.uuid) } }, of: added)
        case .rule: return Self.ownCopies(fetch(ids) { chunk in #Predicate<PlanRule> { chunk.contains($0.uuid) } }, of: added)
        case .measurement:
            return Self.ownCopies(fetch(ids) { chunk in #Predicate<BodyMeasurement> { chunk.contains($0.uuid) } }, of: added)
        case .photo: return Self.ownCopies(fetch(ids) { chunk in #Predicate<ProgressPhoto> { chunk.contains($0.uuid) } }, of: added)
        case .mark, .profile: return []
        }
    }

    /// Records by uuid, 500 at a time.
    private func fetch<T: PersistentModel>(_ ids: [UUID], _ predicate: ([UUID]) -> Predicate<T>) -> [T] {
        var result: [T] = []
        var start = 0
        while start < ids.count {
            let chunk = Array(ids[start..<min(start + 500, ids.count)])
            result += (try? context.fetch(FetchDescriptor<T>(predicate: predicate(chunk)))) ?? []
            start += chunk.count
        }
        return result
    }

    /// Of the records with a restored uuid, the ones the restore made (by their store identity);
    /// a uuid with a single record and no identity match is the restore's too (its identity read
    /// differently), one with several is left alone – the restore can't tell its copy then.
    private static func ownCopies<T: PersistentModel & SoftDeletable & BackupIdentified>(_ records: [T],
                                                                                       of added: BackupRestoreAdded) -> [T] {
        var count: [UUID: Int] = [:]
        for record in records { count[record.uuid, default: 0] += 1 }
        var matched = Set<UUID>()
        var result: [T] = []
        for record in records where added.identifiers.contains(record.persistentModelID) {
            result.append(record)
            matched.insert(record.uuid)
        }
        for record in records where !matched.contains(record.uuid) && count[record.uuid] == 1 {
            result.append(record)
        }
        return result
    }
}

/// What a restore added off the main thread (`NinaBackupRestorer`), for its message and Undo.
struct BackupRestoreAdded: Sendable {
    /// Added records that aren't in Recently Deleted (Undo moves them there), by type, day marks aside.
    var live: [BackupType: [UUID]] = [:]
    /// Added day marks, live and from the backup's Recently Deleted: Undo deletes them. Moved to
    /// the trash with today's time, a mark would count as a newer clear of its day ("Back to
    /// schedule"), and a clear from the backup left behind would still hide marks Nina had.
    var marks: [UUID] = []
    /// The added records' identities in the store, so Undo takes the restore's copies only.
    var identifiers: Set<PersistentIdentifier> = []
    /// How many records were added (live and from the backup's Recently Deleted).
    var count = 0
    var missingPhotos = 0
    /// Why the restore stopped before the end (for the log); what was saved until then stays.
    var problem: String?
}

/// What a restore did, for its Undo.
struct BackupRestoreUndo {
    var added: BackupRestoreAdded
    /// The goals & plan, when Nina had none.
    var insertedProfile: NinaProfile?
    /// Nina's goals & plan before the backup's replaced them.
    var profileBefore: SettingsImportUndo.Profile?

    var isEmpty: Bool { added.count == 0 && insertedProfile == nil && profileBefore == nil }
    /// The goals & plan were added or replaced.
    var changedProfile: Bool { insertedProfile != nil || profileBefore != nil }
}

/// Adds a restore's records off the main thread: one context per batch (`BackupRestorePlan.batches`),
/// saved before the next, so the app stays responsive and a photo batch's JPEGs are let go after
/// its save. The profile follows on the main context (`NinaStore.finishRestore`).
struct NinaBackupRestorer {
    let container: ModelContainer

    /// - Parameters:
    ///   - photo: reads a photo's JPEGs (image, thumbnail) from the backup; a photo without its
    ///     image is left out.
    ///   - progress: records done so far, after each batch.
    func restore(_ batches: [[BackupRecord]], photo: (BackupRecord) -> (image: Data?, thumbnail: Data?),
                 progress: (Int) -> Void) -> BackupRestoreAdded {
        var added = BackupRestoreAdded()
        var done = 0
        for batch in batches {
            autoreleasepool {
                let context = ModelContext(container)
                context.autosaveEnabled = false
                var made: [(type: BackupType, uuid: UUID, live: Bool, model: any PersistentModel)] = []
                var missing = 0
                for record in batch {
                    guard let type = record.kind, let model = Self.insert(record, into: context, photo: photo) else {
                        if record.kind == .photo { missing += 1 }
                        continue
                    }
                    made.append((type, record.uuid, record.deletedAt == nil, model))
                }
                do {
                    try context.save()
                } catch {
                    added.problem = LogText.error(error)
                    return
                }
                added.missingPhotos += missing
                for item in made {
                    added.count += 1
                    // Read after the save: the store's lasting identity.
                    added.identifiers.insert(item.model.persistentModelID)
                    if item.type == .mark {
                        added.marks.append(item.uuid)
                    } else if item.live {
                        added.live[item.type, default: []].append(item.uuid)
                    }
                }
            }
            if added.problem != nil { break }
            done += batch.count
            progress(done)
        }
        return added
    }

    /// Inserts one record; nil for the profile, an unknown type or a photo without its image.
    private static func insert(_ record: BackupRecord, into context: ModelContext,
                               photo: (BackupRecord) -> (image: Data?, thumbnail: Data?)) -> (any PersistentModel)? {
        switch record.kind {
        case .food?: return inserted(Food(record), into: context)
        case .recipe?: return insertRecipe(record, into: context)
        case .entry?: return inserted(LogEntry(record), into: context)
        case .water?: return inserted(WaterLog(record), into: context)
        case .weight?: return inserted(WeightEntry(record), into: context)
        case .rule?: return inserted(PlanRule(record), into: context)
        case .measurement?: return inserted(BodyMeasurement(record), into: context)
        case .mark?: return inserted(DayMark(record), into: context)
        case .photo?:
            let data = photo(record)
            guard let image = data.image else { return nil }
            let restored = ProgressPhoto(record)
            restored.image = image
            restored.thumbnail = data.thumbnail
            return inserted(restored, into: context)
        case .profile?, nil:
            return nil
        }
    }

    private static func inserted<T: PersistentModel>(_ model: T, into context: ModelContext) -> T {
        context.insert(model)
        return model
    }

    private static func insertRecipe(_ record: BackupRecord, into context: ModelContext) -> Recipe {
        let recipe = Recipe(record)
        context.insert(recipe)
        recipe.items = []
        for itemRecord in record.records("items") {
            let item = RecipeItem(itemRecord)
            item.recipe = recipe
            context.insert(item)
        }
        return recipe
    }
}

/// Writes a backup, and reads what Nina has for a restore's plan, from a context of its own
/// (`ModelContext(container)`, off the main thread), so Back Up Everything, the automatic weekly
/// backup and Restore never hold up the app. It only reads: nothing is changed or saved.
struct NinaBackupWriter {
    let context: ModelContext

    /// How many photos are read and written at a time.
    static let photoBatch = 10

    /// Every record of a model, live and in Recently Deleted.
    func every<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    /// Every record but the photos, live and in Recently Deleted, the profile first.
    func records() -> [BackupRecord] {
        var records: [BackupRecord] = []
        if let profile = profileRecord() { records.append(profile) }
        records += every(Food.self).map(\.backupRecord)
        records += every(Recipe.self).map(\.backupRecord)
        records += every(LogEntry.self).map(\.backupRecord)
        records += every(WaterLog.self).map(\.backupRecord)
        records += every(WeightEntry.self).map(\.backupRecord)
        records += every(PlanRule.self).map(\.backupRecord)
        records += every(BodyMeasurement.self).map(\.backupRecord)
        records += every(DayMark.self).map(\.backupRecord)
        return records
    }

    /// What Nina has for a restore's plan, per type: uuid → last change (live and in Recently Deleted).
    func existing() -> [BackupType: [UUID: Date]] {
        func stamps<T: PersistentModel>(_ type: T.Type, _ uuid: (T) -> UUID, _ modified: (T) -> Date) -> [UUID: Date] {
            var result: [UUID: Date] = [:]
            for record in every(type) { result[uuid(record)] = modified(record) }
            return result
        }
        return [
            .food: stamps(Food.self, \.uuid, \.modifiedAt),
            .recipe: stamps(Recipe.self, \.uuid, \.modifiedAt),
            .entry: stamps(LogEntry.self, \.uuid, \.modifiedAt),
            .water: stamps(WaterLog.self, \.uuid, \.modifiedAt),
            .weight: stamps(WeightEntry.self, \.uuid, \.modifiedAt),
            .rule: stamps(PlanRule.self, \.uuid, \.modifiedAt),
            .measurement: stamps(BodyMeasurement.self, \.uuid, \.modifiedAt),
            .mark: stamps(DayMark.self, \.uuid, \.modifiedAt),
            .photo: photoStamps(),
        ]
    }

    /// The photos' uuids and last changes, without loading their JPEGs.
    private func photoStamps() -> [UUID: Date] {
        var descriptor = FetchDescriptor<ProgressPhoto>()
        descriptor.propertiesToFetch = [\.uuid, \.modifiedAt]
        var result: [UUID: Date] = [:]
        for photo in (try? context.fetch(descriptor)) ?? [] { result[photo.uuid] = photo.modifiedAt }
        return result
    }

    /// The photos' uuids, without loading their JPEGs.
    private func photoIDs() -> [UUID] {
        var descriptor = FetchDescriptor<ProgressPhoto>()
        descriptor.propertiesToFetch = [\.uuid]
        var seen = Set<UUID>()
        return ((try? context.fetch(descriptor)) ?? []).map(\.uuid).filter { seen.insert($0).inserted }
    }

    /// The goals & plan: the oldest profile, as `NinaStore.profile()` keeps it, with the plan of a
    /// newer duplicate when the oldest has none (the store merges duplicates the same way; this
    /// only reads).
    func profileRecord() -> BackupRecord? {
        let all = (try? context.fetch(FetchDescriptor<NinaProfile>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        // The copy the store keeps (`NinaProfile.merge`); the donors are the other profiles.
        guard let first = NinaProfile.merge(all)?.keep else { return nil }
        let others = all.filter { $0.uuid != first.uuid }
        var record = first.backupRecord
        if first.coachPlan.isEmpty,
           let donor = others.filter({ !$0.coachPlan.isEmpty }).max(by: { $0.modifiedAt < $1.modifiedAt }) {
            let fields = donor.backupRecord
            for key in ["coachPlan", "targets", "trainingTargets", "trainingDays", "goal", "ratePerWeek", "targetWeight"] {
                record[key] = fields[key]
            }
        }
        // The settings for every device (Thalia's switch), from a newer duplicate when the oldest
        // has none – as the store merges them.
        if first.syncedSettings.isEmpty,
           let donor = others.filter({ !$0.syncedSettings.isEmpty }).max(by: { $0.modifiedAt < $1.modifiedAt }) {
            record.set("syncedSettings", donor.syncedSettings)
        }
        return record
    }

    /// Writes the backup folder (manifest, records and – with `includePhotos` – the photos' JPEGs)
    /// at `folder`, which must not exist yet. `records`: what `records()` gave, when the caller
    /// already has them. The photos go `photoBatch` at a time, each batch on a context of its own
    /// that is let go once its JPEGs are written. Returns the manifest.
    @discardableResult
    func write(to folder: URL, records given: [BackupRecord]? = nil, includePhotos: Bool, appVersion: String, device: String,
               now: Date = Date()) throws -> NinaBackup.Manifest {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var records = given ?? self.records()
        var photoFiles = 0
        if includePhotos {
            try files.createDirectory(at: folder.appendingPathComponent(NinaBackup.photosFolder), withIntermediateDirectories: true)
            let ids = photoIDs()
            var start = 0
            while start < ids.count {
                let chunk = Array(ids[start..<min(start + Self.photoBatch, ids.count)])
                start += chunk.count
                let written = try autoreleasepool { () throws -> (records: [BackupRecord], files: Int) in
                    try writePhotos(chunk, to: folder)
                }
                records += written.records
                photoFiles += written.files
            }
        }
        try NinaBackup.encode(records).write(to: folder.appendingPathComponent(NinaBackup.recordsName))
        let manifest = NinaBackup.Manifest(app: AppInfo.name, appVersion: appVersion, created: now, device: device,
                                           counts: NinaBackup.counts(records), photos: photoFiles)
        try NinaBackup.encode(manifest).write(to: folder.appendingPathComponent(NinaBackup.manifestName))
        AppLog.info("Backup written: \(records.count) records, \(photoFiles) photos", category: "backup")
        return manifest
    }

    /// One batch of photos: their JPEGs into the folder, their records with the files' paths.
    private func writePhotos(_ ids: [UUID], to folder: URL) throws -> (records: [BackupRecord], files: Int) {
        let batch = ModelContext(context.container)
        let photos = (try? batch.fetch(FetchDescriptor<ProgressPhoto>(predicate: #Predicate<ProgressPhoto> { ids.contains($0.uuid) }))) ?? []
        var records: [BackupRecord] = []
        var files = 0
        for photo in photos {
            var record = photo.backupRecord
            if let image = photo.image {
                let path = NinaBackup.photoPath(photo.uuid)
                try image.write(to: folder.appendingPathComponent(path))
                record.set("image", path)
                files += 1
            }
            if let thumbnail = photo.thumbnail {
                let path = NinaBackup.photoPath(photo.uuid, thumbnail: true)
                try thumbnail.write(to: folder.appendingPathComponent(path))
                record.set("thumbnail", path)
            }
            records.append(record)
        }
        return (records, files)
    }
}

// MARK: - Models ↔ backup records

private extension BackupRecord {
    mutating func stamp(created: Date, modified: Date, deleted: Date?) {
        set("createdAt", date: created)
        set("modifiedAt", date: modified)
        set("deletedAt", date: deleted)
    }
}

/// The dates every restored record keeps.
private protocol BackupStamped: AnyObject {
    var createdAt: Date { get set }
    var modifiedAt: Date { get set }
}

private extension BackupStamped {
    func restoreDates(_ record: BackupRecord) {
        createdAt = record.createdAt ?? createdAt
        modifiedAt = record.modifiedAt ?? modifiedAt
    }
}

extension LogEntry: BackupStamped {}
extension Food: BackupStamped {}
extension Recipe: BackupStamped {}
extension WaterLog: BackupStamped {}
extension WeightEntry: BackupStamped {}
extension PlanRule: BackupStamped {}
extension BodyMeasurement: BackupStamped {}
extension DayMark: BackupStamped {}
extension ProgressPhoto: BackupStamped {}
extension NinaProfile: BackupStamped {}

/// The records a restore adds and its Undo finds again by uuid.
private protocol BackupIdentified: AnyObject {
    var uuid: UUID { get }
}

extension LogEntry: BackupIdentified {}
extension Food: BackupIdentified {}
extension Recipe: BackupIdentified {}
extension WaterLog: BackupIdentified {}
extension WeightEntry: BackupIdentified {}
extension PlanRule: BackupIdentified {}
extension BodyMeasurement: BackupIdentified {}
extension DayMark: BackupIdentified {}
extension ProgressPhoto: BackupIdentified {}

/// The day of a record ("2030-01-07"), for the models' initialisers (the raw text is set after).
private func backupDay(_ record: BackupRecord) -> DayKey {
    DayKey(record.string("day")) ?? DayKey(date: record.date("time") ?? Date())
}

extension LogEntry {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.entry, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("meal", meal)
        r.set("status", status)
        r.set("name", name)
        r.set("brand", brand)
        r.set("foodRef", foodRef)
        r.set("category", category)
        r.set("quantity", quantity)
        r.set("unitLabel", unitLabel)
        r.set("unitAmount", unitAmount)
        r.set("baseUnit", baseUnit)
        r.set("nutrients", nutrients)
        r.set("note", note)
        r.set("tags", tags)
        r.set("source", source)
        r.set("planKey", planKey)
        r.set("groupID", groupID)
        r.set("sortOrder", sortOrder)
        r.set("importKey", importKey)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), time: r.date("time") ?? Date(), meal: r.string("meal", "snack"), name: r.string("name"))
        uuid = r.uuid
        day = r.string("day", day)
        status = r.string("status", "eaten")
        brand = r.string("brand")
        foodRef = r.string("foodRef")
        category = r.string("category", "other")
        quantity = r.double("quantity", 1)
        unitLabel = r.string("unitLabel", "g")
        unitAmount = r.double("unitAmount", 1)
        baseUnit = r.string("baseUnit", "g")
        nutrients = r.string("nutrients")
        note = r.string("note")
        tags = r.string("tags")
        source = r.string("source")
        planKey = r.string("planKey")
        groupID = r.string("groupID")
        sortOrder = r.double("sortOrder")
        importKey = r.string("importKey")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension Food {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.food, uuid: uuid)
        r.set("catalogID", catalogID)
        r.set("name", name)
        r.set("nameDE", nameDE)
        r.set("brand", brand)
        r.set("category", category)
        r.set("unit", unit)
        r.set("density", density)
        r.set("nutrients", nutrients)
        r.set("servings", servings)
        r.set("aliases", aliases)
        r.set("barcode", barcode)
        r.set("tags", tags)
        r.set("notes", notes)
        r.set("isFavorite", isFavorite)
        r.set("isHidden", isHidden)
        r.set("source", source)
        r.set("usualAmount", usualAmount)
        r.set("importKey", importKey)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(name: r.string("name"))
        uuid = r.uuid
        catalogID = r.string("catalogID")
        nameDE = r.string("nameDE")
        brand = r.string("brand")
        category = r.string("category", "other")
        unit = r.string("unit", "g")
        density = r.double("density", 1)
        nutrients = r.string("nutrients")
        servings = r.string("servings")
        aliases = r.string("aliases")
        barcode = r.string("barcode")
        tags = r.string("tags")
        notes = r.string("notes")
        isFavorite = r.bool("isFavorite")
        isHidden = r.bool("isHidden")
        source = r.string("source", "custom")
        usualAmount = r.double("usualAmount")
        importKey = r.string("importKey")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension Recipe {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.recipe, uuid: uuid)
        r.set("name", name)
        r.set("kind", kind)
        r.set("emoji", emoji)
        r.set("notes", notes)
        r.set("tags", tags)
        r.set("servings", servings)
        r.set("totalWeight", totalWeight)
        r.set("defaultMeal", defaultMeal)
        r.set("isFavorite", isFavorite)
        r.set("sortOrder", sortOrder)
        r.set("lastUsedAt", date: lastUsedAt)
        r.set("importKey", importKey)
        r.set("items", sortedItems.map(\.backupRecord))
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(name: r.string("name"), kind: RecipeKind(rawValue: r.string("kind")) ?? .meal)
        uuid = r.uuid
        kind = r.string("kind", "meal")
        emoji = r.string("emoji")
        notes = r.string("notes")
        tags = r.string("tags")
        servings = r.double("servings", 1)
        totalWeight = r.double("totalWeight")
        defaultMeal = r.string("defaultMeal")
        isFavorite = r.bool("isFavorite")
        sortOrder = r.double("sortOrder")
        lastUsedAt = r.date("lastUsedAt")
        importKey = r.string("importKey")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension RecipeItem {
    var backupRecord: BackupRecord {
        var r = BackupRecord(type: "RecipeItem", uuid: uuid)
        r.set("name", name)
        r.set("brand", brand)
        r.set("foodRef", foodRef)
        r.set("category", category)
        r.set("quantity", quantity)
        r.set("unitLabel", unitLabel)
        r.set("unitAmount", unitAmount)
        r.set("baseUnit", baseUnit)
        r.set("nutrients", nutrients)
        r.set("sortOrder", sortOrder)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(name: r.string("name"))
        uuid = r.uuid
        brand = r.string("brand")
        foodRef = r.string("foodRef")
        category = r.string("category", "other")
        quantity = r.double("quantity", 1)
        unitLabel = r.string("unitLabel", "g")
        unitAmount = r.double("unitAmount", 1)
        baseUnit = r.string("baseUnit", "g")
        nutrients = r.string("nutrients")
        sortOrder = r.double("sortOrder")
    }
}

extension WaterLog {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.water, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("amount", amount)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), time: r.date("time") ?? Date(), amount: r.double("amount"))
        uuid = r.uuid
        day = r.string("day", day)
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension WeightEntry {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.weight, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("kilograms", kilograms)
        r.set("bodyFat", bodyFat)
        r.set("note", note)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), time: r.date("time") ?? Date(), kilograms: r.double("kilograms"))
        uuid = r.uuid
        day = r.string("day", day)
        bodyFat = r.double("bodyFat")
        note = r.string("note")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension PlanRule {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.rule, uuid: uuid)
        r.set("recipeID", recipeID)
        r.set("title", title)
        r.set("meal", meal)
        r.set("minutes", minutes)
        r.set("weekdays", weekdays)
        r.set("isActive", isActive)
        r.set("notify", notify)
        r.set("startDay", startDay)
        r.set("endDay", endDay)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(recipeID: r.uuidValue("recipeID") ?? UUID(), title: r.string("title"), meal: r.string("meal", "breakfast"),
                  minutes: r.int("minutes", 450), weekdays: Weekdays(encoded: r.string("weekdays", "1,2,3,4,5,6,7")))
        uuid = r.uuid
        recipeID = r.string("recipeID", recipeID)
        weekdays = r.string("weekdays", weekdays)
        isActive = r.bool("isActive", true)
        notify = r.bool("notify", true)
        startDay = r.string("startDay")
        endDay = r.string("endDay")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension BodyMeasurement {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.measurement, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("kind", kind)
        r.set("values", values)
        r.set("method", method)
        r.set("device", device)
        r.set("conditions", conditions)
        r.set("note", note)
        r.set("importKey", importKey)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), time: r.date("time") ?? Date(), kind: BodyRecordKind(rawValue: r.string("kind")) ?? .tape,
                  values: BodyValues(encoded: r.string("values")))
        uuid = r.uuid
        day = r.string("day", day)
        kind = r.string("kind", kind)
        values = r.string("values")
        method = r.string("method")
        device = r.string("device")
        conditions = r.string("conditions")
        note = r.string("note")
        importKey = r.string("importKey")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension DayMark {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.mark, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("kind", kind)
        r.set("key", key)
        r.set("values", values)
        r.set("meta", meta)
        r.set("note", note)
        r.set("importKey", importKey)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), kind: DayMarkKind(rawValue: r.string("kind")) ?? .event, key: r.string("key"),
                  time: r.date("time") ?? Date())
        uuid = r.uuid
        day = r.string("day", day)
        kind = r.string("kind", kind)
        values = r.string("values")
        meta = r.string("meta")
        note = r.string("note")
        importKey = r.string("importKey")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension ProgressPhoto {
    /// Without the JPEGs: `NinaBackupWriter.write` adds their paths when it writes them.
    var backupRecord: BackupRecord {
        var r = BackupRecord(.photo, uuid: uuid)
        r.set("day", day)
        r.set("time", date: time)
        r.set("pose", pose)
        r.set("note", note)
        r.set("measurementID", measurementID)
        r.stamp(created: createdAt, modified: modifiedAt, deleted: deletedAt)
        return r
    }

    convenience init(_ r: BackupRecord) {
        self.init(day: backupDay(r), time: r.date("time") ?? Date(), pose: PhotoPose(rawValue: r.string("pose")) ?? .front)
        uuid = r.uuid
        day = r.string("day", day)
        pose = r.string("pose", pose)
        note = r.string("note")
        measurementID = r.string("measurementID")
        deletedAt = r.deletedAt
        restoreDates(r)
    }
}

extension NinaProfile {
    var backupRecord: BackupRecord {
        var r = BackupRecord(.profile, uuid: uuid)
        r.set("targets", targets)
        r.set("trainingTargets", trainingTargets)
        r.set("trainingDays", trainingDays)
        r.set("meals", meals)
        r.set("sex", sex)
        r.set("birthYear", birthYear)
        r.set("heightCm", heightCm)
        r.set("activity", activity)
        r.set("goal", goal)
        r.set("ratePerWeek", ratePerWeek)
        r.set("targetWeight", targetWeight)
        r.set("macroSplit", macroSplit)
        r.set("foodLanguage", foodLanguage)
        r.set("energyUnit", energyUnit)
        r.set("dayStartHour", dayStartHour)
        r.set("activityBonusShare", activityBonusShare)
        r.set("focusNutrients", focusNutrients)
        r.set("waterGlass", waterGlass)
        r.set("coachPlan", coachPlan)
        // Only when there is one: a backup from before this field reads the same as a profile
        // without synced settings (the restore's "same goals & plan" check compares every field).
        if !syncedSettings.isEmpty { r.set("syncedSettings", syncedSettings) }
        r.set("createdAt", date: createdAt)
        r.set("modifiedAt", date: modifiedAt)
        return r
    }

    /// The backup's goals, preferences and plan. `keepIdentity`: an existing profile keeps its uuid
    /// and creation date (it replaces values, not the record).
    func apply(backup r: BackupRecord, keepIdentity: Bool) {
        if !keepIdentity {
            uuid = r.uuid
            restoreDates(r)
        }
        targets = r.string("targets", targets)
        trainingTargets = r.string("trainingTargets")
        trainingDays = r.string("trainingDays")
        meals = r.string("meals", meals)
        sex = r.string("sex", "unspecified")
        birthYear = r.int("birthYear")
        heightCm = r.double("heightCm")
        activity = r.string("activity", "light")
        goal = r.string("goal", "maintain")
        ratePerWeek = r.double("ratePerWeek", 0.5)
        targetWeight = r.double("targetWeight")
        macroSplit = r.string("macroSplit", "balanced")
        foodLanguage = r.string("foodLanguage")
        energyUnit = r.string("energyUnit", "kcal")
        dayStartHour = r.int("dayStartHour")
        activityBonusShare = r.double("activityBonusShare")
        focusNutrients = r.string("focusNutrients", "protein,carbs,fat")
        waterGlass = r.double("waterGlass", 250)
        coachPlan = r.string("coachPlan")
        // Thalia's switch and the other settings for every device (lenient JSON, read by
        // `SyncedSettings`). A backup from before them leaves what is here: empty on a new profile.
        syncedSettings = r.string("syncedSettings", syncedSettings)
    }
}
#endif
