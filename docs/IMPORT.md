# Nina – import and export

**Set up everything at once:** ⋯ → Create… → Import My Data → **Set Up Nina with Your AI** → **Copy
Prompt** (on the Mac: Create in the toolbar → Import My Data). Paste it into ChatGPT, Claude or any AI, add a few
lines about you (age, height, weight, goal, training, meal times) and the foods and meals you eat
(product names, label photos, your own dishes), and paste its whole answer back. It writes up to
four CSV blocks – goals & settings, foods, meals & recipes and (if you give one) your weight and
body history – and Nina imports them together, settings first, with a preview of every change.

Each format also works on its own: in Settings → Import & Export (or ⋯ → Create… → Import My Data),
under **Formats & Prompts**, tap the format (Foods, Diary …), then **Copy Prompt**: paste the prompt into any AI
together with your data – photos of nutrition labels, product names, notes, screenshots, another
app's export (Yazio, MyFitnessPal …) – and paste the CSV it writes back into Nina. Nina shows a
preview first; nothing changes until you tap Import. Everything is read on the device.

Importing the same file again **updates instead of duplicating**, and changes only what the file
changed. Rows Nina exported carry their record's own id, so they find it again; rows without one –
or with an AI's own numbering 1, 2, 3 … – are matched by their content: a food by name and brand
(also against the foods you made yourself), a diary row by date, meal, food and amount. A column
the file doesn't have, an empty nutrient cell and differences from rounding never change anything
(write 0 to clear a nutrient); in a food row without Nina's id, an empty cell keeps what Nina has
(a favourite, tags, a barcode). The exports use the same formats and hold every value Nina stores –
every nutrient a food or entry has at full precision, the diary's meal names and portions – so
you can export, edit and import again, and only what you changed changes. Edit in **Numbers**; in
**Excel** use Data → From Text/CSV with the barcode column set to Text (opening the file directly
turns 13-digit barcodes into `5.2E+12`; Nina leaves such barcodes out and says so).

| Format | One row per | Nutrition values | Header |
|---|---|---|---|
| Goals & settings | setting | – | `setting,value` |
| Foods | food | per 100 g (or 100 ml for drinks) | `id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes` |
| Diary | thing eaten | totals of that row | `id,date,time,meal,food,brand,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,note,status` |
| Meals & recipes | ingredient | totals of that ingredient | `recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes` |
| Weight & body history | moment (a weigh-in, a tape session or a scan) | – (kg, cm and %) | `date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note` |

The exports add a column for every other nutrient a row has (`monounsaturated_fat` …
`caffeine_mg`, and `sodium_mg` next to `salt`) and, in the diary, `base` (`ml` or `serving`) when
an entry isn't in grams. Their files start with a byte order mark, so Excel shows umlauts right.

**Getting files in**: paste the AI's answer (on iPhone and iPad **Paste** pastes and previews in one
tap), choose a file, or drop a CSV or text file on Import & Export (Mac and iPad). A loaded file
shows as "name · 1,204 rows" with a button to clear it. **Getting files out**: each export has
Save as File, Share and Copy (on the Mac side by side: Export … (CSV)…, the share button and Copy CSV).

A file with several parts – an AI's answer with foods and meals & recipes – is read the same way
whether you paste it, choose it or drop it: each part starts with its header line, and Nina finds
the next part at its header (after an empty line, or right after the last row). Files written on
Windows or by a script (line ends CR LF) work the same as any other.

## From the clipboard – Import CSV

**Copy, open, import:** copy the CSV your AI wrote (its whole answer is fine), then open Nina. When
the clipboard holds one of Nina's files, **Import CSV** opens by itself with the preview – tap
**Import** (one Undo takes it back). On the Mac it happens when you switch to Nina.

- Nina only offers it for text that is clearly one of its files: every part starts with a header of
  Nina's formats (four or more of its columns, or `setting,value`), has at least one row, and the
  parts are most of the text. A message that only quotes a header – one of Nina's prompts, a recipe
  with commas – is never offered.
- Nina looks only when the clipboard changed since it last looked, never at its own copies (a
  prompt, an export) and never at a copied link or picture, and offers each text once. Everything is
  read on the device; only the formats and the number of rows go to the app log.
- Not over another open sheet or the tour: then it waits until you come back to Nina next time.
- **iPhone and iPad** ask "Allow Paste?" the first time text from another app is read. To stop the
  question: Settings → Apps → Nina → **Paste from Other Apps** → **Allow**.
- To turn it off: Import CSV or Import & Export → **Check the Clipboard When Nina Opens** (this
  device only).

**Import CSV any time:** iPhone and iPad: Today → ⋯ → **Import CSV…**; Mac: File → **Import CSV…**
(⌥⌘I); or the link `nina://import` (Shortcuts, "Open URL"). Tap **Paste** (or ⌘V, a dropped file, or
Choose File…), check the preview, Import. **All Import & Export Options** at the bottom opens the
full hub (prompts, formats, exports, backups, the AI Package).

## AI Package – ask, add photos, one file back

The easiest way to get your foods into Nina without typing – and to have the AI fill or plan your
days: ⋯ → Create… → **AI Package** (on the Mac also File → AI Package…, or the top of Import &
Export). One screen, three steps:

1. **Ask and add.**
   - **What should the AI do?** Write it in your own words – "Plan the next 3 days, high protein,
     no fish", "Fill the missing meals of today, I have 40 minutes to cook" – or tap a suggestion:
     **Fill Today** (the missing meals of today), **Tomorrow** (plan tomorrow), **Next 3 Days**,
     **This Week** (today through Sunday; on Saturday and Sunday the week ahead too) or
     **Yesterday** (log what I ate). A suggestion fills in its words and its days; your own words
     stay when you tap another one. Under it are the days: **From** (the first day) and how many
     (1 to 14). Days from a month back to a month ahead work – past days for "log what I ate". A
     suggestion keeps its days fresh ("Tomorrow" is always tomorrow); days you set yourself stay on
     their dates. ⓧ clears the request (with Undo). A request alone is enough: photos and notes are
     optional.
   - **Photos and notes.** **Take Photos** (iPhone and iPad: the camera stays open, one photo
     after the other, ✕ when you're done), **Choose Photos** (several at once; on the Mac **From
     Photos**), on the Mac also **From Files…** or drag image files onto the list; **Add a Note**
     for things without a photo, e.g. "every weekday: 50 g oats, 150 g Greek yoghurt, 1 banana,
     10 g chia seeds". Each
     photo or note has a kind – **Package label** (the default for photos), **Food**, **Recipe** or
     **Usual meal** (the default for notes) – and a note field for what it is and the amounts. Swipe
     left (Mac: the − button or right-click) to remove one; Undo brings it back. Photos keep their
     full size and quality – only their location and camera details are left out (a JPEG keeps its
     own picture; HEIC photos, the iPhone's usual format, become a full-size JPEG at 95 %, because
     not every AI reads HEIC).
   - Everything here – the request too – stays on this device (not in iCloud, not in Nina's
     backups) until you remove it.
2. **Download AI Package.** Makes `Nina AI Package 2030-01-07.zip` and opens the share sheet
   (ChatGPT, Save to Files, AirDrop …); on the Mac a save panel (Share… is next to it). **Copy the
   Message** copies the line to send with it, with your request and its days: "Here is my Nina AI
   package. My request: Plan the next 3 days. Days: Thu 10 – Sat 12 Jan. Open README-for-AI.md in
   the zip and do exactly what it says. Answer with one CSV file." The zip holds:
   - `README-for-AI.md` – the whole task for the AI, so it needs nothing else. With a request it
     starts with it, word for word, then one line per day – "Thursday 2030-01-10 · Gym day:
     Breakfast logged (420 kcal); Lunch, Dinner, Snacks empty; 1,980 kcal left of 2,400; 112 g
     protein left of 140; water 750 of 3,000 ml." – and what to do: **add only what is missing**,
     never write, change or remove an entry you have, fit each day to its goals, leave a skipped
     meal empty, use Nina's foods and your meals and recipes, define a new food first (part 1, values
     per 100 g), and write days ahead as planned. Then what to make of each kind of photo or note
     (a label becomes a food with the label's values per 100 g; a food photo a food with typical
     values marked "estimated"; a recipe a recipe; a usual meal a saved meal with each part's usual
     amount), to use the names Nina already has instead of making duplicates, never to invent
     brands, to ask nothing back, and the exact answer format with an example of each part;
   - `days/days.csv` (with a request) – one row per day: day type, the goals (kcal, protein,
     carbs, fat, fiber, water), what is eaten and planned, kcal and protein left, water so far and
     the meals still empty. The goals are your plan's: nothing read from Apple Health (no active
     energy, no Health weigh-ins) is in the package;
   - `days/diary.csv` (with a request) – every entry those days have, eaten, planned or skipped, in
     the diary format below (without ids – the AI never writes them again);
   - `items.csv` – one row per photo or note: file, kind, note, when you added it (only with photos
     or notes);
   - `photos/01.jpg` …;
   - `inventory/` – what Nina already has: `my-foods.csv` and `meals-and-recipes.csv` (the same as
     the exports), `built-in-foods.csv` (Nina's 1,081 basic foods with their English and German
     names, aliases, values per 100 g or 100 ml and portions) and `settings.csv` (goals, meals and
     meal times, for context).
3. **Import the answer.** The AI answers with one file, `nina-import.csv`: your new foods, one
   empty line, your meals & recipes, one empty line, then the diary rows for your days (each part
   only when it has something). **Choose the CSV File…**, share the file to Nina from the AI's app,
   drop it on the window (Mac, iPad), or copy the answer and tap **Paste**. You get Import &
   Export's preview, headed "Adds 9 entries on 3 days · 2 already there · 1 new food", then each
   day with what it adds by meal and one line "Already there: …". Nothing changes until you import,
   and one Undo takes it all back. Ingredients and diary rows Nina knows (built-in foods, your
   foods, your meals and recipes, the new ones of the same answer) get Nina's values for that
   amount. Afterwards Nina asks "Remove the 12 photos you sent?" – **Remove** (with Undo) or
   **Keep** them to send them again.

**The answer only adds.** An answer from the AI Package – opened from its screen, or a file named
`nina-import.csv` (also "nina-import (1).csv") opened anywhere – never changes or removes an entry
you logged:

- a diary row with the same day, meal, food and amount as an entry you have is **already there**
  and left out – the food by its name, or by the food it means ("Rolled oats" finds the entry you
  logged as "Haferflocken"); the amount in its unit ("0.15 kg" is the 150 g pot, "2 slices" is
  2 × slice). Each entry counts once: two coffees in the answer and one in your diary add one;
- a row that would change one of your entries is left as it is;
- a row whose food Nina doesn't know (no values, no food of that name) is left out ("not found");
- rows on a day ahead come in **planned** unless the row says eaten; today and earlier, eaten
  unless it says planned.

A usual meal arrives as a saved meal: one tap in search logs all its parts at their usual amounts.

## Back up everything

iCloud sync keeps your iPhone, iPad, Mac and Apple Watch the same – but it isn't a backup: a
deletion, a bad import or "Delete data" in iCloud settings reaches every device. Settings →
Import & Export → **Back Up Everything…** (on the Mac also File → Back Up Nina… ⇧⌘B, which starts it
right away) saves one folder,
`Nina Backup 2030-01-07`, wherever you choose – Files, iCloud Drive, a USB stick or your Mac:

- `manifest.json` – what's inside (format version, date, device, counts);
- `records.jsonl` – every record Nina keeps in iCloud, one per line, with its id and dates: diary,
  foods (also personalised and hidden catalog foods), meals & recipes, water, weigh-ins, routines,
  goals & plan (the whole coach plan, and the settings for all your devices such as Thalia's
  switch), measurements, day marks (day types, checks, check-ins,
  phase decisions) and Recently Deleted;
- `photos/` – your progress photos as JPEG files (switch **Include Progress Photos** off for a
  small backup). They are written a few at a time, so a backup with a year of photos never holds
  them all in memory.

Nothing from Apple Health is in it (Nina stores none), and nothing that only lives on one device
(reminder settings, the record of what Nina wrote to Health). Import & Export shows when this
device last saved a backup.

### Automatic backup every week

Settings → Import & Export → Automatic Backup → **Back Up Automatically Every Week**. It is on by
default on iPhone and off on iPad and Mac (they usually hold the same data); the switch is per
device and isn't synced.

- **When**: at most once every 7 days, in the background shortly after you open Nina (after its
  first iCloud sync). Nothing waits for it, and an empty Nina (a new device before iCloud has
  brought your data) saves nothing. **Back Up Now** saves one right away.
- **What**: the same folder as Back Up Everything, `Nina Backup 2030-01-07`, with the photos when
  **Include Progress Photos** is on – but not while **Lock Photos with Face ID** is on, because the
  folder would show them without Face ID (Back Up Everything still includes them when you save one
  yourself).
- **Where**: on iPhone and iPad in Nina's own folder – the Files app → On My iPhone (On My iPad) →
  Nina (**Show in Files**). On the Mac in Nina's own folder in its container (**Show in Finder**).
  **Choose Folder…** sends them to a folder you pick instead, e.g. iCloud Drive → Nina, so they
  are safe even if the iPhone is lost; Nina saves one there right away so you see it works. If
  that folder can't be opened later (deleted, a drive not connected), the backup goes to Nina's
  own folder and Import & Export says so. **Use Nina's Own Folder** switches back.
- **How many**: the last 4 automatic backups in a folder stay; older ones are removed after a new
  one was saved. Only folders the automatic backup of that device made are ever removed – never
  one you saved yourself or renamed. When a lot went missing (the newer backups hold less than
  half of an older one), that fuller backup is kept too, until the newer ones are about as full
  again.
- **When it doesn't work** (full device, folder gone), Import & Export says why in plain words and
  Nina tries again a few hours later. If there has been no backup for two weeks, one short message
  says so.
- **The list**: under the switch, **Backups on This iPhone** (iPad, Mac) shows every automatic
  backup this device saved, newest first, with its date, size and folder; the newest says
  **Latest**. The ⋯ button next to one (or a long press, on the Mac a right-click):
  - **Restore…** opens the restore preview for that backup – the same as Restore from Backup…
    below: only what is missing is added, and one Undo takes it back.
  - **Show in Files** (Mac: **Show in Finder**) opens its folder. If Files can't jump there (a
    folder of another app), a message says where to find it.
  - Nina keeps the last 4 by itself. To delete one sooner, delete its folder in Files (Mac: the
    Finder).
  - A backup you deleted in Files or the Finder says "Not in … any more"; **Remove from List**
    takes it off (with Undo). Nothing is deleted then.

  Backups you saved yourself with Back Up Everything aren't in the list – restore those with
  Restore from Backup….

**Restore from Backup…**: choose the folder (an automatic one: On My iPhone → Nina → `Nina Backup …`,
or in the folder you chose – quicker from the list above). The preview lists per kind what is in the backup,
what is new and what is already here. Nothing Nina has is changed or deleted – only what is missing
is added, with its original dates, so the links between diary, foods, recipes, routines, check-ins
and photos stay intact. Things deleted more than 30 days before the backup stay out. If your goals
& plan differ from the backup's, yours stay unless you switch on **Use the Backup's Goals & Plan**.
One Undo takes the whole restore back (what it added goes to Recently Deleted).

- **New device? Let iCloud finish first.** iCloud tells records apart by its own ids, not Nina's,
  so a record restored while iCloud is still bringing the same one down would show up twice (every
  diary entry, weigh-in and food). Until iCloud has synced since Nina opened – or while it catches
  up after a long break, like a Mac asleep for a week – the preview says "iCloud is still bringing
  your data to this device" and **Restore** waits; it turns on by itself when iCloud is done. When
  iCloud reports a problem, the preview says so (Settings → iCloud & Data says why). **Restore
  Anyway** is there for a device that really won't sync. Without iCloud (or signed out) Restore
  runs at once.
- **Restore checks again**: tapping Restore looks at what Nina has at that moment, so whatever
  iCloud brought since the preview isn't added a second time ("Nothing to restore – Nina has
  everything in this backup" when it brought it all).
- **Big backups**: the records are added in batches in the background with a progress bar, the
  photos a few at a time, so Nina stays responsive and never holds every photo at once. If a batch
  can't be saved, the restore stops there: what it added stays (Undo takes it back), and restoring
  again adds the rest.
- **The message** says what happened: "Restored 1,204 records · goals & plan · 2 photos missing",
  or "Goals & plan restored" when only the goals & plan changed.

**What the CSV exports cover**: goals & settings with the plan, foods, diary, meals & recipes and
the weight & body history – not photos, water, check-ins, day types, daily checks or routines. For
everything, use the backup.

## Goals & settings

Two columns, one row per setting; only the settings in the file change. The full list with allowed
values is in the prompt below (`SettingsCSV.keys` in NinaCore).

- **Body data** (`sex`, `birth_year` or `age`, `height_cm`, `weight_kg`, `activity`, `goal`,
  `rate_kg_per_week`, `macro_split`) recalculates calories and macros exactly like Settings → Goals &
  Plan (Mifflin–St Jeor, activity factor, ±7,700 kcal per kg). `weight_kg` is also logged as today's
  weight.
- **Fixed numbers** (`calories`, `protein_g`, `carbs_g`, `fat_g`, `fiber_g`, `sugar_max_g`,
  `saturated_fat_max_g`, `salt_max_g`, `water_ml`) win over the calculation. Calories without macros
  keep the current split (or use `macro_split`, also as percent: `30/40/30`).
- **Repeated numbers**: when a file repeats your current calories and grams (an AI copied your
  whole settings back) and changes your goal, pace, body data or macro split, the calories and grams
  are calculated again for the new numbers, and the preview says so in orange when the calories
  change. To keep fixed calories, import `calories` on its own. The prompts tell the AI not to copy
  them.
- **A third column** (a comment or reason next to the value) is fine: only the `value` column is
  read. The `setting,value` line itself may be missing too.
- **Training days** (`training_days` = `mon;wed;fri` or `none`, `training_extra_kcal`) add calories on
  those weekdays, 70 % carbs and 30 % protein. With a coach plan, day types do this (see below).
- **Meals** (`meals` = `Breakfast 07:30 🥐;Lunch 12:30 🥗;Jause 10:00`): `Frühstück`, `Mittagessen`,
  `Abendessen`, `Jause` map to the standard meals; other names become own meals.
- **Preferences**: `food_names` (english/german), `day_starts_at`, `water_glass_ml`,
  `add_burned_calories` (none/half/all), `focus_nutrients`. Nina always uses kcal: an `energy_unit`
  row in an older file is read and left out (no change in the preview), and the export no longer
  writes it.
- **Body values** (`body_fat_percent` with `body_fat_method`, and `neck_cm`, `chest_cm`, `arm_cm`,
  `waist_cm`, `waist_narrow_cm`, `hip_cm`, `thigh_cm`, `calf_cm`) become today's baseline: one
  body-fat record (method `estimate` unless the file says otherwise) and one tape record. Each value
  is listed in the preview with its own switch; switch one off and it isn't saved. The methods are
  `dexa`, `bodpod`, `bia_pro` (InBody …), `scan_3d` (a 3D body scanner), `scale`, `skinfold`, `navy`
  (tape) and `estimate`. Values with a date in the past belong in the weight & body history below.
- **`note`** rows: advice from a plan that isn't a setting (training, recovery, timing). They are
  kept in the coach plan and shown there.
- **`not_supported`** rows: only real wishes – something you want Nina to do that no row covers.
  The preview lists them under "Not supported".
- Settings → Import & Export → Formats & Prompts → **Goals** → **Export Goals & Settings
  (CSV)** writes the same format, including
  the whole coach plan. So do **Export Goals & Plan** and **Copy Export** at the bottom of Settings →
  Goals & Plan → My Plan. Their `weight_kg` is your latest weigh-in typed in Nina; a weight from
  Apple Health goes in only when "Include Apple Health weights" (My Plan, iPhone and iPad) is
  switched on. The same holds for the prompts that carry your current settings.

## Coach plan

The same `setting,value` file can carry a whole plan: dated phases, calorie cycling by day type,
body measurements, the weekly check-in, supplements, protein per meal, a long-term goal and notes.
Keys are read like every setting (`.`, spaces and `-` become `_`, upper or lower case), so
`phase.1.gym.calories`, `Phase 1 Gym Calories` and `phase_1_gym_calories` are the same row. Ids
(`gym`, `creatine`, the phase number) are lowercase letters and digits.

| Rows | What they set |
|---|---|
| `day_type.<id>.name`, `.emoji`, `.days` (`mon;wed;fri`, `flexible` or `default`), `.per_week`, `.workouts` | Up to 4 kinds of day with their own targets. Exactly one is the default (all other days). Gym, tennis and rest get an emoji by themselves. |
| `phase.<n>.name`, `.goal`, `.start`, `.end`, `.rate_kg_per_week` (`0.15-0.25`), `.rate_percent_per_week`, `.review_weight_kg` (`82-83`), `.target_weight_kg`, `.target_body_fat_percent`, `.max_waist_gain_cm`, `.body_fat_ceiling_percent`, `.note`, `.remove` (`yes` deletes the phase) | Dated phases. Dates are `YYYY-MM-DD` or `YYYY-MM` (a start becomes the 1st, an end the last day of the month); `~` or "about" in front marks them as approximate. `.body_fat_ceiling_percent` is optional and only for gain phases: when your body fat reaches it, Nina suggests reviewing the phase (`0` or no row = off). |
| `phase.<n>.calories`, `.protein_g`, `.carbs_g`, `.fat_g`, `.fiber_g`, `.water_ml`, `.macros_g` (`160/328/72`) | A phase's baseline targets (for a later phase – the current phase uses the flat rows). |
| `phase.<n>.<day type>.calories`, `.macros_g`, `.protein_g`, `.carbs_g`, `.fat_g`, `.fiber_g`, `.water_ml` | Targets of one day type in that phase. Missing values come from the baseline; calories without carbs keep protein and fat and give carbs the rest. |
| `check.<id>.name`, `.emoji`, `.dose`, `.when` (a meal, `08:00` or `anytime`), `.days` (`daily`, weekdays or day-type ids), `.optional`, `.remind`, `.affects_weight` | Daily checks such as a supplement (`supplement.<id>.*` works too). A new check gets a reminder unless `.remind` is `no`; a check you already have keeps its setting. Creatine is marked "affects weight" by itself. |
| `measure.weigh_in` (`daily 07:00`), `.morning_until`, `.weekly` (`waist`), `.full` (`waist;chest;arm;thigh;hip`), `.full_every_weeks`, `.body_fat_every_weeks`, `.body_fat_method`, `.side`, `.thigh_mark`, `.two_readings` | The measuring routine. |
| `checkin.day` (`mon`), `.adjust_after_weeks` (`2-3`), `.step_kcal` (`100-150`), `.lock_days` | The weekly check-in and calorie adjustments (`check-in.*` works too). |
| `long_term.weight_kg`, `.body_fat_percent`, `.waist_cm`, `.date`, `.note` | The long-term goal, separate from the current phase's target weight. A new goal weight or body-fat goal counts from the day you import it; importing the same goal again keeps its day. |
| `meal_protein_g` (`35-45`), `protein_meals` (`4` or `breakfast;lunch;snack;dinner`) | Protein per eating occasion. |
| `note` (one row each) | Plan notes. |

**Workouts** (`day_type.<id>.workouts`, for example `day_type.tennis.workouts,tennis` or
`day_type.gym.workouts,strength`): the Apple Health workouts that suggest this day type on iPhone
and iPad (see [HEALTH.md](HEALTH.md)), separated by `;`. Upper or lower case, spaces or `_`, and
accents don't matter (`Fußball` = `fussball`). Nina knows these words:

- `strength` (also `strength_training`, `gym`, `weights`, `lifting`, `kraft`, `krafttraining`;
  `functional` for functional strength), `core`, `hiit` (`intervals`), `crossfit`, `cardio`
- `tennis`, `table_tennis` (`ping_pong`, `tischtennis`), `badminton`, `squash`, `pickleball`,
  `racquetball`, `football` (`soccer`, `fussball`), `basketball`, `volleyball`, `golf`
- `running` (`run`, `jogging`, `laufen`), `cycling` (`bike`, `biking`, `cycle`, `radfahren`, `rad`),
  `swimming` (`swim`, `schwimmen`), `walking` (`walk`, `gehen`), `hiking` (`hike`, `wandern`),
  `rowing` (`row`, `rudern`), `elliptical` (`crosstrainer`), `stairs`
- `yoga`, `pilates`, `stretching`, `dance` (`dancing`, `tanzen`), `jump_rope`, `boxing`,
  `kickboxing`, `martial_arts`, `climbing` (`bouldering`, `klettern`), `skiing` (`ski`, `langlauf`),
  `snowboarding`

Apple Health's own names work too (`traditional_strength_training`, `high_intensity_interval_training`,
`stair_climbing`, `flexibility` …). Other workouts don't suggest a day type.

How an import changes the plan:

1. **A group replaces the whole group.** If the file has any `day_type.*` rows, the day types become
   exactly those in the file; the same for `phase.*`, `check.*` and `note`. The preview lists what is
   removed. A phase that keeps its number keeps its history (when it was started, earlier targets).
   **A phase that has already started (running or done) stays** when the file leaves it out – its
   history judges your past days – and the preview says so in orange; `phase.N.remove,yes` deletes
   it. A file with only `remove` rows leaves the other phases as they are. Planned phases that
   haven't started are replaced. `long_term.*`, `measure.*`, `checkin.*` and the protein rows change
   only the values in the file.
2. **Setting up a plan.** The first file with day types or phases turns the current goal into a plan
   (training days become a "Training" day type plus "Rest", the goal one open-ended phase from today),
   then applies the file.
3. **Flat rows belong to the current phase.** `goal`, `rate_kg_per_week`, `target_weight_kg` and
   `calories`, `protein_g`, `carbs_g`, `fat_g`, `fiber_g`, `water_ml` are the running phase's values
   (its baseline targets). Without a running phase they work as before. A maintain phase has no
   pace: `rate_kg_per_week` doesn't change it (its own `phase.N.rate_kg_per_week` row does), and the
   export writes `phase.N.rate_kg_per_week,0` for it.
4. **New targets start today.** Changed targets of a running phase become a new set from today, so
   earlier days keep theirs. They also replace a change planned for a later day (for example a
   check-in adjustment applied "from tomorrow"); the preview says so in orange. A planned phase gets
   its targets from its start. A phase the file starts with a start before today keeps, for the days
   up to yesterday, the targets those days had; its own targets start today.
5. **A start today or earlier counts as "Start".** Importing a phase whose start has come starts it;
   of several, the one that started last runs and the earlier ones end the day before. A phase that
   was already planned with the same start is left for the "phase starts today" card.
6. **`training_days`** still works without `day_type` rows (it becomes the "Training" and "Rest" day
   types once there is a plan); next to `day_type` rows it is skipped with a note.
7. **Checks in orange**: macros more than 5 % off the calories, overlapping phase dates (trimmed), a
   day-type id that doesn't exist, rates outside 0.05–1 kg (or 1.5 %) per week, more than 4 day types,
   a body-fat ceiling on a phase that isn't a gain phase (left out).

Example (made-up numbers):

```csv
setting,value
weight_kg,80
goal,gain
rate_kg_per_week,0.15-0.25
target_weight_kg,83
calories,2600
protein_g,160
carbs_g,328
fat_g,72
body_fat_percent,20
body_fat_method,estimate
waist_cm,88
meal_protein_g,35-45
protein_meals,4
long_term.weight_kg,78
long_term.body_fat_percent,14
day_type.gym.name,Gym
day_type.gym.days,mon;wed;fri
day_type.tennis.name,Tennis
day_type.tennis.days,flexible
day_type.tennis.per_week,2
day_type.rest.name,Rest
day_type.rest.days,default
phase.1.name,Lean gain
phase.1.goal,gain
phase.1.start,2030-01-07
phase.1.end,~2030-05-31
phase.1.rate_kg_per_week,0.15-0.25
phase.1.review_weight_kg,82-83
phase.1.gym.calories,2600
phase.1.gym.macros_g,160/328/72
phase.1.tennis.calories,2800
phase.1.tennis.macros_g,160/378/72
phase.1.rest.calories,2400
phase.1.rest.macros_g,160/278/72
phase.2.name,Fat loss
phase.2.goal,lose
phase.2.start,~2030-06
phase.2.end,~2030-08
phase.2.target_weight_kg,78
check.creatine.name,Creatine monohydrate
check.creatine.dose,3-5 g
check.creatine.when,breakfast
check.creatine.optional,yes
measure.weekly,waist
measure.full,waist;chest;arm;thigh;hip
checkin.day,mon
checkin.adjust_after_weeks,2-3
checkin.step_kcal,100-150
note,An extra gym session counts as a gym day: pick Gym on that day.
```

## The preview, Undo and coach reminders

A goals & settings file opens a preview grouped the way the plan is built: **Body · Targets · Day
types (3) · Phases (2) · Daily checks (1) · Measuring · Check-in · Long-term goal · Notes ·
Preferences · Not supported** (a group shows only when the file changes something in it; the
number is how many there will be).

- Each line reads "old → new", just the new value, or "removed". Everything Nina wants you to look
  at (macros that don't add up, overlapping phases, an unknown day type, a planned change that the
  file replaces) is listed in orange at the top.
- **Body values have a switch each** (body fat and every tape site). Switch one off and it isn't
  saved; the rest of the file still imports.
- **Import** is only active when the file changes something. Afterwards a message says what
  changed, and its **Undo** puts back everything the import touched: your goals and settings, the
  whole plan, the body values and the weight it logged. When the same import also brings foods,
  diary entries or meals & recipes, that one Undo takes them back too: new ones go to Recently
  Deleted, changed ones get their old values.
- **Foods, diary and meals & recipes**: an update line says what it replaces ("was Greek yogurt 2%
  · 73 → 63 kcal per 100 g"); a meal or recipe lists each ingredient Nina looks up ("Oats → Oats,
  rolled · Kidney beans → not found"). One that has an ingredient Nina can't find is listed in
  orange and not saved, rather than saved lighter than it is.
- **A corrected food reaches your meals**: when an import (or an AI Package answer) updates one of
  your foods, the saved meals and recipes that use it get its new values for their amounts – the
  message says so ("Imported: 0 new, 1 updated · also in 2 meals") and the same Undo puts them
  back. The food editor does the same ("Updated “Greek yogurt” · also in 2 meals", with Undo), and
  so does **Reset to Built-in Values** on a built-in food you changed: your meals get the built-in
  values back. Diary entries you already logged keep their values.
- **Diary rows, day by day**: a diary file of up to two weeks shows each day with what it adds by
  meal ("Lunch · 150 g · looked up: Chicken breast, roasted · planned"), what it can't find in
  orange and one line "Already there: Rolled oats, Banana". A row with the same day, meal, food and
  amount as an entry you have is **already there** and isn't added again – in every import, so
  importing the same file twice never doubles your diary. A row without a status on a day ahead
  comes in **planned**; up to today, **eaten**. Longer files (a year's export) show the usual list.
  An AI Package answer **only adds** (see AI Package above); any other diary file still updates the
  entries whose id it has (an export edited in Numbers), as before.
- **Diary rows and Apple Health**: when this device writes your meals to Apple Health and the file
  has rows from the last 14 days, the preview asks **Also write these to Apple Health** – off by
  default, because rows from another app (Yazio, MyFitnessPal …) are usually in Health already.
  Rows imported where the switch isn't shown (on the Mac, with Meals and nutrients off, or only
  older rows) are never written to Health – not later by the iPhone either.
- **Day starts at** (Settings): a diary row or weigh-in at 00:30 with the day starting at 3:00
  belongs to the end of its day, as when you log it – so an export imported again comes back
  exactly the same.
- **Only what the file needs is read**: a diary file is matched against the entries with its ids
  and on its days, not your whole diary, so even a big diary previews quickly.
- The first import that sets up a plan asks once: **"Turn on coach reminders?"** (Turn On / Not
  Now). You can change them any time in Settings → Reminders → Coach.
- **Imported checks remind you** (a supplement at its meal or time) unless the file says
  `check.<id>.remind,no`. A check you already have keeps its reminder setting, and a check you add
  yourself in My Plan gets a reminder too (switch off **Remind me** on the check).

## Copy for My AI

Settings → Goals & Plan → My Plan → **Copy for My AI** puts a plain text on the clipboard for your
AI (nothing is sent anywhere by Nina):

- about you (age, height, sex, activity) and your plan: phases, day types with their targets,
  checks, protein per meal, the measuring routine and the long-term goal;
- the last four weeks, one line each: average morning weight, pace, average calories per day type
  against the target, protein days and protein meals, checks, waist and that week's check-in;
- the latest full tape set and body fat by method (the tape estimate included), and your plan's notes;
- your current settings file, and at the end: "If you suggest changes, answer only with a
  setting,value block using these keys" with the key table.

Paste it into your AI with your question. Its answer is a goals & settings block you import as
above, with the preview and Undo. Weigh-ins from Apple Health are only included when "Include
Apple Health weights" is switched on (iPhone and iPad; off by default).

## Weight & body history

Past weigh-ins, tape measurements and body-fat results – an old spreadsheet, another app's export,
or a DEXA, InBody, Bod Pod or 3D-scan report – come into Nina with this format: ⋯ → Create… →
Import My Data → **Body** (Mac: File → Import My Data… → Body), or **Import History…** in Progress →
Body → All measurements → Import & Export. Copy the prompt, give it to your AI together with your
data (a photo or PDF of the report works), and paste its answer back. The setup prompt asks for it
too, as its fourth block.

```csv
date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note
2030-01-07,07:10,78.4,,,,,,,,,,,84.5,,,,,,,,morning;fasted,
2030-01-20,09:30,78.6,19.8,dexa,Hologic Horizon,60.1,15.6,2.9,,,,,,,,,,,,,morning;fasted,Visceral fat 410 g
2030-02-03,,,21.5,scan_3d,Styku,,,,,100.5,35.2,,83.6,,98,57.5,37,,,,,
```

- **One row = one moment**: a weigh-in, a tape session or a scan. A row may have only a weight,
  only tape values, only body fat, or any mix; Nina makes up to three records of it – a weigh-in,
  a tape session and a body-fat value.
- **Time**: a row without a time counts as 07:00. A time in the date cell works too
  (`2030-01-07 07:15`).
- **Conditions** (`morning`, `fasted`, `later`, `after_training`, `late_heavy_meal`, `high_salt`,
  `alcohol_yesterday`, `sick`, `menstrual_phase`, `not_fasted`, separated by `;`): without them Nina
  goes by the time, like the measure sheet – before your morning cutoff (11:00 unless you change it)
  a reading counts as morning and fasted, after it as later. Only morning, fasted readings without
  an exception count for trends ([BODY.md](BODY.md)). Salty, late meal, alcohol, ill and period
  become a weigh-in's reason.
- **Body fat**: `body_fat_method` is `dexa`, `bodpod`, `bia_pro` (InBody and other professional
  machines), `scan_3d` (a 3D body scanner: Styku, Fit3D …), `scale` (smart scale), `skinfold`,
  `navy` (tape formula) or `estimate`; words like "DXA", "InBody 770" or "Styku 3D scan" work too.
  Without a method the value is saved as an estimate, and the preview says so. `device` keeps each
  machine its own series. Lean, fat and bone mass are kept as the report gives them; a weight with
  a smart scale's body fat (and no masses) stays one weigh-in with its body fat.
- **Unknown numbers go to the note**: a column Nina doesn't know (visceral fat, skeletal muscle
  mass, BMR …) is kept in that row's note, for example "Visceral fat: 8", so nothing from a report
  is lost.
- **The preview** counts what will be added ("12 weigh-ins · 4 tape sessions · 2 body-fat values to
  add · 3 already saved") with a line per record. Rows Nina can't read – a date it doesn't
  understand, a value that looks like a typo, a day in the future – are listed in orange and left
  out.
- **Importing again adds nothing**: a row Nina already has (the same file again, or the same
  values on the same day) counts as "already saved". Nothing you have is changed.
- **One Undo** takes the whole import back; the new weigh-ins and measurements go to Recently
  Deleted.
- **Apple Health**: imported weigh-ins are never written to Apple Health (they may be there already
  from the scale they came from) and show as "Imported" in the weigh-in list.
- **Export**: Import & Export → Formats & Prompts → **Body** → **Export Weight & Body
  (CSV)**, or Progress → Body → All
  measurements → **Import & Export** (save as a file, share or copy). It holds only what you typed
  or imported in Nina, never values from Apple Health, and importing it again adds nothing.

## Forgiving on purpose

- **Delimiters**: comma, semicolon, tab or `|` – detected from the header line.
- **Numbers**: `4.5`, `4,5`, `1.234,5`, `1 234`, `120 kcal`, `4,5 g` all work, and so do
  approximations and limits: `~52`, `≈ 52`, `ca. 52`, `<0.5` (as EU labels print it), `12.5 (est.)`.
- **Thousands** in kcal, kJ and gram columns: `1.050` or `1,050` can mean 1.05 or 1050. Nina reads
  it the way the rest of the file writes decimals (`4,5` elsewhere → `1.050` is 1050; `4.5`
  elsewhere → `1,050` is 1050); otherwise by what fits the row (kcal against its protein, carbs and
  fat; grams against their kcal), and kcal under 10 without macros as thousands. A recipe's cooked
  weight is never a few grams. The preview says what it read as thousands ("Row 3 (Pizza): “1.050”
  kcal read as 1050 kcal") and which small amounts could mean more ("“5.000” g read as 5 g").
  Files Nina exported (rows with Nina's id) are read exactly as written.
- **Units and amounts**: a food's unit `ml`, `100 ml` or `per 100 ml` means millilitres. In the
  diary and recipes an amount with its unit (`40.00 g`, `0.2 l`, `2 slices`) works without a unit
  column, and in the diary and recipes `cl` and `dl` are converted to ml. In meals & recipes, an
  ingredient with its own nutrition values is stored in ml when its unit is a liquid unit (`ml`,
  `l`, `cl`, `dl`, `litre`, `millilitres` …), or when it has a portion word with its amount in
  `grams` (`1` + `glass`, `250`) and Nina knows it as a drink: the same ingredient is in ml in the
  stored recipe, or there is a drink of exactly that name (English or German). `g`, `kg`,
  `serving` and `portion` always stay grams. Rows without nutrition take the unit of the food Nina
  looks up.
- **Headers**: German and label wording is understood: `Brennwert (kcal)`, `Eiweiß`,
  `Kohlenhydrate`, `davon Zucker`, `Fett`, `gesättigte Fettsäuren`, `Ballaststoffe`, `Salz`,
  `Lebensmittel`, `Produkt`, `Artikel`, `Nahrungsmittel`, `Marke`, `Datum`, `Mahlzeit` …
- **The AI's answer in other shapes**: a title or label before a block (`# 2. Foods`,
  `Goals & settings:`), the `csv` and `Copy code` lines you get when copying a chat, two files in
  one code block (a blank line between them), settings rows without the `setting,value` line. A
  block Nina doesn't recognise is listed in orange ("Block 3, starting …, wasn't recognised").
- **Energy** in kJ (`kj` column) is converted; **salt** (EU labels) or **sodium_mg** (US labels).
- **Optional nutrients** (foods format): `monounsaturated_fat`, `polyunsaturated_fat`, `trans_fat`,
  `cholesterol_mg`, `potassium_mg`, `calcium_mg`, `iron_mg`, `magnesium_mg`, `zinc_mg`,
  `vitamin_a_ug`, `vitamin_c_mg`, `vitamin_d_ug`, `vitamin_e_mg`, `vitamin_b12_ug`, `folate_ug`,
  `water_g`, `alcohol_g`, `caffeine_mg`.
- **Lists in a cell** (tags, portions): separated by `;` (`|` works too).
- **Diary and recipe rows without nutrition** (empty `kcal`): Nina looks the food up by name in the
  built-in catalog and your foods and uses the amount (`grams`, or `amount` + `unit` like
  `2` + `slice`); foods from the same answer count ("from this import"). Diary rows it can't find
  are reported in the preview and skipped; a meal or recipe with an ingredient it can't find isn't
  saved.
- **Ranges** (rates, review weight, protein per meal, check-in steps): `0.15-0.25`, `0.15–0.25`,
  `0.15 to 0.25`.
- **Dates**: `2026-11-13`, `13.11.2026`, `13.11.26`, `11/13/2026`; in the weight & body history
  also `7 Jan 2030`, `Jan 7, 2030`, `7. Jänner 2030` and `Mo, 07.01.2030`. **Meals**: `breakfast`,
  `lunch`, `dinner`, `snack` or your own meal names; `Frühstück`, `Mittagessen`, `Abendessen`,
  `Jause` work too. A diary row without a meal goes to the meal nearest its time.
- **Weight & body history**: units in the header are converted – `Weight (lb)` and `Waist (in)` to
  kg and cm, `Lean (g)` and `Fat (g)` from a DEXA report to kg; a body fat of `0.198` reads as
  19.8 %. German headers work (`Gewicht`, `Körperfett`, `Taille`, `Hüfte`, `Oberarm links`,
  `Fettfreie Masse`, `Datum`, `Uhrzeit`, `Bemerkung` …), and so do conditions like `nüchtern` or
  `nach dem Training`.

## The prompts

These are exactly what the app copies (the app also adds your current settings and lists your
existing tags, meal names and recipes so the AI reuses them). Regenerate this section with
`NINA_PROMPTS_OUT=docs/.prompts.md swift test --package-path Packages/NinaCore --filter writePrompts`.

### Set up Nina (everything at once)

````text
You set up my nutrition app "Nina" from what I tell you: about me (body, goal, training, habits, meal times, preferences), my plan if I have one (phases, calorie cycling, measurements, check-ins, supplements), the foods I eat (product names, label photos, my own dishes), my usual meals and recipes, and my weight and body history if I give one (weigh-ins, tape measurements, body-fat results).

## Output rules
- Answer with up to FOUR csv code blocks and nothing else, in this order. Each block starts with its header line. Leave a block out when my notes have nothing for it.
  1. Goals & settings – header: setting,value
  2. My foods – header: id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes
  3. My meals & recipes – header: recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes
  4. My weight and body history – header: date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note
- Comma separated, UTF-8. Put a value in "double quotes" if it contains a comma, a quote or a line break. Decimal point, not comma (4.5). No units inside number cells.
- Never invent data; leave a cell empty when it doesn't apply and skip a row when it's unclear. Keep my own words and names as I wrote them.
- Nina already knows about 1,000 basic foods (fruit, vegetables, bread, dairy, meat, fish, drinks …) in English and German. Put a food into block 2 only if it's a branded product, my own item, or I give label values. Ingredients of meals and recipes may be basic foods: leave their nutrient cells empty and Nina looks them up.

## 1. Goals & settings (setting,value)
- One row per setting. Leave out every setting my notes don't say anything about – only the rows in the file change.
- Prefer my body data (birth_year or age, height_cm, weight_kg, activity, goal, rate_kg_per_week) over fixed numbers: Nina calculates calories and macros from them with the Mifflin–St Jeor formula. Write calories or grams only if I give fixed numbers (e.g. from a dietitian).
- Put a value in "double quotes" if it contains a comma. Decimal point, not comma (67.5). No units inside number cells.
- Advice from my plan that isn't a setting (training, recovery, timing tips): one row each with setting note – Nina keeps it in my plan.
- Only a real wish that no row covers (e.g. allergies, a diet I follow, a medication, a reminder I want): one row each with setting not_supported – the app shows the list.

| setting | value |
|---|---|
| sex | female, male or unspecified (only for the calorie formula) – e.g. female |
| birth_year | Year of birth, e.g. 1991 (or use age) – e.g. 1991 |
| age | Age in years, if the birth year isn't known |
| height_cm | Height in cm – e.g. 171 |
| weight_kg | Current weight in kg (logged as today's weight) – e.g. 67.3 |
| body_fat_percent | Body fat in %, if I know it (saved as today's body-fat value) |
| body_fat_method | How that body fat was measured: dexa, bodpod, bia_pro (InBody …), scan_3d (3D body scanner), scale, skinfold, navy (tape) or estimate (the default) |
| neck_cm | Neck circumference in cm, just below the larynx (today's tape values; also chest_cm, arm_cm, waist_cm, hip_cm, thigh_cm, calf_cm) |
| chest_cm | Chest at nipple height in cm |
| arm_cm | Relaxed upper arm in cm |
| waist_cm | Waist at the navel in cm |
| waist_narrow_cm | Narrowest waist in cm (women's tape estimate) |
| hip_cm | Hip at the widest point in cm |
| thigh_cm | Thigh halfway between hip crease and kneecap in cm |
| calf_cm | Calf at the widest point in cm |
| activity | sedentary (desk job), light (exercise 1–3 days/week), moderate (3–5 days), active (6–7 days), very_active (physical job plus training) – e.g. moderate |
| goal | lose, maintain or gain (weight) – e.g. lose |
| rate_kg_per_week | How fast to lose or gain, kg per week: 0.05–1; a range like 0.15-0.25 is fine – e.g. 0.5 |
| target_weight_kg | Target weight in kg (of the current phase, if my plan has phases) – e.g. 62 |
| macro_split | balanced, high_protein, low_carb, endurance or keto – or percent of calories as protein/carbs/fat, e.g. 30/40/30 – e.g. high_protein |
| calories | Daily calories in kcal – only if I have a fixed number; otherwise leave it out and Nina calculates it from my body data |
| protein_g | Daily protein in g (only a fixed number) |
| carbs_g | Daily carbohydrates in g (only a fixed number) |
| fat_g | Daily fat in g (only a fixed number) |
| fiber_g | Daily fiber goal in g |
| sugar_max_g | Most sugar per day in g |
| saturated_fat_max_g | Most saturated fat per day in g |
| salt_max_g | Most salt per day in g |
| water_ml | Daily water goal in ml – e.g. 2500 |
| meal_protein_g | Protein per protein meal in g, a range like 35-45 (or just a minimum) |
| protein_meals | Protein meals per day (4) – or which meals, separated by ; (breakfast;lunch;snack;dinner) |
| training_days | Weekdays with more calories, e.g. mon;wed;fri – or none (with a coach plan use day_type rows instead) – e.g. mon;wed;fri |
| training_extra_kcal | Extra kcal on training days (mostly carbs), e.g. 300 – e.g. 300 |
| meals | My meals with their usual time and an emoji, separated by ; – e.g. Breakfast 07:30 🥐;Lunch 12:30 🥗;Snack 16:00 🍎;Dinner 19:00 🍝 |
| food_names | english or german – e.g. german |
| day_starts_at | Hour the diary day starts, 0–6 (e.g. 3: a 2 am snack still counts for yesterday) |
| water_glass_ml | Size of one glass of water in ml – e.g. 300 |
| add_burned_calories | none, half or all – how much of the calories burned (Apple Health) is added to the day – e.g. half |
| focus_nutrients | Up to 4 nutrients shown first, separated by ; (protein, carbs, fat, fiber, sugar, saturated fat, salt, water …) – e.g. protein;fiber;sugar |
| note | Advice from my plan that isn't a setting (training, recovery, timing) – one row each; Nina keeps it in my plan |
| not_supported | Only a real wish: something I want the app to do that no row covers (one row each) – Nina lists it so I can ask for it |

### Coach plan (in block 1, only if my notes describe one)
Same block, same two columns. Use these rows only when my notes describe a plan: dated phases, calorie cycling, body measurements, weekly check-ins or supplements.
- Dated phases (muscle building, fat loss, maintenance with dates) → phase.N.* rows, N = 1, 2, 3 … in date order. Dates YYYY-MM-DD or YYYY-MM; put ~ in front of an approximate date.
- Calorie cycling (different calories on different kinds of days) → one day_type.ID.* group per kind of day plus phase.N.ID.* targets in each phase that has numbers. IDs are lowercase letters and digits (gym, tennis, rest); at most 4 day types, exactly one with days default.
- The flat goal, rate_kg_per_week, target_weight_kg, calories, protein_g, carbs_g, fat_g, fiber_g and water_ml rows are the current phase's. Without day_type rows, training_days still works.
- Body fat and tape measurements I have now → body_fat_percent, body_fat_method and the *_cm rows (saved as today's values).
- Supplements my plan names → check.ID.* (only what my plan says; never add one).
- Advice that isn't a setting (training, recovery, timing tips) → one note row each. not_supported is only for real wishes: something I want the app to do that no row covers.
- Ranges are written 0.15-0.25, 82-83, 35-45; macros_g is protein/carbs/fat in grams like 160/328/72.
- A group you write replaces that whole group: if you change a day type, a phase or a check, write all day_type.*, phase.N.* and check.* rows again (copy the unchanged ones from my current settings). Leave the groups out when nothing in them changes. A phase that has already started stays even when you leave it out; to delete one, write phase.N.remove,yes.

| setting | value |
|---|---|
| long_term.weight_kg | Long-term goal weight in kg (separate from the current phase's target_weight_kg) – e.g. 78 |
| long_term.body_fat_percent | Long-term body-fat goal in % – e.g. 14 |
| long_term.waist_cm | Long-term waist goal in cm |
| long_term.date | By when (YYYY-MM-DD or YYYY-MM), only if I said so |
| long_term.note | The long-term goal in my words – e.g. Leaner and stronger |
| day_type.ID.name | A kind of day with its own calories (calorie cycling). ID: lowercase letters and digits like gym, tennis, rest; at most 4 day types – e.g. Gym |
| day_type.ID.emoji | One emoji (optional; gym, tennis and rest get one by themselves) – e.g. 🏋️ |
| day_type.ID.days | Fixed weekdays (mon;wed;fri), flexible (picked by hand on the day) or default (all other days – exactly one day type) – e.g. mon;wed;fri |
| day_type.ID.per_week | Flexible day types: how many per week (a hint) – e.g. 2 |
| day_type.ID.workouts | Apple Health workouts that suggest this day: strength, tennis, running, cycling …, separated by ; – e.g. strength |
| phase.N.name | A dated phase of my plan. N = 1, 2, 3 … in date order – e.g. Lean gain |
| phase.N.goal | gain, maintain or lose – e.g. gain |
| phase.N.start | Start date YYYY-MM-DD or YYYY-MM; ~ in front = approximate. A start today or earlier means the phase is running – e.g. 2030-01-07 |
| phase.N.end | End date, same format – e.g. ~2030-05-31 |
| phase.N.rate_kg_per_week | kg per week, 0.05–1; a range like 0.15-0.25 is fine – e.g. 0.15-0.25 |
| phase.N.rate_percent_per_week | Or the rate in % of body weight per week (0.05–1.5) |
| phase.N.review_weight_kg | Weight (range) at which to review the phase – e.g. 82-83 |
| phase.N.target_weight_kg | Target weight of the phase in kg – e.g. 83 |
| phase.N.target_body_fat_percent | Target body fat of the phase in % |
| phase.N.max_waist_gain_cm | Review the phase when the waist grew this much (gain phases: 4 by default) |
| phase.N.body_fat_ceiling_percent | Gain phases: review the phase when body fat reaches this % (optional; 0 or left out = off) |
| phase.N.calories | A later phase's daily calories (also phase.N.protein_g, carbs_g, fat_g, fiber_g, water_ml, or macros_g). Leave it out for the current phase: the flat calories, protein_g … rows are its numbers |
| phase.N.macros_g | Protein/carbs/fat in grams in one cell – e.g. 160/278/72 |
| phase.N.ID.calories | Calories on that day type in this phase (also phase.N.ID.protein_g, carbs_g, fat_g, fiber_g, water_ml) – e.g. 2600 |
| phase.N.ID.macros_g | Protein/carbs/fat in grams on that day type – e.g. 160/328/72 |
| phase.N.note | A note about the phase |
| phase.N.remove | yes deletes the phase. A phase that has started stays (with its history) when the file leaves it out – only this row deletes it |
| check.ID.name | A daily check my plan names (a supplement). ID like creatine – e.g. Creatine monohydrate |
| check.ID.emoji | One emoji (optional) |
| check.ID.dose | The dose as written in my plan – e.g. 3-5 g |
| check.ID.when | A meal (breakfast, lunch, snack, dinner or my own), a time (08:00) or anytime – e.g. breakfast |
| check.ID.days | daily, weekdays (mon;wed;fri) or day-type ids (gym;tennis) – e.g. daily |
| check.ID.optional | yes when a day without it is fine – e.g. yes |
| check.ID.remind | no to turn its reminder off (on by default) |
| check.ID.affects_weight | yes when it can move the scale (creatine – set by itself for creatine) |
| measure.weigh_in | When I weigh myself – e.g. daily 07:00 |
| measure.morning_until | Weigh-ins before this time count as morning weights – e.g. 11:00 |
| measure.weekly | Tape sites every week, separated by ; (waist, waist_narrow, hip, chest, arm, thigh, neck, calf) – e.g. waist |
| measure.full | Tape sites of the full set – e.g. waist;chest;arm;thigh;hip |
| measure.full_every_weeks | Full set every n weeks – e.g. 8 |
| measure.body_fat_every_weeks | Body-fat check every n weeks – e.g. 8 |
| measure.body_fat_method | The body-fat method I'll repeat: dexa, bodpod, bia_pro, scan_3d, scale, skinfold, navy or estimate |
| measure.side | right, left or both (arm, thigh, calf) |
| measure.thigh_mark | Where the thigh is measured, e.g. 20 cm above the kneecap |
| measure.two_readings | yes: two readings per site in a full set |
| checkin.day | Weekday of the weekly check-in – e.g. mon |
| checkin.adjust_after_weeks | Weeks of weigh-ins before calories are adjusted – e.g. 2-3 |
| checkin.step_kcal | Size of one calorie adjustment in kcal – e.g. 100-150 |
| checkin.lock_days | Days without a new adjustment after a change – e.g. 14 |

Example with a coach plan (made-up numbers):
```csv
setting,value
weight_kg,80
goal,gain
rate_kg_per_week,0.15-0.25
target_weight_kg,83
calories,2600
protein_g,160
carbs_g,328
fat_g,72
fiber_g,30
water_ml,2500
body_fat_percent,20
body_fat_method,estimate
waist_cm,88
meal_protein_g,35-45
protein_meals,4
long_term.weight_kg,78
long_term.body_fat_percent,14
long_term.note,Leaner and stronger
day_type.gym.name,Gym
day_type.gym.days,mon;wed;fri
day_type.gym.workouts,strength
day_type.tennis.name,Tennis
day_type.tennis.days,flexible
day_type.tennis.per_week,2
day_type.tennis.workouts,tennis
day_type.rest.name,Rest
day_type.rest.days,default
phase.1.name,Lean gain
phase.1.goal,gain
phase.1.start,2030-01-07
phase.1.end,~2030-05-31
phase.1.rate_kg_per_week,0.15-0.25
phase.1.review_weight_kg,82-83
phase.1.target_weight_kg,83
phase.1.gym.calories,2600
phase.1.gym.macros_g,160/328/72
phase.1.tennis.calories,2800
phase.1.tennis.macros_g,160/378/72
phase.1.rest.calories,2400
phase.1.rest.macros_g,160/278/72
phase.2.name,Fat loss
phase.2.goal,lose
phase.2.start,~2030-06
phase.2.end,~2030-08
phase.2.target_weight_kg,78
phase.2.target_body_fat_percent,14
check.creatine.name,Creatine monohydrate
check.creatine.dose,3-5 g
check.creatine.when,breakfast
check.creatine.optional,yes
measure.weigh_in,daily 07:00
measure.weekly,waist
measure.full,waist;chest;arm;thigh;hip
measure.full_every_weeks,8
measure.body_fat_every_weeks,8
checkin.day,mon
checkin.adjust_after_weeks,2-3
checkin.step_kcal,100-150
note,An extra gym session counts as a gym day: pick Gym on that day.
note,The fat-loss start depends on progress.
```

## 2. My foods
Turn the foods I give you (photos of nutrition labels, product names, a spreadsheet or another app's export) into my food list. Values are per 100 g, or per 100 ml for drinks.
- One row per food. Copy the values exactly as printed on the label (per 100 g / 100 ml). If I only give a product name, use the manufacturer's label values or a national food composition database (USDA, BLS, Swiss Food Composition Database) and never guess wildly; if you're unsure, leave the row out.
- If kcal and the macros clearly don't fit together (about 4 kcal per g protein and carbs, 9 per g fat), leave the row out instead of changing the label's numbers.
- Decimal point, not comma (4.5). No units inside the number cells.
- category must be one of the listed values.
- Leave the id column empty for new rows; keep ids that are already in my data (Nina writes them when it exports).

| column | meaning | required |
|---|---|---|
| id | Leave it empty for new foods. Nina writes an id when it exports; keep it when you edit that file, so importing again updates instead of duplicating. | no |
| name | Food name in my words, short ("Greek yogurt 2%", "Oat milk Barista"). | yes |
| name_de | German name, if you know it (optional). | no |
| brand | Brand or shop, empty for generic foods. | no |
| category | One of: fruit, vegetables, legumes, grains, bread, cereals, dairy, cheese, eggs, meat, poultry, sausages, fish, plantProtein, nuts, fats, sweets, snacks, beverages, alcohol, condiments, spices, dishes, fastFood, other. | no |
| tags | Optional labels separated by ; (e.g. breakfast;high-protein). | no |
| unit | g if the values are per 100 g, ml if per 100 ml (drinks). | no |
| kcal | Energy in kcal per 100 g/ml. | yes |
| protein | Protein in g per 100 g/ml. | yes |
| carbs | Carbohydrates in g per 100 g/ml. | yes |
| fat | Fat in g per 100 g/ml. | yes |
| fiber | Fiber in g per 100 g/ml. | no |
| sugar | Sugars in g per 100 g/ml. | no |
| saturated_fat | Saturated fat in g per 100 g/ml. | no |
| salt | Salt in g per 100 g/ml (as on EU labels). | no |
| portions | Household portions as name=amount separated by ; – amount in g or ml, e.g. slice=30;pack=250;glass=250. | no |
| barcode | EAN/GTIN barcode digits, if known. | no |
| favorite | yes for foods I eat often. | no |
| notes | Anything else. | no |

## 3. My meals & recipes
Turn my recipes and usual meals into rows: one row per ingredient, rows of the same recipe share its name. Nutrition values are the totals for the ingredient amount, not per 100 g.
- Use kind=meal for combinations I eat as they are (e.g. my usual breakfast) and kind=recipe for dishes cooked once and eaten in portions.
- Use reliable values (product labels, USDA, BLS). If you can't know an ingredient's values, leave its nutrient cells empty – the app looks it up.
- Decimal point, not comma. No units inside the number cells.

| column | meaning | required |
|---|---|---|
| recipe | Name of the meal or recipe (the same on every row of it). | yes |
| kind | meal (several foods logged together, e.g. my usual breakfast) or recipe (cooked once, eaten in portions). | no |
| servings | How many portions the recipe makes (recipes only). | no |
| total_weight_g | Cooked weight of the whole recipe in g, if known. | no |
| ingredient | One food of the meal or recipe. | yes |
| amount | How many of unit. | no |
| unit | g, ml, or a portion word like piece, slice, tbsp. | no |
| grams | Weight in g (ml for liquids) of this ingredient. | no |
| kcal | Total kcal of this ingredient amount (not per 100 g). Leave empty if unknown – the app looks it up. | no |
| protein | Total protein in g. | no |
| carbs | Total carbohydrates in g. | no |
| fat | Total fat in g. | no |
| fiber | Total fiber in g. | no |
| sugar | Total sugar in g. | no |
| saturated_fat | Total saturated fat in g. | no |
| salt | Total salt in g. | no |
| notes | Notes for the recipe (preparation), on its first row. | no |

## 4. My weight and body history (only if I give dated weigh-ins, measurements or scan results)
Turn my weight and body history – weigh-ins, tape measurements and body-fat results from a DEXA, InBody or 3D-scan report, an old spreadsheet, another app's export or my notes – into rows.
- Dated values go here, not into block 1: block 1's body_fat_percent and *_cm rows are only for values I give without a date.
- One row per moment: a weigh-in, a tape session or a scan. A row may have only a weight, only tape values, only body fat, or any mix – leave the other cells empty.
- A scan or lab report (DEXA, InBody, Bod Pod, 3D scan): one row with its date, weight_kg, body_fat_pct, body_fat_method, device, lean_kg, fat_kg, bone_kg and any girths it lists. Other numbers worth keeping (visceral fat, skeletal muscle mass, segment values) go into note.
- Smart-scale weigh-ins with body fat: weight_kg and body_fat_pct with body_fat_method scale.
- Lean mass is not skeletal muscle mass: skeletal muscle mass goes into note.
- Copy the values as written; don't calculate missing ones (Nina works out lean and fat mass itself).
- Decimal point, not comma (84.5). Only kg, cm and %: convert pounds (× 0.4536), inches (× 2.54) and grams from a DEXA report (÷ 1000).
- Tape values are circumferences in cm. arm, thigh and calf are the right side (or the only side measured); the _l columns are the left side.

| column | meaning | required |
|---|---|---|
| date | Day of the measurement in YYYY-MM-DD. | yes |
| time | Time HH:MM (24 h), if known. Empty = 07:00. | no |
| weight_kg | Body weight in kg. | no |
| body_fat_pct | Body fat in %. | no |
| body_fat_method | How the body fat was measured: dexa, bodpod, bia_pro (InBody and other professional machines), scan_3d (3D body scanner: Styku, Fit3D …), scale (smart scale), skinfold, navy (tape formula) or estimate. | no |
| device | The machine or scale model (InBody 570, Styku), if known. Each device is its own series. | no |
| lean_kg | Lean mass in kg, if the report gives it (DEXA: lean without bone; InBody: fat-free mass). | no |
| fat_kg | Fat mass in kg, if the report gives it. | no |
| bone_kg | Bone mineral mass in kg (DEXA: BMC), if the report gives it. | no |
| neck_cm | Neck in cm, just below the larynx. | no |
| chest_cm | Chest at nipple height in cm. | no |
| arm_cm | Relaxed upper arm in cm (right side, or the only side). | no |
| arm_flexed_cm | Flexed upper arm in cm. | no |
| waist_cm | Waist at the navel in cm. | no |
| waist_narrow_cm | Narrowest waist in cm. | no |
| hip_cm | Hip at the widest point in cm. | no |
| thigh_cm | Thigh in cm (right side, or the only side). | no |
| calf_cm | Calf in cm (right side, or the only side). | no |
| arm_l_cm | Left upper arm in cm, only if I measure both sides. | no |
| thigh_l_cm | Left thigh in cm, only if I measure both sides. | no |
| calf_l_cm | Left calf in cm, only if I measure both sides. | no |
| conditions | How it was measured, separated by ; – morning, fasted, later, after_training, late_heavy_meal, high_salt, alcohol_yesterday, sick, menstrual_phase, not_fasted. Empty = Nina decides from the time (before the morning cutoff, 11:00 by default: morning;fasted). | no |
| note | Anything else worth keeping (visceral fat, skeletal muscle mass, where it was measured). | no |

## Example answer
```csv
setting,value
birth_year,1991
height_cm,171
weight_kg,67.3
activity,moderate
goal,lose
rate_kg_per_week,0.5
macro_split,high_protein
training_days,mon;wed;fri
meals,Breakfast 07:30 🥐;Lunch 12:30 🥗;Snack 16:00 🍎;Dinner 19:00 🍝
not_supported,I'm lactose intolerant
```
```csv
id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes
,Greek yogurt 2%,Griechisches Joghurt 2 %,Fage,dairy,breakfast;high-protein,g,73,10,3.6,2,,3.6,1.3,0.1,pot=170,5201054017197,yes,
```
```csv
recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes
Usual breakfast,meal,,,Oats,60,g,60,233,8.1,40,4.1,6,0.6,0.7,0,
Usual breakfast,meal,,,Milk 1.5%,250,ml,250,118,8.5,12,3.8,0,12,2.4,0.3,
```
```csv
date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note
2030-01-07,07:10,78.4,,,,,,,,,,,84.5,,,,,,,,morning;fasted,
```

## About me and my foods
(I write or paste it below – a few lines are enough.)
````

### Goals & settings

````text
You set up my nutrition app "Nina" from what I tell you about myself (body, goal, training, habits, my meals and their times, preferences) and from my plan if I have one (phases, calorie cycling, measurements, check-ins, supplements). Write the settings as a CSV with two columns.

## Output rules
- Answer with ONE csv code block and nothing else. The first line is exactly this header:
setting,value
- One row per setting. Leave out every setting my notes don't say anything about – only the rows in the file change.
- Prefer my body data (birth_year or age, height_cm, weight_kg, activity, goal, rate_kg_per_week) over fixed numbers: Nina calculates calories and macros from them with the Mifflin–St Jeor formula. Write calories or grams only if I give fixed numbers (e.g. from a dietitian).
- Put a value in "double quotes" if it contains a comma. Decimal point, not comma (67.5). No units inside number cells.
- Advice from my plan that isn't a setting (training, recovery, timing tips): one row each with setting note – Nina keeps it in my plan.
- Only a real wish that no row covers (e.g. allergies, a diet I follow, a medication, a reminder I want): one row each with setting not_supported – the app shows the list.

## Settings
| setting | value |
|---|---|
| sex | female, male or unspecified (only for the calorie formula) – e.g. female |
| birth_year | Year of birth, e.g. 1991 (or use age) – e.g. 1991 |
| age | Age in years, if the birth year isn't known |
| height_cm | Height in cm – e.g. 171 |
| weight_kg | Current weight in kg (logged as today's weight) – e.g. 67.3 |
| body_fat_percent | Body fat in %, if I know it (saved as today's body-fat value) |
| body_fat_method | How that body fat was measured: dexa, bodpod, bia_pro (InBody …), scan_3d (3D body scanner), scale, skinfold, navy (tape) or estimate (the default) |
| neck_cm | Neck circumference in cm, just below the larynx (today's tape values; also chest_cm, arm_cm, waist_cm, hip_cm, thigh_cm, calf_cm) |
| chest_cm | Chest at nipple height in cm |
| arm_cm | Relaxed upper arm in cm |
| waist_cm | Waist at the navel in cm |
| waist_narrow_cm | Narrowest waist in cm (women's tape estimate) |
| hip_cm | Hip at the widest point in cm |
| thigh_cm | Thigh halfway between hip crease and kneecap in cm |
| calf_cm | Calf at the widest point in cm |
| activity | sedentary (desk job), light (exercise 1–3 days/week), moderate (3–5 days), active (6–7 days), very_active (physical job plus training) – e.g. moderate |
| goal | lose, maintain or gain (weight) – e.g. lose |
| rate_kg_per_week | How fast to lose or gain, kg per week: 0.05–1; a range like 0.15-0.25 is fine – e.g. 0.5 |
| target_weight_kg | Target weight in kg (of the current phase, if my plan has phases) – e.g. 62 |
| macro_split | balanced, high_protein, low_carb, endurance or keto – or percent of calories as protein/carbs/fat, e.g. 30/40/30 – e.g. high_protein |
| calories | Daily calories in kcal – only if I have a fixed number; otherwise leave it out and Nina calculates it from my body data |
| protein_g | Daily protein in g (only a fixed number) |
| carbs_g | Daily carbohydrates in g (only a fixed number) |
| fat_g | Daily fat in g (only a fixed number) |
| fiber_g | Daily fiber goal in g |
| sugar_max_g | Most sugar per day in g |
| saturated_fat_max_g | Most saturated fat per day in g |
| salt_max_g | Most salt per day in g |
| water_ml | Daily water goal in ml – e.g. 2500 |
| meal_protein_g | Protein per protein meal in g, a range like 35-45 (or just a minimum) |
| protein_meals | Protein meals per day (4) – or which meals, separated by ; (breakfast;lunch;snack;dinner) |
| training_days | Weekdays with more calories, e.g. mon;wed;fri – or none (with a coach plan use day_type rows instead) – e.g. mon;wed;fri |
| training_extra_kcal | Extra kcal on training days (mostly carbs), e.g. 300 – e.g. 300 |
| meals | My meals with their usual time and an emoji, separated by ; – e.g. Breakfast 07:30 🥐;Lunch 12:30 🥗;Snack 16:00 🍎;Dinner 19:00 🍝 |
| food_names | english or german – e.g. german |
| day_starts_at | Hour the diary day starts, 0–6 (e.g. 3: a 2 am snack still counts for yesterday) |
| water_glass_ml | Size of one glass of water in ml – e.g. 300 |
| add_burned_calories | none, half or all – how much of the calories burned (Apple Health) is added to the day – e.g. half |
| focus_nutrients | Up to 4 nutrients shown first, separated by ; (protein, carbs, fat, fiber, sugar, saturated fat, salt, water …) – e.g. protein;fiber;sugar |
| note | Advice from my plan that isn't a setting (training, recovery, timing) – one row each; Nina keeps it in my plan |
| not_supported | Only a real wish: something I want the app to do that no row covers (one row each) – Nina lists it so I can ask for it |

## Coach plan (only if my notes describe one)
Same block, same two columns. Use these rows only when my notes describe a plan: dated phases, calorie cycling, body measurements, weekly check-ins or supplements.
- Dated phases (muscle building, fat loss, maintenance with dates) → phase.N.* rows, N = 1, 2, 3 … in date order. Dates YYYY-MM-DD or YYYY-MM; put ~ in front of an approximate date.
- Calorie cycling (different calories on different kinds of days) → one day_type.ID.* group per kind of day plus phase.N.ID.* targets in each phase that has numbers. IDs are lowercase letters and digits (gym, tennis, rest); at most 4 day types, exactly one with days default.
- The flat goal, rate_kg_per_week, target_weight_kg, calories, protein_g, carbs_g, fat_g, fiber_g and water_ml rows are the current phase's. Without day_type rows, training_days still works.
- Body fat and tape measurements I have now → body_fat_percent, body_fat_method and the *_cm rows (saved as today's values).
- Supplements my plan names → check.ID.* (only what my plan says; never add one).
- Advice that isn't a setting (training, recovery, timing tips) → one note row each. not_supported is only for real wishes: something I want the app to do that no row covers.
- Ranges are written 0.15-0.25, 82-83, 35-45; macros_g is protein/carbs/fat in grams like 160/328/72.
- A group you write replaces that whole group: if you change a day type, a phase or a check, write all day_type.*, phase.N.* and check.* rows again (copy the unchanged ones from my current settings). Leave the groups out when nothing in them changes. A phase that has already started stays even when you leave it out; to delete one, write phase.N.remove,yes.

| setting | value |
|---|---|
| long_term.weight_kg | Long-term goal weight in kg (separate from the current phase's target_weight_kg) – e.g. 78 |
| long_term.body_fat_percent | Long-term body-fat goal in % – e.g. 14 |
| long_term.waist_cm | Long-term waist goal in cm |
| long_term.date | By when (YYYY-MM-DD or YYYY-MM), only if I said so |
| long_term.note | The long-term goal in my words – e.g. Leaner and stronger |
| day_type.ID.name | A kind of day with its own calories (calorie cycling). ID: lowercase letters and digits like gym, tennis, rest; at most 4 day types – e.g. Gym |
| day_type.ID.emoji | One emoji (optional; gym, tennis and rest get one by themselves) – e.g. 🏋️ |
| day_type.ID.days | Fixed weekdays (mon;wed;fri), flexible (picked by hand on the day) or default (all other days – exactly one day type) – e.g. mon;wed;fri |
| day_type.ID.per_week | Flexible day types: how many per week (a hint) – e.g. 2 |
| day_type.ID.workouts | Apple Health workouts that suggest this day: strength, tennis, running, cycling …, separated by ; – e.g. strength |
| phase.N.name | A dated phase of my plan. N = 1, 2, 3 … in date order – e.g. Lean gain |
| phase.N.goal | gain, maintain or lose – e.g. gain |
| phase.N.start | Start date YYYY-MM-DD or YYYY-MM; ~ in front = approximate. A start today or earlier means the phase is running – e.g. 2030-01-07 |
| phase.N.end | End date, same format – e.g. ~2030-05-31 |
| phase.N.rate_kg_per_week | kg per week, 0.05–1; a range like 0.15-0.25 is fine – e.g. 0.15-0.25 |
| phase.N.rate_percent_per_week | Or the rate in % of body weight per week (0.05–1.5) |
| phase.N.review_weight_kg | Weight (range) at which to review the phase – e.g. 82-83 |
| phase.N.target_weight_kg | Target weight of the phase in kg – e.g. 83 |
| phase.N.target_body_fat_percent | Target body fat of the phase in % |
| phase.N.max_waist_gain_cm | Review the phase when the waist grew this much (gain phases: 4 by default) |
| phase.N.body_fat_ceiling_percent | Gain phases: review the phase when body fat reaches this % (optional; 0 or left out = off) |
| phase.N.calories | A later phase's daily calories (also phase.N.protein_g, carbs_g, fat_g, fiber_g, water_ml, or macros_g). Leave it out for the current phase: the flat calories, protein_g … rows are its numbers |
| phase.N.macros_g | Protein/carbs/fat in grams in one cell – e.g. 160/278/72 |
| phase.N.ID.calories | Calories on that day type in this phase (also phase.N.ID.protein_g, carbs_g, fat_g, fiber_g, water_ml) – e.g. 2600 |
| phase.N.ID.macros_g | Protein/carbs/fat in grams on that day type – e.g. 160/328/72 |
| phase.N.note | A note about the phase |
| phase.N.remove | yes deletes the phase. A phase that has started stays (with its history) when the file leaves it out – only this row deletes it |
| check.ID.name | A daily check my plan names (a supplement). ID like creatine – e.g. Creatine monohydrate |
| check.ID.emoji | One emoji (optional) |
| check.ID.dose | The dose as written in my plan – e.g. 3-5 g |
| check.ID.when | A meal (breakfast, lunch, snack, dinner or my own), a time (08:00) or anytime – e.g. breakfast |
| check.ID.days | daily, weekdays (mon;wed;fri) or day-type ids (gym;tennis) – e.g. daily |
| check.ID.optional | yes when a day without it is fine – e.g. yes |
| check.ID.remind | no to turn its reminder off (on by default) |
| check.ID.affects_weight | yes when it can move the scale (creatine – set by itself for creatine) |
| measure.weigh_in | When I weigh myself – e.g. daily 07:00 |
| measure.morning_until | Weigh-ins before this time count as morning weights – e.g. 11:00 |
| measure.weekly | Tape sites every week, separated by ; (waist, waist_narrow, hip, chest, arm, thigh, neck, calf) – e.g. waist |
| measure.full | Tape sites of the full set – e.g. waist;chest;arm;thigh;hip |
| measure.full_every_weeks | Full set every n weeks – e.g. 8 |
| measure.body_fat_every_weeks | Body-fat check every n weeks – e.g. 8 |
| measure.body_fat_method | The body-fat method I'll repeat: dexa, bodpod, bia_pro, scan_3d, scale, skinfold, navy or estimate |
| measure.side | right, left or both (arm, thigh, calf) |
| measure.thigh_mark | Where the thigh is measured, e.g. 20 cm above the kneecap |
| measure.two_readings | yes: two readings per site in a full set |
| checkin.day | Weekday of the weekly check-in – e.g. mon |
| checkin.adjust_after_weeks | Weeks of weigh-ins before calories are adjusted – e.g. 2-3 |
| checkin.step_kcal | Size of one calorie adjustment in kcal – e.g. 100-150 |
| checkin.lock_days | Days without a new adjustment after a change – e.g. 14 |

Example with a coach plan (made-up numbers):
```csv
setting,value
weight_kg,80
goal,gain
rate_kg_per_week,0.15-0.25
target_weight_kg,83
calories,2600
protein_g,160
carbs_g,328
fat_g,72
fiber_g,30
water_ml,2500
body_fat_percent,20
body_fat_method,estimate
waist_cm,88
meal_protein_g,35-45
protein_meals,4
long_term.weight_kg,78
long_term.body_fat_percent,14
long_term.note,Leaner and stronger
day_type.gym.name,Gym
day_type.gym.days,mon;wed;fri
day_type.gym.workouts,strength
day_type.tennis.name,Tennis
day_type.tennis.days,flexible
day_type.tennis.per_week,2
day_type.tennis.workouts,tennis
day_type.rest.name,Rest
day_type.rest.days,default
phase.1.name,Lean gain
phase.1.goal,gain
phase.1.start,2030-01-07
phase.1.end,~2030-05-31
phase.1.rate_kg_per_week,0.15-0.25
phase.1.review_weight_kg,82-83
phase.1.target_weight_kg,83
phase.1.gym.calories,2600
phase.1.gym.macros_g,160/328/72
phase.1.tennis.calories,2800
phase.1.tennis.macros_g,160/378/72
phase.1.rest.calories,2400
phase.1.rest.macros_g,160/278/72
phase.2.name,Fat loss
phase.2.goal,lose
phase.2.start,~2030-06
phase.2.end,~2030-08
phase.2.target_weight_kg,78
phase.2.target_body_fat_percent,14
check.creatine.name,Creatine monohydrate
check.creatine.dose,3-5 g
check.creatine.when,breakfast
check.creatine.optional,yes
measure.weigh_in,daily 07:00
measure.weekly,waist
measure.full,waist;chest;arm;thigh;hip
measure.full_every_weeks,8
measure.body_fat_every_weeks,8
checkin.day,mon
checkin.adjust_after_weeks,2-3
checkin.step_kcal,100-150
note,An extra gym session counts as a gym day: pick Gym on that day.
note,The fat-loss start depends on progress.
```

## My notes
(I paste or describe them below.)
````

### Foods

```text
You convert my data into the CSV import format of my app "Nina". Turn the foods I give you (photos of nutrition labels, product names, a spreadsheet or another app's export) into my food list. Values are per 100 g, or per 100 ml for drinks.

## Output rules
- Answer with ONE csv code block and nothing else. The first line is exactly this header:
id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes
- Comma separated, UTF-8. Put a value in "double quotes" if it contains a comma, a quote or a line break.
- Leave a column empty when it doesn't apply. Never invent data; skip a row if it is unclear.
- Keep my own words and names exactly as I wrote them.
- One row per food. Copy the values exactly as printed on the label (per 100 g / 100 ml). If I only give a product name, use the manufacturer's label values or a national food composition database (USDA, BLS, Swiss Food Composition Database) and never guess wildly; if you're unsure, leave the row out.
- If kcal and the macros clearly don't fit together (about 4 kcal per g protein and carbs, 9 per g fat), leave the row out instead of changing the label's numbers.
- Decimal point, not comma (4.5). No units inside the number cells.
- category must be one of the listed values.
- Leave the id column empty for new rows; keep ids that are already in my data (Nina writes them when it exports).

## Columns
| column | meaning | required |
|---|---|---|
| id | Leave it empty for new foods. Nina writes an id when it exports; keep it when you edit that file, so importing again updates instead of duplicating. | no |
| name | Food name in my words, short ("Greek yogurt 2%", "Oat milk Barista"). | yes |
| name_de | German name, if you know it (optional). | no |
| brand | Brand or shop, empty for generic foods. | no |
| category | One of: fruit, vegetables, legumes, grains, bread, cereals, dairy, cheese, eggs, meat, poultry, sausages, fish, plantProtein, nuts, fats, sweets, snacks, beverages, alcohol, condiments, spices, dishes, fastFood, other. | no |
| tags | Optional labels separated by ; (e.g. breakfast;high-protein). | no |
| unit | g if the values are per 100 g, ml if per 100 ml (drinks). | no |
| kcal | Energy in kcal per 100 g/ml. | yes |
| protein | Protein in g per 100 g/ml. | yes |
| carbs | Carbohydrates in g per 100 g/ml. | yes |
| fat | Fat in g per 100 g/ml. | yes |
| fiber | Fiber in g per 100 g/ml. | no |
| sugar | Sugars in g per 100 g/ml. | no |
| saturated_fat | Saturated fat in g per 100 g/ml. | no |
| salt | Salt in g per 100 g/ml (as on EU labels). | no |
| portions | Household portions as name=amount separated by ; – amount in g or ml, e.g. slice=30;pack=250;glass=250. | no |
| barcode | EAN/GTIN barcode digits, if known. | no |
| favorite | yes for foods I eat often. | no |
| notes | Anything else. | no |

## Example
```csv
id,name,name_de,brand,category,tags,unit,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,portions,barcode,favorite,notes
,Greek yogurt 2%,Griechisches Joghurt 2 %,Fage,dairy,breakfast;high-protein,g,73,10,3.6,2,,3.6,1.3,0.1,pot=170,5201054017197,yes,
,Oat drink Barista,Haferdrink Barista,Oatly,beverages,,ml,59,1,6.6,3,0.8,3.4,0.3,0.1,glass=250,,,
```

Here is my data:
```

### Diary

```text
You convert my data into the CSV import format of my app "Nina". Turn what I ate (notes, screenshots or an export from another nutrition app) into diary rows. Nutrition values are the TOTALS for each row, not per 100 g.

## Output rules
- Answer with ONE csv code block and nothing else. The first line is exactly this header:
id,date,time,meal,food,brand,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,note,status
- Comma separated, UTF-8. Put a value in "double quotes" if it contains a comma, a quote or a line break.
- Leave a column empty when it doesn't apply. Never invent data; skip a row if it is unclear.
- Keep my own words and names exactly as I wrote them.
- One row per food eaten. A meal with several foods becomes several rows with the same date and meal.
- Use the values from my data. If you must estimate, use reliable sources (product labels, USDA, BLS) and say so in the note column.
- Decimal point, not comma. No units inside the number cells.
- Leave the id column empty for new rows; keep ids that are already in my data (Nina writes them when it exports).

## Columns
| column | meaning | required |
|---|---|---|
| id | Leave it empty for new rows. Nina writes an id when it exports; keep it when you edit that file. | no |
| date | Day in YYYY-MM-DD. | yes |
| time | Time HH:MM (24 h), if known. | no |
| meal | breakfast, lunch, dinner or snack (or one of my own meal names). | yes |
| food | What was eaten, short and in my words. | yes |
| brand | Brand, if any. | no |
| amount | How many of unit (e.g. 2 for two slices, 150 for 150 g). | no |
| unit | g, ml, or a portion word like slice, piece, cup, tbsp, glass. | no |
| grams | Total weight in g (or ml for drinks), if known. | no |
| kcal | Total kcal for this row (not per 100 g). Leave empty only if you can't know – the app then looks the food up. | no |
| protein | Total protein in g for this row. | no |
| carbs | Total carbohydrates in g for this row. | no |
| fat | Total fat in g for this row. | no |
| fiber | Total fiber in g. | no |
| sugar | Total sugar in g. | no |
| saturated_fat | Total saturated fat in g. | no |
| salt | Total salt in g. | no |
| note | Anything else. | no |
| status | eaten or planned. Empty: eaten up to today, planned on a day ahead. | no |

## Names that already exist in Nina (reuse them exactly)
- Meals: Breakfast, Lunch, Snacks, Dinner

## Example
```csv
id,date,time,meal,food,brand,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,note,status
,2026-11-12,07:30,breakfast,Oats,,60,g,60,233,8.1,40,4.1,6,0.6,0.7,0,,
,2026-11-12,07:30,breakfast,Banana,,1,piece,118,105,1.3,27,0.4,3.1,14.4,0.1,0,,
```

Here is my data:
```

### Meals & recipes

```text
You convert my data into the CSV import format of my app "Nina". Turn my recipes and usual meals into rows: one row per ingredient, rows of the same recipe share its name. Nutrition values are the totals for the ingredient amount, not per 100 g.

## Output rules
- Answer with ONE csv code block and nothing else. The first line is exactly this header:
recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes
- Comma separated, UTF-8. Put a value in "double quotes" if it contains a comma, a quote or a line break.
- Leave a column empty when it doesn't apply. Never invent data; skip a row if it is unclear.
- Keep my own words and names exactly as I wrote them.
- Use kind=meal for combinations I eat as they are (e.g. my usual breakfast) and kind=recipe for dishes cooked once and eaten in portions.
- Use reliable values (product labels, USDA, BLS). If you can't know an ingredient's values, leave its nutrient cells empty – the app looks it up.
- Decimal point, not comma. No units inside the number cells.

## Columns
| column | meaning | required |
|---|---|---|
| recipe | Name of the meal or recipe (the same on every row of it). | yes |
| kind | meal (several foods logged together, e.g. my usual breakfast) or recipe (cooked once, eaten in portions). | no |
| servings | How many portions the recipe makes (recipes only). | no |
| total_weight_g | Cooked weight of the whole recipe in g, if known. | no |
| ingredient | One food of the meal or recipe. | yes |
| amount | How many of unit. | no |
| unit | g, ml, or a portion word like piece, slice, tbsp. | no |
| grams | Weight in g (ml for liquids) of this ingredient. | no |
| kcal | Total kcal of this ingredient amount (not per 100 g). Leave empty if unknown – the app looks it up. | no |
| protein | Total protein in g. | no |
| carbs | Total carbohydrates in g. | no |
| fat | Total fat in g. | no |
| fiber | Total fiber in g. | no |
| sugar | Total sugar in g. | no |
| saturated_fat | Total saturated fat in g. | no |
| salt | Total salt in g. | no |
| notes | Notes for the recipe (preparation), on its first row. | no |

## Example
```csv
recipe,kind,servings,total_weight_g,ingredient,amount,unit,grams,kcal,protein,carbs,fat,fiber,sugar,saturated_fat,salt,notes
Usual breakfast,meal,,,Oats,60,g,60,233,8.1,40,4.1,6,0.6,0.7,0,
Usual breakfast,meal,,,Milk 1.5%,250,ml,250,118,8.5,12,3.8,0,12,2.4,0.3,
```

Here is my data:
```

### Weight & body history

```text
You convert my data into the CSV import format of my app "Nina". Turn my weight and body history – weigh-ins, tape measurements and body-fat results from a DEXA, InBody or 3D-scan report, an old spreadsheet, another app's export or my notes – into rows.

## Output rules
- Answer with ONE csv code block and nothing else. The first line is exactly this header:
date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note
- Comma separated, UTF-8. Put a value in "double quotes" if it contains a comma, a quote or a line break.
- Leave a column empty when it doesn't apply. Never invent data; skip a row if it is unclear.
- Keep my own words and names exactly as I wrote them.
- One row per moment: a weigh-in, a tape session or a scan. A row may have only a weight, only tape values, only body fat, or any mix – leave the other cells empty.
- A scan or lab report (DEXA, InBody, Bod Pod, 3D scan): one row with its date, weight_kg, body_fat_pct, body_fat_method, device, lean_kg, fat_kg, bone_kg and any girths it lists. Other numbers worth keeping (visceral fat, skeletal muscle mass, segment values) go into note.
- Smart-scale weigh-ins with body fat: weight_kg and body_fat_pct with body_fat_method scale.
- Lean mass is not skeletal muscle mass: skeletal muscle mass goes into note.
- Copy the values as written; don't calculate missing ones (Nina works out lean and fat mass itself).
- Decimal point, not comma (84.5). Only kg, cm and %: convert pounds (× 0.4536), inches (× 2.54) and grams from a DEXA report (÷ 1000).
- Tape values are circumferences in cm. arm, thigh and calf are the right side (or the only side measured); the _l columns are the left side.

## Columns
| column | meaning | required |
|---|---|---|
| date | Day of the measurement in YYYY-MM-DD. | yes |
| time | Time HH:MM (24 h), if known. Empty = 07:00. | no |
| weight_kg | Body weight in kg. | no |
| body_fat_pct | Body fat in %. | no |
| body_fat_method | How the body fat was measured: dexa, bodpod, bia_pro (InBody and other professional machines), scan_3d (3D body scanner: Styku, Fit3D …), scale (smart scale), skinfold, navy (tape formula) or estimate. | no |
| device | The machine or scale model (InBody 570, Styku), if known. Each device is its own series. | no |
| lean_kg | Lean mass in kg, if the report gives it (DEXA: lean without bone; InBody: fat-free mass). | no |
| fat_kg | Fat mass in kg, if the report gives it. | no |
| bone_kg | Bone mineral mass in kg (DEXA: BMC), if the report gives it. | no |
| neck_cm | Neck in cm, just below the larynx. | no |
| chest_cm | Chest at nipple height in cm. | no |
| arm_cm | Relaxed upper arm in cm (right side, or the only side). | no |
| arm_flexed_cm | Flexed upper arm in cm. | no |
| waist_cm | Waist at the navel in cm. | no |
| waist_narrow_cm | Narrowest waist in cm. | no |
| hip_cm | Hip at the widest point in cm. | no |
| thigh_cm | Thigh in cm (right side, or the only side). | no |
| calf_cm | Calf in cm (right side, or the only side). | no |
| arm_l_cm | Left upper arm in cm, only if I measure both sides. | no |
| thigh_l_cm | Left thigh in cm, only if I measure both sides. | no |
| calf_l_cm | Left calf in cm, only if I measure both sides. | no |
| conditions | How it was measured, separated by ; – morning, fasted, later, after_training, late_heavy_meal, high_salt, alcohol_yesterday, sick, menstrual_phase, not_fasted. Empty = Nina decides from the time (before the morning cutoff, 11:00 by default: morning;fasted). | no |
| note | Anything else worth keeping (visceral fat, skeletal muscle mass, where it was measured). | no |

## Example
```csv
date,time,weight_kg,body_fat_pct,body_fat_method,device,lean_kg,fat_kg,bone_kg,neck_cm,chest_cm,arm_cm,arm_flexed_cm,waist_cm,waist_narrow_cm,hip_cm,thigh_cm,calf_cm,arm_l_cm,thigh_l_cm,calf_l_cm,conditions,note
2030-01-07,07:10,78.4,,,,,,,,,,,84.5,,,,,,,,morning;fasted,
2030-01-14,07:05,78.1,,,,,,,38.5,101,35,,84,,98.5,58,,,,,morning;fasted,
2030-01-20,09:30,78.6,19.8,dexa,Hologic Horizon,60.1,15.6,2.9,,,,,,,,,,,,,morning;fasted,Visceral fat 410 g
2030-02-03,,,21.5,scan_3d,Styku,,,,,100.5,35.2,,83.6,,98,57.5,37,,,,,
```

Here is my data:
```
