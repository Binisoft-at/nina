import Foundation
import BinisoftKitCore

/// What the tour's practice day looks like right now (built from the demo store after every change).
public struct NinaTourSnapshot: Equatable, Sendable {
    public var eatenCount = 0
    public var plannedCount = 0
    public var trashedCount = 0
    /// Entries per meal, e.g. "breakfast:2|lunch:1" – changes when something moves to another meal.
    public var mealLayout = ""
    public var water = 0.0
    public var favoriteCount = 0
    public var isCreateOpen = false
    public var isAddOpen = false
    public var isQuickAddOpen = false
    /// Today's day type id ("" without a plan): changes when a type is picked on the chip.
    public var dayType = ""
    /// Days other than today with a day type picked by hand (the week strip's menu).
    public var plannedDayTypes = 0
    /// Daily checks ticked done.
    public var checksDone = 0
    /// Body measurements saved (tape and body fat).
    public var measureCount = 0
    /// Weigh-ins saved in Nina.
    public var weighIns = 0

    public init() {}
}

/// Nina's interactive tour. To teach a new feature: add a step with `since: version + 1` and bump
/// `version`; people who already took the tour then get just the new steps as "What's new". Then
/// put the step into one of the `chapters` (NinaTour+Chapters.swift): every step is in exactly one.
/// The iPhone texts have at most two sentences; the Mac texts may say more (menus and shortcuts).
/// `swift test` checks the catalog and the chapters.
public enum NinaTour {
    public static let version = 15

    public static let catalog = TourCatalog<NinaTourSnapshot>.standard(
        appName: "Nina",
        version: version,
        practiceNoun: "diary",
        replayHint: "Settings or Help → Nina Tour",
        steps: [
            TourStep(
                id: "create", symbol: "plus.circle", title: "Everything starts at Create",
                body: "Tap ⋯ at the top, then Create…: foods, quick entries, meals, recipes, water, weight – and importing the data you already have.",
                macBody: "Click Create in the toolbar or press ⇧⌘N: foods, quick entries, meals, recipes, water, weight – and importing the data you already have.",
                goal: .isTrue(\.isCreateOpen)
            ),
            TourStep(
                id: "setup-ai", since: 2, symbol: "sparkles", title: "Let your AI set Nina up",
                body: "In ⋯ → Create… → Import My Data, tap Copy Prompt under Set Up Nina with Your AI. Paste it into ChatGPT or Claude with a few lines about you, then paste its answer back: goal, targets, meal times, foods and meals arrive in one go, with a preview first.",
                macBody: "In Create → Import My Data, click Copy Prompt under Set Up Nina with Your AI. Paste it into ChatGPT or Claude with a few lines about you and the foods you eat, then paste its answer back: goal, targets, meal times, foods and meals are set in one go – with a preview first.",
                goal: .none
            ),
            TourStep(
                id: "log", symbol: "magnifyingglass", title: "Log a food",
                body: "Tap + next to Breakfast, search for \u{201C}banana\u{201D} (or \u{201C}Banane\u{201D}) and tap the + next to it. Nina knows about 1,000 everyday foods in English and German.",
                macBody: "Click + next to Breakfast (or press ⌘N), search for \u{201C}banana\u{201D} and press Return. Nina knows about 1,000 everyday foods in English and German.",
                goal: .increased(\.eatenCount)
            ),
            TourStep(
                id: "quick", symbol: "text.bubble", title: "Type it like a message",
                body: "In Log Food's field at the bottom, type a whole meal like a message: \u{201C}2 eggs, 1 toast and 200 ml milk\u{201D}. Send logs it all – \u{201C}10 dag Extrawurst\u{201D} or \u{201C}ein Achtel Rotwein\u{201D} too.",
                macBody: "In the search field, write \u{201C}2 eggs, 1 toast and 200 ml milk\u{201D} and press Return. Nina understands amounts and units and logs everything at once.",
                goal: .increased(\.eatenCount)
            ),
            TourStep(
                id: "recentsPerMeal", since: 6, symbol: "clock.arrow.circlepath", title: "Recents for this meal",
                body: "When you log, the foods you usually have at that meal come first, under \u{201C}Mostly at breakfast\u{201D}. Change the meal above the field and the list follows – on your Apple Watch too.",
                macBody: "When you log (⌘N), the foods you usually have at that meal come first – under \u{201C}Mostly at breakfast\u{201D}. Everything else you logged lately follows, newest first. Change the meal at the top and the list follows.",
                goal: .none
            ),
            TourStep(
                id: "undo", symbol: "arrow.uturn.backward", title: "Mistakes are fine",
                body: "Swipe left on an entry and tap Delete, then tap Undo in the message. Shaking your iPhone undoes the last change too.",
                macBody: "Right-click an entry and choose Delete, then click Undo in the message – or press ⌘Z.",
                goal: .undone(\.trashedCount)
            ),
            TourStep(
                id: "move", symbol: "arrow.left.arrow.right", title: "Wrong meal? Move it",
                body: "Touch and hold an entry → Move to → Lunch. You can also drag entries between meals, or swipe right to log it again.",
                macBody: "Right-click an entry → Move to → Lunch, or drag it onto another meal.",
                goal: .changed(\.mealLayout)
            ),
            TourStep(
                id: "plan", symbol: "checklist", title: "Plan, then just confirm",
                body: "Planned entries start with a dashed circle. Tap the one next to the planned dinner once you've eaten it – that's all the logging it needs.",
                macBody: "Planned entries start with a dashed circle. Click the one next to the planned dinner once you've eaten it – that's all the logging it needs.",
                goal: .decreased(\.plannedCount)
            ),
            TourStep(
                id: "water", symbol: "drop.fill", title: "Water in one tap",
                body: "At the bottom of Today, tap + in the water line to add a glass. Touch and hold it for other amounts; − takes the last one back.",
                macBody: "Click + in the water line at the bottom of Today to add a glass, or − to take the last one back. In a wide window, the water card sits in the day column on the left.",
                goal: .increased(\.water)
            ),
            TourStep(
                id: "daytype", since: 3, symbol: "figure.strengthtraining.traditional", title: "Your day type",
                body: "With a plan, the coach card under the summary says what kind of day today is – Gym, Tennis or Rest – and today's targets follow it. Tap the day type and pick Tennis.",
                macBody: "With a plan, the coach card under the summary says what kind of day today is – Gym, Tennis or Rest – and today's targets follow it. Click the day type and choose Tennis, or use Day → Day Type (⌃⌘1 to ⌃⌘4).",
                goal: .changed(\.dayType)
            ),
            TourStep(
                id: "plan-ahead", since: 3, symbol: "calendar", title: "Plan ahead",
                body: "Tennis on Thursday? Touch and hold that day in the week strip and pick its type – its targets are ready when the day comes.",
                macBody: "Tennis on Thursday? Right-click that day in the week strip and choose its type. Its targets are ready when the day comes.",
                goal: .increased(\.plannedDayTypes)
            ),
            TourStep(
                id: "planDayTypes", since: 6, symbol: "calendar.day.timeline.left", title: "Day types in Plan",
                body: "In the Plan tab, each of the next 7 days shows its day type's emoji on the right. Tap it to make that day a Gym, Tennis or Rest day – Back to Schedule undoes it, and every change has Undo.",
                macBody: "In Plan (⌘4), each of the next 7 days shows its day type's emoji on the right. Click it (or right-click the day → Day Type) to change that day's type – Back to Schedule undoes it, and every change has Undo.",
                goal: .none
            ),
            TourStep(
                id: "checks", since: 3, symbol: "pills", title: "Daily checks",
                body: "Your plan's daily checks – creatine, say – sit in the coach card under the summary: the next one shows, the arrow shows them all. Tap Creatine to tick it off, or touch and hold it for Not Today.",
                macBody: "What your plan asks for every day – creatine, say – sits in the coach card under the summary: the next one shows, and the arrow opens them all. Click Creatine to tick it off. Right-click it for Not Today.",
                goal: .increased(\.checksDone)
            ),
            TourStep(
                id: "protein", since: 3, symbol: "fork.knife", title: "Protein per meal",
                body: "With a protein minimum in your plan, each meal with food shows a pill like P 17/25 g – the protein eaten there against the minimum your plan asks for – with a ✓ once the meal has enough; tap it to see what the numbers mean. When you add food, Nina says what's missing: +8 g protein to reach 25.",
                macBody: "With a protein minimum in your plan, each meal with food shows a pill like P 17/25 g: the protein eaten at that meal and the minimum your plan asks for. It gets a ✓ once the meal has enough – click it to see what the numbers mean. When you add food (⌘N), search says what's missing: +8 g protein to reach 25.",
                goal: .none
            ),
            TourStep(
                id: "weigh-in", since: 3, symbol: "scalemass", title: "Weigh in",
                body: "Each morning, tap Weigh in in the coach card under the summary (or ⋯ → Create… → Weight), adjust your last weight and tap Save. After a salty dinner or a late meal, pick it under More so that morning won't count for your pace.",
                macBody: "Each morning, click Weigh in in the coach card under the summary, or choose Log Weight… in the File menu. Your last weight is already there: adjust it and click Save. A salty dinner or a late meal? Pick it under More, and that morning won't count for your pace.",
                goal: .increased(\.weighIns)
            ),
            TourStep(
                id: "measure", since: 3, symbol: "ruler", title: "Measure in seconds",
                body: "Tap ⋯ → Create… → Measurements: one site per page, last time's value already there – type your waist or nudge it with − and +, then tap Done. The coach card under the summary tells you when the next one is due.",
                macBody: "Choose File → Log Measurements… (⇧⌘M). One site per page, with last time's value already there: type your waist and click Done. The coach card under the summary tells you when the next measurement is due.",
                goal: .increased(\.measureCount)
            ),
            TourStep(
                id: "progress", since: 3, symbol: "chart.line.uptrend.xyaxis", title: "Progress",
                body: "The Progress tab → Body shows your 7-day average weight and its pace against your plan, your tape and body-fat values, your phases and your check-ins. Tap a tile to see its chart.",
                macBody: "Body in the sidebar (⌘6) shows your 7-day average weight and its pace against your plan, your tape and body-fat values, your phases and your check-ins. Click a tile to see its chart.",
                goal: .none
            ),
            TourStep(
                id: "checkin", since: 3, symbol: "calendar.badge.checkmark", title: "Weekly check-in",
                body: "Once a week a card asks for a two-minute check-in in four steps: your week, your waist, how it went and next week – with a small calorie change when the numbers call for it. Nothing changes until you tap Apply, and Undo takes it back.",
                macBody: "Once a week a card asks for a two-minute check-in in four steps: your week, your waist, how it went and next week – with a small calorie change when the numbers call for it. Nothing changes until you click Apply, and Undo (⌘Z) takes it back.",
                goal: .none
            ),
            TourStep(
                id: "photos", since: 4, symbol: "camera", title: "Progress photos",
                body: "Progress → Body → Photos → Take Photos: front, side and back, with your last photo faintly over the camera so you stand the same way. Compare puts two days side by side; the photos sync only to your iCloud, and the card's ⋯ menu locks them with Face ID.",
                macBody: "Body → Photos → Add Photos: pick front, side and back from Photos or a file. Compare shows two days side by side, or one over the other with a slider, with your weight and waist. Photos sync only to your iCloud; lock them with Touch ID in the card's ⋯ menu.",
                goal: .none
            ),
            TourStep(
                id: "watchCoach", since: 4, symbol: "applewatch", title: "Coach on your watch",
                body: "With a plan, your Apple Watch shows today's day type in the middle of the rings – tap them to switch. Weigh in or measure your waist with the Digital Crown, tick Creatine when you've had it, and see how your weight is going.",
                macBody: "With a plan, Nina on your Apple Watch shows today's day type, your checks and how your weight is going. Weigh in and measure your waist with the Digital Crown.",
                goal: .none
            ),
            TourStep(
                id: "watchHealth", since: 6, symbol: "applewatch", title: "Your iPhone's numbers on your watch",
                body: "Your Apple Watch shows the same weight numbers as your iPhone, weigh-ins from your scale in Apple Health included. Your iPhone passes them on in the background – no need to open Nina.",
                macBody: "Your Apple Watch now shows the same weight numbers as your iPhone, including weigh-ins from your scale in Apple Health. Your iPhone passes them on directly, never through iCloud. This Mac can't read Apple Health, so its numbers only count weigh-ins typed in Nina.",
                goal: .none
            ),
            TourStep(
                id: "healthBody", since: 4, symbol: "heart.text.square", title: "Body data from Apple Health",
                body: "Turn on Body in Settings → Apple Health: body fat, lean mass and waist from your scale show in Progress → Body as their own series, marked Health. After a workout, Today offers to make it a tennis day – only your tap changes the day.",
                macBody: "List workouts in My Plan → a day type → Apple Health workouts (tennis, strength …). After a matching workout, your iPhone asks whether to make it that kind of day – only your tap changes it.",
                goal: .none
            ),
            TourStep(
                id: "history", since: 4, symbol: "clock.arrow.circlepath", title: "Bring your history",
                body: "Old weigh-ins, tape logs or a DEXA, InBody or 3D-scan report? ⋯ → Create… → Import My Data → Body: copy its prompt, give it to your AI with your data and paste the answer back – Nina adds only what's new, with one Undo.",
                macBody: "Old weigh-ins, tape logs or a DEXA, InBody or 3D-scan report? File → Import & Export… (⇧⌘I) → Body: copy the prompt, give it to your AI with your data and paste its answer back. Nina adds only what's new, and Undo takes it all back.",
                goal: .none
            ),
            TourStep(
                id: "thalia", since: 6, symbol: "arrow.up.forward.app", title: "Your numbers in Thalia",
                body: "Nina hands Thalia your daily calories, protein, carbs, fat, water and morning weight on this device – Thalia takes them as soon as you open it. One switch for all your devices: Settings → Thalia → An Thalia liefern.",
                macBody: "Nina hands Thalia your daily calories, protein, carbs, fat, water and morning weight on this Mac – Thalia takes them as soon as you open it here. One switch for all your devices: Settings (⌘,) → Data → Thalia → An Thalia liefern.",
                goal: .none
            ),
            TourStep(
                id: "backup", since: 6, symbol: "externaldrive", title: "Back up, move, find",
                body: "Settings → Import & Export → Back Up Everything saves all your Nina data in one folder – photos and check-ins too, nothing from Apple Health. Logged something on the wrong day: touch and hold the entry → Move to Day…",
                macBody: "File → Back Up Nina… (⇧⌘B) saves all your Nina data in one folder – photos and check-ins too. Search in the sidebar (⇧⌘F) finds any food or day. On Today, ⌫ deletes the selected entries, ⌘C and then ⌘V on another day copies them, and right-click → Move to Day… moves them.",
                goal: .none
            ),
            TourStep(
                id: "autobackup", since: 6, symbol: "clock.badge.checkmark", title: "A backup every week",
                body: "Nina saves a full backup once a week by itself and keeps the last 4 – in the Files app under On My iPhone → Nina, or in iCloud Drive with Choose Folder… in Settings → Import & Export. On iPad, switch on Back Up Automatically Every Week there first.",
                macBody: "Settings (⌘,) → Data → Import & Export… → Back Up Automatically Every Week saves a full backup once a week and keeps the last 4 – in Nina's own folder (Show in Finder) or a folder you choose. It's off on the Mac until you switch it on. File → Back Up Nina… (⇧⌘B) still saves one whenever you like.",
                goal: .none
            ),
            TourStep(
                id: "coachWidget", since: 6, symbol: "rectangle.stack", title: "The coach on your Home Screen",
                body: "Add the Coach widget (touch and hold the Home Screen → Edit → Add Widget → Nina): today's day type, your 7-day average and weekly rate, the next measurement and the checks still open. Tap a check to tick it off, or Weigh in before your morning cutoff.",
                macBody: "On your iPhone, add the Coach widget (touch and hold the Home Screen → Edit → Add Widget → Nina): today's day type, your 7-day average and weekly rate, the next measurement and the checks still open – one tap away.",
                goal: .none
            ),
            TourStep(
                id: "menubar", since: 6, symbol: "menubar.rectangle", title: "Today and Nutrition, everywhere",
                body: "The Today tab is your diary and Progress → Nutrition shows how you eat – the Mac now uses the same names. On a Mac, Nina also sits in the menu bar with what's left today.",
                macBody: "The sidebar now uses the iPhone's names: Today (⌘1) is your diary, Nutrition (⌘5) shows how you eat. And Nina sits in the menu bar: calories left, protein and water today, a glass of water, Log Food… and Weigh In… without switching apps. Settings (⌘,) → General → Menu Bar turns it off.",
                goal: .none
            ),
            TourStep(
                id: "dragdrop", since: 7, symbol: "hand.draw", title: "Drag to another day",
                body: "Touch and hold an entry and drag it onto a day in the week strip: it moves there at the same time of day, and Undo puts it back. On iPad, drag a picture from Photos or Files onto a pose of your progress photos.",
                macBody: "Drag entries onto a day in the week strip to move them there – hold ⌥ to copy them instead – and Undo puts them back. Drop a picture from Finder on a pose to add a progress photo. Settings (⌘,) now has a tab for each topic: General, Goals, My Plan, Meals, Reminders, Siri, AI, Data and About.",
                goal: .none
            ),
            TourStep(
                id: "backgroundWeighIns", since: 7, symbol: "scalemass", title: "Scale weigh-ins without opening Nina",
                body: "Weighed on your scale? Nina picks it up from Apple Health in the background, so the Coach widget and your Apple Watch show it without opening Nina – with Settings → Apple Health → Weight on.",
                macBody: "Weighed on your scale? Nina on your iPhone now picks it up from Apple Health in the background, so its Coach widget and your Apple Watch show it without opening Nina. This Mac still counts only weigh-ins typed in Nina.",
                goal: .none
            ),
            TourStep(
                id: "backupList", since: 7, symbol: "list.bullet.rectangle", title: "Your backups in one list",
                body: "Settings → Import & Export → Backups on This iPhone lists every weekly backup with its date and size. Tap ⋯ next to one to restore it – only what's missing comes back, with Undo – or to show it in Files.",
                macBody: "Settings (⌘,) → Data → Import & Export… → Backups on This Mac lists every weekly backup with its date and size. Click ⋯ next to one to restore it – only what's missing comes back, with Undo – or to show it in the Finder.",
                goal: .none
            ),
            TourStep(
                id: "aiPackage", since: 8, symbol: "shippingbox", title: "No typing: the AI Package",
                body: "Create → AI Package: take photos of labels, foods and recipes, add a note like \u{201C}every day: 50 g oats, 150 g yoghurt\u{201D}, tap Download AI Package and send it to ChatGPT. Choose the file it answers with – your foods, usual meals and recipes come in at once, with a preview and one Undo.",
                macBody: "File → AI Package…: drag photos of labels, foods and recipes onto the list or choose them, add a note like \u{201C}every day: 50 g oats, 150 g yoghurt\u{201D}, save the zip and attach it in ChatGPT. Drop the file it answers with on the window – foods, usual meals and recipes come in at once, with a preview and one Undo.",
                goal: .none
            ),
            TourStep(
                id: "quickAddSmarter", since: 8, symbol: "text.bubble", title: "Quick add, smarter",
                body: "Type a whole meal: \u{201C}ein Viertel Wein\u{201D}, \u{201C}ein Krügerl\u{201D}, \u{201C}1 Pizza\u{201D} (the whole one) and \u{201C}250 ml milk\u{201D} land on the right food and amount. Without Ask Nina, a line Nina doesn't know stays in the field, and an amount Nina had to guess says so.",
                macBody: "Type a whole meal and press Return: \u{201C}ein Viertel Wein\u{201D}, \u{201C}ein Krügerl\u{201D}, \u{201C}1 Pizza\u{201D} (the whole one) and \u{201C}250 ml milk\u{201D} now land on the right food and amount. A line Nina doesn't know stays in the search field, and an amount Nina had to guess says so.",
                goal: .none
            ),
            TourStep(
                id: "adjustMeal", since: 8, symbol: "slider.horizontal.3", title: "Your usual meal, adjusted",
                body: "Touch and hold one of Your meals when logging – or use a meal's + menu on Today → Adjust & Log – to change its usual amounts with − and +, untick what you skip, then Log. Remember these amounts keeps them for next time.",
                macBody: "Right-click one of Your meals when logging – or click a meal's + on Today → Adjust & Log – to see its foods with their usual amounts. Click − or + or type a number, untick what you skip, add a food, then press Return to log. Remember these amounts keeps them; Edit Meal… in the meal's + menu changes a meal you logged already.",
                goal: .none
            ),
            // Version 9: the redesign. Each is read-only (the practice page has no suggestion
            // history, no bottom bar and no menu bar). Its usual-meal and watch steps moved to
            // version 11 with new texts.
            TourStep(
                id: "undoBar", since: 9, symbol: "arrow.uturn.backward.circle", title: "Undo, right where you look",
                body: "On iPhone and iPad, Undo now shows right above the field at the bottom for a few seconds after you log, delete or tick something. Shaking your iPhone still undoes too.",
                macBody: "Every change still shows a message with Undo at the bottom of the window, and ⌘Z undoes it. Sheets now end in one row of buttons: Cancel on the left, the main button on the right – Return presses it, Esc cancels.",
                goal: .none
            ),
            TourStep(
                id: "allChecked", since: 9, symbol: "checkmark.seal", title: "Everything checked",
                body: "Tick the last daily check in the coach card under the summary and the row folds into \u{201C}All done today\u{201D}.",
                macBody: "Your daily checks sit in the coach card under the summary in the day column. Click the last one and the row folds into \u{201C}All done today\u{201D}.",
                goal: .none
            ),
            TourStep(
                id: "menubarChecks", since: 9, symbol: "menubar.rectangle", title: "A ring in the menu bar",
                body: "On a Mac, Nina's menu bar icon is now a ring that fills as you eat. Its menu ticks off today's checks too.",
                macBody: "Nina's menu bar icon is now a ring that fills as you eat, next to what's left today. Its menu lists Today's Checks: click one to tick it off, with Undo in the window.",
                goal: .none
            ),
            TourStep(
                id: "checkinFast", since: 9, symbol: "forward.end", title: "Skip to Next Week",
                body: "Your weekly check-in opens with Nina's verdict. Tap Skip to Next Week to decide right away – every step stays one tap away.",
                macBody: "Your weekly check-in opens with Nina's verdict. Click Skip to Next Week to decide straight away – every step stays one click away.",
                goal: .none
            ),
            TourStep(
                id: "chartScrub", since: 9, symbol: "hand.point.up.left", title: "Read any day on a chart",
                body: "Touch and slide along the weight or calories chart. That day's numbers show at the top.",
                macBody: "Click and drag across the weight or calories chart: that day's numbers show at the top.",
                goal: .none
            ),
            // Version 10 (1.6.0): the clipboard import and the daily checks for Thalia. Read-only.
            TourStep(
                id: "clipboardImport", since: 10, symbol: "doc.on.clipboard", title: "Copy, open, import",
                body: "Copy a CSV from your AI, then open Nina: Import CSV shows its preview right away – tap Import. Today's ⋯ → Import CSV… takes pasted text any time.",
                macBody: "Copied a CSV from your AI? Switch to Nina and Import CSV shows its preview right away – click Import. File → Import CSV… (⌥⌘I) takes pasted or dropped text any time, and Import & Export has the switch to stop checking the clipboard.",
                goal: .none
            ),
            TourStep(
                id: "thaliaChecks", since: 10, symbol: "checklist", title: "Your daily checks in Thalia",
                body: "Thalia now also gets each day's checks: logged, calories in range, protein target, on plan and water target. An item linked to one ticks itself in Thalia.",
                macBody: "Thalia now also gets each day's checks from this Mac: logged, calories in range, protein target, on plan and water target – an item linked to one ticks itself in Thalia. Settings (⌘,) → Data → Thalia switches it all.",
                goal: .none
            ),
            // Version 11 (rounds 7 and 8): Today, planning ahead, logging, Plan, Nutrition, the watch,
            // widgets, Siri, reminders and the AI Package. The usual-meal, watch and Siri steps come
            // back with new texts. Planning tomorrow's food is hands-on (the practice page's Log Food
            // picks the day); the rest are read-only.
            TourStep(
                id: "heroBand", since: 11, symbol: "rectangle.compress.vertical", title: "A calmer summary",
                body: "Today's summary is one compact band – tap the ring for the full card, or double-tap it for all of the day's nutrients. The field at the bottom is where you log, and it stays put while you scroll.",
                macBody: "In a narrow window, Today's summary is a compact band – click the ring for the full card, or double-click it for all of the day's nutrients. A wide window's day column always shows the full card.",
                goal: .none
            ),
            TourStep(
                id: "usualMeal", since: 11, symbol: "list.bullet.circle", title: "Everything for a meal",
                body: "Tap a meal's name for its menu – Quick Calories, a saved meal, Copy from Yesterday and more – and ✓ Eaten confirms its planned food. The meal you're about to have shows what you usually eat there as chips, like \u{201C}🥣 Overnight Oats · 420\u{201D}: one tap logs it.",
                macBody: "Click a meal's name for its menu – Quick Calories, Log a Saved Meal, Adjust & Log, Copy from Yesterday and more – and ✓ Eaten confirms its planned food at once. The meal you're about to have shows what you usually eat there as chips: click one to log it, or right-click it for another amount or Not Today.",
                goal: .none
            ),
            TourStep(
                id: "planFood", since: 11, symbol: "calendar.badge.plus", title: "Plan tomorrow's food",
                body: "Open Log Food, tap the meal above the field at the bottom and pick Tomorrow, then add a food: it's planned, not eaten. On Today, tapping tomorrow in the week strip does the same, and one tap on its circle marks it eaten when the day comes.",
                macBody: "Press ⌘N, click the meal above the results and choose Tomorrow, then add a food: it's planned, not eaten. On Today, click tomorrow in the week strip and log as usual – or right-click a day in Plan → Plan Food…. When the day comes, one click on its circle marks it eaten.",
                goal: .increased(\.plannedCount)
            ),
            TourStep(
                id: "logTools", since: 11, symbol: "barcode.viewfinder", title: "Everything where you log",
                body: "In Log Food, the barcode and ⚡ icons next to the meal scan a package or log just the calories; tap the meal for another meal, another day or Close After Adding. Touch and hold + at the top of Today for Quick Calories, water, a weigh-in and more.",
                macBody: "In Log Food (⌘N), the barcode and ⚡ icons in the search field look up a barcode or log just the calories. Click the meal above the results for another meal or another day – Other Day… opens a calendar – or to turn on Close After Adding; then right-click a food for Add and Keep Open. The arrow next to + in Today's toolbar has Quick Calories, water, a weigh-in, measurements and the check-in.",
                goal: .none
            ),
            TourStep(
                id: "searchLog", since: 11, symbol: "magnifyingglass", title: "Log right from Search",
                body: "In the Search tab, tap ⊕ next to a food to log it to the meal of the hour, or touch and hold it for Log to. Type a whole meal and the top row logs it; your recent searches wait there before you type.",
                macBody: "In Search (⇧⌘F), click ⊕ next to a food to log it to the meal of the hour, or right-click it for Log to. Type a whole meal and the top row opens Log Food with it filled in; a diary result opens its day, and your recent searches show before you type.",
                goal: .none
            ),
            TourStep(
                id: "undoLater", since: 11, symbol: "arrow.uturn.backward.circle", title: "Undo later, share the day",
                body: "Missed the Undo? For two minutes, ⋯ → Undo \u{201C}…\u{201D} takes back the last change, and ⋯ → Share Day… sends the day as plain text to a message, a note or your coach.",
                macBody: "Missed the Undo? ⌘Z still takes back the last change. Share Day… in Today's toolbar, or Day → Copy Day as Text (⌥⌘C), gives you the day as plain text – each meal with its foods, your totals against the goal and water – for a message, a note or your coach.",
                goal: .none
            ),
            TourStep(
                id: "goalSetup", since: 11, symbol: "wand.and.stars", title: "Your goal in four steps",
                body: "Tap Set Your Goal on Today, or Goals & Plan → Guided Setup…: four short questions, then your targets. Use These Targets saves them, with Undo.",
                macBody: "Go → Guided Goal Setup… asks four short questions – you, your activity, your goal – then shows your targets and how they're calculated. Use These Targets saves only what changed, with Undo.",
                goal: .none
            ),
            TourStep(
                id: "planWeek", since: 11, symbol: "calendar.badge.clock", title: "Your week at a glance",
                body: "Plan now shows the next 7 days at a glance: each day's type and how full its plan is. Swipe a day to the right to plan food there.",
                macBody: "Plan (⌘4) now shows the next 7 days at a glance: each day's type and how full its plan is – click a day to open it. Right-click a day for Plan Food…, Copy Today Here or Plan Like Last Week, or click + for Plan Tomorrow Like Today.",
                goal: .none
            ),
            TourStep(
                id: "nutritionFocus", since: 11, symbol: "chart.bar.xaxis", title: "Your average first",
                body: "Progress → Nutrition now opens with your average and how it compares with your goal, and a line shows it across the chart. Tap Week, Month, 3 Months or Year at the top to change the period.",
                macBody: "Nutrition (⌘5) now opens with your average and how it compares with your goal, and a line shows it across the chart. Click Week, Month, 3 Months or Year at the top to change the period.",
                goal: .none
            ),
            TourStep(
                id: "nutrientMarkers", since: 11, symbol: "gauge.with.dots.needle.67percent", title: "Your nutrients, at a glance",
                body: "Progress → Nutrition now shows Nutrient markers: your 7-day average of fiber, salt, iron, vitamin D and more against EFSA and WHO reference values. Tap one for its numbers and sources – a guide, not a diagnosis.",
                macBody: "Nutrition (⌘5) now shows Nutrient markers: your 7-day average of fiber, salt, iron, vitamin D and more against EFSA and WHO reference values. Click one for its numbers; All Markers and Sources show every value and where it comes from – a guide, not a diagnosis.",
                goal: .none
            ),
            TourStep(
                id: "nutritionPatterns", since: 11, symbol: "sparkles", title: "Patterns in your eating",
                body: "Progress → Nutrition also shows Patterns: what repeats over your last 8 weeks, like weekends, late snacks or water on training days. When a new one shows up, the evening Your day card tells you – tap it for the numbers behind it.",
                macBody: "Nutrition (⌘5) also shows Patterns: what repeats over your last 8 weeks – weekends, late snacks, protein over the day, water on training days – sorted into Good and Worth a look. Click one to see the numbers and the days behind it. When a new pattern shows up, the evening Your day card in the day column tells you: click it to see the numbers, or ✕ to put it away.",
                goal: .none
            ),
            TourStep(
                id: "yourDay", since: 11, symbol: "moon.stars.fill", title: "Your day, summed up",
                body: "From 19:00, Today shows a Your day card: on plan or not, calories and protein, what the week means for your plan and one tip for tomorrow. Tap More for the details.",
                macBody: "From 19:00, the day column shows a Your day card: on plan or not, calories and protein, what the week means for your plan and one tip for tomorrow. Click More for the details – past days have it too.",
                goal: .none
            ),
            TourStep(
                id: "watchPages", since: 11, symbol: "applewatch", title: "Rings and Up next on your watch",
                body: "On your Apple Watch, Today now shows the same rings as your iPhone, and Up next under them does the next thing in one tap – a planned meal, your usual or a glass of water. Turn the Digital Crown for Log and Coach; after a few minutes away, it opens on Today again.",
                macBody: "Nina on your Apple Watch shows the same rings as here – calories outside, then protein and water or your next priority – and Up next under them does the next thing with one tap or a double tap of finger and thumb. Tap the rings to change today's day type; turn the Digital Crown for Log and Coach.",
                goal: .none
            ),
            TourStep(
                id: "watchLog", since: 11, symbol: "plus.circle.fill", title: "Log on your watch",
                body: "On your watch's Log page, ⊕ adds a food's usual amount and you stay for the next one; the microphone, ⚡ and 💧 at the bottom take a spoken meal, quick calories or a glass of water. After you dictate, tap a line to fix its amount or food before Add All.",
                macBody: "On your Apple Watch's Log page, ⊕ adds a food's usual amount in one tap; tap a name to set another amount with the Digital Crown and see what's left of today. The microphone, ⚡ and 💧 at the bottom take a spoken meal, quick calories or water – tap a dictated line to fix it. Siri works on the watch without your iPhone too: \u{201C}Log food in Nina\u{201D}, \u{201C}How many calories are left in Nina\u{201D}.",
                goal: .none
            ),
            TourStep(
                id: "widgetButtons", since: 11, symbol: "square.grid.2x2", title: "Widgets with buttons",
                body: "In the medium and large Today widgets, ⊕ logs your usual, ✓ confirms planned food and + adds a glass without opening Nina, with Undo on the widget. The new Water widget fills toward your goal, and on the Lock Screen one tap adds a glass.",
                macBody: "On your iPhone, the medium and large Today widgets log your usual (⊕), confirm planned food (✓) and add a glass (+) without opening Nina, with Undo on the widget – and Nina offers it again when you open it. The new Water widget fills toward your goal, and the Smart Stack brings Today up at meal times.",
                goal: .none
            ),
            TourStep(
                id: "moreWidgets", since: 11, symbol: "square.grid.3x3", title: "New widgets and watch faces",
                body: "Edit your Home Screen → Add Widget → Nina for the new Coach widgets (tick your checks right on them), Nutrient, Week and Quick Log. On your Apple Watch, touch and hold the face → Edit to add Nina's Coach, a nutrient, Log Food or Water.",
                macBody: "On your iPhone, Edit Home Screen → Add Widget → Nina now has a large Coach widget with your last four weeks and checks you tick right on it, plus Nutrient, Week and Quick Log. Control Center adds Daily Check and Log a Favorite, and your Apple Watch face can show Coach, a nutrient, Log Food and Water.",
                goal: .none
            ),
            TourStep(
                id: "siri", since: 11, symbol: "waveform", title: "Siri, Shortcuts and controls",
                body: "Say \u{201C}Lunch eaten in Nina\u{201D}, \u{201C}Log Overnight Oats in Nina\u{201D} or \u{201C}Log weight in Nina\u{201D} – German works too (\u{201C}Heute ist ein Tennistag in Nina\u{201D}), and Settings → Siri & Shortcuts lists every phrase. In Control Center, tap + and then Add a Control → Nina: Add Water adds a glass without opening Nina, and Scan Barcode opens the camera.",
                macBody: "Ask Siri or use the Shortcuts app: \u{201C}Lunch eaten in Nina\u{201D}, \u{201C}Log Overnight Oats in Nina\u{201D}, \u{201C}Log weight in Nina\u{201D}, \u{201C}Today is a Gym day in Nina\u{201D} – in English or German (\u{201C}Gewicht in Nina eintragen\u{201D}). Settings (⌘,) → Siri lists every phrase and what Siri shows; Shortcuts has Get My Day, Log a Food and Open Food.",
                goal: .none
            ),
            TourStep(
                id: "reminderAnswers", since: 11, symbol: "bell.badge", title: "Answer a reminder",
                body: "Touch and hold \u{201C}Lunch logged?\u{201D}: Type It… logs \u{201C}2 eggs and a toast\u{201D} and Log My Usual adds your usual, without opening Nina. Water reminders (Settings → Reminders → Remind me to drink) come only when you're behind and add a glass from the notification.",
                macBody: "Your iPhone's meal reminders can be answered in place: Type It… logs \u{201C}2 eggs and a toast\u{201D}, Log My Usual adds your usual meal. Water reminders come only when you're behind your goal and add a glass right from the notification; a workout from Apple Health asks whether to make today that kind of day.",
                goal: .none
            ),
            TourStep(
                id: "aiPackageFillDays", since: 11, symbol: "text.badge.plus", title: "The AI fills your days",
                body: "Create → AI Package: tell the AI what to do – \u{201C}Plan the next 3 days\u{201D} or Fill Today – and pick the days; the package brings their goals and everything you logged. Import its answer: it only adds what's missing, day by day, with one Undo.",
                macBody: "File → AI Package…: tell the AI what to do – \u{201C}Plan the next 3 days\u{201D} or Fill Today – and pick the days; the package brings their goals and everything you logged. Drop its answer on the window: it only adds what's missing, day by day, with one Undo.",
                goal: .none
            ),
            TourStep(
                id: "meetNina", since: 11, symbol: "face.smiling", title: "Meet Nina",
                body: "Nina, the pear with the bowl of berries, now greets you in Ask Nina, beside its evening note and on an empty day. Settings → Nina on screen sets how much you see: Full, Compact or Quiet, with no figure and no hints you didn't ask for.",
                macBody: "Nina, the pear with the bowl of berries, now greets you in Ask Nina and sits beside its evening note on the Your day card. Settings (⌘,) → General → Nina on screen sets how much you see: Full, Compact or Quiet, with no figure and no hints you didn't ask for.",
                goal: .none
            ),
            TourStep(
                id: "askNina", since: 11, symbol: "sparkles", title: "Ask Nina",
                body: "Tap Nina at the top of Today (✦ when Settings → Nina on screen is Quiet) to ask about your week, your protein or your plan – or let Nina plan tomorrow. In the chat, what it suggests shows as a preview, and nothing is saved until you tap Confirm.",
                macBody: "Ask Nina in the sidebar (⌘J) answers questions about your diary, plan and progress and plans meals with your own Anthropic key. In the chat, what it suggests shows as a preview with ticks; nothing is saved until you click Confirm, and one Undo takes it back. Set it up in Settings (⌘,) → AI.",
                goal: .none
            ),
            TourStep(
                id: "aiSummaries", since: 11, symbol: "text.quote", title: "Your evening, summed up by Ask Nina",
                body: "Turn on Settings → AI → Evening summary with AI, and after 7 pm the Your day card has a few sentences from Ask Nina on your plan and your health. Ask Nina about this day on the card, or Explain with Nina on Patterns, opens the chat with the question ready.",
                macBody: "Turn on Settings (⌘,) → AI → Evening summary with AI, and after 7 pm the Your day card has a few sentences from Ask Nina on your plan and your health – Update writes it again after you log more. Ask Nina about this day on the card, and Explain with Nina on Progress → Nutrition → Patterns, open the chat with the question ready.",
                goal: .none
            ),
            // Version 12 (round 9): day and meal words in what is typed pick where it goes, and Nina
            // adds what the library doesn't know. Round 10: the field's look and its buttons are
            // logField's (right after it), so this text no longer quotes the old prompt.
            TourStep(
                id: "omniLog", since: 12, symbol: "text.cursor", title: "Tell Nina what you ate",
                body: "Type \u{201C}2 eggs and a toast\u{201D} or \u{201C}gestern Abend Pizza\u{201D} in the field at the bottom of Today and tap Send – words like yesterday or dinner pick the day and meal. What Nina knows is logged at once with Undo; with Ask Nina set up, Nina works out the rest for you to check.",
                macBody: "Type what you ate in the field at the bottom of Today, or press ⌘N – \u{201C}2 eggs and a toast\u{201D} or \u{201C}gestern Abend Pizza\u{201D} – then press Return. Words like yesterday or dinner pick the day and meal, and what Nina knows is logged at once, with Undo. With Ask Nina set up (Settings → AI), Nina works out the foods it doesn't know yet and shows you what it thinks before anything is added.",
                goal: .none
            ),
            TourStep(
                id: "logField", since: 13, symbol: "character.cursor.ibeam", title: "Type what you ate, right on Today",
                body: "The field at the bottom of Today takes \u{201C}banana\u{201D}, \u{201C}2 eggs and toast\u{201D} or \u{201C}yesterday pizza\u{201D} – tap ⊕ on a match to add it, or Send for the one marked ↵. Anything Nina doesn't know goes to her, and 📷 and 🎙 sit right next to it.",
                macBody: "The field at the bottom of Today takes \u{201C}banana\u{201D}, \u{201C}2 eggs and toast\u{201D} or \u{201C}yesterday pizza\u{201D}. Above it, Nina shows what she knows – click ⊕ to add one at its usual amount, or press Return for the one marked ↵ (↑ and ↓ pick another, Esc closes). Anything she doesn't know goes to Nina, and you check it before it's added.",
                goal: .none
            ),
            TourStep(
                id: "reviewBeforeAdding", since: 13, symbol: "checklist", title: "Check before it's added",
                body: "When Nina works out what you ate – typed, from a photo or in a check-in – you see every food first, with its amount, kcal and ✦ Estimate where she guessed. Change or remove anything, then tap Add to Lunch (or another meal): nothing goes in before that, and Undo takes it back.",
                macBody: "When Nina works out what you ate – from Log Food (⌘N), a meal photo or a check-in – you see it first: every food with its amount, kcal and macros, ✦ Estimate where Nina guessed. Change anything, remove what's wrong, then press Return to add it to the meal, or click another meal. Nothing is added until you do, and Undo takes it back. Settings (⌘,) → AI → Review before adding turns it off.",
                goal: .none
            ),
            TourStep(
                id: "photoLog", since: 13, symbol: "camera.viewfinder", title: "Photograph your meal",
                body: "Tap 📷 in the field on Today, or Photo of a Meal in Log Food, and point it at a barcode, a nutrition label or your plate. Codes and labels need no AI – \u{201C}No AI needed – here's the data\u{201D} – and a plate goes to Nina, whose suggestion you check before it's added.",
                macBody: "In Log Food (⌘N), choose Photo of a Meal, or drop a picture onto Log Food. A barcode or nutrition label is read on your Mac: \u{201C}No AI needed – here's the data\u{201D}. A meal goes to Nina (with Ask Nina set up in Settings → AI), who suggests the foods and amounts for you to check before you add them.",
                goal: .none
            ),
            TourStep(
                id: "talkToNina", since: 13, symbol: "waveform", title: "Talk to Nina",
                body: "Tap 🎙 on Today and tell Nina everything at once: \u{201C}Breakfast two eggs and a toast, lunch a schnitzel.\u{201D} She reads it back meal by meal, and nothing is added until you say yes or tap Add – with Ask Nina set up in Settings → AI.",
                macBody: "Talking to Nina works on your iPhone and iPad: tap 🎙 on Today and tell her what you ate. On the Mac, type it in the field at the bottom of Today or press ⌘N – Nina handles typed words the same way.",
                goal: .none
            ),
            TourStep(
                id: "eveningCheckIn", since: 13, symbol: "bell.badge", title: "An evening check-in",
                body: "Switch it on in Settings → Check-ins with Nina: at 20:30, if a main meal is still empty, Nina asks once – Talk to Nina, In 30 min or Not today. Never in your quiet hours or a coach pause, and it goes away once your meals are logged.",
                macBody: "The evening check-in comes on your iPhone or iPad. Switch it on there: Settings → Check-ins with Nina. At 20:30, if a main meal is still empty, Nina asks once – never in your quiet hours or during a coach pause.",
                goal: .none
            ),
            TourStep(
                id: "startInField", since: 13, symbol: "keyboard", title: "Start typing right away",
                body: "Settings → Diary → Start with the log field: when Nina opens on Today, or you come back after 10 minutes, the keyboard is already up. Just type what you ate.",
                macBody: "Settings (⌘,) → General → Start with the log field: when Nina opens on Today, the field at the bottom is ready – just type what you ate.",
                goal: .none
            ),
            TourStep(
                id: "leanCoach", since: 13, symbol: "rectangle.compress.vertical", title: "Your coach in one card",
                body: "Under the summary, one small card holds your coach: the day type and what's next – Creatine, \u{201C}Check-in due\u{201D} or On track. Tap the arrow to open it in place, and your meals come right after it.",
                macBody: "Under the summary, one small card holds the coach: your day type, then what's next – a check like Creatine, \u{201C}Check-in due · Open\u{201D}, or On track. Click the arrow to open it in place: all your checks, your week average, Ask Nina and Body Progress. Your meals come right after it.",
                goal: .none
            ),
            TourStep(
                id: "nutritionScore", since: 13, symbol: "gauge.with.needle", title: "Your nutrition score",
                body: "Your day card now shows a nutrition score from 0 to 100 – how the day fits your plan and what the food brought, like fiber, salt and vegetables. Tap it for every part and where the most room is; Progress → Nutrition shows your weeks.",
                macBody: "The Your day card in the day column now shows a nutrition score from 0 to 100: how the day fits your plan, and what the food brought – fiber, fats, salt, vegetables, whole grains and more. Click it to see every part, where the most room is and where each line comes from; Nutrition (⌘5) shows your weeks. A part your log can't tell is simply left out. Don't want it? Settings (⌘,) → General → Show nutrition score.",
                goal: .none
            ),
            TourStep(
                id: "heraScore", since: 13, symbol: "heart.text.square", title: "Your score in Hera",
                body: "Hera, Binisoft's health app, can now show your nutrition score: Nina leaves each day's score on this device for it, never anything from Apple Health. Settings → Hera → Deliver to Hera turns it off.",
                macBody: "Hera, Binisoft's health app, can now show your nutrition score. Nina leaves each day's score on this Mac for it, and Thalia's day files now also carry fiber, caffeine, your meal times and your targets. Nothing from Apple Health. Settings (⌘,) → Data → Hera → Deliver to Hera turns it off.",
                goal: .none
            ),
            // Version 14: the evening check-in can ring like an alarm (AlarmKit, iPhone and iPad). Last
            // in the catalog so "What's new" lists it after the version 13 steps; in Everywhere it
            // follows eveningCheckIn.
            TourStep(
                id: "checkInAlarm", since: 14, symbol: "alarm", title: "A check-in that rings like an alarm",
                body: "Settings → Check-ins with Nina → Ring like an alarm: the evening check-in rings also on silent and in a Focus, on your Lock Screen and Apple Watch. Talk to Nina starts it right away, and it's cancelled once your meals are logged.",
                macBody: "On your iPhone or iPad, Settings → Check-ins with Nina → Ring like an alarm makes the evening check-in ring like an alarm – also on silent and in a Focus, on the Lock Screen and a paired Apple Watch. Talk to Nina on the alarm opens the check-in right away, and logging your meals before then cancels it.",
                goal: .none
            ),
            // Version 15 (round 11): folding meals and saved meals as one row, talking in Ask Nina,
            // Nina's notes and filled-in vitamins, and the score's vitamins and variety. In the
            // catalog after the version 14 step ("What's new" order); the chapters place them.
            TourStep(
                id: "foldMeals", since: 15, symbol: "chevron.down.circle", title: "Fold a meal, open a saved meal",
                body: "Tap a meal's header or its chevron to fold it to one line. A saved meal you log is one row \u{2013} tap its chevron to see its foods, or tap the row to edit them.",
                macBody: "Click a meal's chevron to fold it to one line. A saved meal you log is one row \u{2013} click its chevron to see its foods, or double-click it to edit them.",
                goal: .none
            ),
            TourStep(
                id: "talkInAskNina", since: 15, symbol: "mic", title: "Type or talk, one screen",
                body: "In Ask Nina, tap 🎙 next to the field and just talk \u{2013} a pause sends, Nina answers out loud and listens again. Say yes to add a preview or no to change it; Talk to Nina on Today and the evening check-in open it too.",
                macBody: "On your iPhone and iPad, Ask Nina is also where you talk: tap 🎙 next to the field, and Nina answers out loud. On the Mac, type to her in Ask Nina (⌘J) \u{2013} the same chat, for questions and for logging.",
                goal: .none
            ),
            TourStep(
                id: "ninaRemembers", since: 15, symbol: "brain", title: "Nina remembers \u{2013} and fills in vitamins",
                body: "Ask Nina keeps a few short notes about you for later chats \u{2013} see or delete them in Settings \u{2192} AI \u{2192} What Nina Remembers. She can also fill in the vitamins and minerals your foods are missing; you confirm first.",
                macBody: "Ask Nina (⌘J) keeps a few short notes about you for later chats \u{2013} see or delete them in Settings (⌘,) \u{2192} AI \u{2192} What Nina Remembers. Ask her to fill in the vitamins and minerals your foods are missing; nothing changes until you confirm.",
                goal: .none
            ),
            TourStep(
                id: "scoreVariety", since: 15, symbol: "leaf", title: "Vitamins, minerals and variety",
                body: "Your nutrition score now counts Vitamins & minerals and Variety too \u{2013} a vitamin or mineral only counts when enough of the day's foods list it, so a missing value is never a zero. Tap the score to see what each part needs.",
                macBody: "Your nutrition score now counts Vitamins & minerals and Variety too. A vitamin or mineral only counts when enough of the day's foods list it \u{2013} a missing value is never a zero. Click the score on Today or in Nutrition to see what each part needs.",
                goal: .none
            ),
            TourStep(
                id: "everywhere", symbol: "applewatch", title: "Everywhere you are",
                body: "Nina syncs through your iCloud with your Mac and Apple Watch. Log from the watch, see what's left in widgets, and send everything to Apple Health in Settings.",
                macBody: "Nina syncs through your iCloud with your iPhone and Apple Watch. Settings (⌘,) has a tab for each topic: General, Goals, My Plan, Meals, Reminders, Siri, AI, Data and About.",
                goal: .none
            ),
        ]
    )
}
