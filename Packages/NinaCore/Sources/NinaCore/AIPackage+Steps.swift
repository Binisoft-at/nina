import Foundation

extension AIPackage {
    /// The package's three steps (round 6's timeline): 0 add photos and notes, 1 download, 2 import
    /// the answer. The current one is the first not done: step 1 is done once something is in the
    /// package, step 2 once all of it was sent – a photo added after sending goes back to step 2.
    public static func currentStep(items: [AIPackageItem]) -> Int {
        if items.isEmpty { return 0 }
        return items.contains { $0.sent == nil } ? 1 : 2
    }

    /// The header's note for a step that is ready: "3 photos and 1 note ready", "Sent".
    public static func stepNote(items: [AIPackageItem]) -> String? {
        switch currentStep(items: items) {
        case 1:
            let photos = items.filter(\.hasPhoto).count
            return "\(countText(photos: photos, notes: items.count - photos)) ready"
        case 2:
            return "Sent – now the answer"
        default:
            return nil
        }
    }
}

extension AIPackage {
    /// With a request (round 8): step 1 is done once something is asked or added, step 2 once all
    /// of it went into a package – a request is sent while its words and days are the ones sent
    /// (`AIPackageRequest.isSent`), so "Plan tomorrow" asks again the next day.
    public static func currentStep(items: [AIPackageItem], request: AIPackageRequest?, today: DayKey,
                                   calendar: Calendar = .current) -> Int {
        let asked = request?.isActive == true
        if items.isEmpty, !asked { return 0 }
        let itemsWaiting = items.contains { $0.sent == nil }
        let requestWaiting = asked && request?.isSent(today: today, calendar: calendar) != true
        return itemsWaiting || requestWaiting ? 1 : 2
    }

    /// The header's note: "Request ready", "Request and 2 photos ready", "Request, 3 photos and
    /// 1 note ready", "3 photos and 1 note ready", "Sent – now the answer".
    public static func stepNote(items: [AIPackageItem], request: AIPackageRequest?, today: DayKey,
                                calendar: Calendar = .current) -> String? {
        switch currentStep(items: items, request: request, today: today, calendar: calendar) {
        case 1:
            let photos = items.filter(\.hasPhoto).count
            guard request?.isActive == true else { return "\(countText(photos: photos, notes: items.count - photos)) ready" }
            if items.isEmpty { return "Request ready" }
            let count = countText(photos: photos, notes: items.count - photos)
            // One "and" only: "Request, 3 photos and 1 note ready".
            return count.contains(" and ") ? "Request, \(count) ready" : "Request and \(count) ready"
        case 2:
            return "Sent – now the answer"
        default:
            return nil
        }
    }

    /// Under the download button with a request: "3 days", "3 days · 2 photos · 1.2 MB",
    /// "1 day · 1 note"; without one as before.
    public static func downloadDetail(days: Int, photos: Int, notes: Int, photoBytes: Int) -> String {
        guard days > 0 else { return downloadDetail(photos: photos, notes: notes, photoBytes: photoBytes) }
        let dayText = AIPackageRequest.daysText(days)
        if photos == 0, notes == 0 { return dayText }
        return dayText + " · " + downloadDetail(photos: photos, notes: notes, photoBytes: photoBytes)
    }

    /// "Download AI Package · 3 days · 2 photos · 1.2 MB".
    public static func downloadTitle(days: Int, photos: Int, notes: Int, photoBytes: Int) -> String {
        guard days > 0 else { return downloadTitle(photos: photos, notes: notes, photoBytes: photoBytes) }
        return "Download AI Package · " + downloadDetail(days: days, photos: photos, notes: notes, photoBytes: photoBytes)
    }
}
