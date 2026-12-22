import Foundation
import NinaCore

// Today's "Up next" on the wrist (round 7): the one next thing for the day (NinaCore `NextUp`, the
// same answer as the iPhone's Today and the widget), done right there with one tap or a double
// tap – eaten as planned, the usual of the meal, a glass of water, the day type a workout
// suggests, the next daily check – or opened (the weigh-in, the Log page on a meal).

extension WatchModel {
    /// Now – or, in the demo, a fixed time of the home day (`WatchDemoScreen.nextUpMinutes`), so
    /// the screenshot is the same whenever it is taken.
    func clock() -> Date {
        guard let demo else { return Date() }
        return homeDay.date(minutes: demo.nextUpMinutes, calendar: store.calendar)
    }

    /// Works out Up next for the home day. The usual meals are read once per quarter hour and
    /// change of data (`usualCache`); the coach part comes from the loaded coach.
    func updateNextUp() {
        let store = self.store
        let day = homeDay
        let now = clock()
        guard day == settings.today(now: now, calendar: store.calendar) else {
            if nextUp != nil { nextUp = nil }
            return
        }
        let offer = currentWorkoutOffer()
        var coachPart = coach?.nextUpCoach ?? NextUpCoach()
        coachPart.dayTypeSuggestion = offer?.typeName
        let minutes = ClockTime.minutes(of: now, calendar: store.calendar)
        let key = "\(day.rawValue)|\(dataVersion)|\(minutes / 15)"
        let cached = usualCache?.key == key ? usualCache?.usual : nil
        let input = store.nextUpInput(day: day, now: now, settings: settings, usual: cached, coach: coachPart)
        if cached == nil { usualCache = (key, input.usual) }
        var item = NextUp.first(input, energy: { Fmt.energy($0) })
        if item.kind == .answerDayType, let offer {
            // "Tennis day?" – "Tennis workout found".
            item.subtitle = offer.found
            item.emoji = offer.emoji
        }
        if offer != workoutOffer { workoutOffer = offer }
        if item != nextUp { nextUp = item }
    }

    /// The workout the iPhone found, while the day still follows its default type here.
    private func currentWorkoutOffer() -> WatchSnapshotRelay.PhoneCoach.Workout? {
        guard let coach, coach.day == homeDay else { return nil }
        // The demo's made-up one shows whatever the demo day's type is, until that type is picked.
        if let demoWorkout { return demoWorkout.typeID == coach.chip?.id ? nil : demoWorkout }
        return WatchSnapshotRelay.workoutOffer(WatchPhoneLink.phoneCoach, watchToday: homeDay.rawValue,
                                               currentTypeID: coach.chip?.id, currentIsDefault: coach.followsDefaultType)
    }

    /// Does Up next's thing (a tap or a double tap).
    func perform(_ item: NextUp.Item) {
        let day = homeDay
        switch item.kind {
        case .confirmPlanned(let id, _):
            let planned = store.plannedEntries(nextUpID: id, on: day)
            if planned.isEmpty {
                updateNextUp()
            } else {
                confirm(planned)
            }
        case .logUsual(let meal, let usual):
            logUsual(FoodRef(usual), meal: meal)
        case .logMeal(let meal):
            openLog(meal: meal)
        case .answerDayType:
            if let offer = workoutOffer {
                setDayType(offer.typeID, on: day)
            }
        case .weighIn:
            page = .coach
            route = .weighIn
        case .tickChecks:
            if let check = coach.flatMap({ WatchCoach.nextOpenCheck($0.tiles) }), case .check(let id)? = WatchCoach.act(for: check) {
                toggleCheck(id, on: day)
            } else {
                page = .coach
            }
        case .water:
            addWater(settings.waterGlass)
        case .none:
            break
        }
        updateNextUp()
    }

    /// The usual of a meal in one tap: a saved meal as saved (eaten as planned when it is planned
    /// there), a food at the amount it is usually logged with. The food's details come from the
    /// food library (built now if it isn't yet); a food that is gone opens the Log page on the meal.
    private func logUsual(_ ref: FoodRef, meal: String) {
        if ref.kind == .recipe {
            guard let id = ref.uuid, let saved = store.recipe(id), saved.deletedAt == nil else {
                openLog(meal: meal)
                return
            }
            logRecipe(saved, meal: meal)
            return
        }
        let day = homeDay
        let usual = nextUp.flatMap { (item: NextUp.Item) -> String? in
            guard case .logUsual(let usualMeal, let usualItem) = item.kind, usualMeal == meal, usualItem == ref.rawValue else { return nil }
            return usualCache?.usual[meal]?.amount
        }
        guard let amount = store.watchUsualAmount(ref: ref, meal: meal, text: usual, before: day) else {
            openLog(meal: meal)
            return
        }
        if let record = library?.record(ref) {
            log(record, amount: amount, meal: meal)
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.prepareLibrary()
            if let record = self.library?.record(ref) {
                self.log(record, amount: amount, meal: meal)
            } else {
                self.openLog(meal: meal)
            }
            self.updateNextUp()
        }
    }
}
