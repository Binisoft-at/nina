import Foundation
import NinaCore

// nina:// links on the watch (round 7): a complication, a Smart Stack widget or a Shortcut opens
// the page it is about, or writes right away – a glass of water, a daily check, the day type –
// with the same short Undo as a tap (NinaCore `WatchLinkAction`).

extension WatchModel {
    /// Opens a nina:// link; anything else opens Today.
    func open(_ url: URL) {
        open(WatchLinkAction.action(for: NinaLink.parse(url, scheme: AppInfo.urlScheme)))
    }

    func open(_ action: WatchLinkAction) {
        let day = today
        route = nil
        switch action {
        case .today:
            page = .today
        case .log(let meal):
            openLog(meal: meal)
        case .confirm(let text, let meal):
            openLog(meal: meal)
            route = .confirm(text, meal: knownMeal(meal))
        case .logItem(let item, let meal):
            openLog(meal: meal)
            openAmount(FoodRef(item), meal: knownMeal(meal))
        case .water(let milliliters):
            page = .today
            addWater(milliliters ?? settings.waterGlass)
        case .weighIn:
            guard settings.plan.isSetUp else {
                page = .today
                return
            }
            page = .coach
            route = .weighIn
        case .coach:
            page = settings.plan.isSetUp ? .coach : .today
        case .check(let id, let state):
            page = settings.plan.isSetUp ? .coach : .today
            setCheck(id, state: state, on: day)
        case .dayType(let id):
            page = .today
            // An id the plan doesn't have writes nothing.
            if let id, settings.plan.dayType(id: id) == nil { return }
            setDayType(id, on: day)
        }
    }

    /// The meal a link named when the settings have it, else the meal of the hour.
    func knownMeal(_ meal: String?) -> String {
        if let meal, settings.meals.contains(where: { $0.id == meal }) { return meal }
        return store.suggestedMeal().id
    }

    /// A food's or saved meal's amount from a link: a saved meal logs as saved (on the Log page),
    /// a food opens its amount with the Digital Crown once the library is in.
    private func openAmount(_ ref: FoodRef, meal: String) {
        if ref.kind == .recipe {
            if let id = ref.uuid, let saved = store.recipe(id), saved.deletedAt == nil {
                logRecipe(saved, meal: meal)
                page = .today
            }
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.prepareLibrary()
            if let record = self.library?.record(ref) {
                self.route = .amount(record, meal: meal)
            }
        }
    }
}
