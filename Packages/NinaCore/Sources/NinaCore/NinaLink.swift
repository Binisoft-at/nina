import Foundation

/// Every nina:// link Nina understands, in one table. Widgets, the watch, Home Screen quick
/// actions, notifications, Siri and Shortcuts build their links here (`url`, `string`), and the
/// app reads them back (`parse`) – `AppModel.open` switches on the result. A link with another
/// scheme (a CSV opened from Files) or a host Nina doesn't know is nil: the app shows Today.
///
/// Values stay as the link wrote them (a meal id, a water amount, a check id): whether the plan
/// has that check or the settings that meal is the app's business, and a value it can't use is
/// said there ("“abc” isn't an amount of water"). `parse(link.url) == link` for every link.
public enum NinaLink: Hashable, Sendable {
    /// Today on `day` (nil: today). `nina://today[?day=2030-03-14]`
    case today(day: DayKey?)
    /// The log sheet on `meal` (a meal id; nil: the meal of the hour) and `day` (the app keeps it
    /// at today or before), with `text` typed into the search (quick add: "2 eggs and a toast").
    /// `nina://add[?meal=lunch][&day=2030-03-14][&text=…]`
    case add(meal: String?, day: DayKey?, text: String?)
    /// The log sheet straight on one food's or saved meal's page (`item`: its `FoodRef` raw value,
    /// "usda:09040", "recipe:<uuid>"), so a tap on "Lunch – your usual" only asks to confirm.
    /// Unknown item: the log sheet. `nina://log?item=usda%3A09040[&meal=lunch]`
    case log(item: String, meal: String?)
    /// Quick Calories (kcal without a food). `nina://quick`
    case quick
    /// The barcode scanner. `nina://scan`
    case scan
    /// The food camera (round 10): a photo of a meal for Nina, a barcode or a nutrition label, on
    /// `meal` (a meal id; nil: the meal of the hour) and `day` (the app keeps it at today or
    /// before). It only opens the camera – nothing is sent before the person takes a photo.
    /// `nina://photo[?meal=lunch][&day=2030-03-14]`
    case photo(meal: String?, day: DayKey?)
    /// Water: `ml` as written (nil: the glass size from Settings; one that isn't an amount adds
    /// nothing and says so). `nina://water[?ml=250]`
    case water(ml: String?)
    /// A weigh-in: `value` in kg as written (nil: the weigh-in sheet); `check`: always show the
    /// sheet first. `nina://weigh[?value=74.2][&check=1]`
    case weigh(value: String?, check: Bool)
    /// Tape: `mode` "weekly", "full", "assessment" (the body-fat sheet) or a site key ("waist",
    /// "arm_l"); nil or unknown: the set that is due. `nina://measure[?mode=weekly]`
    case measure(mode: String?)
    /// The weekly check-in. `nina://checkin`
    case checkIn
    /// Today's day type (nil: back to the schedule). `nina://daytype[/<id>]`
    case dayType(id: String?)
    /// A daily check of today set to `state`: done, skipped ("Not today") or nil, open again (nil
    /// id: Today only). `nina://check/<id>[?state=skipped|open]`
    case check(id: String?, state: CheckState?)
    /// Import CSV. `nina://import`
    case importCSV
    /// The plan editor ("My Plan"). `nina://plan`
    case plan
    /// The Progress tab on its body page. `nina://progress`
    case progress
    /// A phase's review (nil or unknown phase: Today). `nina://review/<phase id>`
    case review(phase: String?)
    /// The Foods tab (Mac: the Foods page). `nina://foods`
    case foods
    /// Settings. `nina://settings`
    case settings
    /// Search (iPhone: the Search tab; Mac: the Search page). `nina://search`
    case search
    /// A saved meal logged at once, Undo in the message (`id`: the meal's UUID as written; `meal`:
    /// a meal id, nil: the meal of the hour) – the Home Screen's "Log Overnight Oats". A meal
    /// that is gone: Today. `nina://savedmeal?id=<uuid>[&meal=breakfast]`
    case savedMeal(id: String, meal: String?)
    /// Ask Nina, the AI chat, with `text` ready in the question field (sent only when the person
    /// taps Send). `nina://ask[?text=…]`
    case ask(text: String?)
    /// The nutrition score of `day` (nil: today) – its detail with every part. A day ahead or
    /// a score switched off shows Today. `nina://score[?day=2030-03-14]`
    case score(day: DayKey?)
    /// Round 10: a check-in with Nina ("Talk to Nina"). Opens the Start screen; the microphone starts
    /// only with a tap there – a link alone never starts listening, whatever it carries. `reason`:
    /// why it opened ("evening": the evening check-in's notification). `nina://call[?reason=evening]`
    case call(reason: String?)

    /// The app's URL scheme (`AppInfo.urlScheme`).
    public static let scheme = "nina"

    // MARK: Building

    /// The link with Nina's scheme.
    public var url: URL { url(scheme: NinaLink.scheme) }

    /// The link as text ("nina://add?meal=lunch").
    public var string: String { string(scheme: NinaLink.scheme) }

    /// The link with another scheme (the app passes `AppInfo.urlScheme`).
    public func url(scheme: String) -> URL {
        URL(string: string(scheme: scheme)) ?? URL(string: "\(scheme)://today") ?? URL(fileURLWithPath: "/")
    }

    /// The link as text with another scheme.
    public func string(scheme: String) -> String {
        let parts = self.parts
        var text = "\(scheme)://\(parts.host)"
        if let path = parts.path, !path.isEmpty { text += "/" + NinaLink.encode(path, allowing: NinaLink.pathAllowed) }
        let query = parts.query.compactMap { (item: (name: String, value: String?)) -> String? in
            item.value.map { "\(item.name)=\(NinaLink.encode($0, allowing: NinaLink.queryAllowed))" }
        }
        if !query.isEmpty { text += "?" + query.joined(separator: "&") }
        return text
    }

    /// The host ("add", "water", …).
    public var host: String { parts.host }

    /// Host, path and query items, in the order the link writes them.
    private var parts: (host: String, path: String?, query: [(name: String, value: String?)]) {
        switch self {
        case .today(let day): return ("today", nil, [("day", day?.rawValue)])
        case .add(let meal, let day, let text): return ("add", nil, [("meal", meal), ("day", day?.rawValue), ("text", text)])
        case .log(let item, let meal): return ("log", nil, [("item", item), ("meal", meal)])
        case .quick: return ("quick", nil, [])
        case .scan: return ("scan", nil, [])
        case .photo(let meal, let day): return ("photo", nil, [("meal", meal), ("day", day?.rawValue)])
        case .water(let ml): return ("water", nil, [("ml", ml)])
        case .weigh(let value, let check): return ("weigh", nil, [("value", value), ("check", check ? "1" : nil)])
        case .measure(let mode): return ("measure", nil, [("mode", mode)])
        case .checkIn: return ("checkin", nil, [])
        case .dayType(let id): return ("daytype", id, [])
        case .check(let id, let state): return ("check", id, [("state", NinaLink.stateText(state))])
        case .importCSV: return ("import", nil, [])
        case .plan: return ("plan", nil, [])
        case .progress: return ("progress", nil, [])
        case .review(let phase): return ("review", phase, [])
        case .foods: return ("foods", nil, [])
        case .settings: return ("settings", nil, [])
        case .search: return ("search", nil, [])
        case .savedMeal(let id, let meal): return ("savedmeal", nil, [("id", id), ("meal", meal)])
        case .ask(let text): return ("ask", nil, [("text", text)])
        case .score(let day): return ("score", nil, [("day", day?.rawValue)])
        case .call(let reason): return ("call", nil, [("reason", reason)])
        }
    }

    // MARK: Builders with numbers

    /// `nina://water?ml=250` (whole millilitres).
    public static func water(milliliters: Double) -> NinaLink {
        .water(ml: NumberText.plain(milliliters, decimals: 0))
    }

    /// `nina://weigh?value=74.25[&check=1]` (kg, at most two decimals).
    public static func weigh(kilograms: Double, check: Bool = false) -> NinaLink {
        .weigh(value: NumberText.plain(kilograms, decimals: 2), check: check)
    }

    // MARK: Reading

    /// The link of a nina:// URL; nil for another scheme or a host Nina doesn't know.
    public static func parse(_ url: URL, scheme: String = NinaLink.scheme) -> NinaLink? {
        guard url.scheme == scheme else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        func query(_ name: String) -> String? { components?.queryItems?.first { $0.name == name }?.value }
        let path = url.pathComponents.first { $0 != "/" }
        switch url.host ?? "" {
        case "today": return .today(day: query("day").flatMap(DayKey.init))
        case "add": return .add(meal: query("meal"), day: query("day").flatMap(DayKey.init), text: query("text"))
        case "log":
            guard let item = query("item"), !item.isEmpty else { return .add(meal: query("meal"), day: nil, text: nil) }
            return .log(item: item, meal: query("meal"))
        case "quick": return .quick
        case "scan": return .scan
        case "photo": return .photo(meal: query("meal"), day: query("day").flatMap(DayKey.init))
        case "water": return .water(ml: query("ml"))
        case "weigh": return .weigh(value: query("value"), check: query("check") != nil)
        case "measure": return .measure(mode: query("mode"))
        case "checkin": return .checkIn
        case "daytype": return .dayType(id: path)
        case "check": return .check(id: path, state: checkState(query("state")))
        case "import": return .importCSV
        case "plan": return .plan
        case "progress": return .progress
        case "review": return .review(phase: path)
        case "foods": return .foods
        case "settings": return .settings
        case "search": return .search
        case "savedmeal":
            guard let id = query("id"), !id.isEmpty else { return .add(meal: query("meal"), day: nil, text: nil) }
            return .savedMeal(id: id, meal: query("meal"))
        case "ask": return .ask(text: query("text"))
        case "score": return .score(day: query("day").flatMap(DayKey.init))
        case "call": return .call(reason: query("reason").flatMap { $0.isEmpty ? nil : $0 })
        default: return nil
        }
    }

    /// The link of a URL written as text ("nina://water?ml=250"); nil when it isn't one.
    public static func parse(_ text: String, scheme: String = NinaLink.scheme) -> NinaLink? {
        URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { parse($0, scheme: scheme) }
    }

    /// A check link's state: "skipped", "open" (nil) – anything else, or none, ticks it.
    private static func checkState(_ text: String?) -> CheckState? {
        switch text {
        case "skipped": return .skipped
        case "open": return nil
        default: return .done
        }
    }

    /// Done is the default, so its link has no state.
    private static func stateText(_ state: CheckState?) -> String? {
        switch state {
        case .done?: return nil
        case .skipped?: return "skipped"
        case nil: return "open"
        }
    }

    // MARK: Encoding

    /// Unreserved characters only (RFC 3986): the same bytes on every platform, and "+", "&",
    /// "=", "/", "?" and "#" inside a value never change the link's meaning.
    private static let queryAllowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    /// A path segment: the same, so an id with "/" stays one segment.
    private static let pathAllowed = queryAllowed

    private static func encode(_ value: String, allowing allowed: CharacterSet) -> String {
        value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

extension NinaLink: CustomStringConvertible {
    public var description: String { string }
}

// MARK: - In words

extension NinaLink {
    /// What the link does, in plain words, for a card that asks before anything opens (the food
    /// camera's "A Nina link"): "Opens Today", "Opens Log Food with “2 eggs” typed in", "Opens your
    /// nutrition score". A link that would change something says what it would change ("Adds
    /// 250 ml of water", "Ticks “creatine” for today"). No full stop: the caller adds one.
    public var inWords: String {
        switch self {
        case .today(let day): return "Opens Today" + NinaLink.on(day)
        case .add(_, let day, let text): return "Opens Log Food" + NinaLink.on(day) + NinaLink.typedIn(text)
        case .log(let item, _): return item.hasPrefix("recipe:") ? "Opens a saved meal in Log Food" : "Opens a food in Log Food"
        case .quick: return "Opens Quick Calories"
        case .scan: return "Opens the barcode scanner"
        case .photo(_, let day): return "Opens the food camera" + NinaLink.on(day)
        case .water(let ml):
            guard let ml else { return "Adds a glass of water" }
            guard let amount = WaterAmount.parse(ml) else { return "Adds water" }
            return "Adds \(NumberText.plain(amount, decimals: 0)) ml of water"
        case .weigh(let value, let check):
            guard let value, let kilograms = NumberText.parse(value) else { return "Opens the weigh-in" }
            let weight = NumberText.plain(kilograms, decimals: 2) + " kg"
            return check ? "Opens the weigh-in with \(weight)" : "Saves a weigh-in of \(weight)"
        case .measure(let mode): return mode == "assessment" ? "Opens the body-fat measurement" : "Opens the tape measurement"
        case .checkIn: return "Opens the weekly check-in"
        case .dayType(let id):
            guard let id else { return "Sets today back to your schedule" }
            return "Sets today's day type to \(NinaLink.quoted(id))"
        case .check(let id, let state):
            guard let id else { return "Opens Today" }
            switch state {
            case .done?: return "Ticks \(NinaLink.quoted(id)) for today"
            case .skipped?: return "Marks \(NinaLink.quoted(id)) as not today"
            case nil: return "Opens \(NinaLink.quoted(id)) for today again"
            }
        case .importCSV: return "Opens Import CSV"
        case .plan: return "Opens My Plan"
        case .progress: return "Opens Progress"
        case .review(let phase): return phase == nil ? "Opens Today" : "Opens a phase's review"
        case .foods: return "Opens Foods"
        case .settings: return "Opens Settings"
        case .search: return "Opens Search"
        case .savedMeal: return "Logs a saved meal right away"
        case .ask(let text): return "Opens Ask Nina" + NinaLink.typedIn(text)
        case .score(let day): return "Opens your nutrition score" + (day.map { " for " + NinaLink.dayText($0) } ?? "")
        case .call: return "Opens Talk to Nina"
        }
    }

    /// " on 14 Mar 2030" for a day the link names; "" without one.
    private static func on(_ day: DayKey?) -> String {
        day.map { " on " + dayText($0) } ?? ""
    }

    /// " with “2 eggs” typed in" (long text shortened); "" without text.
    private static func typedIn(_ text: String?) -> String {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
        return " with \(quoted(text)) typed in"
    }

    /// “text” in quotes, at most `quotedLimit` characters of it.
    private static func quoted(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = trimmed.count > quotedLimit ? String(trimmed.prefix(quotedLimit - 1)) + "\u{2026}" : trimmed
        return "\u{201C}\(short)\u{201D}"
    }

    private static let quotedLimit = 40

    /// "14 Mar 2030": the same text on every device (no locale in NinaCore).
    private static func dayText(_ day: DayKey) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(day.day) \(months[max(0, min(11, day.month - 1))]) \(day.year)"
    }
}
