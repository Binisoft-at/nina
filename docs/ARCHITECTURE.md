# Nina – architecture

```
Packages/NinaCore      logic without Apple UI frameworks (Swift Testing, runs on Linux in CI)
  Nutrients            26 nutrients, NutrientValues (unknown ≠ 0, salt/sodium, macro shares, kJ
                       labels read as kcal – Nina shows and edits kcal only)
  Foods, FoodCategory  FoodRef (usda:… / nina:… / food:<uuid> / recipe:<uuid>), FoodRecord, Serving
  Catalog              the bundled foods.json (USDA SR28 + DACH staples), loaded once
  Search               normalisation (umlauts, "ae"→a, accents), typo-tolerant ranked search with usage
  RecentFoods          usage per meal; the log sheet's Recent list for the meal being logged
                       ("Mostly at breakfast" first, then the rest by recency; `keptOrder` keeps
                       the order shown while foods are added from it)
  QuickAddOutcome      quick add's lines not found: "Add 2 of 3", the toast naming them, what
                       stays in the field (Log Food's field at the bottom; the Mac's search field)
  FoodCustomization    an own version of a built-in food that changes it (only those are "My Foods")
  QuickParser          "200 g chicken, 2 eggs and 1 Semmel" → items with amounts (EN/DE, dag, Achtel …);
                       a guess never logs more than 2,500 kcal from one line (`guessLimit`)
  QuickChoice          a quick-add line's food: the words decide, the unit settles close calls
                       (a glass of milk is milk), never a meal for one of its foods
  Goals                Mifflin–St Jeor calculator with explainable steps, targets, macro splits
  GoalSetupPrompt      when Today shows "Set your goal" (no plan; starting targets or no body
                       data) and its "Not now" (7 days) / "Don't show again" (device-only)
  Days, Diary          day keys (optional late-night day start), meals, day totals and progress;
                       the meal to log to now (`MealSlot.suggested(atMinutes:in:logged:)`: a late
                       breakfast with nothing logged yet is still breakfast)
  Insights             period stats, streaks, top foods, weight trend, measured maintenance
  Plan                 weekday rules, materialisation keys, multi-device duplicate convergence
  FoodCSV, DiaryCSV,   the three import/export formats and their AI prompts; header aliases
  Recipes, ImportColumns  (German labels, kJ, salt), forgiving cells (~52, <0.5, 1 234, "40 g"),
  RecipeCSV+RoundTrip  exports with every nutrient at full precision, re-imports merged over the
                       stored records (only what the file changed; an untouched export changes
                       nothing), ids only Nina's own (UUIDs; an AI's 1, 2, 3 use the content key)
  Backup, BackupRestore  "Back Up Everything": the folder format (manifest.json, records.jsonl,
                       photos/), generic records (type, uuid, fields), the restore plan (match by
                       uuid per type, add only what is missing)
  BackupSchedule       the automatic weekly backup: when one is due (at most every 7 days), the
                       next folder's name, which old ones go (the last 4 stay), the status line
  SettingsCSV(+Plan)   the goals & settings format, including the whole coach plan, the preview
                       groups and the export; SetupPrompt is the combined prompt for an AI
  OpenFoodFacts        barcode product JSON → food draft
  Snapshot             today's numbers (with the day type) for widgets/complications; Health mapping
  CoachSnapshot        the coach widget's summary (day type, checks, weigh-in, weight status, next
                       measurement) and what it shows at a moment; Siri's spoken names (CoachSiriNames)
  NinaTour             the interactive tour catalog
  -- coach & body --
  CoachPlan            the plan: day types, dated phases with target revisions, long-term goal,
                       protein per meal, daily checks, measuring routine, adjustment rules, pauses,
                       notes; the profile mirror; day-mark kinds and key=value texts
  PlanEdits            plan editor changes (set up, add/change day types and checks, targets as a
                       revision from a day, pause and resume)
  WeightSignal         morning weight, 7-day average, pace (least squares), status, corridor,
                       review checkpoint, unusual readings and reason tags, sanity check
  Body                 tape sites (landmarks, plausible ranges, measurement error), sides, the
                       measuring protocol and conditions, readings (2 + 1), body-fat methods
  BodyComposition      tape trends, US Navy tape estimate (live), body-fat series per method and
                       device, lean and fat mass, FFMI, ratios, the long-term goal card, ceilings
  BodySchedule         what is due when: weigh-in, weekly sites, full sets, body fat, events
  ProteinMeals         protein per meal: the rule, each meal's fill, the "+18 g to reach 35" hint
  Adherence            one day against its targets, a week's or window's summary and grade
  CheckInEngine        the weekly check-in: input, rules, verdict, proposal, snapshot, phase
                       transition targets
  CoachGlue            the seams between them (weight signal → check-in, composition, schedule)
  CoachBoard           what Today shows: day-type chip, checks strip, at most one coach card,
                       week average line
  CoachReminders       the coach notifications as plain values (times, quiet hours, actions)
  CoachCopy            the "Copy for My AI" text
  WatchCoach           the coach on Apple Watch: day-type chip, checks row (weigh-in, weekly
                       tape, daily checks), Digital Crown values, the status line in the phone's words
  WatchSnapshotRelay   iPhone → watch over WatchConnectivity: today's snapshot (with the activity
                       bonus) and the iPhone's coach part (Health morning weigh-in, status line with
                       Health weigh-ins, active energy for the diary day); freshness and merge rules
                       (usesPhoneNumbers, coachView)
  HealthBody           Apple Health body data as series of their own: body fat (with lean mass)
                       per source app and the method it counts as, waist, the height hint
  HealthWorkouts       a finished Health workout → which day type it suggests ("Make it a tennis day?")
  HealthWeightSync     which weigh-ins the iPhone writes to Health on its sync (saved on the watch,
                       iPad or Mac; edits and deletions follow; imported ones never)
  BodyHistoryCSV       the weight & body history import and export (weigh-ins, tape, body fat; one
                       row = one moment), its AI prompt, re-import adds nothing
  ProgressPhotos       photo poses, the session order, image sizes, what Compare shows (the pair of
                       days, the days between, 7-day average weight and waist on each day)
  PhotoLockGrace       when the photos lock again on the Mac (five minutes away, at once on
                       leaving the Mac)
  -- Mac --
  MenuBarSummary       what the Mac's menu bar item shows: calories left or over, protein, water
  -- Binisoft exchange --
  ExchangeFormat       Thalia's reference file, copied unchanged: format v1 types, tolerant reader,
                       dates without fractions, FNV-1a
  ThaliaFeed           what Nina hands Thalia: the six metrics and their refs, one value per metric
                       and day from plain records (a metric without values that day left out; the
                       morning weigh-in as body_weight_kg), source.json, the German status line,
                       Thalia's catalog (read only)
  ThaliaFeed+DayFacts  the metrics beyond the table (1.9.0, ThaliaFeed.Extra): nutrition_score with
                       nutrition_final (the final flag), fiber/sugar/saturated fat/sodium per day,
                       caffeine and alcohol per entry,
                       first_meal/last_meal (clock minutes), kcal_target/protein_target_g
  ThaliaExchangeWriter the day files of the last 62 days (only changed ones, atomically, old ones
                       deleted) and source.json (on changes, else once a day)
  HeraScoreFile,       Nina's score.json for Hera (the last 62 days, parts, tip; byte-exact
  HeraScoreWriter      sample) and writing it: only with Hera's folder, only on change or once a
                       day, removed when off
  SyncedSettings       settings for every device as lenient JSON in NinaProfile.syncedSettings
                       (unknown keys kept, versioned); Thalia's switch and the move of the old
                       device switch
Shared/                compiled into the app, the Mac app and the watch app
  Model/Models         SwiftData models (CloudKit rules: defaults, optional relationships with
                       inverses, nothing unique; nutrients as one text field so new nutrients need
                       no schema change); BodyMeasurement and DayMark for the coach;
                       ProgressPhoto (the photo and its thumbnail with external storage, synced as
                       CKAssets; app only – the watch's store leaves it out, Persistence.models)
  Model/Model+Core     conversions to Core types, NinaSettings (the profile and the plan as plain
                       values: every day's targets and day type)
  Store/NinaStore      every change goes through here: logging, editing, moving, copying, plans,
                       soft delete, save, widget snapshot, change notification, settings import
  Store/NinaStore+Coach  reading and writing body records and day marks, the plan (with its
                       mirror), check-ins and phase decisions – each write returns a CoachUndo
  Store/NinaStore+Diary  the meal to log to now; quick add for the log sheet, Siri and the watch
                       (a saved meal planned there is eaten as planned; one Undo); Eaten, Mark as
                       Planned and Delete with an exact Undo (status, time, trash, change date, so a
                       routine's planned entry stays untouched; an entry eaten after the Undo gets a
                       new change date, so Apple Health's version only grows); the usual amount's Undo
  Store/NinaStore+History  the weight & body history: Nina's own weigh-ins and measurements as
                       BodyHistoryRecord, the import plan and the import (imported weigh-ins get
                       the #import tag), the export – never Apple Health values
  Store/NinaStore+Backup  every synced model as backup records and back (uuid and dates kept),
                       writing the backup folder, the restore in one save and its Undo (app only)
  Store/FoodLibrary    catalog + own foods + recipes merged, search index, usage ranking, quick add
  Store/Persistence    opens the store via BinisoftKit ModelStore (+ the tour's practice store)
  Store/DemoData       sample data for -Demo launches and the tour (in memory, never synced)
  Store/WidgetBridge   today's and the coach snapshot in the shared App Group, the controls' intents
                       (also compiled into the widgets; the app runs them, NinaIntentRoute)
  UI/Rings, Format     ring, nutrient colours and locale-aware formatting (also in the widgets)
App/Sources            iOS + macOS app (targets Nina and NinaMac, one source tree)
  Root                 AppModel (state, actions with Undo toasts, coach actions, deep links),
                       navigation, sheets, commands; MainWindow (the Mac's windows: bringing the
                       main window forward, the Settings window); MenuBar (the Mac's menu bar
                       item, an AppKit NSStatusItem – a SwiftUI MenuBarExtra scene kept the main
                       window from opening at launch: today's numbers, water, Log Food…, Weigh
                       In…, Open Nina, Settings…, its Settings switch)
  Today                the diary day: week strip, summary ring, meals, entries, water, editors;
                       TodayEntryDrag (dragged entries: a private exported type
                       `<bundle id>.diary-entry`, declared in both Info.plists, plus a text line;
                       drops on a week-strip day move like Move to Day…, ⌥ copies on the Mac)
  Add                  search & quick add, portion picker, quick calories, barcode lookup
  Foods                library (group/sort/filter), detail with nutrition label, editor
  Recipes, Plan        meals & recipes, routines and the week plan
  Insights             Nutrition page: charts, consistency, macros, top foods, rhythm, maintenance;
                       Weigh-ins list and Recently Deleted
  Coach                CoachContext (everything for one day, built in one go); TodayCoach* (chip,
                       checks strip, coach card, protein pills); BodySheets* (weigh-in, measure,
                       body fat); ProgressHome and BodyPage*/BodyDetails (Progress → Body);
                       CheckInSheet*; PhaseSheets* (phase and review); PlanEditor* (My Plan);
                       BodyPhotos* (progress photos: card, camera, session, compare, viewer, lock,
                       store helpers, demo; BodyPhotosDrop: images dropped on poses go through
                       the Choose Photo path); HealthBodyPage/HealthBodyViews (Health on the body
                       page, the workout hint under Today's chip, the height hint); TodayCoachSync
                       (the card for a check-in change that didn't stick)
  Settings, Import     goals, meals, Health (incl. the Body switches), reminders (incl. Coach),
                       data; SettingsMacTabs (the Mac Settings window's tabs and sheets;
                       SettingsView shares its Diary, Help and About sections); ImportView (Import & Export: back up & restore, prompts, paste, drop,
                       previews, export menus), ImportPreview (reading and planning off the main
                       thread, ImportApply writes only what changed, the Undo states),
                       ImportBackup (the backup and restore sections, reading a backup folder),
                       ImportAutoBackup (the weekly backup: background writer, folder bookmark,
                       retention, its section), ImportAutoBackupList (this device's automatic
                       backups: Restore…, Show in Files/Finder; nothing in it deletes),
                       ImportTransfer (export texts with a byte order mark, share and drop types),
                       ImportHistory (the history preview lines and the menu of All measurements)
  Services             Apple Health (HealthService; HealthService+Body reads body fat, lean mass,
                       waist, height and today's workouts live), notifications (meal and coach,
                       with banner actions), App Intents (Intents: Siri, Shortcuts, the coach
                       intents; CoachWidgetFeed publishes the coach widget's summary),
                       ThaliaExchange (the App Group folder, the Mac entitlement check,
                       ThaliaDelivery: the passes for Thalia), HeraDelivery (score.json for Hera),
                       ExchangeScores (one score read for both), WatchLink (PhoneWatchLink: today's
                       snapshot and the coach part to the watch, iPhone only)
  Tour                 the tour on the practice day + TipKit hints
Watch/Sources          watch app: today, water, planned meals, dictation, Digital Crown amounts,
                       recent foods per meal; the coach (WatchModel+Coach: one load for the day and
                       the writes with Undo; WatchCoachViews: chip, checks, Crown screens, status
                       line); WatchPhoneLink keeps the iPhone's coach part in a device-only file
                       out of backups (`DeviceOnlyFile`, never SwiftData or UserDefaults)
Widgets/Sources        widgets (iPhone) and complications (watch) from one source, day-type emoji;
                       the coach widget and the controls (iPhone only); docs/SIRI.md
```

## Data flow

- **Every mutation** goes through `NinaStore`; `save()` writes, refreshes the widget snapshot and
  posts `.ninaDataChanged`. `AppModel` coalesces those into one refresh: settings, food library,
  Health sync, notification schedule.
- **Performance**: the food library reads the store on the main actor and builds the catalog
  merge, A–Z order and search index off the main thread (NinaCore `LibraryBuild`,
  `FoodLibrary.rebuildInBackground` for the launch and the refresh after a burst of saves;
  `rebuild` stays synchronous for Siri, imports, the demo and the tour). While the iPhone app is in
  front, the widget snapshot is written once per burst of saves by the refresh
  (`NinaStore.publishesWidgetOnSave`); in the background every save writes it; the Mac writes none.
  Health weigh-in readings are cached by their samples and the day start. Insights reads its
  period in a context of its own off the main thread (the demo stays on the main context).
- **Save → refresh** (round 7): a save bumps the store generation at once, then
  `AppModel.scheduleRefresh` coalesces the burst (150 ms after a local save, 600 ms when a change
  from another device is in it) into one `refresh`: settings and the weight signal (each decoded
  once, `CoachPlan.decoded`, `WeightSignalMemo`), the food library off the main thread (only the
  diary usage and changed own foods are read again), the widget snapshot (the `WidgetKinds.todayData`
  kinds only, skipped when nothing changed), the watch (`PhoneWatchLink.refreshed`, one send per
  refresh, reusing the snapshot and signal just built), the coach widget feed, Health, and the
  reminders (skipped when `NotificationScheduler.RescheduleInputs` didn't change). The launch shows
  the body weight of the last refresh (`LaunchBodyWeight`, device-only) until the first refresh.
- **Store reads per generation** (`Shared/Store/StoreReads.swift`, NinaCore `GenerationCache`): the
  settings, weigh-ins, measurements, day marks and a day's entries are read once per store
  generation per context and kept until the next change. The generation moves with every context
  save, `NSPersistentStoreRemoteChange`, a context taking in changes and `forgetAll()` when Nina
  comes to the front; a context with unsaved changes always reads live. In NinaStore a read is
  wrapped in `kept("key") { … }` – never for values that depend on the time of day. Every cache
  keys on the generation (or on `HealthService.weightsVersion` for Health weigh-ins, never a
  count); the device-only flag `nina.storeReads.off` turns the keeping off.
- **PerfTrace** (`Shared/Store/PerfTrace.swift`, NinaCore `PerfWave`): signposts for Instruments,
  and one App Log line per wave of work in the category "perf" (Settings → App Log), for example
  `local → 3× refresh 162 ms, todaySnapshot 21 ms · 84 fetches · 162 ms main`: what started the
  wave (a local save, a remote change, a launch), each traced step with how often it ran and its
  time, how many store fetches it made, and the time spent on the main thread (and in the
  background). `PerformanceBudgetTests` in NinaCore hold the budgets of the pure parts.
- **Widget actions** (round 7, iPhone and iPad): a widget or control button runs an intent in the
  app's process (`Shared/Store/WidgetActions.swift`, also compiled into the widget targets);
  `WidgetActionRunner` applies it through `NinaStore` once, records it as `LastExternalAction`
  (Undo on the widget for two minutes, a toast with Undo when Nina comes to the front within ten)
  and publishes. When iOS doesn't start Nina for the tap, it waits in `<group>/Nina/actions`
  (`WidgetActionQueue`), the widget draws it at once (`TodaySnapshot.applying`), and Nina applies
  it once when it next launches or comes to the front. A background launch (`BackgroundLaunch`)
  skips the food library and the full refresh until a window shows.
- **Today's next thing** (NinaCore `NextUp`, `Shared/Store/NinaStore+NextUp.swift`): one answer for
  the watch's Up next, the widget's action line and the reminders. Since round 9 Today's bar is the
  way into Log Food and names the day and meal it logs to (NinaCore `LogTarget`,
  `AppModel+Log.swift`). **Links**: every nina:// route is NinaCore `NinaLink`, opened by
  `AppModel.open(_:)` and on the watch through `WatchLinkAction`.
- **Store notifications** (`RemoteChanges`, `.ninaRemoteChange`): the store posts
  `NSPersistentStoreRemoteChange` for this app's own saves too. A filter that reads the SwiftData
  history and passes on only changes from elsewhere (NinaCore `StoreHistoryCheck`, refreshing
  whenever in doubt) is built but off by default, because `fetchHistory` can crash instead of
  failing; the device-only flag `nina.history.filter` turns it on for a trial. Off, every
  notification refreshes, as before.
- **Entries copy their nutrients** when logged (totals of the amount), so editing or deleting a food
  never rewrites history; changing an entry's amount scales its totals.
- **Catalog foods** live in the bundle, not in iCloud. Favouriting, tagging or correcting one creates
  a personal `Food` with `catalogID` set; it keeps the catalog reference, so history and usage stay
  attached.
- **Plans** are entries with `status = planned`. Routines (`PlanRule`) create them for the next days
  once per rule and day (`planKey`), even when deleted (then they stay deleted) or moved to another
  day (a moved entry keeps its key, and the store looks the window's keys up on every day). Two
  devices that planned before syncing converge on the oldest group.
- **Apple Health** (iPhone only): eaten entries of the last 14 days are written as food correlations
  with `HKMetadataKeySyncIdentifier` + version; edits replace, deletions remove. What was written is
  remembered in a device-only file (`HealthLedger`), and so is a delete Health refused
  (`HealthCleanup`, planned by `HealthDiarySync`): it is tried at every sync until Health confirms
  it. No sync while the iPhone is locked (protected data); it runs once unlocked. Weight and active
  energy are read live, never stored; a failed read never carries yesterday's active energy into
  today (`ActiveEnergyReading`).
  Weigh-ins saved on the watch, iPad or Mac are written by the iPhone on its sync
  (`HealthWeightSync`): once, found again if already there, removed when edited, deleted or gone
  from the window; the ledger remembers them. Weight samples carry the sync identifier
  `nina.weight.<uuid>` + version, so two devices or passes never write one twice. Every weight write
  asks `HealthWeightSync.writes` first: weigh-ins whose note has the `#import` tag are never written.
- **Scale weigh-ins in the background** (iPhone and iPad, `HealthBackgroundDelivery` in
  HealthService+Background): with Weight on, an `HKObserverQuery` on body mass with
  `enableBackgroundDelivery(.immediate)` (entitlement `com.apple.developer.healthkit.background-delivery`)
  is registered at every launch. A new weigh-in in Health wakes Nina; it reads Health live (in
  memory only), refreshes, and so publishes the widget and coach snapshots and the watch relay,
  then calls HealthKit's completion handler. While the iPhone is locked the read waits for the
  unlock. Nothing is stored.
- **Apple Health body data** (iPhone and iPad, `HealthBodyReader` in HealthService+Body): body fat,
  lean mass, waist, height and today's workouts are read live when their switch is on and kept in
  memory. They become series of their own (`HealthBody`), never merged into Nina's records or the
  goal; a workout only offers a day type (`HealthWorkouts`) and the person's tap writes the mark.
- **Sync**: SwiftData + CloudKit private database of `iCloud.at.binisoft.nina`; the watch syncs on its
  own. The shared App Group only holds today's snapshot for widgets and complications, the coach
  widget's summary and the day values for Thalia (below). Settings that follow the person to every
  device without a schema change go into `NinaProfile.syncedSettings` (`SyncedSettings`, JSON).
- **iPhone → watch** (`PhoneWatchLink`, `WatchPhoneLink`, `WatchSnapshotRelay`): after every
  refresh the iPhone hands today's snapshot and what only it knows from Apple Health (this
  morning's Health weigh-in, the status line over typed and Health weigh-ins, today's active
  energy) to its watch over WatchConnectivity, never iCloud. The watch keeps them in a device-only
  file kept out of backups (`DeviceOnlyFile` in WidgetBridge.swift), never in its synced store or
  UserDefaults, and shows the iPhone's numbers while they are fresher than its own. The activity
  bonus (iPhone and watch) and `today.json` are kept out of backups the same way.

### The exchange with Thalia

Binisoft exchange, format v1 (owner doc: [THALIA.md](THALIA.md)). Each app writes only its own
folder of the shared App Group `group.at.binisoft.shared` on the device it runs on; Thalia reads
them when it opens there.

- **Files**: `<group>/Nina/exchange/source.json` (source `nina`, app `Nina`, the app version, the
  six metrics as refs of kind `metric`) and `days/<YYYY-MM-DD>.json` – one `value` fact per metric
  and day: `kcal`, `protein_g`, `carbs_g`, `fat_g` (eaten entries, `EntryStatus.eaten` as Today's
  totals count them, with a value for the metric; a metric no entry has is left out that day),
  `water_ml` (the day's water logs, Today's water line) and `body_weight_kg` (the day's morning
  weigh-in by WeightSignal's rule from `WeightEntry`, 25–300 kg, 0.1 kg, never Health). Id
  `<metric>-<day>`, German `refTitle`, `origin` `app`, kcal and ml whole, grams and kg to 0.1,
  `at` = the day's latest record with a value for the metric (the weigh-in's time for the weight).
  The day is the record's diary day.
- **Passes** (`ThaliaDelivery`, App/Sources/Services/ThaliaExchange.swift): after every own save
  (`.ninaDataChanged`, 2 s of quiet), at the end of the own CloudKit import
  (`NSPersistentCloudKitContainer.eventChangedNotification`, an import with an end date), when the
  app comes to the foreground, at the day change and when the switch changes; the first one 5 s
  after launch. A pass reads the last 62 days on the main actor into plain values
  (`ThaliaFeed.FoodRecord`, `.WaterRecord`, `.WeightRecord`, the plan's `.WeighInRule`); building the
  facts, writing and the Darwin notification
  `at.binisoft.exchange.changed` (once per pass that wrote something) run in a detached task.
  `ThaliaExchangeWriter.sync` writes a day only when its facts changed (compared without
  `generatedAt`), gives a day that lost its facts `"facts":[]`, and deletes files older than 62
  days. Errors only go to the app log.
- **Where it never runs**: the watch (App/Sources isn't in its target, and the file is
  `#if !os(watchOS)`), `-Demo`, the tour's practice store, an in-memory or fallback store
  (`AppModel.keepsData`, `isStoredInMemoryOnly`), SwiftUI previews and tests. On the Mac the
  folder is used only when the signed app has the group (`SecTaskCopyValueForEntitlement`, checked
  once, off the main thread); without the group (unsigned builds) nothing is written.
- **The switch** "An Thalia liefern" syncs (`SyncedSettings.thaliaDeliver` in
  `NinaProfile.syncedSettings`, default on). Every trigger re-reads it; off on one device is off on
  all of them: each device runs one pass without facts (per-device `nina.thalia.cleared`), then
  only deletes files older than 62 days once a day, and source.json stays. An old device-only
  `nina.thalia.deliver` "off" is written into the synced setting once, if the profile has none,
  then removed. On: a full pass at once.
- **Same bytes on every device**: the diary day as stored, sums in id order, kcal/ml whole and grams
  to 0.1, `at` cut to the whole second (iCloud keeps dates to the millisecond), facts by (`at`,
  `id`), sorted keys. A file that can't be written doesn't stop the others
  (`ThaliaExchangeWriter.SyncFailure` says whether anything was written, so the notification still
  goes out).
- **No Apple Health values**: Nina doesn't import foods, water or weights from Health; a record from
  Health (`ThaliaFeed.isHealthSource`) would never count, the weight read live from Health is never
  sent, and active energy is never added.
- **Beyond the table** (1.9.0, `ThaliaFeed.Extra`, for Hera and Thalia's score): the records carry
  fiber, sugar, saturated fat, sodium, caffeine and alcohol; `DayRule.hasGoals` keeps the standard
  targets out; the day rules come from `NinaStore.settings` (with the day-type marks). The scores
  (`ExchangeScores`: `NutritionScoreRead` for the window, shared with Hera's pass for one minute
  and one store generation) are read after the records and only while "Show nutrition score" is on;
  `source.json` lists `nutrition_score` and `nutrition_final` only then (`ThaliaFeed.sourceRefs(score:)`).
  A new diary day (also at a late day start) starts a pass of both deliveries (`AppModel.rollDay`).

### The score file for Hera

Owner doc: [HERA.md](HERA.md). `HeraDelivery` (App/Sources/Services/HeraDelivery.swift) runs after
the same triggers as `ThaliaDelivery`: it looks for `<group>/Hera/` off the main thread, reads the
scores only when it will write them, builds `HeraScoreFile.make` for the diary's today and lets
`HeraScoreWriter.sync` write (atomically; on iOS `.completeFileProtectionUntilFirstUserAuthentication`)
or remove the file; the file and its folder are excluded from backups, and every write or removal
posts the Darwin notification `at.binisoft.nina.hera.changed`. The switches are synced
(`SyncedSettings.heraDeliver`, `nutritionScore`); off, one pass removes the file, then nothing
until it is on again. Per device: `nina.hera.lastWritten`. Never on the watch, in the demo, the
tour, previews, tests or in-memory stores.

### Coach & body

- **The plan** is one JSON text in `NinaProfile.coachPlan` (`CoachPlan`, sorted keys, `v: 1`):
  day types, phases, long-term goal, protein per meal, daily checks, measuring routine, adjustment
  rules, pauses and notes. New plan fields need no CloudKit change. `plan.isSetUp` (a phase or a
  day type) gates every coach part; without it Nina behaves as before.
- **Targets are dated revisions**: a phase holds `revisions` (from a day: a baseline and targets per
  day type). Check-in adjustments and edits add a revision from tomorrow (or today), so past days
  keep the targets they had and adherence history stays right. A day's targets: the day type's
  targets in the phase active that day, else the phase's baseline, else the profile's.
- **The mirror**: every plan save (`NinaStore.updatePlan`) also writes the running phase's targets,
  goal, pace and target weight into the profile's own fields, so older builds and the widgets show
  near-correct numbers.
- **`BodyMeasurement`** holds what you type: tape values in cm (`waist=84.0;chest=101.5`) or a
  body-fat assessment (method, %, optional lean, fat and bone kg, device), with conditions
  (`morning,fasted`). Weigh-ins stay in `WeightEntry`; reason tags are `#salty` tokens in its note.
- **`DayMark`** is a small record per day: a day type picked by hand (`dayType`), a daily check
  (`check`, `state=done|skipped`), a weekly check-in (`checkIn`, key `week-<Monday>`, the snapshot
  in `values` and the decision in `meta`), a phase decision (`phase`, `event=started|…`) or a day
  event (`event`). The newest live mark per day wins.
- Both are synced and soft-deleted like everything else (30-day trash, Undo toasts). Every coach
  write returns a `CoachUndo` (marks added, trashed and edited, the previous plan) that the toast's
  Undo hands back to `NinaStore.undo`.
- **`CoachContext`** (App/Sources/Coach) gathers everything for one day in one go – plan, marks,
  typed weigh-ins plus the live Apple Health ones, the weight signal, the measuring schedule and
  what is due, the `CoachBoard`, the protein rule, body records, saved check-ins – and with
  `checkIn: true` the week's `CheckInEvaluation`. Views build it in `.task(id:)` keyed on
  `app.dataVersion` and keep it in `@State`.
- **`CoachBoard`** (NinaCore) decides what Today shows from plain values: the day-type chip, one
  checks strip (weigh-in, measurements, daily checks; hidden when nothing is open), at most one
  coach card by priority (phase start/end > review > check-in > baseline > welcome back) and the
  week-average line. "Later" on a card is device-only (`nina.coach.later`).
- **Notifications**: `CoachReminders` (NinaCore) plans the coach notifications as values; the app's
  `NotificationScheduler.reschedule` adds them to the meal reminders on every data change (3-day
  window), re-registers their categories from the plan and removes delivered ones whose task is
  done. Banner actions (Weight…, Waist…, a check done, Tennis today) write through `NinaStore`. By default
  only the iPhone schedules them.
- **Apple Health stays live**: Health weigh-ins count in the weight signal but are never written
  into a mark, a measurement, the plan or a check-in snapshot (a snapshot drops its weight numbers
  when a Health weight was involved and recomputes them live). The tape estimate (US Navy) is
  computed live and never stored either.
- **Progress photos** (`ProgressPhoto`): JPEGs at most 2048 px without location or camera
  metadata, plus a 360 px thumbnail, both external storage (CKAssets in the private database).
  Soft-deleted like everything else (Recently Deleted, 30 days). The watch's store doesn't have the
  model, so the watch never downloads them.
- **History import** (`BodyHistoryCSV`, `NinaStore+History`): each row becomes up to three records
  (weigh-in, tape, body fat). Measurements keep an import key, and a record of the same kind on the
  same day with the same values counts as already saved, so importing again adds nothing. One Undo
  trashes what the import added.
- **CSV round trip** (`FoodCSV`, `DiaryCSV`, `RecipeCSV+RoundTrip`): exports write each record's
  uuid as its id and every nutrient it has. On import a row is merged over the record it matches:
  a field changes only when the file has the column and the value differs from what an export of
  the stored record shows, so rounding, columns the file leaves out and empty nutrient cells never
  change anything. An entry keeps its portion, food link and source; a recipe keeps unchanged
  ingredients, its emoji and usual meal. Diary rows an import adds with "Also write these to Apple
  Health" off get the source `import-skiphealth`.
- **Backup** (`NinaBackup`, `BackupRestorePlan`, `NinaStore+Backup`): one folder with every synced
  model (live and in Recently Deleted) and the photos as JPEG files; no Health data (Nina stores
  none) and nothing device-only. A restore matches by uuid per type, adds what is missing with its
  uuid and dates in one save (records deleted longer ago than 30 days stay out), replaces the goals
  & plan only when switched on (with `NinaProfile.syncedSettings`, written only when there are
  some), and one Undo moves what it added to Recently Deleted. When this device last saved one is
  `nina.backup.last` (device-only). The **weekly backup** (`ImportAutoBackup`, `BackupSchedule`)
  writes the same folder from a background model context at most once every 7 days, after launch or
  coming to the front, into Nina's Documents folder (Files → On My iPhone → Nina) or a chosen folder
  (security-scoped bookmark), and keeps the last 4 it made. Device-only: on by default on iPhone,
  off on iPad and Mac.
- **Device-only settings** (UserDefaults, never synced): `nina.coach.later` (Later taps),
  `nina.coach.reminders.device|off|asked|review` (coach reminders on this device, kinds turned off,
  the one-time question, review times), `nina.coach.measureGuideSeen`, `nina.coach.navyFormula`,
  `nina.coach.copyIncludesHealth`, `nina.body.weightRange`, `nina.body.tip.highCarb`,
  `nina.body.tip.glycogen`, `nina.health.body.bodyFat|waist|workouts` (the Body switches),
  `nina.health.body.labels` (the method per Health app), `nina.photos.lock`,
  `nina.photos.afterFullSet`, `nina.thalia.deliver` (the old switch, removed after the move),
  `nina.thalia.lastWritten|cleared` (the last write, the day files emptied after switching off),
  `nina.backup.last|includePhotos` (when this device last saved a backup, the photos switch),
  `nina.backup.auto|autoState` (the weekly backup's switch; its folder, the backups it made and
  its last run), `nina.mac.menuBar|menuBar.title` (the Mac's menu bar item and its number),
  `nina.today.goalCard` ("Set your goal": Not Now / Don't Show Again),
  `nina.watchlink.phone|phoneCoach` (on the watch: what the iPhone last handed over).

## Decisions

| Question | Choice | Why |
|---|---|---|
| Food database | USDA SR28 (public domain), curated to ~1,000 foods with EN/DE names | Accurate, complete nutrients, free to bundle; Open Food Facts only for single barcode lookups (ODbL) |
| Nutrients in the model | One encoded text field | New nutrients without CloudKit schema changes; unknown stays unknown |
| Logging speed | Ranked search with usage + quick-add parser | Typing what you ate is faster than tapping through forms, and deterministic (unlike photo AI) |
| Planning | Planned entries confirmed with one tap / from a notification | Logging becomes confirming |
| Health | Write on iPhone only, sync identifiers | No duplicates across devices; guideline 5.1.3 respected |
| Coach plan storage | One JSON text on the profile, plus `BodyMeasurement` and `DayMark` | One CloudKit deploy; new plan fields need none |
| Target history | Dated revisions per phase | Past days keep their targets; check-ins judge each day by what applied then |
| Coach changes | Proposals only: Apply, Start, a review choice – each with Undo | Nothing changes calories or phases without a tap |
| Weight decisions | Morning weights, 7-day average, least-squares pace over 14–21 days, 2 check-ins in a row | Day-to-day swings never move the plan |
| Thalia | Day values per metric in the shared App Group, rebuilt from the synced store for 62 days on every trigger; one synced switch (NinaProfile.syncedSettings) | Every device writes the same bytes; future synced settings need no schema change |
| Tape estimate | Computed live from tape, height and sex | Never stored, always follows the latest tape |
| Body fat | Each method and device is its own series | Methods disagree by several points; only like with like is compared |
| Training | Day type and a 1–5 rating only | Training lives in the owner's training app |
| Health body data | Read live as series of their own, never stored | Guideline 5.1.3(ii); methods and devices disagree, so they are never mixed with Nina's own values |
| Progress photos | A SwiftData model with external storage, app only | Private iCloud only (not the photo library); the watch doesn't need them |
| Weigh-ins from other devices to Health | The iPhone writes them on its sync, imported ones never | One device writes, so nothing reaches Health twice; history may already be in Health from the scale |
| Backup | A folder (manifest, JSON Lines, JPEG files) made by hand; restore adds only what is missing | iCloud sync isn't a backup (a deletion reaches every device); a folder needs no new file type, photos stay files instead of base64, and nothing is overwritten |
| Weekly backup | The same folder once a week, the last 4 kept, a device-only switch (on on iPhone) | A copy that doesn't depend on remembering; Files shows it without a new file type |
| Cleared day marks | A clear (Back to Schedule, a check opened again, Not Everything Is Logged switched off) stays the newest decision while it is in the trash; before the 30-day purge, the daily sweep moves the live marks it hides into the trash with the clear's time | Reads never write; the day stays cleared after the purge, a newer mark from any device still wins, and the store doesn't grow |
| Plan written by two devices at once | The plan stays one JSON (last save wins); Today notices a check-in change that is missing an hour later and offers Apply Again | No schema change; nothing changes the plan without a tap |
| Weigh-ins in the background | HealthKit background delivery for body mass on iPhone and iPad | The widget and the watch show a scale weigh-in without opening Nina; values stay in memory |
| Own saves coming back as store notifications | History filter built, off by default (`nina.history.filter`) | One or two extra refreshes per save cost less than a possible `fetchHistory` crash at every launch |
| Backups list | Restore and Show only; no Delete in the list | Nina keeps the last 4 itself; every destructive action in Nina has an Undo, a deleted folder wouldn't |
| Energy unit | kcal only; the profile's old `energyUnit` field stays (ignored), an `energy_unit` row in an older settings file is read and left out | The owner's choice ("immer kcal"); old data and files still read |
| Health on the watch | The iPhone hands its Health-based numbers to the watch over WatchConnectivity, kept in a device-only file on the watch, out of backups | Health data never goes through iCloud, device backups included (5.1.3(ii)); the watch shows the same numbers as the iPhone |
| Deletes Health refuses | Kept in the device-only Health ledger and tried at every sync until Health confirms; no sync while the iPhone is locked | A meal deleted on another device while the iPhone is in a pocket never stays in Health |
| Trash purge | Only after this launch's first successful iCloud import; at once where nothing syncs (this device only, no iCloud account) – `TrashSweepTiming` | A device that was off for weeks never deletes for good what another device restored meanwhile |
| Duplicate profiles | The oldest profile wins; copies of one profile (same uuid) keep the newest change; exact twins stay until the next change (`ProfileMerge`) | Every device keeps the same copy, so two devices never delete each other's; a restored backup never beats a newer synced profile |
