import Foundation
import SwiftData
import BinisoftKit
import NinaCore

// The coach on the wrist (F20): what the Today and Coach pages show for today with a set-up plan, and
// the writes it makes – day type, daily checks, weigh-ins and the weekly tape – through the
// same store as the phone, each with a short Undo. Logic lives in NinaCore `WatchCoach`; the
// watch reads no Apple Health data, so its own weight signal has the weigh-ins typed in Nina.
// What only the iPhone knows from Health comes over the watch link (`WatchPhoneLink.phoneCoach`):
// the iPhone's status line while it is at least as fresh, and this morning's Health weigh-in.
//
// Round 7: the coach lives in the model (Up next, links and the demo screens read it too) and is
// read again only when something it rests on changed (`WatchCoachToken`), not on every save.

/// A short Undo after a write on the watch.
struct WatchUndo: Identifiable {
    let id = UUID()
    let message: String
    let symbol: String
    let action: @MainActor () -> Void
}

/// A screen pushed over the pages: from a tap on Today or Coach, Up next, a link or a demo screen.
enum WatchRoute: Hashable {
    /// The day types (a tap on the ring).
    case dayType
    /// The weigh-in with the Digital Crown.
    case weighIn
    /// The weekly tape, site by site.
    case measure([BodySite])
    /// One food's amount with the Digital Crown (`WatchAmountView`), on a meal.
    case amount(FoodRecord, meal: String)
    /// What dictation (or a link's text) was understood as (`WatchQuickConfirmView`), on a meal.
    case confirm(String, meal: String)
    /// Quick Calories with the Digital Crown (`WatchQuickCaloriesView`), on a meal.
    case quickCalories(meal: String)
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
    /// The status line says weigh-ins from Apple Health count on the iPhone: the watch shows its
    /// own numbers and the iPhone said it has Health weigh-ins – or, without word from the iPhone,
    /// fewer than 4 morning weigh-ins were typed in Nina in the last 7 days.
    let showsHealthHint: Bool
    /// The day's type is the plan's default one (not a scheduled or picked other type): a
    /// workout's suggestion may ask about it.
    let followsDefaultType: Bool

    /// The open morning weigh-in, the open checks: what Up next asks about.
    var nextUpCoach: NextUpCoach {
        NextUpCoach(weighInDue: WatchCoach.weighInOpen(tiles), openChecks: WatchCoach.openChecks(tiles))
    }

    /// `phone`: the iPhone's last coach part (`WatchPhoneLink.phoneCoach`). One read each of the
    /// weigh-ins (the signal and the latest from the same array) and the check-ins; the tape
    /// records only when the tape opens (`WatchModel.openMeasure`).
    @MainActor
    static func load(store: NinaStore, day: DayKey, phone: WatchSnapshotRelay.PhoneCoach?, now: Date = Date()) -> WatchCoachData? {
        var settings = store.settings
        let plan = settings.plan
        guard plan.isSetUp else { return nil }
        let calendar = store.calendar
        let today = settings.today(now: now, calendar: calendar)
        let weights = store.weights()
        let signal = WeightSignal.memoized(weights.map(\.reading), cutoffMinutes: plan.routine.morningCutoffMinutes,
                                           dayStartHour: settings.dayStartHour, calendar: calendar)
        settings.bodyWeightKg = signal.bodyWeight(on: today)?.kilograms
        let board = store.coachBoard(for: day, settings: settings, signal: signal, now: now)
        let summary = signal.summary(on: today, plan: plan)
        let latest = weights.max { $0.time < $1.time }?.kilograms
        let mornings = signal.morningCount(from: today.adding(days: -6, calendar: calendar), through: today)
        let own = WatchCoach.status(summary: summary, plan: plan, checkIns: store.checkIns())
        let view = WatchSnapshotRelay.coachView(own: own, watchFreshness: store.watchLinkCoachFreshness(), typedMornings: mornings,
                                                phone: phone, watchToday: today.rawValue)
        let ownReference = signal.average(on: today).value ?? signal.trend(on: today)
        let phoneReference = view.isFromPhone ? view.status?.average : nil
        let weighedInOnPhone = day == today && view.hidesWeighIn
        let chip = board.chip
        let defaultType = plan.dayTypes.first { $0.schedule == .default }?.id
        // As the iPhone asks (`HealthWorkouts.suggestion`): while the day's type is the default one.
        let followsDefault = chip.map { $0.id == defaultType } ?? false
        return WatchCoachData(
            day: day, plan: plan, chip: chip,
            tiles: WatchCoach.tiles(board.strip, weighedInOnPhone: weighedInOnPhone),
            pace: plan.isPaused(on: today) ? nil : CoachSnapshot.Pace(plan: plan, on: today),
            status: view.status, statusIsFromPhone: view.isFromPhone, healthMorning: day == today ? view.healthMorning : nil,
            latestWeight: latest, startWeight: WatchCoach.startWeight(latest: latest, bodyWeight: settings.bodyWeightKg),
            weightReference: phoneReference ?? ownReference, showsHealthHint: view.showsHealthHint,
            followsDefaultType: followsDefault)
    }
}

/// What the coach rests on, read cheaply (a count and the newest change of each kind): the coach is
/// loaded again only when it differs. The weigh-ins, the day marks (day types, checks, check-ins),
/// the tape, the profile with the plan, the iPhone's coach part, the day and whether the morning
/// cutoff has passed (the weigh-in tile goes then).
struct WatchCoachToken: Equatable {
    var weights: Int
    var weightChange: Date?
    var marks: Int
    var markChange: Date?
    var measurements: Int
    var measurementChange: Date?
    var profileChange: Date?
    var phone: WatchSnapshotRelay.PhoneCoach?
    var day: DayKey
    var pastCutoff: Bool

    @MainActor
    static func read(store: NinaStore, day: DayKey, settings: NinaSettings, now: Date = Date()) -> WatchCoachToken {
        let context = store.context
        func newest<T: PersistentModel>(_ type: T.Type, _ sort: SortDescriptor<T>) -> (Int, Date?) where T: WatchChangeDated {
            var descriptor = FetchDescriptor<T>(sortBy: [sort])
            descriptor.fetchLimit = 1
            let count = (try? context.fetchCount(FetchDescriptor<T>())) ?? 0
            let latest = (try? context.fetch(descriptor))?.first?.modifiedAt
            PerfTrace.countFetch(2)
            return (count, latest)
        }
        let weights = newest(WeightEntry.self, SortDescriptor(\WeightEntry.modifiedAt, order: .reverse))
        let marks = newest(DayMark.self, SortDescriptor(\DayMark.modifiedAt, order: .reverse))
        let measurements = newest(BodyMeasurement.self, SortDescriptor(\BodyMeasurement.modifiedAt, order: .reverse))
        let cutoff = settings.plan.routine.morningCutoffMinutes
        let minutes = ClockTime.minutes(of: now, calendar: store.calendar)
        return WatchCoachToken(weights: weights.0, weightChange: weights.1, marks: marks.0, markChange: marks.1,
                               measurements: measurements.0, measurementChange: measurements.1,
                               profileChange: store.profile()?.modifiedAt, phone: WatchPhoneLink.phoneCoach, day: day,
                               pastCutoff: minutes >= cutoff)
    }
}

/// The records the coach token looks at.
protocol WatchChangeDated {
    var modifiedAt: Date { get }
}

extension WeightEntry: WatchChangeDated {}
extension DayMark: WatchChangeDated {}
extension BodyMeasurement: WatchChangeDated {}

extension WatchModel {
    // MARK: Coach

    /// Reads the coach again when what it rests on changed (or `force`). Measured as "watchCoach".
    func reloadCoachIfChanged(force: Bool = false) {
        let store = self.store
        let day = homeDay
        // Siri on the watch hears the plan's day types and checks by name (`WatchIntents`).
        WatchShortcutNames.update(plan: settings.plan)
        guard settings.plan.isSetUp else {
            if coach != nil {
                coach = nil
                // The coach complication leaves the plan's checks and day type behind too.
                WidgetBridge.publishCoach(store.watchCoachSnapshot(phone: WatchPhoneLink.phoneCoach))
            }
            coachToken = nil
            return
        }
        let token = WatchCoachToken.read(store: store, day: day, settings: settings)
        guard force || token != coachToken || coach?.day != day else { return }
        coachToken = token
        #if DEBUG
        let started = Date()
        #endif
        let loaded = PerfTrace.measure("watchCoach") {
            WatchCoachData.load(store: store, day: day, phone: WatchPhoneLink.phoneCoach)
        }
        #if DEBUG
        AppLog.info("coach load \(Int(Date().timeIntervalSince(started) * 1_000)) ms", category: "perf")
        #endif
        coach = loaded
        // The watch's own coach complications (`CoachWidget`): typed weigh-ins and the iPhone's
        // status line, never Apple Health; written and reloaded only when something changed.
        WidgetBridge.publishCoach(store.watchCoachSnapshot(phone: WatchPhoneLink.phoneCoach))
    }

    /// The weekly tape opens: its sites' last readings are read now (not with every coach load).
    func openMeasure(_ sites: [BodySite]) {
        tapeRecords = store.tapeRecords()
        route = .measure(sites)
    }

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
        WatchHaptics.play(.undo)
    }

    // MARK: Coach writes

    /// Picks a day's type by hand (nil = back to the schedule), like the phone's chip menu.
    func setDayType(_ typeID: String?, on day: DayKey) {
        let store = self.store
        let plan = settings.plan
        let change = store.setDayType(day: day, typeID: typeID)
        WatchHaptics.play(.success)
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

    /// A tap on a check tile: open or skipped → done, done → open again. The last open one of
    /// the day gets the goal haptic and "All done today".
    func toggleCheck(_ checkID: String, on day: DayKey) {
        let store = self.store
        let name = settings.plan.check(id: checkID)?.name ?? "Check"
        let wasDone = store.checkStates(on: day)[checkID] == .done
        let change = store.setCheck(day: day, checkID: checkID, state: wasDone ? nil : .done)
        let finishesDay = !wasDone && isLastOpenTile("check.\(checkID)", on: day)
        WatchHaptics.play(wasDone ? .click : (finishesDay ? .goal : .success))
        offerUndo(wasDone ? "\(name) open again" : "\(name) done", symbol: wasDone ? "circle" : "checkmark.circle.fill") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// Sets a daily check from a link (`nina://check/<id>?state=…`); an id the plan doesn't have
    /// writes nothing.
    func setCheck(_ checkID: String, state: CheckState?, on day: DayKey) {
        guard let check = settings.plan.check(id: checkID) else { return }
        let store = self.store
        let change = store.setCheck(day: day, checkID: checkID, state: state)
        guard !change.isEmpty else { return }
        WatchHaptics.play(state == .done ? .success : .click)
        let message: String
        switch state {
        case .done?: message = "\(check.name) done"
        case .skipped?: message = "\(check.name) not today"
        case nil: message = "\(check.name) open again"
        }
        offerUndo(message, symbol: state == .done ? "checkmark.circle.fill" : "circle") { [weak self] in
            self?.store.undo(change)
        }
    }

    /// The tile `id` is the only open one of the day's tiles (as last loaded).
    private func isLastOpenTile(_ id: String, on day: DayKey) -> Bool {
        guard let coach, coach.day == day else { return false }
        let open = coach.tiles.filter { $0.state == .open }
        return open.count == 1 && open.first?.id == id
    }

    /// A weigh-in from the Crown, now and on today's diary day (the weight signal decides whether
    /// it is the morning weight, as for one typed on the phone).
    func logWeight(_ kilograms: Double, time: Date = Date()) {
        let store = self.store
        let entry = store.addWeight(kilograms, day: settings.today(now: time, calendar: store.calendar), time: time)
        let finishesDay = coach.map { WatchCoach.weighInOpen($0.tiles) && $0.tiles.filter { $0.state == .open }.count == 1 } ?? false
        WatchHaptics.play(finishesDay ? .goal : .success)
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
        WatchHaptics.play(.success)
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
