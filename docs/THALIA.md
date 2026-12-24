# Nina → Thalia (Binisoft exchange, format v1)

Thalia (Binisoft's planner, 1.9.0 or newer) can show the day's calories, protein, carbs, fat,
water and morning weight from Nina next to its own measures; from Thalia 1.12.0 also Nina's daily
checks ("Protein-Ziel erreicht" ticks a linked item by itself). Nina hands them over as small files
on the same device; Thalia picks them up the next time it opens there. No network, no server, no
permission prompt.

## What Nina delivers

One value per day and metric – the same number Today shows:

| Metric | Unit | Title in the file | What counts |
|---|---|---|---|
| `kcal` | kcal | Kalorien | eaten entries of the day that have a calorie value |
| `protein_g` | g | Protein | eaten entries of the day that have a protein value |
| `carbs_g` | g | Kohlenhydrate | eaten entries of the day that have a carbs value |
| `fat_g` | g | Fett | eaten entries of the day that have a fat value |
| `water_ml` | ml | Wasser | the day's water logs (the number on Today's water line) |
| `body_weight_kg` | kg | Gewicht | the day's morning weigh-in in Nina (see below) |

- **A metric no entry of the day has a value for is left out that day.** Example: you log only
  "500 kcal" quick entries – Thalia gets calories, but no protein, carbs or fat for that day. Entries
  with a value count (their sum); a 0 you entered (a coffee with 0 g fat) stays 0.
- A day without water logs has no water value; a day without a weigh-in has no weight.
- **Weight**: the day's morning weigh-in by Nina's morning rule – the earliest weigh-in of the diary
  day before the morning cutoff of your plan (11:00 unless you changed it), and if there is none
  before it, the day's earliest. Every weigh-in saved in Nina counts – typed on any device, logged
  on the watch or from a notification, and imported history. To 0.1 kg; its time is that weigh-in's time.
- Planned, skipped and deleted entries never count. Body measurements are not sent; fiber, sugar
  and the other values for Hera are in their own section below (Nina 1.9.0).
- In Thalia, a measure with the source `app:nina:kcal` (or `app:nina:protein_g`, …,
  `app:nina:body_weight_kg`) shows the day's value; an own entry in Thalia for that day wins.

### Daily checks (Nina 1.6.0, for Thalia 1.12.0)

Per day, the checks the coach already counts (week view, check-in), each as a `habit.done` fact –
**only when the day met it**:

| `ref` | Title in the file | Met when |
|---|---|---|
| `logged` | Tag erfasst | something eaten was logged and the day isn't marked "Log Is Incomplete" |
| `kcal_in_band` | Kalorien im Zielbereich | logged, eaten kcal within ±10 % (at least ±150 kcal) of the day's target |
| `protein_target` | Protein-Ziel erreicht | logged, at least 90 % of the day's protein target |
| `on_plan` | Nach Plan | logged, kcal in the band and protein reached |
| `water_target` | Wasser-Ziel erreicht | the day's water reached its target (Today's water line) |

- The targets are the day's own, as Today shows them: the day type in your plan's phase, else
  your goals (training days included).
- Fact shape: `kind` `habit.done`, `id` `<ref>-<day>` (`on_plan-2026-11-22`), `origin` `app`, no
  value. Its time is the day's latest eaten entry (the water check: the day's last water log).
- **Paused days** (a coaching pause in your plan) have no checks; their values still go.
- A target of 0 gives no check for it (no kcal target: no `kcal_in_band` and no `on_plan`).
- A day that changes later (a meal added in the evening) is written again: a check it no longer
  meets is simply missing, so Thalia takes the tick away.
- The switch "An Thalia liefern" covers these too. Nina always has a water target (from your goals,
  2,000 ml unless you set another), so all five checks are delivered.
- In Thalia: link an item to `app:nina:habit=protein_target` (or `logged`, `kcal_in_band`,
  `on_plan`, `water_target`).

### The nutrition score and the values for Hera (Nina 1.9.0)

The same day files carry more facts. Thalia doesn't know them yet: its reader keeps them as
unknown metrics and counts nothing from them, and nothing in Thalia changes. Hera (Binisoft's
health app, docs/HERA.md) reads them from Nina's folder, as it reads Thalia's. Each one is a
`value` fact (`origin` `app`, German `refTitle`), none of them in the exchange format's table, so
`source.json` lists them as refs of kind `metric`.

| Metric | Unit | Title in the file | Per | What counts |
|---|---|---|---|---|
| `nutrition_score` | – (0–100) | Ernährungswert | day | the score as Nina shows it, for days scored so far or final (last value counts) |
| `nutrition_final` | – (1) | Ernährungswert endgültig | day | 1 when that day's score is final (the day is over); none while today's score runs |
| `fiber_g` | g | Ballaststoffe | day | sum of the day's eaten entries with a fiber value, to 0.1 g |
| `sugar_g` | g | Zucker | day | the same for sugar |
| `saturated_fat_g` | g | Gesättigte Fette | day | the same for saturated fat |
| `sodium_mg` | mg | Natrium | day | the same for sodium, whole mg |
| `caffeine_mg` | mg | Koffein | entry | one fact per eaten entry above 0 mg, id `caffeine_mg-<entry uuid>`, at the entry's time |
| `alcohol_g` | g | Alkohol | entry | one fact per eaten entry above 0 g, id `alcohol_g-<entry uuid>`, at the entry's time |
| `first_meal` | Uhrzeit | Erste Mahlzeit | day | minutes after midnight of the day's first eaten entry of 50 kcal or more |
| `last_meal` | Uhrzeit | Letzte Mahlzeit | day | the same for the last one |
| `kcal_target` | kcal | Kalorien-Ziel | day | the day's calorie target, on logged days |
| `protein_target_g` | g | Protein-Ziel | day | the day's protein target, on logged days |

- Caffeine and alcohol add up in Thalia and Hera (aggregation `sum`); two coffees are two facts.
  A decaf with 0 mg gives none.
- **A snack after midnight**: with "Day starts at 3:00", a snack at 00:30 belongs to the evening
  before. It is that day's `last_meal` with the value 30 (the real clock), in that day's file; its
  `at` is the real time (the next calendar date).
- **Targets** as Today shows them (day type, phase, goals) – never the active-energy bonus. Only on
  logged days (something eaten, not marked "Log Is Incomplete"); none without goals; a paused day
  keeps them. A target of 0 is left out. They have no `at`.
- **The score** goes only while the setting "Show nutrition score" is on; off, the score
  facts and their refs are gone at the next pass (Thalia removes the values). Its `at` is the day's
  latest eaten entry. No unit. Today's score is the running one ("so far"), so a goal like "≥ 65" can
  tick and untick during the day; `nutrition_final` marks the days whose score is final.
- Like the six metrics: eaten entries only, never planned, skipped, deleted or from Apple Health,
  a nutrient no entry of the day has a value for is left out, a real 0 stays 0. Never a food's name.
- The switch "An Thalia liefern" covers all of them. Nina's nutrition score file for Hera
  (`<group>/Nina/hera/score.json`) has its own switch in Settings → Hera (docs/HERA.md).

## Where the files go

The shared App Group `group.at.binisoft.shared`, Nina's own folder:

```
<group>/Nina/exchange/source.json             Nina, its version, the six metrics, five checks and the 12 more metrics
<group>/Nina/exchange/days/2026-11-22.json    one file per day: that day's values
```

Nina writes only there. It may read Thalia's `<group>/Thalia/exchange/catalog.json`, but uses
nothing from it (no category choice in Nina). The App Group is a folder on one device, so Nina
writes on every iPhone, iPad and Mac it runs on – always from its synced diary, so every device
writes the same numbers.

## When it writes

- A few seconds after every change in Nina, right after changes from your other devices arrive
  through iCloud, when Nina comes to the front, at midnight and when a new diary day starts
  (Settings → Day starts at: yesterday's nutrition score is final then).
- Each time it works out the last 62 days and rewrites only the days whose numbers changed (also
  older days you edit, and both days when an entry moves to another day). A day that had values
  and now has none gets an empty file, so Thalia removes them. Files older than 62 days are deleted.
- `source.json` is written at once when the refs or Nina's version change (the first pass after
  1.6.0 writes it with the six metrics and the five checks, after 1.9.0 with the 12 more metrics;
  switching the nutrition score off or on changes the refs too), otherwise once a day.
- Writing never slows down Nina, and never shows an error – problems go to the app log
  (Settings → Diagnostics → App Log). A file that can't be written doesn't stop the others; the
  next pass tries it again.

## What never goes there

- **Apple Health**: Nina doesn't import foods, water or weights from Health. The weight Nina shows
  from Health (a scale that writes to Health) is read live and never stored, so it never reaches
  Thalia – only weigh-ins saved in Nina do. The active energy Nina reads from Health is never added.
  Should a record from Health ever exist, it is left out.
- **Demo and practice data**: not in `-Demo` launches, the tour's practice day, previews, tests,
  or when Nina runs on a temporary in-memory store.
- **Apple Watch**: the watch neither reads nor writes these files.

## Settings

Settings → **Thalia** (in German, by your choice): the switch **An Thalia liefern** (on by default),
the line "Zuletzt geschrieben: 22. Nov. 2030, 21:15" ("Noch nichts geschrieben", "Aus") and the hint
"Thalia übernimmt die Werte, sobald Thalia auf diesem Gerät geöffnet wird."

**One switch for all your devices.** It syncs through iCloud with your other settings: turn it off
on the iPhone and it is off on the iPad and the Mac too. Each device then empties its files of the
last 62 days once (Thalia removes the values) and writes nothing more – only files older than 62
days are still deleted, once a day. `source.json` stays, so Thalia still lists Nina. Turning it on
writes everything again at once on that device, and on the others as soon as they get the change
(when Nina opens or iCloud brings it). Settings → iCloud & Data → Where your data lives explains it
under "Thalia".

If you had turned it off on a device before this update, that "off" now counts for all devices
(once, the first time Nina opens there after the update).

## Decisions

1. **Thalia section in German** (your choice "B deutsch"): header "Thalia", toggle "An Thalia
   liefern", "Zuletzt geschrieben: <Datum, Zeit>" (Austrian German date) / "Noch nichts geschrieben"
   / "Aus", footer "Thalia übernimmt die Werte, sobald Thalia auf diesem Gerät geöffnet wird." The
   rest of Nina stays English. The titles inside the files are German too (Kalorien, Protein,
   Kohlenhydrate, Fett, Wasser, Gewicht) – they are data for Thalia.
2. **One switch for all devices** (your choice "immer so dass auf allen Geräten alles funktioniert"):
   stored in the synced profile as `NinaProfile.syncedSettings`, a small JSON text
   (`{"thaliaDeliver":false,"v":1}`) that later settings can join without another iCloud schema
   change. Read leniently; keys a newer Nina adds are kept when an older one writes. The old
   per-device switch (`nina.thalia.deliver`) is moved in once: an "off" there becomes the synced
   "off" when the profile has no value yet; then the old key is removed. A device without a profile
   yet (the synced one still on its way) keeps its old value until there is one. Per device stay:
   the time of the last write and "already emptied" (`nina.thalia.lastWritten`, `nina.thalia.cleared`).
3. **The day of a value is Nina's diary day** of the entry (your choice A: `LogEntry.day`,
   `WaterLog.day`, `WeightEntry.day` – it already follows "Day starts at"). `at` is the time of the
   latest record of that day that has a value for the metric (for the weight: the chosen weigh-in),
   in the device's time zone, cut to the whole second (iCloud keeps times to the millisecond, so
   rounding could differ between devices). Days after today are skipped.
4. **What counts** (your choice B): eaten entries only (`EntryStatus.eaten`, as Today's totals count
   them: not planned, not skipped, not deleted). Per metric only the entries that have a value for it
   (`NutrientValues` keeps "no value" apart from 0); a metric no entry of the day has a value for is
   left out. Water = the sum of the day's water logs (Today's water line). A record from Apple Health
   never counts.
5. **Body weight** (your choice "A am besten auch immer abgleich"): `body_weight_kg` (Thalia sums
   nothing here: the latest value of the day counts, and Nina sends one). Nina's morning rule as for
   the 7-day average (`WeightSignal`), weigh-ins 25–300 kg only, from Nina's own weigh-ins
   (`WeightEntry`: typed, watch, notification, imported) – never Apple Health samples, never
   anything read from HealthKit. Id `body_weight_kg-<day>`.
6. **Rounding**, so every device writes identical bytes: kcal and ml to whole numbers, grams and kg
   to 0.1. One value per metric and day, id `<metric>-<day>` (`kcal-2026-11-22`), kind `value`,
   `ref` = the metric, German `refTitle`, `unit`, `origin` `app`. Sums run in a fixed order, two
   weigh-ins in the same second are told apart by their id, and the facts are sorted by (`at`, `id`).
7. **Switched off, `source.json` stays** (decided): Thalia keeps listing Nina, without values.
8. **Never written** in demo (`-Demo`), the tour's practice day (`isSandbox`), from an in-memory
   or fallback store (`AppModel.keepsData`, `isStoredInMemoryOnly`), in SwiftUI previews
   (`XCODE_RUNNING_FOR_PREVIEWS`), in tests, or on the watch (App/Sources isn't in the watch target,
   and the file is `#if !os(watchOS)`).
9. **Version**: `appVersion` in `source.json` is the app's version (`CFBundleShortVersionString`,
   `MARKETING_VERSION`, 1.1.0 since the first Thalia build).
10. **Tour**: the read-only step "thalia" (since 5) stays; the new parts (weight, one switch for all
    devices) get a "What's new" step with the next tour version.

## Code

- `Packages/NinaCore/Sources/NinaCore/ExchangeFormat.swift` – Thalia's reference file, copied
  unchanged (format types, reader, dates, FNV-1a); the copy of Thalia 1.12.0 since Nina 1.6.0 (no
  own changes in it).
- `Packages/NinaCore/Sources/NinaCore/ThaliaFeed.swift` – what Nina delivers: the six metrics, the
  five checks (`Check`, `DayRule`, `checkFacts` – the coach's `DayAdherence`), the refs, the day
  values from plain records (food, water, weigh-ins with the morning rule), `source.json`, and the
  German status line.
- `Packages/NinaCore/Sources/NinaCore/ThaliaFeed+DayFacts.swift` – the metrics beyond the table
  (Nina 1.9.0, `ThaliaFeed.Extra`): day sums, caffeine and alcohol per entry, first and last meal,
  targets, the score (`scoreValues`), and `sourceRefs(score:)`.
- `App/Sources/Services/ExchangeScores.swift` – the scores of the window, read once for Thalia's
  and Hera's passes (`NutritionScoreRead`).
- `Packages/NinaCore/Sources/NinaCore/SyncedSettings.swift` – the synced settings (lenient JSON,
  unknown keys kept, versioned) and the switch rule with the move of the old device switch.
- `Packages/NinaCore/Sources/NinaCore/ThaliaExchangeWriter.swift` – writing the day files (only
  changed ones, atomically, old ones deleted) and `source.json`.
- `App/Sources/Services/ThaliaExchange.swift` – the App Group folder (on the Mac only when the
  signed app has the group), Thalia's catalog, the Darwin notification `at.binisoft.exchange.changed`,
  and `ThaliaDelivery`, which follows the synced switch and runs the passes.
- `App/Sources/Settings/ThaliaSettingsSection.swift` – Settings → Thalia.
- `Shared/Model/Models.swift` (`NinaProfile.syncedSettings`), `Shared/Store/NinaStore.swift`
  (`syncedSettings()`, `updateSyncedSettings`), `Shared/Model/Model+Core.swift`
  (`NinaSettings.synced`).
- Tests: `Packages/NinaCore/Tests/NinaCoreTests/ThaliaExchangeTests.swift` (with Thalia's fixtures),
  `ThaliaDayFactsTests.swift` (the metrics beyond the table) and `SyncedSettingsTests.swift`.

## For Bini

- **Once, before the TestFlight build with this change**: deploy the iCloud schema (the profile got
  the new field `syncedSettings`): https://icloud.developer.apple.com/dashboard → CloudKit Database →
  `iCloud.at.binisoft.nina` → Development → Deploy Schema Changes… → Deploy.
- The App Group `group.at.binisoft.shared` must be on the App ID `at.binisoft.nina` (iPhone, iPad
  and Mac share it) in the developer portal. The widgets (`at.binisoft.nina.widgets`) already use
  it; the watch doesn't need it.
- `source.json` delivers 23 refs: the six metrics (kind `metric`), the five checks (kind `habit`),
  then the 12 metrics beyond the table (kind `metric`; 21 refs while the nutrition score is hidden).
- To show the nutrition score in Thalia, Thalia's table needs `nutrition_score` (aggregation
  `last`, no unit, a weekly value as the average); `nutrition_final` tells a final day from today's
  running score; the other ten are for Hera and can stay unknown to Thalia.
- In Thalia: link a measure to `app:nina:kcal`, `app:nina:protein_g`, `app:nina:carbs_g`,
  `app:nina:fat_g`, `app:nina:water_ml` or `app:nina:body_weight_kg`; an item to
  `app:nina:habit=logged`, `…=kcal_in_band`, `…=protein_target`, `…=on_plan` or `…=water_target`.

## Answered questions

1. Switch per device or for all devices? → **for all devices** (one synced setting).
2. A metric without values on a day? → **B**: left out that day; a real 0 stays 0.
3. A snack at 1:00 with "Day starts at 3:00"? → **A**: Nina's diary day, as Today shows it.
4. `source.json` when switched off? → **A**: it stays.
5. Language of the Thalia section? → **German**.
6. The weight too? → **yes**, the morning weigh-in as `body_weight_kg`.
