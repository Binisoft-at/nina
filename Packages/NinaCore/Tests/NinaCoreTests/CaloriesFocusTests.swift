import Foundation
import Testing
@testable import NinaCore

struct CaloriesFocusTests {
    @Test func averageAndShareOfGoal() {
        let focus = CaloriesFocus(average: 2_357, target: 2_430, loggedDays: 21)
        #expect(focus.average == 2_357)
        #expect(focus.goalPercent == 97)
        #expect(focus.lean == .onGoal)
        #expect(focus.showsLine)
    }

    @Test func overAndUnderOutsideTheBand() {
        #expect(CaloriesFocus(average: 2_700, target: 2_400, loggedDays: 7).lean == .over)
        #expect(CaloriesFocus(average: 2_100, target: 2_400, loggedDays: 7).lean == .under)
        // Exactly at the band's edges still counts as on goal.
        #expect(CaloriesFocus(average: 2_640, target: 2_400, loggedDays: 7).lean == .onGoal)
        #expect(CaloriesFocus(average: 2_160, target: 2_400, loggedDays: 7).lean == .onGoal)
    }

    @Test func lineNeedsThreeDays() {
        #expect(!CaloriesFocus(average: 2_000, target: 2_400, loggedDays: 1).showsLine)
        #expect(!CaloriesFocus(average: 2_000, target: 2_400, loggedDays: 2).showsLine)
        #expect(CaloriesFocus(average: 2_000, target: 2_400, loggedDays: 3).showsLine)
    }

    @Test func nothingWithoutFinishedDays() {
        let focus = CaloriesFocus(average: 0, target: 2_400, loggedDays: 0)
        #expect(focus.average == nil)
        #expect(focus.goalPercent == nil)
        #expect(focus.lean == nil)
        #expect(!focus.showsLine)
    }

    @Test func noGoalNoShare() {
        let focus = CaloriesFocus(average: 1_900, target: 0, loggedDays: 10)
        #expect(focus.average == 1_900)
        #expect(focus.goalPercent == nil)
        #expect(focus.lean == nil)
        #expect(focus.showsLine)
    }

    @Test func defaultDayIsTheLastLogged() {
        #expect(CaloriesFocus.defaultIndex(logged: [true, false, true, false, false]) == 2)
        #expect(CaloriesFocus.defaultIndex(logged: [false, false]) == nil)
        #expect(CaloriesFocus.defaultIndex(logged: []) == nil)
        #expect(CaloriesFocus.defaultIndex(logged: [false, true]) == 1)
    }

    @Test func axisKeepsRoomAboveTheBars() {
        // The tallest bar wins over the band.
        #expect(CaloriesFocus.axisTop(energies: [2_000, 3_000], targets: [2_400]) == 3_000 * CaloriesFocus.headroom)
        // The band's top wins over low bars.
        let band = 2_400 * 1.1 * CaloriesFocus.headroom
        #expect(abs(CaloriesFocus.axisTop(energies: [1_200], targets: [2_000, 2_400]) - band) < 0.001)
        #expect(CaloriesFocus.axisTop(energies: [], targets: []) == 0)
    }

    @Test func roundAxisNumbers() {
        #expect(CaloriesFocus.axisTicks(top: 4_000, goal: nil) == [0, 1_000, 2_000, 3_000, 4_000])
        #expect(CaloriesFocus.axisTicks(top: 4_450, goal: nil) == [0, 2_000, 4_000])
        #expect(CaloriesFocus.axisTicks(top: 3_400, goal: nil) == [0, 1_000, 2_000, 3_000])
        #expect(CaloriesFocus.axisTicks(top: 0, goal: 2_000).isEmpty)
        #expect(CaloriesFocus.niceStep(850) == 1_000)
        #expect(CaloriesFocus.niceStep(230) == 250)
        #expect(CaloriesFocus.niceStep(1_100) == 2_000)
    }

    @Test func goalLabelGetsRoom() {
        // 2,100 is close to 2,000 (within 8 % of a 4,000 axis): the axis says "goal" there instead.
        #expect(CaloriesFocus.axisTicks(top: 4_000, goal: 2_100) == [0, 1_000, 3_000, 4_000])
        // 2,500 is far enough from both.
        #expect(CaloriesFocus.axisTicks(top: 4_000, goal: 2_500) == [0, 1_000, 2_000, 3_000, 4_000])
    }

    @Test func largeLabelsNeedMoreRoom() {
        // Default size: a 14 pt label on a 180 pt plot – the 8 % floor applies.
        #expect(CaloriesFocus.labelClearance(labelHeight: 14, plotHeight: 180) == CaloriesFocus.goalLabelClearance)
        // Large text: 27 pt labels on a 169 pt plot need about 16 % of the axis.
        let large = CaloriesFocus.labelClearance(labelHeight: 27, plotHeight: 169)
        #expect(abs(large - 27.0 / 169.0) < 0.0001)
        // Goal 2,400 on a 3,036 axis: 2,000 is 13 % away – it stays at the default size and makes
        // way at large text, where it touched the "goal" label.
        #expect(CaloriesFocus.axisTicks(top: 3_036, goal: 2_400) == [0, 1_000, 2_000, 3_000])
        #expect(CaloriesFocus.axisTicks(top: 3_036, goal: 2_400, clearance: large) == [0, 1_000, 3_000])
        // Never more than half the axis, and nonsense falls back to the default.
        #expect(CaloriesFocus.labelClearance(labelHeight: 300, plotHeight: 100) == 0.5)
        #expect(CaloriesFocus.labelClearance(labelHeight: 14, plotHeight: 0) == CaloriesFocus.goalLabelClearance)
        #expect(CaloriesFocus.labelClearance(labelHeight: .nan, plotHeight: 180) == CaloriesFocus.goalLabelClearance)
    }

    @Test func accessibilityLargeKeepsTheTopNumber() {
        // The large-text screenshot (accessibility large): caption2 at 29 pt on a 163 pt plot.
        // 3,000 is 600 kcal from the 2,400 goal, clear of "goal", and stays; 2,000 makes way.
        let clearance = CaloriesFocus.labelClearance(labelHeight: 29, plotHeight: 163)
        #expect(CaloriesFocus.axisTicks(top: 3_036, goal: 2_400, clearance: clearance) == [0, 1_000, 3_000])
    }

    @Test func averageLabelSide() {
        #expect(CaloriesFocus.averageLabelAbove(average: 2_500, goal: 2_400))
        #expect(!CaloriesFocus.averageLabelAbove(average: 2_300, goal: 2_400))
        #expect(CaloriesFocus.averageLabelAbove(average: 2_300, goal: nil))
    }

    @Test func widerPeriods() {
        #expect(CaloriesFocus.widerPeriod(than: 7) == 30)
        #expect(CaloriesFocus.widerPeriod(than: 30) == 90)
        #expect(CaloriesFocus.widerPeriod(than: 90) == 365)
        #expect(CaloriesFocus.widerPeriod(than: 365) == nil)
    }
}
