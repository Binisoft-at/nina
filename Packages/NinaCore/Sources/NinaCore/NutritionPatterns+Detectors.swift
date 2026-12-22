import Foundation

// The detectors. Each one needs its own minimum of days and a clear effect; strengths combine the
// size of the effect (0…1) with how many days back it (`confidence`: 0.5 … 1).

extension NutritionPatterns {
    // MARK: Text helpers

    /// "420 kcal" (to 10 kcal).
    static func kcal(_ value: Double) -> String {
        DisplayNumber.grouped((abs(value) / 10).rounded() * 10) + " kcal"
    }

    /// "+320 kcal vs goal", "−150 kcal vs goal", "on goal".
    static func balanceText(_ value: Double) -> String {
        let rounded = (value / 10).rounded() * 10
        if abs(rounded) < 10 { return "on goal" }
        return (rounded > 0 ? "+" : "−") + DisplayNumber.grouped(abs(rounded)) + " kcal vs goal"
    }

    /// "450 ml" (to 50 ml).
    static func milliliters(_ value: Double) -> String {
        DisplayNumber.grouped((abs(value) / 50).rounded() * 50) + " ml"
    }

    /// "1 day", "12 days".
    static func daysText(_ count: Int) -> String { count == 1 ? "1 day" : "\(count) days" }

    /// "1 meal", "3 meals".
    static func mealsText(_ count: Int) -> String { count == 1 ? "1 meal" : "\(count) meals" }

    /// "6 of 9".
    static func ofText(_ part: Int, _ whole: Int) -> String { "\(part) of \(whole)" }

    // MARK: Weekend vs weekday

    static func weekend(_ context: Context) -> [Pattern] {
        let calendar = context.calendar
        let weekend = context.counted.filter { $0.day.weekday(calendar: calendar) >= 6 }
        let weekdays = context.counted.filter { $0.day.weekday(calendar: calendar) < 6 }
        let weekends = Set(weekend.map { $0.day.startOfWeek(calendar: calendar) }).count
        guard weekend.count >= 4, weekdays.count >= 8, weekends >= 3 else { return [] }
        let endBalance = weekend.map(\.balance), dayBalance = weekdays.map(\.balance)
        let difference = mean(endBalance) - mean(dayBalance)
        let sameGoal = abs(mean(weekend.map(\.targets.energy)) - mean(weekdays.map(\.targets.energy))) < 50
        let figures = scaled([
            Figure(label: "Weekends", value: mean(weekend.map(\.energy)), text: kcal(mean(weekend.map(\.energy))),
                   detail: "\(balanceText(mean(endBalance))) · \(daysText(weekend.count))"),
            Figure(label: "Weekdays", value: mean(weekdays.map(\.energy)), text: kcal(mean(weekdays.map(\.energy))),
                   detail: "\(balanceText(mean(dayBalance))) · \(daysText(weekdays.count))"),
        ])
        let method = "Average calories on Saturdays and Sundays against Monday to Friday, each measured against "
            + "that day's goal, over the last 8 weeks."
        let confidence = confidence(weekends, full: 8)
        if difference >= 200, effectSize(endBalance, dayBalance) >= 0.5 {
            let finding = sameGoal
                ? "On weekends you eat \(kcal(difference)) more than on weekdays (\(weekends) weekends)."
                : "Measured against your goal, weekends run \(kcal(difference)) higher than weekdays (\(weekends) weekends)."
            return [Pattern(id: Kind.weekendEnergy.rawValue, kind: .weekendEnergy, isPositive: false, title: "Weekends run higher",
                            finding: finding,
                            suggestion: "Plan the weekend's meals ahead – the extra usually comes from eating out, drinks and snacks.",
                            strength: clamp(difference / 600) * confidence, evidenceDays: weekend.map(\.day), figures: figures,
                            method: method)]
        }
        if abs(difference) <= 100, weekends >= 4 {
            return [Pattern(id: Kind.weekendEnergy.rawValue, kind: .weekendEnergy, isPositive: true, title: "Steady weekends",
                            finding: "Weekends stay as close to your goal as weekdays – within \(kcal(max(10, abs(difference)))) (\(weekends) weekends).",
                            suggestion: "Keep it up – steady weekends are what make a weekly average work.",
                            strength: (0.4 + 0.3 * (1 - abs(difference) / 100)) * confidence, evidenceDays: weekend.map(\.day),
                            figures: figures, method: method)]
        }
        return []
    }

    // MARK: Late eating

    static func lateEating(_ context: Context) -> [Pattern] {
        let late = context.counted.filter { $0.energy(from: lateMinutes) >= 150 }
        let other = context.counted.filter { $0.energy(from: lateMinutes) < 150 }
        guard late.count >= 4, other.count >= 4 else { return [] }
        let lateOver = late.filter(\.isEnergyOver).count, otherOver = other.filter(\.isEnergyOver).count
        let shareDifference = Double(lateOver) / Double(late.count) - Double(otherOver) / Double(other.count)
        let balanceDifference = mean(late.map(\.balance)) - mean(other.map(\.balance))
        guard shareDifference >= 0.25, balanceDifference >= 150 else { return [] }
        let figures = [
            Figure(label: "After 21:00", value: Double(lateOver) / Double(late.count), text: "\(ofText(lateOver, late.count)) days over",
                   detail: balanceText(mean(late.map(\.balance))), bar: Double(lateOver) / Double(late.count)),
            Figure(label: "Other days", value: Double(otherOver) / Double(other.count), text: "\(ofText(otherOver, other.count)) days over",
                   detail: balanceText(mean(other.map(\.balance))), bar: Double(otherOver) / Double(other.count)),
        ]
        let strength = (0.6 * clamp(balanceDifference / 500) + 0.4 * clamp(shareDifference)) * confidence(min(late.count, other.count), full: 10)
        return [Pattern(id: Kind.lateEating.rawValue, kind: .lateEating, isPositive: false, title: "Eating late",
                        finding: "On the \(late.count) days you ate after 21:00 you went over your goal \(lateOver) times – on other days \(ofText(otherOver, other.count)).",
                        suggestion: "Plan an evening snack into the day's calories – or make dinner more filling, with protein and vegetables.",
                        strength: strength, evidenceDays: late.map(\.day), figures: figures,
                        method: "Days with at least 150 kcal after 21:00 against the other days: how often the day went over its goal (by more than 10 %).")]
    }

    // MARK: Skipped breakfast

    static func skippedBreakfast(_ context: Context) -> [Pattern] {
        let skipped = context.counted.filter { $0.energy(before: breakfastEndMinutes) < 50 }
        let normal = context.counted.filter { $0.energy(before: breakfastEndMinutes) >= 50 }
        guard skipped.count >= 4, normal.count >= 4 else { return [] }
        let skippedEvening = mean(skipped.map { $0.energy(from: eveningMinutes) })
        let normalEvening = mean(normal.map { $0.energy(from: eveningMinutes) })
        let difference = skippedEvening - normalEvening
        let balanceDifference = mean(skipped.map(\.balance)) - mean(normal.map(\.balance))
        guard difference >= 200, balanceDifference >= 100 else { return [] }
        let figures = scaled([
            Figure(label: "No breakfast", value: skippedEvening, text: kcal(skippedEvening) + " in the evening",
                   detail: "\(balanceText(mean(skipped.map(\.balance)))) · \(daysText(skipped.count))"),
            Figure(label: "With breakfast", value: normalEvening, text: kcal(normalEvening) + " in the evening",
                   detail: "\(balanceText(mean(normal.map(\.balance)))) · \(daysText(normal.count))"),
        ])
        return [Pattern(id: Kind.skippedBreakfast.rawValue, kind: .skippedBreakfast, isPositive: false, title: "Skipped breakfast",
                        finding: "On the \(skipped.count) days without breakfast you ate \(kcal(difference)) more in the evening than on days with one.",
                        suggestion: "A breakfast with some protein makes the evening easier.",
                        strength: clamp(difference / 600) * confidence(skipped.count, full: 10), evidenceDays: skipped.map(\.day),
                        figures: figures,
                        method: "Days with under 50 kcal before 11:00 against days with breakfast: calories from 18:00 on.")]
    }

    // MARK: Protein over the day

    static func proteinSpread(_ context: Context) -> [Pattern] {
        let days = context.counted
        guard days.count >= 10 else { return [] }
        let hits = days.filter { $0.proteinMeals(minimum: minimumProtein($0)) >= 3 }
        let share = Double(hits.count) / Double(days.count)
        let minimums = Set(days.map { minimumProtein($0) })
        // A no-break space: "25 g" never breaks between the number and its unit.
        let gram = minimums.count == 1 ? "\(DisplayNumber.plain(minimums.first ?? 25, decimals: 0))\u{00A0}g" : "your minimum"
        let figures = [Figure(label: "3 protein meals", value: share, text: "\(ofText(hits.count, days.count)) days",
                              detail: "Meals with \(gram) of protein or more", bar: share)]
        let method = "Days with at least 3 meals of \(gram) of protein or more (the plan's minimum per meal, else 25\u{00A0}g)."
        if share >= 0.6 {
            return [Pattern(id: Kind.proteinSpread.rawValue, kind: .proteinSpread, isPositive: true, title: "Protein over the day",
                            finding: "On \(ofText(hits.count, days.count)) days you had 3 meals with \(gram) of protein or more.",
                            suggestion: "Keep it that way – three good protein meals make the day's goal easy.",
                            strength: (0.3 + 0.5 * clamp((share - 0.6) / 0.4)) * confidence(days.count, full: 28),
                            evidenceDays: hits.map(\.day), figures: figures, method: method)]
        }
        if share <= 0.25, days.count >= 14 {
            return [Pattern(id: Kind.proteinSpread.rawValue, kind: .proteinSpread, isPositive: false, title: "Protein in few meals",
                            finding: hits.isEmpty
                                ? "None of the \(days.count) days had 3 meals with \(gram) of protein or more."
                                : "Only \(ofText(hits.count, days.count)) days had 3 meals with \(gram) of protein or more.",
                            suggestion: "Build each main meal around a protein food – eggs, skyr, fish, meat, legumes or tofu.",
                            strength: (0.3 + 0.5 * clamp((0.25 - share) / 0.25)) * confidence(days.count, full: 28),
                            evidenceDays: days.filter { !hits.map(\.day).contains($0.day) }.map(\.day), figures: figures, method: method)]
        }
        return []
    }

    static func minimumProtein(_ day: NutritionDay) -> Double {
        day.proteinMealMinimum > 0 ? day.proteinMealMinimum : NutritionDay.defaultProteinMealMinimum
    }

    // MARK: Logging

    static func logging(_ context: Context) -> [Pattern] {
        var found: [Pattern] = []
        let logged = Set(context.all.filter(\.isLogged).map(\.day))
        let paused = Set(context.all.filter(\.isPaused).map(\.day))
        var streak: [DayKey] = []
        var day = context.end
        while logged.contains(day) {
            streak.append(day)
            day = day.adding(days: -1, calendar: context.calendar)
        }
        if streak.count >= 7 {
            let finding = streak.count >= windowDays
                ? "You've logged every day for the last 8 weeks."
                : "You've logged \(streak.count) days in a row."
            found.append(Pattern(id: Kind.loggingStreak.rawValue, kind: .loggingStreak, isPositive: true, title: "Logging streak",
                                 finding: finding,
                                 suggestion: "This is what makes every number in Nina trustworthy – keep going.",
                                 strength: 0.3 + 0.5 * clamp(Double(streak.count) / 28), evidenceDays: streak,
                                 figures: [Figure(label: "In a row", value: Double(streak.count), text: daysText(streak.count))],
                                 method: "Days in a row with something eaten logged, up to yesterday."))
        }
        guard let first = logged.min() else { return found }
        let span = DayKey.range(first, through: context.end, calendar: context.calendar).filter { !paused.contains($0) }
        let missing = span.filter { !logged.contains($0) }
        let share = Double(missing.count) / Double(max(span.count, 1))
        if span.count >= 14, share >= 0.25 {
            found.append(Pattern(id: Kind.loggingGaps.rawValue, kind: .loggingGaps, isPositive: false, title: "Gaps in the log",
                                 finding: span.count >= windowDays
                                    ? "Nothing is logged on \(missing.count) of the last \(span.count) days."
                                    : "Nothing is logged on \(ofText(missing.count, span.count)) days since your first entry.",
                                 suggestion: "Even a rough entry counts – Quick add takes seconds and keeps the averages accurate.",
                                 strength: (0.3 + 0.6 * clamp((share - 0.25) / 0.5)) * confidence(span.count, full: 42),
                                 evidenceDays: missing,
                                 figures: [Figure(label: "Logged", value: Double(span.count - missing.count),
                                                  text: daysText(span.count - missing.count), bar: 1 - share),
                                           Figure(label: "Not logged", value: Double(missing.count), text: daysText(missing.count),
                                                  bar: share)],
                                 method: "Days without anything eaten logged, from the first logged day in the last 8 weeks; paused days left out."))
        }
        return found
    }

    // MARK: Fiber and vegetables

    static func fiber(_ context: Context) -> [Pattern] {
        let known = context.counted.filter { $0.coverage(.fiber) >= NutrientMarkers.minimumCoverage }
        guard known.count >= 10 else { return [] }
        let goal = 25.0
        func reached(_ day: NutritionDay) -> Bool {
            day.coverage(.fiber) >= NutrientMarkers.minimumCoverage && day.eaten.value(.fiber).rounded() >= goal
        }
        let hits = known.filter(reached)
        let share = Double(hits.count) / Double(known.count)
        let run = context.currentRun(reached)
        let method = "Days with at least 25 g of fiber (EFSA's reference), counting only days where most of the food lists fiber."
        let figures = [Figure(label: "25 g or more", value: share, text: "\(ofText(hits.count, known.count)) days", bar: share),
                       Figure(label: "In a row", value: Double(run.count), text: daysText(run.count))]
        if run.count >= 5 {
            return [Pattern(id: Kind.fiberDays.rawValue, kind: .fiberDays, isPositive: true, title: "Fiber streak",
                            finding: "Fiber at 25 g or more \(run.count) days in a row.",
                            suggestion: "Whole grains, beans and vegetables are doing their job – keep them in.",
                            strength: 0.3 + 0.5 * clamp(Double(run.count) / 14), evidenceDays: run, figures: figures, method: method)]
        }
        if share >= 0.7 {
            return [Pattern(id: Kind.fiberDays.rawValue, kind: .fiberDays, isPositive: true, title: "Plenty of fiber",
                            finding: "Fiber reached 25 g on \(ofText(hits.count, known.count)) days.",
                            suggestion: "Whole grains, beans and vegetables are doing their job – keep them in.",
                            strength: (0.3 + 0.5 * clamp((share - 0.7) / 0.3)) * confidence(known.count, full: 28),
                            evidenceDays: hits.map(\.day), figures: figures, method: method)]
        }
        return []
    }

    static func vegetables(_ context: Context) -> [Pattern] {
        // Only days with mostly single foods: a recipe's vegetables can't be seen.
        let days = context.counted.filter { $0.groupedEntries >= 3 }
        guard days.count >= 14 else { return [] }
        let hits = days.filter { $0.vegetableEntries > 0 }
        let share = Double(hits.count) / Double(days.count)
        let run = context.currentRun { $0.groupedEntries >= 3 && $0.vegetableEntries > 0 }
        let figures = [Figure(label: "With vegetables", value: share, text: "\(ofText(hits.count, days.count)) days", bar: share)]
        let method = "Days with a food from the vegetables or legumes group, counting days logged mostly as single foods "
            + "(recipes aren't looked inside)."
        if share >= 0.8 || run.count >= 7 {
            let finding = run.count >= 7 && share < 0.8
                ? "Vegetables or legumes \(run.count) days in a row."
                : "Vegetables or legumes on \(ofText(hits.count, days.count)) days."
            return [Pattern(id: Kind.vegetableDays.rawValue, kind: .vegetableDays, isPositive: true, title: "Vegetables most days",
                            finding: finding, suggestion: "Great base – colour and variety bring the vitamins.",
                            strength: (0.3 + 0.4 * clamp((share - 0.6) / 0.4)) * confidence(days.count, full: 28),
                            evidenceDays: hits.map(\.day), figures: figures, method: method)]
        }
        if share <= 0.3 {
            return [Pattern(id: Kind.vegetableDays.rawValue, kind: .vegetableDays, isPositive: false, title: "Few vegetables",
                            finding: "Vegetables or legumes on only \(ofText(hits.count, days.count)) days.",
                            suggestion: "Add one vegetable to lunch or dinner – frozen ones count too.",
                            strength: (0.3 + 0.5 * clamp((0.3 - share) / 0.3)) * confidence(days.count, full: 28),
                            evidenceDays: days.filter { $0.vegetableEntries == 0 }.map(\.day), figures: figures, method: method)]
        }
        return []
    }

    // MARK: Water on training days

    static func water(_ context: Context) -> [Pattern] {
        let days = context.counted.filter { $0.water > 0 }
        let training = days.filter(\.isTrainingDay), rest = days.filter { !$0.isTrainingDay }
        guard training.count >= 4, rest.count >= 4 else { return [] }
        let trainingWater = mean(training.map(\.water)), restWater = mean(rest.map(\.water))
        let difference = trainingWater - restWater
        let figures = scaled([
            Figure(label: "Training days", value: trainingWater, text: milliliters(trainingWater), detail: daysText(training.count)),
            Figure(label: "Rest days", value: restWater, text: milliliters(restWater), detail: daysText(rest.count)),
        ])
        let method = "Average water logged on training days against rest days (days with water logged)."
        let strength = clamp(abs(difference) / 750) * confidence(min(training.count, rest.count), full: 12)
        if difference <= -250 {
            return [Pattern(id: Kind.waterTraining.rawValue, kind: .waterTraining, isPositive: false, title: "Less water on training days",
                            finding: "On training days you drink \(milliliters(difference)) less than on rest days.",
                            suggestion: "Take a full bottle to training and log it afterwards – sweat needs replacing.",
                            strength: strength, evidenceDays: training.map(\.day), figures: figures, method: method)]
        }
        if difference >= 250 {
            return [Pattern(id: Kind.waterTraining.rawValue, kind: .waterTraining, isPositive: true, title: "Drinking for training",
                            finding: "On training days you drink \(milliliters(difference)) more than on rest days.",
                            suggestion: "Just right – you replace what you sweat out.",
                            strength: 0.8 * strength, evidenceDays: training.map(\.day), figures: figures, method: method)]
        }
        return []
    }

    // MARK: The day after drinking

    static func alcohol(_ context: Context) -> [Pattern] {
        let lookup = context.byDay
        var after: [NutritionDay] = [], drinking: [DayKey] = [], otherAfter: [NutritionDay] = []
        for day in context.counted {
            guard let next = lookup[day.day.adding(days: 1, calendar: context.calendar)] else { continue }
            let grams = day.eaten.value(.alcohol)
            if grams >= 10 {
                after.append(next)
                drinking.append(day.day)
            } else if grams < 1 {
                otherAfter.append(next)
            }
        }
        guard after.count >= 3, otherAfter.count >= 4 else { return [] }
        let difference = mean(after.map(\.balance)) - mean(otherAfter.map(\.balance))
        guard difference >= 200 else { return [] }
        let figures = scaled([
            Figure(label: "After drinking", value: mean(after.map(\.energy)), text: kcal(mean(after.map(\.energy))),
                   detail: "\(balanceText(mean(after.map(\.balance)))) · \(daysText(after.count))"),
            Figure(label: "Other days", value: mean(otherAfter.map(\.energy)), text: kcal(mean(otherAfter.map(\.energy))),
                   detail: "\(balanceText(mean(otherAfter.map(\.balance)))) · \(daysText(otherAfter.count))"),
        ])
        return [Pattern(id: Kind.alcoholNextDay.rawValue, kind: .alcoholNextDay, isPositive: false, title: "The day after drinking",
                        finding: "The day after drinking you eat \(kcal(difference)) more against your goal (\(after.count) times).",
                        suggestion: "Plan the next morning's breakfast ahead, and have water before bed.",
                        strength: clamp(difference / 600) * confidence(after.count, full: 8), evidenceDays: drinking + after.map(\.day),
                        figures: figures,
                        method: "Days after one with at least 10 g of alcohol (about one drink) against days after one without, each measured against that day's goal.")]
    }

    // MARK: Planned meals

    static func plannedMeals(_ context: Context) -> [Pattern] {
        let days = context.all.filter { $0.isLogged && !$0.isPaused }
        let meals = days.flatMap { day in day.plannedMeals.filter(\.isRoutine).map { (day.day, $0) } }
        guard meals.count >= 6 else { return [] }
        let eaten = meals.filter { $0.1.state == .eaten }
        let skipped = meals.filter { $0.1.state == .skipped }.count
        let open = meals.count - eaten.count - skipped
        let share = Double(eaten.count) / Double(meals.count)
        let total = Double(meals.count)
        let figures = [Figure(label: "Eaten", value: Double(eaten.count), text: mealsText(eaten.count), bar: Double(eaten.count) / total),
                       Figure(label: "Skipped", value: Double(skipped), text: mealsText(skipped), bar: Double(skipped) / total),
                       Figure(label: "Left as planned", value: Double(open), text: mealsText(open), bar: Double(open) / total)]
        let method = "Meals your plan's routines put in the diary on logged days: eaten, skipped, or never confirmed."
        let confidence = confidence(meals.count, full: 20)
        if share >= 0.85 {
            return [Pattern(id: Kind.plannedMeals.rawValue, kind: .plannedMeals, isPositive: true, title: "Planned meals eaten",
                            finding: "You ate \(ofText(eaten.count, meals.count)) planned meals.",
                            suggestion: "Your routines fit your days – planning ahead works for you.",
                            strength: (0.3 + 0.5 * clamp((share - 0.85) / 0.15)) * confidence,
                            evidenceDays: Array(Set(eaten.map(\.0))), figures: figures, method: method)]
        }
        if share <= 0.6 {
            return [Pattern(id: Kind.plannedMeals.rawValue, kind: .plannedMeals, isPositive: false, title: "Planned meals skipped",
                            finding: "You ate \(ofText(eaten.count, meals.count)) planned meals.",
                            suggestion: "Change the routine to what you really eat – or plan it for fewer days.",
                            strength: (0.3 + 0.5 * clamp((0.6 - share) / 0.6)) * confidence,
                            evidenceDays: Array(Set(meals.filter { $0.1.state != .eaten }.map(\.0))), figures: figures, method: method)]
        }
        return []
    }

    // MARK: Day types

    static func dayTypes(_ context: Context) -> [Pattern] {
        let typed = context.counted.filter { !$0.dayTypeName.isEmpty }
        let groups = Dictionary(grouping: typed, by: { $0.dayTypeID ?? $0.dayTypeName }).filter { $0.value.count >= 5 }
        guard groups.count >= 2 else { return [] }
        struct Group { var id: String; var name: String; var days: [NutritionDay]; var hits: Int; var share: Double; var balance: Double }
        let rated = groups.map { id, days -> Group in
            let hits = days.filter(\.isEnergyInBand).count
            return Group(id: id, name: days[0].dayTypeName, days: days, hits: hits, share: Double(hits) / Double(days.count),
                         balance: mean(days.map(\.balance)))
        }.sorted { $0.share != $1.share ? $0.share > $1.share : $0.id < $1.id }
        guard let best = rated.first, let worst = rated.last else { return [] }
        let figures = rated.map {
            Figure(label: $0.name, value: $0.share, text: "\(ofText($0.hits, $0.days.count)) on target", detail: balanceText($0.balance),
                   bar: $0.share)
        }
        let method = "For each day type with at least 5 logged days: how often calories landed within 10 % of that day's goal."
        var found: [Pattern] = []
        if best.share >= 0.7 {
            found.append(Pattern(id: Kind.dayTypeAdherence.rawValue + "." + best.id, kind: .dayTypeAdherence, isPositive: true,
                                 title: "\(best.name) days on target",
                                 finding: "On \(best.name) days you hit your calories \(ofText(best.hits, best.days.count)) times.",
                                 suggestion: "Whatever you do on these days works – borrow it for the others.",
                                 strength: (0.3 + 0.5 * clamp((best.share - 0.7) / 0.3)) * confidence(best.days.count, full: 12),
                                 evidenceDays: best.days.filter(\.isEnergyInBand).map(\.day), figures: figures, method: method))
        }
        if worst.share <= 0.5, best.share - worst.share >= 0.25 {
            let over = worst.balance > 0
            found.append(Pattern(id: Kind.dayTypeAdherence.rawValue + "." + worst.id, kind: .dayTypeAdherence, isPositive: false,
                                 title: "\(worst.name) days off target",
                                 finding: "On \(worst.name) days you hit your calories only \(ofText(worst.hits, worst.days.count)) times – mostly \(over ? "over" : "under").",
                                 suggestion: over
                                    ? "\(worst.name) days have their own goal – plan them ahead so the difference doesn't catch you out."
                                    : "Eat a little more on \(worst.name) days – an extra snack around training helps.",
                                 strength: (0.3 + 0.6 * clamp((best.share - worst.share) / 0.6)) * confidence(worst.days.count, full: 12),
                                 evidenceDays: worst.days.filter { !$0.isEnergyInBand }.map(\.day), figures: figures, method: method))
        }
        return found
    }

    // MARK: Streaks

    static func streaks(_ context: Context) -> [Pattern] {
        var found: [Pattern] = []
        let protein = context.currentRun { $0.targets.protein > 0 && $0.isProteinReached }
        let bestProtein = context.longestRun { $0.targets.protein > 0 && $0.isProteinReached }
        if protein.count >= 5 {
            found.append(Pattern(id: Kind.proteinStreak.rawValue, kind: .proteinStreak, isPositive: true, title: "Protein streak",
                                 finding: "Protein goal reached \(protein.count) days in a row.",
                                 suggestion: "Keep going – the same breakfast and snacks make it easy.",
                                 strength: 0.3 + 0.5 * clamp(Double(protein.count) / 14), evidenceDays: protein,
                                 figures: scaled([Figure(label: "In a row", value: Double(protein.count), text: daysText(protein.count)),
                                                  Figure(label: "Best in 8 weeks", value: Double(bestProtein.count),
                                                         text: daysText(bestProtein.count))]),
                                 method: "Days in a row, up to yesterday, with at least 90 % of the protein goal."))
        } else if bestProtein.count >= 7 {
            found.append(Pattern(id: Kind.proteinStreak.rawValue, kind: .proteinStreak, isPositive: true, title: "Protein streak",
                                 finding: "Your best protein run lately: \(bestProtein.count) days in a row.",
                                 suggestion: "You've done it before – the same breakfast and snacks bring it back.",
                                 strength: 0.25 + 0.4 * clamp(Double(bestProtein.count) / 14), evidenceDays: bestProtein,
                                 figures: [Figure(label: "Best in 8 weeks", value: Double(bestProtein.count), text: daysText(bestProtein.count))],
                                 method: "The longest run in the last 8 weeks of days with at least 90 % of the protein goal."))
        }
        let calories = context.currentRun(\.isEnergyInBand)
        if calories.count >= 5 {
            found.append(Pattern(id: Kind.calorieStreak.rawValue, kind: .calorieStreak, isPositive: true, title: "Calorie streak",
                                 finding: "Calories on target \(calories.count) days in a row.",
                                 suggestion: "Steady days add up – this is how the weekly average stays on plan.",
                                 strength: 0.3 + 0.5 * clamp(Double(calories.count) / 14), evidenceDays: calories,
                                 figures: [Figure(label: "In a row", value: Double(calories.count), text: daysText(calories.count))],
                                 method: "Days in a row, up to yesterday, with calories within 10 % (at least 150 kcal) of the day's goal."))
        }
        return found
    }
}
