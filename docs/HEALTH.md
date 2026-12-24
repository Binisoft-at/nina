# Nina – Apple Health, data and privacy

## What goes where

| Data | Where it lives | Who can read it |
|---|---|---|
| Diary, own foods, meals, recipes, routines, water, weigh-ins typed in Nina, goals | SwiftData on each device, synced through the user's **private** iCloud database (`iCloud.at.binisoft.nina`) | Only the user's Apple Account |
| Coach plan (phases, day types, daily checks, measuring routine, long-term goal, notes) | In the profile, synced the same way | Only the user's Apple Account |
| Body measurements typed in Nina (tape, body fat), day types picked by hand, check ticks, saved check-ins, phase decisions | SwiftData (`BodyMeasurement`, `DayMark`), synced the same way | Only the user's Apple Account |
| Progress photos (front, side, back) – Nina's own data, not Health data | SwiftData (`ProgressPhoto`), the photo and its thumbnail as files in Nina's private iCloud database; not in iCloud Photos, not on the watch | Only the user's Apple Account |
| Built-in food catalog | In the app bundle | Everyone (public data) |
| Today's numbers for widgets and complications | `group.at.binisoft.shared/Nina/today.json` on each device, kept out of device backups (its budget can hold today's active energy from Health) | Nina's widgets on that device |
| The coach widget's summary (day type, daily checks, 7-day average and rate – which can count Health weigh-ins –, next measurement) | `group.at.binisoft.shared/Nina/coach.json` on that iPhone, never synced and kept out of device backups; the weight is hidden on the locked Lock Screen | Nina's coach widget on that iPhone |
| Today's numbers handed from the iPhone to its Apple Watch, so the watch face follows what is logged on the iPhone or Mac (activity bonus included), plus what only the iPhone knows from Apple Health: this morning's weigh-in from Health, the 7-day average, rate and status words worked out with Health weigh-ins, and today's active energy | Sent device to device (WatchConnectivity, never iCloud). The numbers go into the watch's `today.json`; the rest goes into a device-only file on the watch (Application Support → Nina → Device only), kept out of backups, never its synced store | Nina on that watch |
| Widget and control taps waiting for Nina (`actions/`) and the last change made outside the app, for its Undo (`last-action.json`: what was added, e.g. "+250 ml water") – no Health values | `group.at.binisoft.shared/Nina/` on that iPhone or iPad, never synced | Nina and its widgets on that device |
| The body weight for the first screen after a launch (worked out at the last refresh, so it may come from Health weigh-ins) | A device-only file on that device (Application Support → Nina → Device only), kept out of device backups | Nina on that device |
| Today's active energy for the widget budget (when "Add to my budget" is on) | A device-only file on that iPhone (Application Support → Nina → Device only), with its day, kept out of device backups | Nina on that device |
| The day values for Thalia (calories, protein, carbs, fat, water and the morning weight of the last 62 days, the daily checks, the nutrition score; for Hera also fiber, sugar, saturated fat, sodium, caffeine, alcohol, the first and last meal and the targets – from Nina's own diary and weigh-ins, never from Health) | `group.at.binisoft.shared/Nina/exchange/` on each iPhone, iPad and Mac (not the watch), while Settings → Thalia → An Thalia liefern is on (one synced switch for all devices) | Thalia, Hera and Nina on that device |
| The nutrition scores for Hera (the last 62 days with their parts and today's tip – from Nina's own diary, never from Health) | `group.at.binisoft.shared/Nina/hera/score.json` on each iPhone, iPad and Mac where Hera is (not the watch), kept out of device backups, while Settings → Hera → Deliver to Hera and Show nutrition score are on (synced switches) | Hera and Nina on that device |
| Apple Health values (weight, active energy) | Read live from HealthKit on each device, kept in memory only | Never stored or synced by Nina |
| Apple Health body values (body fat, lean mass, waist, height) and today's workouts | Read live from HealthKit on iPhone and iPad, kept in memory only | Never stored or synced by Nina |
| What Nina wrote to Health | A device-only ledger file (entry id → version, the weigh-ins it wrote, and what still has to leave Health when a delete was refused) in Application Support | Nina on that device |
| Whether background weigh-ins, active energy and workouts are switched on with HealthKit (they follow the Weight, Activity and Workouts switches; no Health values) | UserDefaults on that iPhone or iPad | Nina on that device |
| Which workouts Nina already notified about (a day and a workout type, kept a week; no Health values) | UserDefaults on that iPhone or iPad | Nina on that device |
| Show Foods in Spotlight, water reminders on or off, Siri tips seen | UserDefaults on that device | Nina on that device |
| Nina's foods in Spotlight (names, kcal per 100 g, category – the catalog and your own foods, never the diary or Health) | The device's Spotlight index, with a fingerprint file in Application Support → Nina → Device only | Spotlight on that device |
| The Body switches (Settings → Apple Health → Body), the "Body fat from" labels, "Not now" on a workout hint | UserDefaults on that device | Nina on that device |
| Coach settings of one device (coach reminders on or off, "Later" on a card, chart range, tips seen, the tape formula when sex isn't set, "Include Apple Health weights", "Lock Photos with Face ID", "Then add progress photos") | UserDefaults on that device | Nina on that device |
| Other settings of one device: Import & Export → Back Up Automatically Every Week, its chosen folder and the list of automatic backups; the Mac's menu bar switches; Not Now / Don't Show Again on "Set your goal" and whether the guided setup was offered; Today's summary as band or full card; Log Food's Close After Adding; Search's recent searches | UserDefaults on that device | Nina on that device |
| Automatic weekly backups (the same folders as Back Up Everything: Nina's own data, nothing from Apple Health) | Files → On My iPhone → Nina (on the Mac, Nina's own folder), or the folder you chose, such as iCloud Drive | You, like any file |
| App log | Application Support on each device | The user (Settings → Diagnostics → Copy log) |

No servers, accounts or analytics. App Store guideline 5.1.3(ii) – no Health data in iCloud – is
respected: Nina writes *its own* diary to Health, and reads Health values only live.

## Thalia and Hera get no Apple Health values

The day values Nina hands Thalia ([THALIA.md](THALIA.md)) – which Hera reads too – and the
nutrition scores for Hera ([HERA.md](HERA.md)) come only from what you save in Nina:
eaten entries, water logs and weigh-ins (typed, from the watch or a notification, or imported).
The day's calorie target goes without the active-energy bonus from Health.
Thalia keeps what it receives in its iCloud, so nothing from Health may go there: Nina doesn't
import foods, water or weights from Health, the weight and active energy it reads from Health are
never stored and never sent, and body measurements aren't sent at all. Should a record from Health
ever exist in Nina, it is left out.

## The coach and Apple Health

- **Weigh-ins from your scale or another app** count live: in the 7-day average, the pace, the
  unusual-reading check and the weekly check-in. They are never copied into Nina's data – not into
  a measurement, a day mark, the plan or a saved check-in. A saved check-in leaves its weight
  numbers out when a Health weigh-in was part of them and works them out again live.
- **The weigh-in list** (Progress → Body → All weigh-ins) shows Health weigh-ins with a heart; they
  can't be edited or deleted in Nina.
- **Weigh-ins typed in Nina** – in the weigh-in sheet or in the morning notification's Weight… field
  – are written to Health when weight sharing is on (Settings → Apple Health).
- **Copy for My AI**, **Export Goals & Plan** and **Copy Export** (Goals & Plan → My Plan), and the
  goals & settings export and prompts in Import & Export, only go where you send them. They include
  Health weigh-ins only when "Include Apple Health weights" is switched on (iPhone and iPad; off by
  default, remembered on that device); otherwise the weight in them is your latest weigh-in typed
  in Nina.
- **Tape and body fat** are typed (or imported) in Nina. The tape estimate of body fat is worked out
  live from them and never stored. More in [BODY.md](BODY.md).
- **Imported history** (past weigh-ins from an import, see [IMPORT.md](IMPORT.md)) shows as
  "Imported" in the weigh-in list and is never written to Health – it may be there already from the
  scale it came from.
- **Mac** reads nothing from Health (it can't). Its 7-day average, pace and "Weigh in" pill only
  know the weigh-ins typed in Nina, so they can differ from the iPhone's.
- **Apple Watch** doesn't ask Health either. Your iPhone passes on what it knows, device to device
  and never through iCloud:
  - this morning's weigh-in from your scale (the watch shows "♥ This morning 74.6 kg" and hides the
    Weigh in pill)
  - the 7-day average, rate and status words worked out with Health weigh-ins
  - today's active energy, so the watch ring and the watch face show the same budget as the iPhone

  The watch keeps these on the watch only, never in Nina's synced data. It shows the iPhone's
  numbers while they are up to date. Right after you weigh in on the watch, it shows its own numbers
  until your iPhone has the new weigh-in; until then "Weigh-ins from Apple Health count on your
  iPhone" can show under them. Your iPhone passes on new Health values once Nina on the iPhone has
  read them: when you open it, and – for a weigh-in from your scale – in the background as well
  (see the next section).

## Weigh-ins in the background (iPhone and iPad)

While Settings → Apple Health → **Weight** is on, a weigh-in that your scale or another app saves
to Apple Health wakes Nina in the background. You don't have to open Nina for it:

- the coach widget shows the new 7-day average and rate and no longer asks you to weigh in (the
  Today widget's budget also picks up today's active energy, when "Add to my budget" is on);
- your iPhone passes it on to your Apple Watch ("♥ This morning 74.6 kg", the 7-day average);
- the morning weigh-in reminder goes away once you have weighed in.

Nina reads the weigh-ins from Health the same way as when you open it, keeps them in memory only
and never saves them in its data or in iCloud. iOS decides when to wake Nina – usually within a few
minutes, sometimes later (for example in Low Power Mode). While the iPhone is locked, Health can't
be read; Nina reads once you unlock it, or when you open Nina. Turning **Weight** off stops it.
Since round 7 two more things wake Nina:

- **Active energy** (while Settings → Apple Health → Activity is on and some of it goes to your
  budget): at most once an hour, so the Today widget's budget and the watch follow your day.
- **A workout** (while there is a plan and Settings → Apple Health → Body → Workouts is on): a
  workout that fits one of your plan's day types brings a notification – "🎾 Tennis workout found –
  Make today a tennis day?" with **Make It Tennis** and **Not Now** (one per workout type and day;
  none between 22:00 and 7:00 – it then comes at 7:00, or, after a late evening workout, Today's
  card asks instead). Nothing else from the workout is kept.

A new body fat or waist value doesn't wake Nina – nothing outside Nina shows them.

### The nightly refresh

Shortly after your day starts (Settings → Day starts at), iOS may wake Nina for a moment: the new
day, the routines' meals planned for it, Apple Health read again (only while unlocked), the widgets,
the watch, the reminders and the Home Screen quick actions made current – so the Lock Screen and the
watch face show the new day before you open Nina. iOS decides if and when; nothing depends on it.
None of these background launches build the food search – that waits until Nina is in front.

### If the TestFlight build can't be signed

Background weigh-ins need the HealthKit "Background Delivery" permission in Nina's app ID
(technically the entitlement `com.apple.developer.healthkit.background-delivery`). It comes with
HealthKit, which Nina's app ID already has, so normally there is nothing to do. If a TestFlight run
stops with a signing error that names `healthkit.background-delivery` (for example "Provisioning
profile … doesn't include the com.apple.developer.healthkit.background-delivery entitlement"):

1. Open https://developer.apple.com/account/resources/identifiers/list (Certificates, Identifiers
   & Profiles → Identifiers) and click **at.binisoft.nina** (the bundle ID from
   `Config/Base.xcconfig`, the iPhone/iPad/Mac app – not `…watchkitapp` or `…widgets`).
2. Under **Capabilities**, check that **HealthKit** is ticked. If HealthKit shows a **Configure**
   button or a **Background Delivery** option, turn Background Delivery on. (Apple's page had no
   separate switch for it when this was written – in Xcode it is a box under HealthKit.)
3. Click **Save**, confirm if asked, and tell Claude: the next TestFlight run makes a new profile.

If it still fails, Claude can take the entitlement out again: Nina then works as before and reads
your scale's weigh-ins when you open it.

## Body data from Apple Health (iPhone and iPad)

Settings → Apple Health → **Body** has three switches: **Body fat and lean mass**, **Waist** and
**Workouts suggest the day type**. They are set on each device. iOS asks for permission when you
first turn one on; if you said no, allow it in the Health app: your picture → Apps → Nina.

- **Body fat and lean mass** from your scale or another app show in Progress → Body → Body
  composition as a series per app, marked Health. They count as **Smart scale** unless you change
  it under **Body fat from** (for example an app that writes your DEXA results → DEXA scan), so the
  chart draws the right error band. They are never mixed with what you type in Nina and never drive
  goal progress or the check-in.
- **Waist** from Health shows on the Waist tile and under your tape readings as its own series.
- **Height**: Goals & Plan → Body & Calculator shows "Health: 176 cm" under your height as a hint.
  Set your height with the stepper; nothing from Health is copied into your profile.
- **Workouts suggest the day type**: when today is your default day and Health has a finished
  workout that a day type lists (My Plan → a day type → Apple Health workouts, for example tennis or
  strength), Today shows "🎾 Tennis workout found · Make it a tennis day?" under the chip. Only your
  tap changes the day (with Undo in the message); × hides it for today. If two day types fit, the
  one with more calories is offered.

## Writing to Apple Health (iPhone)

Settings → Apple Health → turn on what to share:

- **Meals and nutrients** – every eaten entry of the last 14 days as a *food* correlation with all
  known nutrients (energy, protein, carbs, fat, fiber, sugar, saturated/mono/poly fat, cholesterol,
  sodium, potassium, calcium, iron, magnesium, zinc, vitamins A, C, D, E, B12, folate, caffeine).
  Each correlation carries a sync identifier and a version: editing an entry replaces it, deleting or
  un-eating it removes it. Planned and skipped entries are not written. Undo right after logging
  takes it out of Health at once; ⌘Z and an entry deleted for good on another device remove it too
  (the next sync looks for every entry it wrote that has no record left on any day). Diary rows
  imported from another app's export are written only when "Also write these to Apple Health" was
  on in the import – that app has usually written them to Health already.
- **Water** – each water log; Undo and deleting remove it again.
- **Days ahead** – nothing logged on a day still ahead goes to Health before that day comes. Food
  there is planned, not eaten, and is written once you mark it eaten on its day; water is written
  on its day. Anything Nina wrote earlier for a day ahead is taken out of Health until then.
- **Weight** – weigh-ins typed in Nina are written; weigh-ins from the scale are read live for the
  trend and the coach. Weigh-ins you save on the watch, iPad or Mac are written by your iPhone on its
  next sync, once (editing or deleting one there updates or removes it in Health too, and so does
  moving it more than 14 days back). Each weigh-in carries a sync identifier, so Health keeps it
  once even when your iPhone and iPad both write it. Imported history is never written to Health –
  not when you edit it, restore it from Recently Deleted or undo either.
- **Active energy** – read to show "budget incl. activity" when you choose to add half or all of it.
  It counts from the start of your diary day (Settings → Day starts at), so a late night still adds
  to the day it belongs to. The widget's budget uses the value read for today only (never yesterday's,
  also when the iPhone is locked at the day start and Health can't be read yet).
- **Water amounts** – 1 to 5,000 ml per glass, wherever it comes from (the water sheet, a
  `nina://water?ml=` link, Siri); anything else is refused, never sent to Health.

The iPhone writes – and an iPad where these switches are on, too –, so entries from the Mac or the
watch reach Health once one of them has synced them (usually within seconds when Nina is open).
Every entry, water log and weigh-in carries the same sync identifier on each device, so Health keeps
it once even when both write it. Settings → Apple Health says which device you are on.

Three safety rules:

- **A delete Health refuses is tried again.** While the iPhone is locked, Health can't be reached:
  a meal, glass of water or weigh-in deleted on the Mac, iPad or watch meanwhile would otherwise
  stay in Health. Nina doesn't sync with Health while the iPhone is locked (it does once you unlock
  it), and a delete Health refuses for any reason waits in the device-only ledger until Health
  confirms it – it is never forgotten before.
- **Nothing is written while Nina runs on temporary storage** (Settings → About → Storage says
  "Temporary (not saved)"): what is typed then is lost on quit, so it must not stay in Health.
- **A store that suddenly looks empty removes nothing.** After signing out of iCloud or switching
  to another Apple Account, the device's copy of Nina's data can be empty for a while. When all of
  them vanish at once (or more than 20 entries, or more than 3 weigh-ins, in one sync), Nina only
  forgets what it wrote instead of deleting it from Health; once the data is back, the sync
  identifiers keep each entry and weigh-in in Health once.

## Barcode lookups

Scanning sends **only the barcode number** to Open Food Facts (`world.openfoodfacts.org`), with a
user agent naming the app. The answer is shown for review; nothing is saved until the user saves it.
Open Food Facts data is under the Open Database License (ODbL), © Open Food Facts contributors.
