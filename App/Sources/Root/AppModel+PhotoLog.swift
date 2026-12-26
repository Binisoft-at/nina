import SwiftUI
import NinaCore

// Round 10: the food camera (`PhotoLogSheet`, docs/AI.md → "Meal photos") – how it opens and its
// six screenshots. Entry points: Log Food's Photo button, a meal card's menu, Today's ⋯ and +
// menus, the log bar's camera, `nina://photo`; on the Mac also an image dropped on Log Food. The
// demo screens run at the demos' fixed 12:30 (`demoMinutes`) with made-up data; nothing is sent.

extension AppModel {
    /// Opens the food camera for `day` and `meal` (nil: the meal of the hour, as the bar). The
    /// camera starts at once – while a sheet that was open closes (`present` waits for it) and this
    /// one slides in – so the picture is there when the sheet shows (`BarcodeCapture.warmUp`: only
    /// with camera access given already; it stops again if no sheet takes it over).
    func openPhotoLog(day: DayKey, meal: String?) {
        #if os(iOS)
        if !launch.isDemo { BarcodeCapture.food.warmUp() }
        #endif
        present(.photoLog(day: day, meal: meal))
    }

    /// The barcode sheet the same way: its camera starts while the sheet that was open closes.
    func openBarcodeScanner(day: DayKey, meal: String?) {
        #if os(iOS)
        if !launch.isDemo { BarcodeCapture.scanner.warmUp() }
        #endif
        present(.scanBarcode(day: day, meal: meal))
    }

    /// An image dropped on Log Food (the Mac): the food camera reads it as if it had been chosen.
    func openPhotoLog(day: DayKey, meal: String?, image: Data) {
        PhotoLog.current(self).pendingImage = image
        present(.photoLog(day: day, meal: meal))
    }

    /// Your own food with this barcode, also under its other forms (`BarcodeScan.variants`).
    func ownFood(barcode: String) -> FoodRecord? {
        let digits = barcode.filter(\.isNumber)
        guard digits.count >= 6 else { return nil }
        let forms = BarcodeScan.variants(digits)
        return library.records.first { !$0.barcode.isEmpty && forms.contains($0.barcode) }
    }

    /// `-DemoScreen photo-camera`: the camera with the drawn sample meal; `photo-code`: the "No AI
    /// needed" card of a made-up oat drink (no network); `photo-label`: the label card from a canned
    /// table; `photo-review`: Nina's review of the sample meal (three foods, the thumbnail);
    /// `photo-link`: the card of a Nina link (nina://today) seen live; `photo-unknown`: a made-up
    /// barcode nobody knows – "Take a Photo of the Label". Called from `applyLaunchOptions`' default
    /// branch; true when it was one of them.
    func demoScreenPhoto(_ screen: String) -> Bool {
        guard launch.isDemo, let demo = PhotoLogDemo(screen: screen) else { return false }
        prepareTodayDemo(screen)
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.library.ready()
            let meals = self.settings.meals
            let lunch = meals.first(where: { $0.id == "lunch" })?.id ?? meals.dropFirst().first?.id ?? meals.first?.id
            let photoLog = PhotoLog.current(self)
            switch demo {
            case .review:
                guard let prepared = PhotoLogSample.prepared() else { return }
                let request = PhotoLog.request(day: self.today, meal: lunch, app: self)
                photoLog.showDemoReview(prepared, request: request, app: self)
            case .camera, .code, .label, .link, .unknown:
                photoLog.pendingDemo = demo
                self.openPhotoLog(day: self.today, meal: lunch)
            }
        }
        return true
    }
}
