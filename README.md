<p align="center"><img src="design/icon-1024.png" width="160" alt="Nina app icon"></p>

# Nina – Your Nutrition Buddy

A nutrition diary for iPhone, iPad, Mac and Apple Watch that keeps the familiar flow of apps like
Yazio – a day, its meals, the calories and macros left – and removes the friction that makes people
stop logging: about 1,000 everyday foods built in (English and German, Austrian words included),
type a whole meal like a message, plan meals and just confirm them, and organise everything the way
you think.

With a plan, Nina also works as your **nutrition coach who measures you**: phases with dates and a
pace, calories that follow the kind of day (gym, tennis, rest), a morning weigh-in and the tape
once a week, body fat every few weeks, and a two-minute check-in every week that proposes a small
calorie change only when your numbers call for it. Nothing changes without your tap. Training
itself stays in your training app.

## What's new in 1.9.0

- **A lean Today** – the summary, one small coach card (your day type and what's next; the arrow
  opens all your checks, the week average, Ask Nina and Body Progress in place), then your meals.
- **Type right on Today** – the field at the bottom of Today takes "banana", "2 eggs and toast" or
  "yesterday pizza": matches show above it (⊕ adds one, Send takes the one marked ↵), anything Nina
  doesn't know goes to her. Settings → Diary → Start with the log field puts the keyboard up as
  soon as Today opens.
- **Check before it's added** – what Nina works out (typed, from a photo, in a check-in) shows first
  as an editable list: amounts, units, kcal and macros, the meal; nothing is added before you tap
  Add, and one Undo takes it back. Settings → AI → Review before adding.
- **Photograph your meal** – 📷 in Today's field, Photo of a Meal in Log Food or a meal's ⊕ menu.
  A barcode or a nutrition label is read on the device – "No AI needed – here's the data" (with the
  Nutri-Score from Open Food Facts as information); a plate goes to Nina, who suggests the foods and
  amounts for you to check ([docs/AI.md](docs/AI.md#meal-photos)).
- **Talk to Nina** – 🎙 on Today (iPhone and iPad): say all your meals at once, Nina reads them back
  meal by meal and adds them only after your yes or a tap. Settings → Check-ins with Nina: an
  evening check-in at 20:30 when a main meal is still empty, in the device voice or an ElevenLabs
  voice with your own key ([docs/CALL.md](docs/CALL.md)).
- **Nutrition score** – 0 to 100 for each day on the Your day card, from how the day fits your plan
  and what the food brought (fiber, fats, salt, vegetables, whole grains …); tap it for every part
  and where the most room is, Progress → Nutrition (Mac: Nutrition, ⌘5) shows your weeks. Settings → Show nutrition
  score ([docs/NUTRITION.md](docs/NUTRITION.md)).
- **Hera and Thalia** – Hera gets each day's score on this device (Settings → Hera); Thalia gets the
  score and more day values (fiber, caffeine, meal times, targets) – nothing from Apple Health
  ([docs/HERA.md](docs/HERA.md), [docs/THALIA.md](docs/THALIA.md)).
- **Testing notes** (TestFlight builds only) – a floating note button on iPhone and iPad (Mac: Help →
  Add Testing Note…, ⌃⌘N): write what you notice, with a picture of the screen and your own
  screenshots or videos, then send them all to Claude at once – as a zip, as text and pictures, or
  straight into the chat through a private GitHub repository ([docs/TESTING.md](docs/TESTING.md)).

**Ask Nina asks for your OK once more on each device**, because meal photos and check-ins now go to
it too. The tour's "What's new" shows it all in nine steps ([docs/TOUR.md](docs/TOUR.md)). On
iPhone and iPad, 1.9.0 needs iOS/iPadOS 26.1 or later (the field at the bottom of Today needs it).

## What's new in 1.8.0

- **Tell Nina what you ate** – the bar at the bottom says where your food goes: "Yesterday's
  Breakfast – what did you eat?" while Today shows yesterday, the meal of the hour on today and on
  the other tabs. One tap opens Log Food with the field at the bottom, right above the keyboard.
  Type a food, a whole meal ("2 eggs and a toast") or the day and meal with it ("gestern Abend
  Pizza") and tap Send: what Nina knows is logged at once, with Undo. The bar no longer folds into
  the tab bar while you scroll.
- **Nina adds what it doesn't know** – with Ask Nina set up (your own Anthropic key, Settings → AI),
  what you type that isn't in your foods or the built-in foods goes to Ask Nina in one request:
  it uses the foods it finds in your library, adds new ones with estimated values (marked
  "✦ Estimate" until you edit them) and says what it added – one Undo takes it all back, also
  from Today's ⋯. Settings → AI → "Let Nina add foods it can't find" turns it off. Without AI,
  Log Food works as before: Create, Scan or Quick Calories.
  **Ask Nina asks for your OK once more on each device**, because it now also gets what you type
  in Log Food when a food isn't found ([docs/AI.md](docs/AI.md)).
- **Calmer meals** – "P 12/35 g" shows on meals that have food: the protein eaten there against the
  minimum your plan asks for at each meal, with a ✓ once it is reached – tap it for what the numbers
  mean. An empty meal is one line; only the meal you're about to have shows your usual foods as
  chips; an empty past day offers one Copy row ("Copy Monday · 1,840 kcal").
- **Your meals tiles** – each card keeps its name on two lines and its kcal on one, at every text
  size; one saved meal, or large text, shows as a plain row.
- **Back to today** – after 10 minutes away (or on a new day) Today shows today again; a reminder or
  a link still opens its own day.

The tour's "What's new" shows it in one step, "Tell Nina what you ate" ([docs/TOUR.md](docs/TOUR.md)).

## What's new in 1.7.0

- **Plan tomorrow by logging on it** – tap tomorrow in the week strip, or pick Tomorrow in Log
  Food's meal menu, and log as usual: the food is planned, not eaten. Apple Health gets it only on
  its day, once you mark it eaten.
- **A calmer Today** – the summary is one compact band (tap the ring for the full card, double-tap
  for the day's nutrients). Each meal is a card: its name opens everything for that meal, ✓ Eaten
  confirms its planned food, and an empty meal offers your usual foods as one-tap chips. The bar at
  the bottom shows the next thing to do, with one ⊕. ⋯ → Undo "…" works for two minutes after the
  message is gone, and Share Day… sends the day as text. A workout from Apple Health asks in its own
  card.
- **Faster logging** – Log Food has the barcode and Quick Calories next to the meal, picks the day
  (Yesterday, Today, Tomorrow, Other Day…) and can close after each add. Touch and hold + at the
  top of Today for Quick Calories, water, a weigh-in, measurements and the check-in. The Search tab
  logs a food with ⊕ and remembers your last searches.
- **Your goal in four steps** – Set Your Goal on Today (or Goals & Plan → Guided Setup…): you, your
  activity, your goal, then your targets. Use These Targets saves them, with Undo.
- **Plan's week at a glance** – each day's type and how full its plan is; swipe a day to plan food
  there, or + → Plan Tomorrow Like Today.
- **Nutrition** – opens with your average against your goal, with Week, Month, 3 Months and Year at
  the top. **Nutrient markers**: your 7-day average of fiber, salt, iron, vitamin D and more against
  EFSA and WHO reference values for healthy adults – a guide from your food log, not a diagnosis
  ("Not enough data" with fewer than 4 logged days, or when foods with values make up less than
  60 % of your calories). **Patterns**: what repeats over the last 8 weeks, once 14 days count.
  When a new one shows up, the evening Your day card tells you – tap it for the numbers, ✕ puts it
  away.
- **Your day** – from 19:00 (or 30 minutes after your last meal time), a card on Today sums up the
  day: on plan or not, calories and protein, what the week means for your plan, one tip for
  tomorrow.
- **Apple Watch** – Today shows the same rings as your iPhone, with Up next under them: one tap (or
  a double tap of finger and thumb) does the next thing. The Log page puts foods first with a
  one-tap ⊕, dictation you can correct line by line, Quick Calories and water. Siri works on the
  watch without your iPhone.
- **Widgets and controls with buttons** – the medium and large Today widgets log your usual,
  confirm planned food and add a glass without opening Nina, with Undo on the widget. A new Water
  widget; Add Water in Control Center adds the glass without opening Nina; new controls Scan
  Barcode and Quick Calories. The Smart Stack brings Today up at meal times and Coach at the
  weigh-in.
- **Siri, reminders, Spotlight** – "Lunch eaten in Nina", "Log Overnight Oats in Nina"; Settings →
  Siri & Shortcuts lists every phrase. Answer "Lunch logged?" right in the notification (Type It…,
  Log My Usual). Water reminders come only when you're behind; a workout notification offers the
  day type. Your foods in Spotlight, quick actions on Nina's icon, Handoff between iPhone, iPad and
  Mac: [docs/SIRI.md](docs/SIRI.md).
- **The AI Package fills your days** – tell the AI what to do ("Plan the next 3 days", Fill Today)
  and pick the days; its answer only adds what's missing, day by day, with one Undo.
- **Ask Nina** – an AI chat inside Nina, on your own Anthropic API key (Settings → AI). It reads
  your diary, plan and progress while it answers, runs the numbers, and can create foods and meals
  and log them on the right days – always as a preview you confirm, with one Undo. With "Evening
  summary with AI" on, the Your day card has a few sentences from Ask Nina on your plan and your
  health. iPhone and iPad: Nina's face at the top of Today (✦ when Nina on screen is Quiet); Mac:
  Ask Nina in the sidebar (⌘J). Setup and privacy: [docs/AI.md](docs/AI.md).
- **Nina, your nutrition buddy** – the green pear with the bowl of berries is the new app icon and
  shows up in a few calm places: as the Ask Nina button on Today, in the chat (she thinks while an
  answer is on its way and nods once after a confirmed save), in Today's cards when she isn't
  already the button, on the tour's first page and in Settings → About. Settings → **Nina on
  screen** sets how much: Full (larger), Compact (small, the default) or Quiet (no figure and no
  hints you didn't ask for). It is one setting for all your devices. The watch and the widgets
  don't show her: [docs/AI.md](docs/AI.md#nina-on-screen).
- **Looks and speed** – food tiles in the food's own colour, badges that grow with the text size,
  one gold star for favourites, page tabs on iPhone, empty screens that suggest the next step.
  Saving, syncing and opening do less work while you look; over more than six months the weight
  chart shows weekly values.

The tour's "What's new" shows all of it in 22 steps ([docs/TOUR.md](docs/TOUR.md)).

## Highlights

- **Coach & Body** – a plan with dated phases (gain, maintain, lose) and a pace range, up to four
  day types with their own targets (calorie cycling), daily checks such as a supplement, protein
  per meal and a long-term goal. Today shows the day-type chip, what's due (weigh in, waist,
  creatine …) at the foot of the summary card and at most one coach card. The weekly check-in looks at your 7-day
  average weight, its pace and how well you followed the plan, and offers "Apply from tomorrow"
  with Undo. Phase starts and the review weight ask before anything switches. How to measure and
  how the check-in decides: [docs/BODY.md](docs/BODY.md).
- **Progress** – **Body**: the 7-day average weight against your plan's corridor, the pace, tape
  tiles with a chart per site, body fat per method with lean and fat mass, the body goal, your
  phases on a timeline, check-ins and all weigh-ins and measurements. **Nutrition**: your average
  against your goal first, consistency streaks, macros, fiber/sugar/salt limits, nutrient markers
  against reference values, top foods, eating rhythm, patterns over 8 weeks and your *measured*
  maintenance calories.
- **Progress photos** – front, side and back, with your last photo shown faintly over the camera so
  you stand the same way, and Compare: two days side by side, faded or with a slider, next to your
  weight and waist. Kept only in Nina's private iCloud, with an optional Face ID lock.
- **Coach on Apple Watch** – three pages you scroll with the Digital Crown: Today (the rings –
  calories, protein and water or your next priority – what's left, and Up next: one tap or a
  double tap does the next thing), Log, and Coach (your checks as tiles with how many are done,
  weigh-in and waist with the Crown, your pace); each write with Undo – with your iPhone's numbers,
  Apple Health weigh-ins and workouts included. Back after a few minutes, the watch opens on Today;
  nina:// links open the watch too.
- **Body data from Apple Health** – body fat, lean mass and waist from your scale as series of their
  own, your height as a hint, and "Make it a tennis day?" after a matching workout. Read live, never
  stored: [docs/HEALTH.md](docs/HEALTH.md).
- **Bring your history** – old weigh-ins, tape logs and DEXA, InBody or 3D-scan reports come in
  through your AI; Nina adds only what's new, one Undo takes it back, and the export gives it all
  back as CSV.
- **Thalia** – on each iPhone, iPad and Mac, Nina hands Thalia (Binisoft's planner) the day's
  calories, protein, carbs, fat, water and morning weight, and (Thalia 1.12) the day's checks it
  met – logged, calories in range, protein target, on plan, water target – never anything from Apple Health;
  Settings → Thalia → An Thalia liefern (one switch for all your devices):
  [docs/THALIA.md](docs/THALIA.md).
- **Siri, Shortcuts, widgets and controls** – Siri and Shortcuts in English and German ("Log weight
  in Nina", "Lunch eaten in Nina", "Heute ist ein Tennistag in Nina"), also on the watch;
  Control Center / Lock Screen / Action button controls (Log Food, Weigh In, Add Water, Scan
  Barcode, Quick Calories); Today widgets with buttons, a Water widget and a Coach widget – see
  [docs/SIRI.md](docs/SIRI.md).

- **Explained where it matters** – a small ⓘ next to numbers, cards and settings says in one or two
  sentences what it means and what to do (Today, Body, the check-in, My Plan, import and backup).
- **Today** – a compact band with what's left (swipe it for other days; tap the ring for the full
  card), your priority nutrients, each meal as a card with its menu, and the bar at the bottom that
  names the day and meal you log to, with water in one tap.
  Planned food starts with a dashed circle; tap it when you've eaten it, or ✓ Eaten for the meal.
- **Log in seconds** – search ~1,000 foods (USDA data, names in English and German, "Paradeiser",
  "Topfen", "Erdäpfel" welcome) or type `2 eggs, 1 toast and 200 ml milk`, `10 dag Extrawurst`,
  `ein Achtel Rotwein`, `1/4 Wein`, `ein Krügerl` – Nina understands amounts and units and logs
  everything at once; a line it doesn't know stays in the field to look up or create, never
  dropped – or, with Ask Nina set up, Nina adds it with estimated values and tells you what it
  added. The meal is picked for you (a late breakfast still goes to breakfast). Recents sorted for
  the meal you're logging ("Mostly at breakfast" first) that stay put while you add several,
  favourites, saved meals, quick calories, barcode scan (Open Food Facts).
- **Gestures everywhere** – swipe right to log again or confirm, left to delete (with Undo), drag
  entries between meals or onto a day of the week strip to move them there (on the Mac ⌥ copies),
  or into another app as a line like "Banana · 105 kcal"; drop a picture on a photo pose to add a
  progress photo; select many and move, copy or save them as a meal; ⌘Z and shake to undo.
- **Foods, your way** – group by category, brand, tag or letter; sort by most logged, recent,
  calories or protein per calorie; filter by category, "high protein", "high fiber", "light",
  "low sugar" and your own tags. Customise any built-in food with your label's values (Reset to
  Built-in Values takes it back).
- **Plan** – routines ("usual breakfast, Mon–Fri 07:30") plan themselves; "plan tomorrow like today";
  the notification asks "Lunch planned – eaten?" with ✓ right in the banner.
- **Your usual meal, one tap** – the meal you're about to have on Today offers what you usually
  have there as chips; a tap logs one, holding it gives Adjust & Log (or another amount) and Not Today.
- **Meals & recipes** – each saved meal is a card with a Log button; meals log their foods in one tap; recipes compute per serving and per 100 g
  from the cooked weight. **Adjust & Log…** (hold a meal under "Your meals", its row in Meals &
  Recipes, or a meal's + menu on Today) shows the meal's foods with their usual amounts: − and + in
  steps that fit the unit, tap the number to type one, untick a food for today, add one, live totals,
  then Log – optionally remembering the new amounts in the meal, with one Undo for both. **Edit
  Meal…** in the + menu (or an entry's touch-and-hold menu) changes a meal already logged the same
  way. A meal a routine already planned is eaten as planned instead of logged twice – also when you
  type, say or dictate it – and the meals you log most lead "Your meals".
- **Goals & Plan** – the standard calculator (Mifflin–St Jeor) with every step explained with your
  numbers, a pace from 0.05 to 1 kg a week, which nutrients matter most to you, and **My Plan**:
  phases, day types, daily checks, measuring, adjustments, protein per meal, long-term goal, notes,
  pause. Every number can be typed (or nudged with − and +); Save, Done or simply leaving the page
  writes only what you changed, with Undo. On the Mac it is a tab of the Settings window.
- **AI Package** – no typing: photos of labels, foods, recipes and your usual meals plus a few notes
  (Create → AI Package; on the Mac File → AI Package… or drag photos in) → one zip for ChatGPT or any
  AI, with what Nina already knows and exact instructions → its one CSV answer imports foods, saved
  meals and recipes at once (preview, one Undo). The photos stay on the device.
- **Copy, open, import** – copy the CSV your AI wrote and open Nina: Import CSV shows its preview
  by itself (only for text that is clearly one of Nina's files; off in Import & Export). Any time:
  Today → ⋯ → Import CSV…, on the Mac File → Import CSV… ⌥⌘I.
- **Import from anywhere** – one setup prompt for your AI that writes your goals, the whole coach
  plan, your foods, your meals and your weight history in one go, plus five CSV formats (goals &
  settings, foods, diary, meals & recipes, weight & body history) with their own prompts. Paste,
  pick a file or drop it on the window; preview first, with a switch per body value; importing
  again updates instead of duplicating and changes only what the file changed, and Undo puts
  everything back. The exports hold every value Nina stores, so export → edit → import is safe.
  "Copy for My AI" hands your last four weeks to your AI and asks for an answer you can import.
  Formats and prompts: [docs/IMPORT.md](docs/IMPORT.md).
- **Back Up Everything** – iCloud sync keeps your devices the same, but it isn't a backup: a
  deletion reaches every device. Settings → Import & Export → **Back Up Everything** saves one
  folder with all of it – diary, foods, meals & recipes, water, weigh-ins, measurements, day types,
  checks and check-ins, routines, goals & plan, progress photos and Recently Deleted – to Files,
  iCloud Drive or your Mac (no Apple Health data). **Restore from Backup** adds back only what is
  missing, with one Undo. The CSV exports cover goals & plan, foods, diary, meals & recipes and
  weight & body, not photos, water, check-ins, day types or routines.
- **Automatic weekly backup** (on by default on iPhone): Settings → Import & Export keeps the last 4
  full backups in Files → On My iPhone → Nina, or in a folder you choose such as iCloud Drive.
- **Apple ecosystem** – iCloud sync between all devices, Apple Health (meals, water and weight
  written; weight and activity read live, never stored), Apple Watch app with Digital Crown amounts
  and dictation, complications and widgets with the day type and your priorities, coach reminders
  (weigh in right in the notification), Siri and Shortcuts ("Log food in Nina", see above), Mac
  menus and shortcuts, Liquid Glass, light and dark mode. Energy is always in kcal.
- **On the Mac** – the same pages as on iPhone in the sidebar (Today, Foods, Meals & Recipes, Plan,
  Nutrition, Body), every action in the menus with a shortcut, and Nina in the menu bar: calories
  left, protein and water today, a glass of water, Log Food… and Weigh In… without switching apps.
  [Mac menus and shortcuts](#on-the-mac).

## On the Mac

The sidebar has the iPhone's pages: **Today** (the diary, ⌘1), **Foods** (⌘2), **Meals & Recipes**
(⌘3), **Plan** (⌘4), **Nutrition** (⌘5, on iPhone Progress → Nutrition), **Body** (⌘6, on iPhone
Progress → Body), Search and Recently Deleted. Nina opens on the page you used last.

- **File**: Log Food… ⌘N, Quick Calories… ⌥⌘N, Create… ⇧⌘N, New Food…, New Meal…, New Recipe…,
  Add a Glass of Water ⌃⌘W, Log Weight…, Log Measurements… ⇧⌘M, Log Body Fat…, Add Progress
  Photos…, Weekly Check-in…, Import & Export… ⇧⌘I, Import CSV… ⌥⌘I, Back Up Nina… ⇧⌘B.
- **Day** (while Today shows): Previous Day ⌘[, Next Day ⌘], Go to Today ⌘T, Nutrients of the Day
  ⌘I, Copy Day as Text ⌥⌘C, Day Type (your plan's first four day types ⌃⌘1–⌃⌘4, Back to Schedule).
- **Go**: Today to Body ⌘1–⌘6, Search Everything ⇧⌘F, Goals & Plan… ⇧⌘G, My Plan…, Guided Goal
  Setup….
- **Window → Nina** ⌘0 brings the main window back, also after closing it. **Help → Nina Tour**.
- Commands that open a sheet are off while one is open, so a shortcut never replaces a half-filled
  editor. While the tour is open, they act on its practice day.
- **Settings** (⌘,) has a tab for each topic: General (food names, day start, water glass,
  appearance, menu bar, help), Goals, My Plan, Meals, Reminders, Siri (every phrase and what Siri
  shows), Data (iCloud & data, Import &
  Export, Recently Deleted, Hidden Foods, Thalia, App Log – each opens as a sheet) and About
  (version, food data and licences). It opens on the tab you used last.
- **Menu bar**: the fork-and-knife icon with the calories left today next to it. Its menu shows
  calories left (or over), protein and water against your targets, and has **Add a Glass of
  Water**, **Log Food…**, **Weigh In…**, **Open Nina** and **Settings…**. Log Food and Weigh In
  bring Nina's window forward with the sheet; a sheet that is already open stays. Settings (⌘,) →
  General → Menu Bar turns it off, or just the number next to the icon (this Mac only).
- **Photo lock**: with Lock Photos on, a quick look at another app doesn't ask again – the photos
  lock after five minutes away from Nina, and at once when the screen locks or the Mac sleeps.
- Apple Health isn't on the Mac, so weight and activity from Health show on your iPhone; nothing
  from Health goes into Nina's iCloud.

## Project layout

Nina follows the Binisoft handbook, Binisoft's internal app conventions (version in
`.binisoft-handbook`). Architecture: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

| Path | What |
|---|---|
| `Packages/NinaCore` | All logic without Apple UI frameworks: nutrients, the food catalog, search, quick-add parser, goals, insights, plans, CSV formats, Open Food Facts parsing, tour catalog, and the coach (plan, weight signal, body measurements and composition, schedule, adherence, check-in, Today board, reminders) – tested on Linux |
| `Packages/NinaCore/Sources/NinaCore/Resources/foods.json` | The built-in food catalog (built by `scripts/build_food_db.py`, see [data/README.md](data/README.md)) |
| `Shared` | SwiftData models, the store every change goes through, food library, formatting – compiled into the app, the Mac app and the watch app |
| `App/Sources` | iOS + macOS SwiftUI app |
| `Watch/Sources` | watchOS app |
| `Widgets/Sources` | Home/Lock Screen widgets and watch complications (one source, two targets) |
| `Config/` | Every identifier (`Base.xcconfig`), CI settings (`ci.env`), Info.plists and entitlements |
| `cloudkit/schema.ckdb` | CloudKit schema of `iCloud.at.binisoft.nina` (generated by `tools/cloudkit-schema.py`) |
| `Vendor/BinisoftKit`, `scripts/ci`, handbook workflows | Synced from the handbook – never edited here |
| `design/` | Icon sources and renderer |
| `project.yml` | XcodeGen spec (the `.xcodeproj` is generated) |

## Build

```bash
make check   # without a Mac: Core tests + syntax check
make open    # on a Mac: generates Nina.xcodeproj and opens it
```

Requires Xcode 26+. Accounts, secrets, CloudKit and TestFlight: [docs/SETUP.md](docs/SETUP.md).

## Status, privacy, licence

- **Status**: in development; builds go to TestFlight (iPhone, iPad, Mac, Apple Watch).
- **Privacy**: no servers, no accounts, no analytics. The diary syncs only through the user's own
  private iCloud; Apple Health values are read live on each device and never stored in Nina's iCloud
  data; barcode lookups send only the barcode number to Open Food Facts ([docs/HEALTH.md](docs/HEALTH.md)).
- **Licence**: © Binisoft LLC, all rights reserved – the source is public to read, not to reuse
  ([LICENSE](LICENSE)). Food data: USDA (public domain) and Open Food Facts (ODbL) –
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Feedback**: bug reports and ideas as GitHub issues are welcome; pull requests aren't accepted at
  the moment. Security problems: [SECURITY.md](SECURITY.md).

## Design (1.5.0 "Calm precision")

One summary card on Today (day type, phase, ring, macros, checks), the log sheet always showing the
meal and day you log to, a Portion page that shows what a food does to your day, Progress with a
phase timeline and a pace gauge, the weekly check-in with its verdict first and Skip to Next Week,
Settings with icon tiles, Import & Export as a hub, the tour in chapters (Basics in nine steps), the
watch in three pages, restyled widgets and a ring in the Mac menu bar. Tokens and components live in
`Shared/UI/NinaTheme.swift`, `Shared/UI/NinaGauges.swift` and `App/Sources/Components/`; the
`-DemoScreen gallery` page shows all of them (design/README.md).

Since then (round 7): Today's summary as a compact band with the full card a tap away, meals as
cards, food tiles in the food's own colour (a banana on yellow, an avocado on green), badges that
grow with the text size, one deep-gold star for favourites everywhere, capsule page tabs on iPhone
(Foods | Meals & Recipes, Body | Nutrition) with the segmented control on a wide iPad and the Mac,
empty screens with three food tiles, one sentence and the next step, solid sheets behind number
entry, Nutrition's average first with its line across the chart, the check-in's pace as a gauge
needle, and the same rings on iPhone, watch and widgets. A test in NinaCore keeps raw colours and
caption fonts out of the app's views (`DesignLintTests`).

**Unison Buddy (1.7.0)** – colours: Nina takes the suite's colours for Nina from the Unison Buddy
design system. The green is an emerald: `#126B4D` in light, `#3DBE8C` in dark (it stays readable as
text on the dark cards), with the mint `#8DDDC0` for green text on tinted pills in dark and for the
watch's titles. Buttons with white labels sit on `#126B4D` (light) and the brand green `#16835F`
(dark); the Save and Done buttons at the top of sheets are green text, like Cancel. On iPhone and
iPad, screens are Unison's warm paper white and navy, and cards and list rows white and `#1B2438`,
so Nina's cards match the lists and forms around them (the Mac keeps the system's window colours).
Widgets, the watch's pages and celebrations use the icon's emerald (`#0B6250` → `#07463A`), the
calorie ring runs from a leaf green to the emerald (in dark from the buddy's pear green), and fiber
moved a little towards cyan so it doesn't look like the green. The watch keeps its black screen.
Every coloured text (green, the states, the nutrients) reaches 4.5 : 1 on cards and screens and on
its own tinted pill, in both appearances (the gallery prints each value).

**Round 9 (1.8.0, "Tell Nina what you ate")** – the bar above the tab bar is one calm capsule that
names the day and meal ("Yesterday's Breakfast – what did you eat?") with 💧; it never folds into
the tab bar and changes only for a toast, while Nina works, or for Nina's "Show" line. Log Food's
field sits at the bottom on iPhone and iPad (the Mac and the pick-a-food sheets keep it at the top)
with the day and meal right above it and a strip of the strong matches – a loose hit never counts as
a suggestion. On a meal, the protein pill reads "P 12/35 g" (eaten against the plan's minimum; a
dashed outline when planned food would reach it) and shows only on meals with food; empty meals are
one row, and the 4 pt meter under the meal names is gone. The Your meals tiles grow with their
content, so the text always stays inside the card. The field's placeholder ("Food, a meal, or tell
Nina") has a grey of its own you can read: `#6E6E73` in light, `#9A9AA3` in dark (about 5 : 1).
