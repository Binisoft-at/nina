import Foundation
import SwiftData
import NinaCore

// The coach on the wrist (F20): what the Today and Coach pages show for today with a set-up plan, and
// the writes it makes – day type, daily checks, weigh-ins and the weekly tape – through the
// same store as the phone, each with a short Undo. Logic lives in NinaCore `WatchCoach`; the
// watch reads no Apple Health data, so its own weight signal has the weigh-ins typed in Nina.
// What only the iPhone knows from Health comes over the watch link (`WatchPhoneLink.phoneCoach`):
// the iPhone's status line while it is at least as fresh, and this morning's Health weigh-in.

/// A short Undo after a coach write on the watch.
struct WatchUndo: Identifiable {
    let id = UUID()
    let message: String
    let symbol: String
    let action: @MainActor () -> Void
}

/// Where a tap on the Today or Coach page goes.
enum WatchCoachRoute: Hashable {
    case dayType
    case weighIn
    case measure([BodySite])
}

/// One load of the coach for a day: the chip, the check tiles, the status with the pace and where
/// the Crown screens start. nil without a set-up plan (the watch then shows no Coach page).
struct WatchCoachData {
    let day: DayKey
    let plan: CoachPlan
    let chip: CoachBoard.Chip?
    /// The Coach page's tiles (`WatchCoach.tiles`): what the watch can do today, done ones
    /// included (a tap opens them again). Without the weigh-in once the iPhone saw this
    /// morning's weigh-in in Apple Health.
    let tiles: [CoachBoard.StripItem]
    /// The plan's pace for the gauge (planned range and corridor); nil without a running phase
    /// with a rate range, and while paused.
    let pace: CoachSnapshot.Pace?
    /// The status line: the iPhone's (Health weigh-ins included) while it is at least as fresh as
    /// the watch's own numbers, else the watch's own (`WatchSnapshotRelay.coachView`).
    let status: WatchCoach.Status?
    /// The status line came from the iPhone.
    let statusIsFromPhone: Bool
    /// This morning's weigh-in from Apple Health, as the iPhone reported it ("This morning 74.6 kg").
    let healthMorning: WatchSnapshotRelay.Morning?
    /// The newest weigh-in typed in Nina ("Last 74.2 kg").
    let latestWeight: Double?
    /// Where the weigh-in Crown starts (never a weight from Apple Health: saved with one tap it
    /// would copy Health data into iCloud).
    let startWeight: Double
    /// The 7-day average (else the trend) a new weight is checked against: the iPhone's while its
    /// status line is shown.
    let weightReference: Double?
    /// The tape records, for each site's last reading.
    let tapeRecords: [BodyTapeRecord]
    /// The status line says weigh-ins from Apple Health count on the iPhone: the watch shows its
    /// own numbers and the iPhone said it has Health weigh-ins – or, without word from the iPhone,
    /// fewer than 4 morning weigh-ins were typed in Nina in the last 7 days.
    let showsHealthHint: Bool

    /// `phone`: the iPhone's last coach part (`WatchPhoneLink.phoneCoach`).
    @MainActor
    static func load(store: NinaStore, day: DayKey, phone: WatchSnapshotRelay.PhoneCoach?, now: Date = Date()) -> WatchCoachData? {
        var settings = store.settings
        let plan = settings.plan
        guard plan.isSetUp else { return nil }
        let calendar = store.calendar
        let today = settings.today(now: now, calendar: calendar)
        let signal = store.weightSignal(settings: settings)
        settings.bodyWeightKg = signal.bodyWeight(on: today)?.kilograms
        let board = store.coachBoard(for: day, settings: settings, signal: signal, now: now)
        let summary = signal.summary(on: today, plan: plan)
        let latest = store.weights().max { $0.time < $1.time }?.kilograms
        let mornings = signal.morningCount(from: today.adding(days: -6, calendar: calendar), through: today)
        let own = WatchCoach.status(summary: summary, plan: plan, checkIns: store.checkIns())
        let view = WatchSnapshotRelay.coachView(own: own, watchFreshness: store.watchLinkCoachFreshness(), typedMornings: mornings,
                                                phone: phone, watchToday: today.rawValue)
        let ownReference = signal.average(on: today).value ?? signal.trend(on: today)
        let phoneReference = view.isFromPhone ? view.status?.average : nil
        let weighedInOnPhone = day == today && view.hidesWeighIn
        return WatchCoachData(
            day: day, plan: plan, chip: board.chip,
            tiles: WatchCoach.tiles(board.strip, weighedInOnPhone: weighedInOnPhone),
            pace: plan.isPaused(on: today) ? nil : CoachSnapshot.Pace(plan: plan, on: today),
            status: view.status, statusIsFromPhone: view.isFromPhone, healthMorning: day == today ? view.healthMorning : nil,
            latestWeight: latest, startWeight: WatchCoach.startWeight(latest: latest, bodyWeight: settings.bodyWeightKg),
            weightReference: phoneReference ?? ownReference,
            tapeRecords: store.tapeRecords(), showsHealthHint: view.showsHealthHint)
    }
}

extension WatchModel {
    // MARK: Undo

    /// Shows a short Undo at the bottom of the pages; it goes after `seconds` or the next write.
    func offerUndo(_ message: String, symbol: String, seconds: Double = 8, action: @escaping @MainActor () -> Void) {
        let offer = WatchUndo(message: message, symbol: symbol, action: action)
        undo = offer
        let id = offer.id
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.undo?.id == id else { return }
            self.undo = nil
        }
    }

    func performUndo() {
        guard let offer = undo else { return }
        undo = nil
        offer.action()
        WKHaptics.click()
    }

    // MARK: Coach writes

    /// Picks a day's type by hand (nil = back to the schedule), like the phone's chip menu.
    func setDayType(_ typeID: String?, on day: DayKey) {
        let store = self.store
        let plan = settings.plan
        let change = store.setDayType(day: day, typeID: typeID)
        WKHaptics.success()
        guard !change.isEmpty else { return }
        var message = "Back to the schedule"
        if let typeID, let type = plan.dayType(id: typeID) {
            let emoji = type.emoji.isEmpty ? CoachPlan.DayType.suggestedEmoji(for: type.name) : type.emoji
            message = [emoji, type.name].filter { !$0.isEmpty }.joined(separator: " ")
        }
        offerUndo(message, symbol: "calendar") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// A tap on a check pill: open or skipped → done, done → open again.
    func toggleCheck(_ checkID: String, on day: DayKey) {
        let store = self.store
        let name = settings.plan.check(id: checkID)?.name ?? "Check"
        let wasDone = store.checkStates(on: day)[checkID] == .done
        let change = store.setCheck(day: day, checkID: checkID, state: wasDone ? nil : .done)
        if wasDone { WKHaptics.click() } else { WKHaptics.success() }
        offerUndo(wasDone ? "\(name) open again" : "\(name) done", symbol: wasDone ? "circle" : "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// A weigh-in from the Crown, now and on today's diary day (the weight signal decides whether
    /// it is the morning weight, as for one typed on the phone).
    func logWeight(_ kilograms: Double, time: Date = Date()) {
        let store = self.store
        let entry = store.addWeight(kilograms, day: settings.today(now: time, calendar: store.calendar), time: time)
        WKHaptics.success()
        offerUndo("Weight \(Fmt.kilograms(kilograms)) saved", symbol: "scalemass.fill") { [weak self] in
            _ = self?.store.trash([entry])
        }
    }

    /// Saves a watch tape session: the first site adds a tape record with the automatic
    /// conditions (morning and fasted before the cutoff with nothing eaten logged, else later),
    /// the next sites update it. Undo moves the session's record to the trash.
    @discardableResult
    func saveTape(_ values: BodyValues, into record: BodyMeasurement?, message: String, time: Date) -> BodyMeasurement {
        let store = self.store
        let saved: BodyMeasurement
        if let record {
            var draft = record.draft
            draft.values = values
            _ = store.update(record, to: draft)
            saved = record
        } else {
            let calendar = store.calendar
            let day = settings.today(now: time, calendar: calendar)
            let automatic = BodyProtocol.automatic(at: time, cutoffMinutes: settings.plan.routine.morningCutoffMinutes,
                                                   hasEaten: store.watchHasEaten(on: day, before: time), calendar: calendar)
            let draft = BodyMeasurementDraft(day: day, time: time, kind: .tape, values: values,
                                             conditions: BodyProtocol.encode(automatic))
            saved = store.addMeasurement(draft)
        }
        WKHaptics.success()
        offerUndo(message, symbol: "ruler.fill") { [weak self] in
            _ = self?.store.trash([saved])
        }
        return saved
    }
}

extension NinaStore {
    /// Something eaten is logged on `day` at or before `time` (a tape reading then isn't fasted),
    /// as the phone's measure sheet checks it.
    func watchHasEaten(on day: DayKey, before time: Date) -> Bool {
        entries(on: day).contains { $0.entryStatus == .eaten && $0.time <= time }
    }
}
