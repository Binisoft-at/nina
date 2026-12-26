# Nina – tour

The interactive tour runs the real diary on a separate practice day (in memory, never synced) with
a coach card on top. Each step ticks itself off once the practice page shows it was done.

- Opens by itself **once after install** with the **Basics** chapter (9 steps, about two minutes);
  after an update that added steps it shows only those as **"What's new"**; otherwise never by
  itself.
- **Chapters** (since version 9): **Basics** (log, type a meal, undo, move, confirm a planned meal,
  water, the day type), **The Coach** (checks, weigh-in, measuring, protein, Progress and Nutrition –
  the average, nutrient markers, patterns –, the check-in, Your day, photos, the guided goal,
  planning ahead: day types, tomorrow's food, the week in Plan) and **Everywhere** (Create and
  import, the AI Package, Today's band and meal cards, faster logging, Search, the watch, widgets,
  Siri, reminders, the menu bar, Apple Health, backups, Thalia). Basics' welcome step
  offers Basics, The Coach or Everything; the last step of Basics offers "Continue with The Coach"
  or Done, the coach's last step "Continue with Everywhere" or Done.
- Replay: Settings → Help → Replay the Tour is a menu of the chapters (Basics, The Coach,
  Everywhere, Everything); the ••• menu on iPhone and Help → Nina Tour on the Mac open Basics with
  the chapter choice on its welcome step.
- While it is open, Mac menu commands (⌘N, ⇧⌘M …) act on the practice page.
- The practice day has a small made-up plan a week in (Gym on Monday, Wednesday and Friday, Tennis
  twice a week, Rest otherwise, creatine as a daily check, weighed in this morning), so the
  day type, the week strip's menu and the checks in the coach card (kept open there) can be tried. Nothing
  there touches your real plan.

## Steps

The catalog is `Packages/NinaCore/Sources/NinaCore/NinaTour.swift` (version 15), the chapters
`NinaTour+Chapters.swift`. Every step has its own Mac text (click, right-click, menus and shortcuts
instead of tap and touch and hold); the iPhone texts have at most two sentences.

| id | Since | Teaches | Ticks off when |
|---|---|---|---|
| welcome | 1 | what the tour is | – (Continue) |
| create | 1 | Create… in the ⋯ menu at the top of Today (Mac: the Create button in the toolbar, ⇧⌘N) | the create sheet opens |
| setup-ai | 2 | the setup prompt for another AI in ⋯ → Create… → Import My Data (Mac: Create → Import My Data) | – (Continue) |
| log | 1 | search and add a food | an entry is eaten |
| quick | 1 | type a whole meal like a message in Log Food's field at the bottom; Send logs it all | another entry is eaten |
| recentsPerMeal | 6 | the Recent list follows the meal being logged (the meal above the field): "Mostly at breakfast" first, then the rest, newest first (Mac: ⌘N, the meal at the top; the watch's Log list too) | – (Continue) |
| undo | 1 | delete and Undo | an entry is deleted and restored |
| move | 1 | move an entry to another meal | the meal layout changes |
| plan | 1 | confirm a planned meal: tap the dashed circle of the planned dinner | a planned entry is confirmed |
| water | 1 | water in one tap: + in the water line at the bottom of Today, touch and hold for other amounts, − takes the last one back (Mac: the water card in a wide window's day column) | water goes up |
| daytype | 3 | the day type in the coach card under the summary (Mac: also Day → Day Type, ⌃⌘1–⌃⌘4) | today's day type changes |
| plan-ahead | 3 | touch and hold (Mac: right-click) a day in the week strip to pick its type | another day gets a day type |
| planDayTypes | 6 | in the Plan tab, each of the next 7 days shows its day type's emoji: tap it to change the type, Back to Schedule, Undo (Mac: Plan, ⌘4; click the emoji or right-click the day → Day Type) | – (Continue) |
| checks | 3 | the daily checks in the coach card under the summary (the next one shows, the arrow shows them all): tap to tick off, touch and hold for Not Today | a check is ticked done |
| protein | 3 | the protein pill "P 17/25 g" on meals with food (protein eaten there / the plan's minimum, ✓ once enough; a tap explains it) and the "+8 g protein to reach 25" hint in search | – (Continue) |
| weigh-in | 3 | the weigh-in sheet from Weigh in in the coach card or ⋯ → Create… → Weight (Mac: File → Log Weight…), a reason under More | a weigh-in is saved |
| measure | 3 | ⋯ → Create… → Measurements (Mac: File → Log Measurements…, ⇧⌘M): one site per page, last time's value already there, −/+ by 0.1 cm, Done | a measurement is saved |
| progress | 3 | Progress → Body (Mac: Body in the sidebar, ⌘6) | – (Continue) |
| checkin | 3 | the weekly check-in card and its four steps (your week, waist, how it went, next week), Apply and Undo | – (Continue) |
| photos | 4 | progress photos: Progress → Body → Photos → Take Photos (Mac: Body → Photos → Add Photos), the last photo faintly over the camera, Compare, the Face ID lock in the card's ⋯ menu | – (Continue) |
| watchCoach | 4 | the coach on Apple Watch: today's day type in the middle of the rings (tap them to switch), weigh-in and waist with the Digital Crown, daily checks, the weight status | – (Continue) |
| watchHealth | 6 | the watch shows the iPhone's weight numbers, Apple Health weigh-ins included; a scale weigh-in this morning hides Weigh in; the iPhone passes it on in the background (Mac: the iPhone passes them on directly, the Mac can't read Health) | – (Continue) |
| healthBody | 4 | Settings → Apple Health → Body: body fat, lean mass and waist from Health as their own series, and "Make it a tennis day?" after a workout (Mac: the workouts of a day type in My Plan) | – (Continue) |
| history | 4 | importing old weigh-ins, tape logs and scan reports: ⋯ → Create… → Import My Data → Body (Mac: File → Import & Export…, ⇧⌘I), only what's new, one Undo | – (Continue) |
| thalia | 6 | Nina hands Thalia the day's calories, protein, carbs, fat, water and morning weight on this device; one switch for all devices in Settings → Thalia → An Thalia liefern (Mac: Settings, ⌘, → Data → Thalia). Was version 5's step; it comes back with the new texts | – (Continue) |
| backup | 6 | Settings → Import & Export → Back Up Everything (one folder with all of Nina's data, nothing from Apple Health) and Move to Day… on an entry (Mac: File → Back Up Nina…, ⇧⌘B; Search in the sidebar, ⇧⌘F; on Today ⌫ deletes the selected entries; ⌘C, then ⌘V on another day copies them; right-click → Move to Day…) | – (Continue) |
| autobackup | 6 | the weekly backup: once a week, the last 4 kept, in Files → On My iPhone → Nina or a folder from Choose Folder… (iPad: switch on Back Up Automatically Every Week; Mac: off until switched on, Show in Finder, ⇧⌘B still works) | – (Continue) |
| coachWidget | 6 | the Coach widget: day type, 7-day average and weekly rate, next measurement, open checks (Mac: points to the iPhone) | – (Continue) |
| menubar | 6 | the names Today and Progress → Nutrition, now the same on the Mac; Nina in the Mac menu bar (Mac: Today ⌘1, Nutrition ⌘5, the menu bar with calories left, protein, water, a glass of water, Log Food…, Weigh In…; off in Settings, ⌘, → General → Menu Bar) | – (Continue) |
| dragdrop | 7 | touch and hold an entry and drag it onto a week-strip day to move it there, with Undo; iPad: drop a picture on a photo pose (Mac: drag to move, ⌥ copies, drop a picture from Finder on a pose; Settings, ⌘, has a tab for each topic) | – (Continue) |
| backgroundWeighIns | 7 | a scale weigh-in in Apple Health reaches the Coach widget and the watch without opening Nina; needs Settings → Apple Health → Weight (Mac: it happens on the iPhone; the Mac counts only weigh-ins typed in Nina) | – (Continue) |
| backupList | 7 | Settings → Import & Export → Backups on This iPhone: every weekly backup with date and size; ⋯ → Restore… (only what's missing, Undo) or Show in Files (Mac: Settings, ⌘, → Data → Import & Export… → Backups on This Mac, Show in Finder) | – (Continue) |
| aiPackage | 8 | Create → AI Package: photos of labels, foods and recipes plus notes, Download AI Package for ChatGPT, then its answer file imports foods, usual meals and recipes with a preview and one Undo (Mac: File → AI Package…, drag photos in, drop the answer) | – (Continue) |
| quickAddSmarter | 8 | quick add lands on the right food and amount ("ein Viertel Wein", "ein Krügerl", "1 Pizza", "250 ml milk"); without Ask Nina, a line Nina doesn't know stays in the field (Mac: the search field); a guessed amount says so | – (Continue) |
| adjustMeal | 8 | touch and hold one of Your meals (or a meal's + on Today → Adjust & Log): usual amounts filled in, − / + or type, untick, add a food, Log; Remember these amounts; a planned meal is ticked off instead of logged twice (Mac: right-click, Return logs, Edit Meal… in the meal's + menu) | – (Continue) |
| undoBar | 9 | iPhone and iPad: Undo shows right above the field at the bottom; shaking still undoes (Mac: the message and ⌘Z; sheets end in one row of buttons, Return presses the main one, Esc cancels) | – (Continue) |
| allChecked | 9 | the daily checks sit in the coach card under the summary; the last tick folds them into "All done today" | – (Continue) |
| menubarChecks | 9 | the Mac's menu bar icon is a ring that fills as you eat; its menu ticks off Today's Checks with Undo | – (Continue) |
| checkinFast | 9 | the weekly check-in opens with Nina's verdict; Skip to Next Week decides at once | – (Continue) |
| chartScrub | 9 | touch and slide along the weight or calories chart: that day's numbers at the top (Mac: click and drag) | – (Continue) |
| clipboardImport | 10 | copy an AI's CSV, open Nina: Import CSV shows the preview by itself; Today → ⋯ → Import CSV… any time (Mac: switch to Nina; File → Import CSV…, ⌥⌘I; the switch to stop checking the clipboard is in Import & Export) | – (Continue) |
| thaliaChecks | 10 | Thalia also gets each day's checks (logged, calories in range, protein target, on plan, water target); a linked item in Thalia ticks itself (Mac: Settings, ⌘, → Data → Thalia) | – (Continue) |
| heroBand | 11 | Today's summary is a compact band: tap the ring for the full card, double-tap for the day's nutrients; the field at the bottom is where you log and stays put while scrolling (Mac: the band in a narrow window – click the ring –, the full card in the day column) | – (Continue) |
| usualMeal | 11 | meals are cards: the meal's name opens its menu (Quick Calories, a saved meal, Copy from Yesterday …), ✓ Eaten confirms the planned food, the meal you're about to have offers the usual foods as one-tap chips (Mac: right-click a chip for another amount or Not Today). Was version 9's suggested usual meal | – (Continue) |
| planFood | 11 | plan tomorrow's food: Log Food → the meal above the field at the bottom → Tomorrow, then add a food – planned, not eaten; on Today, tomorrow in the week strip does the same (Mac: ⌘N, or right-click a day in Plan → Plan Food…) | a planned entry is added |
| logTools | 11 | Log Food's barcode and ⚡ icons, the meal menu with the day (Other Day…) and Close After Adding; touch and hold + at the top of Today for Quick Calories, water, a weigh-in and more (Mac: the icons in the search field, Add and Keep Open, the arrow next to + in the toolbar) | – (Continue) |
| searchLog | 11 | the Search tab logs: ⊕ next to a food (the meal of the hour), touch and hold for Log to, a typed meal's top row, recent searches (Mac: Search, ⇧⌘F; a diary result opens its day) | – (Continue) |
| undoLater | 11 | ⋯ → Undo "…" for two minutes after the message is gone, ⋯ → Share Day… as plain text (Mac: ⌘Z; Share Day… in the toolbar, Day → Copy Day as Text, ⌥⌘C) | – (Continue) |
| goalSetup | 11 | the guided goal: Set Your Goal on Today or Goals & Plan → Guided Setup…, four questions, Use These Targets with Undo (Mac: Go → Guided Goal Setup…) | – (Continue) |
| planWeek | 11 | Plan's week at a glance (day types, how full each day's plan is), swipe a day right to plan food (Mac: Plan, ⌘4; right-click a day; + → Plan Tomorrow Like Today) | – (Continue) |
| nutritionFocus | 11 | Progress → Nutrition opens with the average against the goal and its line on the chart; Week, Month, 3 Months, Year at the top (Mac: Nutrition, ⌘5) | – (Continue) |
| nutrientMarkers | 11 | Nutrient markers: the 7-day average of fiber, salt, iron, vitamin D … against EFSA and WHO values, with numbers and sources – a guide, not a diagnosis (Mac: All Markers and Sources) | – (Continue) |
| nutritionPatterns | 11 | Patterns: what repeats over the last 8 weeks (weekends, late snacks, water on training days), with the numbers behind each (Mac: Good and Worth a look); a new one shows on the evening Your day card | – (Continue) |
| yourDay | 11 | the Your day card from 19:00: on plan or not, calories and protein, the week, one tip for tomorrow, More for the details (Mac: in the day column, past days too) | – (Continue) |
| watchPages | 11 | the watch's Today: the same rings as the iPhone and Up next under them (one tap does the next thing); the Digital Crown for Log and Coach; back on Today after a few minutes away (Mac: tap the rings for the day type, double tap). Was version 9's three pages | – (Continue) |
| watchLog | 11 | the watch's Log page: ⊕ adds the usual amount and stays, the microphone, ⚡ and 💧 at the bottom, fixing a dictated line before Add All (Mac: the Crown amount, Siri on the watch without the iPhone) | – (Continue) |
| widgetButtons | 11 | the medium and large Today widgets: ⊕ usual, ✓ planned, + a glass, Undo on the widget; the Water widget and its Lock Screen gauge (Mac: points to the iPhone, the Smart Stack) | – (Continue) |
| moreWidgets | 11 | the new widgets: Coach (tick your checks on it), Nutrient, Week and Quick Log on the Home Screen; Nina's Coach, a nutrient, Log Food and Water on the watch face (Mac: points to the iPhone and the watch) | – (Continue) |
| siri | 11 | Siri and Shortcuts ("Lunch eaten in Nina", "Log Overnight Oats in Nina", "Log weight in Nina", also in German), Settings → Siri & Shortcuts, the controls: Add Water without opening Nina, Scan Barcode (Mac: Settings → Siri; Get My Day, Log a Food, Open Food). Was version 6's step | – (Continue) |
| reminderAnswers | 11 | answer "Lunch logged?" in place: Type It…, Log My Usual; water reminders (Settings → Reminders → Remind me to drink) only when behind (Mac: points to the iPhone; the workout notification) | – (Continue) |
| aiPackageFillDays | 11 | the AI Package's request: what the AI should do (Fill Today, Next 3 Days …) and the days; the answer only adds what's missing, day by day, with one Undo (Mac: File → AI Package…, drop the answer) | – (Continue) |
| meetNina | 11 | Meet Nina: the pear with the bowl of berries greets in Ask Nina, sits beside its evening note and invites on an empty day; Settings → Nina on screen: Full, Compact or Quiet (no figure, no unasked hints) | – (Continue) |
| askNina | 11 | Ask Nina: Nina at the top of Today (✦ with Settings → Nina on screen → Quiet; Mac: the sidebar, ⌘J) asks about the week, protein or the plan, or plans tomorrow; in the chat, what it suggests is a preview, nothing is saved before Confirm | – (Continue) |
| aiSummaries | 11 | Settings → AI → Evening summary with AI: a few sentences from Ask Nina on the Your day card; Ask Nina about this day, Explain with Nina on Patterns | – (Continue) |
| omniLog | 12 | type what you ate in the field at the bottom of Today ("2 eggs and a toast", "gestern Abend Pizza") and Send: words like yesterday or dinner pick the day and meal; what Nina knows is logged at once with Undo; with Ask Nina set up, Nina works out the rest for you to check (Mac: the same field or ⌘N, Return). The field itself (its look, ⊕, 📷, 🎙) is logField's | – (Continue) |
| logField | 13 | the field at the bottom of Today: matches above it (⊕ adds one at its usual amount, Send takes the one marked ↵), the rest goes to Nina; 📷 and 🎙 next to it (Mac: ↑ ↓ pick, Return, Esc) | – (Continue) |
| reviewBeforeAdding | 13 | Nina's suggestion – typed, from a photo or a check-in – shows first: amounts, kcal, ✦ Estimate; change or remove, then Add to the meal; Undo (Mac: Return adds; Settings → AI → Review before adding turns it off) | – (Continue) |
| photoLog | 13 | 📷 in Today's field, Photo of a Meal in Log Food or a meal's ⊕ menu: barcodes and labels need no AI ("No AI needed – here's the data"), a plate goes to Nina for review (Mac: Log Food → Photo of a Meal, or drop a picture) | – (Continue) |
| talkToNina | 13 | 🎙 on Today: say all meals at once, Nina reads them back meal by meal, nothing is added before a yes or Add; needs Ask Nina (Mac: points to the iPhone and iPad, type instead) | – (Continue) |
| eveningCheckIn | 13 | Settings → Check-ins with Nina: at 20:30, if a main meal is still empty, Nina asks once (Talk to Nina, In 30 min, Not today); never in quiet hours or a coach pause (Mac: points to the iPhone and iPad) | – (Continue) |
| startInField | 13 | Settings → Diary → Start with the log field: on Today the keyboard is up at once, also after 10 minutes away (Mac: Settings → General) | – (Continue) |
| leanCoach | 13 | the coach card under the summary: day type and what's next; the arrow opens it in place (all checks, week average, Ask Nina, Body Progress); the meals follow right after | – (Continue) |
| nutritionScore | 13 | the nutrition score 0–100 on the Your day card; tap for its parts and the most room; Progress → Nutrition shows the weeks (Mac: Nutrition, ⌘5; Settings → General → Show nutrition score) | – (Continue) |
| heraScore | 13 | Hera gets the day's nutrition score on this device, nothing from Apple Health; Settings → Hera → Deliver to Hera (Mac: Settings → Data → Hera; Thalia's day files carry more values for Hera) | – (Continue) |
| checkInAlarm | 14 | Settings → Check-ins with Nina → Ring like an alarm: the evening check-in rings also on silent and in a Focus, on the Lock Screen and Apple Watch; Talk to Nina starts it at once; logging the meals cancels it (Mac: points to the iPhone and iPad) | – (Continue) |
| foldMeals | 15 | tap a meal's header or chevron to fold it; a saved meal logged in one go is one row – its chevron shows the foods, a tap edits them (Mac: click the chevron, double-click to edit) | – (Continue) |
| talkInAskNina | 15 | 🎙 next to Ask Nina's field: talk, a pause sends, Nina answers out loud and listens again; yes adds a preview, no changes it; Talk to Nina and the evening check-in open it (Mac: type in Ask Nina, ⌘J) | – (Continue) |
| ninaRemembers | 15 | Ask Nina keeps short notes for later chats – Settings → AI → What Nina Remembers shows and deletes them; she fills in missing vitamins and minerals after you confirm | – (Continue) |
| scoreVariety | 15 | the nutrition score counts Vitamins & minerals (only when enough of the day's foods list them – a missing value is never a zero) and Variety (food groups and different foods); tap the score for each part | – (Continue) |
| everywhere | 1 | sync, watch, widgets, Health | – (Continue) |
| finish | 1 | where to replay | – (Done) |

The chapters add four steps of their own, outside the catalog (never in "What's new"):
**coachIntro** and **everywhereIntro** open The Coach and Everywhere when they run on their own;
**basicsDone** and **coachDone** end Basics and The Coach and offer the next chapter. Everywhere
ends with finish.

People who finished version 14 (Build 85) get "What's new" with the four version 15 steps of round
11, in the order of the table (foldMeals, talkInAskNina, ninaRemembers, scoreVariety), all
read-only (Continue). In the chapters, foldMeals follows usualMeal, talkInAskNina follows
talkToNina and ninaRemembers follows aiSummaries in Everywhere; scoreVariety follows
nutritionScore in The Coach.

People who finished version 13 (1.9.0) get "What's new" with the one version 14 step: checkInAlarm
(read-only, Continue) – the evening check-in can ring like an alarm (AlarmKit, iPhone and iPad). It
is the last new step in the catalog, so "What's new" shows it after the version 13 steps; in
Everywhere it follows eveningCheckIn.

People who finished version 12 (1.8.0) get "What's new" with the nine version 13 steps of round 10
and checkInAlarm, in the order of the table (logField … heraScore, checkInAlarm), all read-only (Continue): on iPhone and iPad the
practice page has Today's log field with 📷 and 🎙, as Today has it (nothing is sent from there), but
no check-in or score. In the chapters, leanCoach opens The Coach and nutritionScore follows yourDay;
logField, startInField, reviewBeforeAdding, photoLog, talkToNina and eveningCheckIn
follow omniLog in Everywhere, and heraScore follows thaliaChecks. The texts of daytype, checks,
allChecked, weigh-in and measure name the coach card under the summary now; heroBand, omniLog and
undoBar name the field at the bottom (Undo shows right above it on iPhone and iPad).

People who finished version 11 (1.7.0) get "What's new" with the one version 12 step of round 9:
omniLog (read-only, Continue). The texts of quick, protein, heroBand, usualMeal and askNina
changed with it (Log Food's field at the bottom, the P x/y g pill, the bar where you log, chips on
the next meal only, previews in the chat), and so did the iPhone texts of recentsPerMeal, planFood
and quickAddSmarter (the meal sits above the field at the bottom now; the Mac texts stay).

People who finished version 10 (1.6.0) get "What's new" with the 22 version 11 steps of rounds 7
and 8, in the order of the table (heroBand … aiSummaries), then omniLog, the version 13 steps and checkInAlarm. planFood is hands-on (on the
practice page, Log Food's meal menu picks Tomorrow – the practice page itself stays on today); the
others are read-only (Continue). usualMeal, watchPages and siri are older steps shown again with
new texts. Folded into these steps instead of steps of their own: the meal menu (usualMeal), the
+ menu and Close After Adding (logTools), the bar's next thing (heroBand), the watch's double tap
and Siri (watchPages, watchLog), the large and Water widgets (widgetButtons), saved meals by voice
(siri), the workout notification (reminderAnswers' Mac text; healthBody already points to Today's
card). Spotlight, the Home Screen quick actions and Handoff have no step: Settings → Siri &
Shortcuts explains them.

People who finished version 9 (1.5.0) get "What's new" with the two version 10 steps:
clipboardImport and thaliaChecks – both read-only (Continue). People who finished version 8 (1.4.0)
also get the version 9 steps of the redesign: undoBar, allChecked, menubarChecks, checkinFast and
chartScrub – all read-only (Continue; usualMeal and watchPages moved to version 11). People who
finished version 7 (build 28 on TestFlight) also get the three version 8 steps aiPackage,
quickAddSmarter and adjustMeal (read-only, Continue). People who finished version 6 (build 22)
also get the three version 7 steps: dragdrop, backgroundWeighIns and backupList – all read-only (Continue). People who finished
version 5 or version 4 also get the nine version 6
steps, in tour order: recentsPerMeal, planDayTypes, watchHealth, thalia (shown again with the
morning weight and the one switch), backup, autobackup, coachWidget and menubar (siri moved to
version 11). People who
finished version 3 also get the four version 4 steps (photos, watchCoach, healthBody, history);
people who finished version 2 also get the eight coach steps (daytype … checkin). Every version 6
step is read-only (Continue): the practice page has no backup, Siri, widget, watch or menu bar.

## Coach parts without their own step

These are easy to find from the steps above, so the tour only points the way. They are explained
in [BODY.md](BODY.md):

- **The check-in** (from the checkin step): four steps – your week with the pace as a bar against
  your phase's range, the waist typed right in the check-in, how it went with optional ratings,
  and next week. **Copy for My AI** on the last step puts your plan and the last 4 weeks on the
  clipboard for your AI.
- **The measure pages** (from the measure step): one site per page with **Next** and **Skip**, −/+
  by 0.1 cm, **Same as Last Time**; a site's own page on Progress → Body has **Measure Waist** (or
  that site) for just that site, and the link `nina://measure?mode=waist` (any site) does the same.
- **Phases**: the pace range is one slider with two handles; a gain phase can have an optional
  body-fat ceiling that asks for a review; after a gain of more than 12 weeks with a fat-loss phase
  next, the review offers a 1–2 week maintenance bridge first.
- **Reminders**: the morning notification takes the weight (Weight…) and, on a day the weekly
  waist is due, the waist too (Waist…). "Turn on coach reminders?" is asked once per device when a
  plan is first set up.
- **Photos** (from the photos step): the timer, Skip, picking from the library, Compare's Side by
  Side, Fade and Slider, the full-screen viewer and Recently Deleted.
- **Watch, Health and history** (from their steps): the version 4 steps are read-only, because the
  practice page has no watch, no Health data and no file to import. [BODY.md](BODY.md),
  [HEALTH.md](HEALTH.md) and [IMPORT.md](IMPORT.md) have the details.
- **Set your goal**: new people see a small card on Today until their goal is set (Not Now = a
  week, Don't Show Again = for good on that device). Its button opens the guided setup (the
  goalSetup step), and after a tour that ends while the card would still show, Nina offers the
  guided setup once per device ([BODY.md](BODY.md)).
- **Siri, controls and the widgets** (from the siri, coachWidget and widgetButtons steps): every
  phrase, the controls, the widgets' buttons, Spotlight, the quick actions, answering
  notifications and Handoff are in [SIRI.md](SIRI.md).

To teach a new feature: add a step with `since: <version + 1>`, bump `NinaTour.version`, and put the
step into one chapter (`NinaTour+Chapters.swift`); people who took the tour get only the new steps.
`swift test` checks the catalog (`NinaTourTests.swift`, the Tour suite in `DiaryTests.swift`) and
the chapters (`NinaTourChapterTests.swift`: every step in exactly one chapter, Basics in nine steps,
What's new unchanged, at most two sentences per iPhone text). The app runs a chapter in
`App/Sources/Tour/TourChapters.swift`: the kit's coach card for each step, Nina's chapter card on
Basics' welcome step and at a chapter's end. The practice page builds its snapshot in
`App/Sources/Tour/TourView.swift` (`PracticePage.snapshot`); the practice data is
`DemoData.seedPractice` in `Shared/Store/DemoData.swift`.
