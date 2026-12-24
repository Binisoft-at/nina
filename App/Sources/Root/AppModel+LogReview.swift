import SwiftUI
import NinaCore

// Round 10: opening Nina's suggestion (`LogReviewSheet`) and its two screenshots. The demo screens
// run at the demos' fixed 12:30 (`demoMinutes`); nothing is sent, and Add saves into the demo's own
// store. All values are made up or from the bundled catalog.

extension AppModel {
    /// Opens a waiting review (the bar's or the meal row's Review, or by itself when the answer
    /// came while the person was still there). A review that is already open stays as it is.
    func openLogReview(_ id: UUID) {
        let quickLog = QuickLog.current(self)
        guard quickLog.job(id)?.isReview == true else { return }
        quickLog.markSeen(id)
        if case .logReview(let shown)? = sheet, shown == id { return }
        present(.logReview(id))
    }

    /// `-DemoScreen quicklog-review`: Nina's suggestion for a typed line at Lunch – a new roll (✦
    /// Estimate), a new coffee whose kcal were typed (Edited) and a built-in Skyr.
    /// `quicklog-review-meals`: a check-in's suggestion over all four meals (Add keeps each item's
    /// meal). Called from `applyLaunchOptions`' default branch; true when it was one of them.
    func demoScreenReview(_ screen: String) -> Bool {
        guard launch.isDemo, screen == "quicklog-review" || screen == "quicklog-review-meals" else { return false }
        prepareTodayDemo(screen)
        let call = screen == "quicklog-review-meals"
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.library.ready()
            self.seedDemoReview(call: call)
        }
        return true
    }

    private func seedDemoReview(call: Bool) {
        let day = today
        let meals = settings.meals
        func slot(_ id: String, _ index: Int) -> String {
            if meals.contains(where: { $0.id == id }) { return id }
            guard !meals.isEmpty else { return id }
            return meals[min(index, meals.count - 1)].id
        }
        let lunch = slot("lunch", 1)
        let text: String
        let input: AIAssistant.ProposalInput
        if call {
            text = "Check-in with Nina"
            func entry(_ food: String, _ amount: Double, _ unit: String, _ meal: String) -> AIAssistant.ProposalInput.Entry {
                AIAssistant.ProposalInput.Entry(day: day.rawValue, meal: meal, item: .init(food: food, amount: amount, unit: unit),
                                                status: .eaten)
            }
            let breakfast = slot("breakfast", 0)
            let dinner = slot("dinner", 2)
            let snack = slot("snack", 3)
            input = AIAssistant.ProposalInput(note: "From our check-in – I took the usual portions.", entries: [
                entry("usda:43218", 1, "serving", breakfast),
                entry("usda:09040", 1, "medium", breakfast),
                entry("nina:wiener-schnitzel-kalb", 1, "schnitzel", lunch),
                entry("nina:erdaepfelsalat", 1, "serving", lunch),
                entry("nina:gulaschsuppe", 1, "serving", dinner),
                entry("usda:09003", 1, "medium", snack),
            ])
        } else {
            text = "Kürbiskernstangerl, ein Verlängerter und 1 Becher Skyr"
            let foods = [
                AIAssistant.ProposalInput.Food(key: "stangerl", name: "Pumpkin seed stick", nameDE: "Kürbiskernstangerl",
                                               per100: NutrientValues([.energy: 300, .protein: 12, .carbs: 45, .fat: 8, .fiber: 5]),
                                               servings: [Serving(en: "piece", de: "Stück", amount: 90)], category: .bread),
                AIAssistant.ProposalInput.Food(key: "verlaengerter", name: "Coffee with milk", nameDE: "Verlängerter", unit: .milliliter,
                                               per100: NutrientValues([.energy: 12, .protein: 0.7, .carbs: 1, .fat: 0.6]),
                                               servings: [Serving(en: "cup", de: "Tasse", amount: 200)], category: .beverages),
            ]
            input = AIAssistant.ProposalInput(note: "I counted the Stangerl as one piece of 90 g.", foods: foods, entries: [
                .init(day: day.rawValue, meal: lunch, item: .init(food: AIProposal.newPrefix + "stangerl", amount: 1, unit: "piece"),
                      status: .eaten),
                .init(day: day.rawValue, meal: lunch, item: .init(food: AIProposal.newPrefix + "verlaengerter", amount: 1, unit: "cup"),
                      status: .eaten),
                .init(day: day.rawValue, meal: lunch, item: .init(food: "nina:skyr", amount: 1, unit: "serving"), status: .eaten),
            ])
        }
        let id = UUID()
        let outcome = AIAssistant.preview(input, id: id.uuidString, world: NinaToolbox.proposalWorld(input, app: self),
                                          calendar: store.calendar, repeats: .allowed)
        let request = QuickLog.request(text: text, day: day, meal: lunch, status: .eaten, app: self)
        let checked = QuickLog.Checked(proposal: outcome.proposal, leftOut: outcome.notes,
                                       note: outcome.proposal?.note ?? input.note)
        var review = QuickLog.review(id: id, request: request, checked: checked, origin: call ? .call : .typed, app: self)
        // One edited line: the coffee's kcal as typed (no ✦ Estimate any more).
        if !call, let coffee = review.items.first(where: { $0.food == AIProposal.newPrefix + "verlaengerter" }) {
            review.setValue(.energy, 30, of: coffee.id)
        }
        QuickLog.current(self).offer(review, request: request, opensNow: true, app: self)
    }
}
