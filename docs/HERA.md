# Nina → Hera

Hera (Binisoft's health app) can use two things from Nina, both on the same device, through the
shared App Group `group.at.binisoft.shared` – no network, no server, no permission prompt:

1. **The nutrition score** (docs/NUTRITION.md): Nina's own file `<group>/Nina/hera/score.json`,
   with each day's score, its parts and today's tip. Hera shows Nina's number instead of its own
   nutrition estimate. Switch: Settings → Hera → **Deliver to Hera**.
2. **Day facts**: fiber, sugar, saturated fat, sodium, caffeine, alcohol, the first and the last
   meal and the day's targets, in the day files Nina already writes for Thalia
   (`<group>/Nina/exchange/days/<day>.json`, docs/THALIA.md). Switch: Settings → Thalia → **An
   Thalia liefern**.

Agreed with Hera's session (hera/docs/SISTER-APPS.md, "Nina tells Hera"). Neither has anything from
Apple Health in it, and neither ever has a food's name.

## 1. `score.json`

`<group>/Nina/hera/score.json` – one small JSON file, at most 128 KB, the whole state: a day missing
from it has no score from Nina. Sample, byte for byte the file Nina writes for it (Hera's tests use
it): `Packages/NinaCore/Tests/NinaCoreTests/Fixtures/hera-score.json`. Shortened:

```json
{"v":1,"source":"nina","appVersion":"1.9.0","writtenAt":"2030-03-14T08:00:00+01:00","scoreVersion":2,"scores":[
{"kind":"nutrition","day":"2030-03-13","value":80,"confidence":"high","parts":[{"id":"energy","value":100,"weight":15,"en":"Calories","de":"Kalorien"}, …]},
{"kind":"nutrition","day":"2030-03-14","value":71,"confidence":"low","isRunning":true,"parts":[…],"tip":{"en":"98 g protein to go today – eggs, yogurt, fish or tofu fit well.","de":"Heute noch 98 g Eiweiß – Eier, Topfen, Fisch oder Tofu passen gut.","url":"nina://score?day=2030-03-14"}}
]}
```

| Field | What it is |
|---|---|
| `v` | 1, the format |
| `source` | `nina` |
| `appVersion` | Nina's version |
| `writtenAt` | when this device wrote it, ISO 8601 with the offset, whole seconds |
| `scoreVersion` | 2 since round 11 (1 before: without Vitamins & minerals and Variety); rises when the calculation changes (then every day is new) |
| `scores[].kind` | `nutrition` |
| `scores[].day` | Nina's diary day (it follows "Day starts at") |
| `scores[].value` | 0–100, a whole number, higher is better |
| `scores[].confidence` | `low`, `medium` or `high` – how much of the score could be judged (always `low` while the day runs) |
| `scores[].isRunning` | `true` while the day isn't over (today); Hera then uses the last finished day for its Health Score |
| `scores[].parts` | the parts that counted: `id`, `value` (0–100), `weight` (percent of the score, the parts add up to 100), `en` and `de` (at most 24 characters) |
| `scores[].tip` | only on the newest day: the one next step that helps most, `en` and `de` (at most 90 characters) and `url`, a `nina://` link that opens it in Nina |

- **Part ids**: `energy`, `protein`, `proteinMeals`, `trainingFuel`, `fibre`, `sugar`,
  `saturatedFat`, `sodium`, `fatQuality`, `vegetables`, `fruit`, `wholeGrains`, `nutsLegumes`,
  `redMeat`, `diversity`, and since score version 2 `micronutrients` (Vitamins & minerals) and
  `variety` (Variety) – the same as Hera's `NutritionPart` where both have one; Hera shows any
  part with its names and weight. The format (`v` 1, the keys and their order) didn't change.
- **The last 62 days**, sorted by day; at most one entry per kind and day. A day without enough
  logged has no entry – never a 0.
- Keys in this fixed order, no spaces, one score per line: every device writes the same bytes for the same diary.

### When Nina writes it

- Only while **Deliver to Hera** and **Show nutrition score** are both on (each one setting for all
  your devices, default on) **and** Hera's folder `<group>/Hera/` exists on this device (Hera makes
  it at its first start). Otherwise a file Nina wrote earlier is removed, with its then empty
  `hera/` folder.
- After the same triggers as Thalia's files: a few seconds after every change in Nina, right after
  changes from your other devices arrive through iCloud, when Nina comes to the front, at
  midnight and when a new diary day starts (Settings → Day starts at).
- Only when a score changed – or once a day, so Hera sees a fresh `writtenAt` every day.
- Atomically (a temporary file, then renamed). On iPhone and iPad readable from the first unlock
  after the device starts (`completeUntilFirstUserAuthentication`). Kept out of iCloud and computer
  backups: it is device-only, like Serena's sleep file.
- After every write or removal: the Darwin notification **`at.binisoft.nina.hera.changed`**.
- Never on the Apple Watch, never from the demo, the tour's practice day, previews, tests or a
  temporary in-memory store. Problems go to the app log (Settings → Diagnostics → App Log), never
  onto the screen, and never with a score or a food in them.

## 2. The day facts for Hera

In Nina's Thalia day files, next to the six metrics and the daily checks (all details in
docs/THALIA.md, "The nutrition score and the values for Hera"). Hera's reader keeps a metric it
doesn't have in the exchange format's table as `extra["nina.<metric>"]`; for these it adds up the
`sum` ones and keeps the last value of the others.

| Metric | Unit | Per | Aggregation |
|---|---|---|---|
| `fiber_g` | g (0.1) | day | sum |
| `sugar_g` | g (0.1) | day | sum |
| `saturated_fat_g` | g (0.1) | day | sum |
| `sodium_mg` | mg (whole) | day | sum |
| `caffeine_mg` | mg (whole) | eaten entry above 0, id `caffeine_mg-<entry uuid>`, `at` = the entry's time | sum |
| `alcohol_g` | g (0.1) | eaten entry above 0, id `alcohol_g-<entry uuid>`, `at` = the entry's time | sum |
| `first_meal` | Uhrzeit (minutes after midnight) | day: the first eaten entry of 50 kcal or more | last |
| `last_meal` | Uhrzeit (minutes after midnight) | day: the last one | last |
| `kcal_target` | kcal | logged day | last |
| `protein_target_g` | g | logged day | last |
| `nutrition_score` | – | scored day (also for Thalia) | last |
| `nutrition_final` | – (1) | a day whose score is final (none while today's runs) | last |

Example (made up) – a day with two coffees, a beer and a snack after midnight:

```json
{"day":"2026-11-22","facts":[
 {"id":"kcal_target-2026-11-22","kind":"value","metric":"kcal_target","origin":"app","ref":"kcal_target","refTitle":"Kalorien-Ziel","unit":"kcal","value":2250},
 {"id":"protein_target_g-2026-11-22","kind":"value","metric":"protein_target_g","origin":"app","ref":"protein_target_g","refTitle":"Protein-Ziel","unit":"g","value":152.5},
 {"at":"2026-11-22T07:15:20+01:00","id":"first_meal-2026-11-22","kind":"value","metric":"first_meal","origin":"app","ref":"first_meal","refTitle":"Erste Mahlzeit","unit":"Uhrzeit","value":435},
 {"at":"2026-11-22T08:10:00+01:00","id":"caffeine_mg-5D2E0000-0000-4000-8000-000000000001","kind":"value","metric":"caffeine_mg","origin":"app","ref":"caffeine_mg","refTitle":"Koffein","unit":"mg","value":80},
 {"at":"2026-11-22T15:30:00+01:00","id":"caffeine_mg-5D2E0000-0000-4000-8000-000000000002","kind":"value","metric":"caffeine_mg","origin":"app","ref":"caffeine_mg","refTitle":"Koffein","unit":"mg","value":60},
 {"at":"2026-11-22T19:05:00+01:00","id":"alcohol_g-5D2E0000-0000-4000-8000-000000000012","kind":"value","metric":"alcohol_g","origin":"app","ref":"alcohol_g","refTitle":"Alkohol","unit":"g","value":19.8},
 {"at":"2026-11-23T00:30:00+01:00","id":"last_meal-2026-11-22","kind":"value","metric":"last_meal","origin":"app","ref":"last_meal","refTitle":"Letzte Mahlzeit","unit":"Uhrzeit","value":30},
 …],"generatedAt":"2026-11-23T08:00:00+01:00","source":"nina","v":1}
```

- **After midnight**: with "Day starts at 3:00", a snack at 00:30 still belongs to the evening
  before. It is that day's `last_meal` with the real clock's minutes (30), in that day's file, and
  its `at` is the real time on the next calendar date. So a `last_meal` below the `first_meal` means
  "after midnight".
- **Targets** as Today shows them (day type, phase, goals), **never with the active-energy bonus**:
  Nina's calorie target already leaves Apple Health's active energy out, so Hera can add strain on
  top without counting it twice. Only on logged days (something eaten, not marked "Log Is
  Incomplete"); none without goals; a paused day keeps them; a target of 0 is left out.
- Eaten entries only: never planned, skipped or deleted ones, never anything from Apple Health. A
  nutrient no entry of the day has a value for is left out; a real 0 stays 0.

## Settings

Settings → **Hera** (under Thalia; on the Mac in the Data tab): the switch **Deliver to Hera** with
the line "Last written Dec 24, 2030 at 9:15 PM" ("Nothing written yet", "Hera isn't on this
device", "Off", or "Off while the nutrition score is hidden" – then the switch can't be turned on),
an ⓘ and a footer in plain words. The switch is one setting for all your devices
(`SyncedSettings.heraDeliver`); each device writes or removes its own file at its next pass.
Settings → iCloud & Data → Where your data lives explains it under "Hera".

## Code

- `Packages/NinaCore/Sources/NinaCore/HeraScoreFile.swift` – the format, the 62 days, the bytes.
- `Packages/NinaCore/Sources/NinaCore/HeraScoreWriter.swift` – write (only changed, or once a day),
  remove, Hera's folder, the status line.
- `Packages/NinaCore/Sources/NinaCore/ThaliaFeed+DayFacts.swift` – the day facts (`ThaliaFeed.Extra`).
- `App/Sources/Services/HeraDelivery.swift` – the passes, file protection, backups, the
  notification; `App/Sources/Services/ExchangeScores.swift` – one score read for Thalia's and
  Hera's passes; `App/Sources/Settings/HeraSettingsSection.swift` – Settings → Hera.
- Tests: `HeraScoreFileTests.swift`, `HeraScoreWriterTests.swift`, `ThaliaDayFactsTests.swift`.

## Not in this version

- Hera's way back (`<group>/Hera/sisters/scores.json`: recovery, strain, sleep …) – a later round.
- The parts of the score as day facts: Hera gets them in `score.json`.
