# Nina – body, measuring and the coach

Nina can work like a nutritionist who also measures you: a plan with phases and day types, a
morning weigh-in, the tape once a week, body fat every few weeks, and a short check-in every week
that looks at the numbers and – only when they call for it – proposes a small calorie change.
Training itself stays in your training app; Nina only needs to know what kind of day it is.

Everything here starts once a plan is set up (Settings → Goals & Plan → My Plan, the My Plan row at
the top of the Plan tab, or an import from your AI, see [IMPORT.md](IMPORT.md)). Without a plan Nina
is the diary it always was – and until you've set your goal, Today shows a small "Set your goal"
card that opens Goals & Plan ("Not Now" hides it for a week, "Don't Show Again" for good on that
device).

## What Nina never does

- **No automatic changes.** Calories, phases and reviews only change when you tap Apply, Start or
  a review choice – and every change shows a message with **Undo**.
- **No medical verdicts.** No "overweight", no diagnosis, no supplement advice. The only reference
  label is the usual guideline "waist-to-height under 0.5". Very low targets or very fast rates get
  a calm caution, nothing more.
- **No training plans.** Nina records the day type (Gym, Tennis, Rest …) and an optional 1–5
  rating of how training felt. Exercises, sets and recovery stay in your training app.
- **No Apple Health data in iCloud.** Weights from Apple Health count live (in the 7-day average,
  for example) but are never saved in Nina's data. See [HEALTH.md](HEALTH.md).

## Weighing in

- **When**: every morning, after the bathroom, before eating, drinking and training, in the same
  clothes (or none). Today shows a "Weigh in" pill until you have weighed in or the morning cutoff
  has passed; the morning reminder comes at your weigh-in time (07:00 unless you change it).
- **Morning weight**: the first weigh-in of the day before the morning cutoff (11:00 unless you
  change it). Later weigh-ins show as faint dots on the chart and are left out of every number.
  If your weigh-in reminder is set at or after the cutoff, My Plan → Measuring says so in orange
  and moves the cutoff for you with one tap.
- **Travelling**: a weigh-in counts by the clock where you typed it. A 07:00 weigh-in at home stays
  a morning weight when you open Nina in Tokyo, and the trip's 07:00 weigh-ins stay morning weights
  back home. (Weigh-ins typed before this update follow your usual time zone while you are far from
  it.)
- **7-day average**: the mean of the morning weights of the last 7 days. It needs at least 4
  mornings; until then Nina says how many more it needs. Day-to-day swings of half a kilo or more
  are normal (water, salt, carbs); the average evens them out.
- **Pace (kg a week)**: a straight line through the morning weights of the last 2–3 weeks. It counts
  once it spans at least 14 days with at least 10 mornings – so weigh in on at least 4 mornings a
  week; with 3 a week Nina says so instead of naming a date. It never reaches back before the
  phase start, the last calorie change or the end of a pause. A calorie change is any change of
  your daily calories: **Apply** in a check-in, an edit in My Plan, **Calculate** in the phase sheet
  or an import – when it moves your planned week by 50 kcal a day or more. Protein-only edits and
  an import of the same targets don't count.
- **Status**: the pace against the phase's range, with a small tolerance of 0.03 kg a week – *In
  range*, *Slower than planned*, *Faster than planned* or *Gathering data*. *Off track* only shows
  after two check-ins in a row (since the last calorie change) outside the range on the same side,
  while the pace is still on that side – the same words the check-in uses. Right after a calorie
  change it says *New targets since Tue · first look Mon 21 Jan* (the first check-in that can judge
  the new targets), and while coaching is paused *Paused · until 12 Feb*, with **Resume** next to it
  on Today.
- **Unusual readings**: a weigh-in far from your trend asks "Unusual reading – anything special?".
  A reason (salty, late meal, alcohol, travel, ill, period, refeed, poor sleep) keeps the dot on the
  chart but leaves it out of the pace. A number that looks like a typo asks "Did you mean …?".
- **The weight chart** (Progress → Body → Weight): over more than six months – All, or a long
  phase – it shows one value per week: the lines (7-day average, trend, corridor) are the week's
  average, the dots the week's lightest and heaviest morning weigh-in. Touch and slide along it to
  read a week.

## Measuring with the tape

The same conditions every time matter more than the exact spot. The measure sheet shows this
checklist – fully the first time you really measure (practising in the tour doesn't count), folded
after that:

1. **Morning**, after the bathroom, **before eating or drinking**.
2. **Before training** – a pump adds 0.5–1 cm to arm, chest and thigh.
3. **Bare skin**, relaxed.
4. **Tape level** all the way round (use a mirror), **snug** without pressing in.
5. **Same spot, same side, same tape** each time.

| Site | Where |
|---|---|
| Waist | At the navel, relaxed, at the end of a normal breath out |
| Narrow waist | The narrowest point between the lowest rib and the hip bone (used instead of the waist for women) |
| Hip | The widest point over the buttocks, feet together |
| Chest | At nipple height (women: the fullest point), arms down, after breathing out |
| Arm | Relaxed upper arm, halfway between shoulder tip and elbow |
| Thigh | Halfway between the hip crease and the top of the kneecap – or your own mark, like "20 cm above the kneecap" |
| Neck | Just below the larynx, tape sloping slightly down at the front (needed for the tape estimate) |
| Calf, flexed arm | Optional extras |

- **One site per page**: after the guide, the time and the conditions, the measure sheet shows one
  site per page – a small drawing of where the tape goes, last time's value in grey and the change
  since then. Type the number, or tap **−** and **+** to move it by 0.1 cm (hold them to keep going);
  **Same as Last Time** fills in last time's value. **Next** goes to the next site (on iPhone and iPad
  you can also swipe), **Skip** leaves a site out, and **Done** on the last page saves everything,
  with Undo. The last page also shows the tape estimate of body fat.
- **Just one site**: on Progress → Body, tap a site's tile (Waist, Arm …) and then **Measure Waist**
  (or that site's name). The sheet opens with only that site – and the other side too when you
  measure both. The link `nina://measure?mode=waist` does the same, for example from a Shortcut; it
  takes any site (`waist`, `hip`, `chest`, `arm`, `arm_l`, `thigh`, `thigh_l`, `neck`, `calf` …), and
  `mode=weekly` or `mode=full` opens the weekly sites or the full set.
- **Side**: chosen once in My Plan → Measuring (right unless you change it). Left and right are kept
  apart and never mixed.
- **Readings**: a full set takes two readings per site and asks for a third when they differ by more
  than 0.5 cm; Nina saves their average (the middle one of three). The weekly waist takes one
  reading and asks for a second when it moved more than 1 cm since last time. A jump of more than
  3 cm within a week asks "Same spot as last time?" – it never blocks saving.
- **Conditions**: Nina notes by itself whether you measured in the morning before eating. Exceptions
  (after training, late heavy meal, salty food, alcohol yesterday, ill, period, not fasted) can be
  added. Only *standard* readings – morning, fasted, no exception – count for trends; the others
  show as hollow dots.
- **Real change or noise**: a careful tape measurement still varies a little. Changes smaller than
  about 1 cm (0.5 cm for arm and neck) read "no clear change".

## Body fat

- **Pick one method and repeat it** every 8 weeks under the same conditions (morning, fasted, same
  device). A smart scale is easy, a professional BIA or DEXA scan more exact.
- **Each method and each device is its own series**, never averaged with another. Changes are only
  worked out within a series; a new method says "new series – compare like with like".
- **Typical error** (body-fat points): DEXA ±1.5, Bod Pod ±2.5, professional BIA ±3, 3D body scan
  ±3–4, skinfolds ±3.5, tape estimate ±3.5, smart scale ±4–5. The charts draw these bands, and a
  lean-mass change smaller than the method's error reads "within measurement error".
- **3D body scan**: a 3D body scanner (Styku, Fit3D …) is its own method; each scanner is its own
  series.
- **Tape estimate**: worked out live from your tape values with the US Navy formula – waist and neck
  (women: narrow waist, hip and neck) plus your height. It is never saved as a value, so it always
  follows your latest tape. It needs your height and sex in Goals & Plan → Body & Calculator. With
  sex "Prefer not to say", Nina asks once whether to use the men's or the women's formula and then
  uses that choice everywhere (Body page, check-in, phase review).
- **Lean and fat mass**: body fat % × the mean of the morning weights from 3 days before to 3 days
  after that day.
  During a gain, part of a "lean" increase is water and glycogen from the extra carbs.
- **Old results**: past weigh-ins, tape logs and DEXA, InBody or 3D-scan reports can be imported
  in one go (⋯ → Create… → Import My Data → Body), see [IMPORT.md](IMPORT.md).

## Body data from Apple Health

On iPhone and iPad, Nina can also show body fat, lean mass and waist from your scale or another app
in Apple Health – each as a series of its own, marked Health, next to what you measure in Nina.
After a workout, Today can ask whether to switch the day type – and since round 7 a notification
asks too, without opening Nina: "🎾 Tennis workout found – Make today a tennis day? 2,600 kcal
instead of 2,200 kcal – today's targets follow it." **Make It Tennis** picks the day type (Undo:
pick it again in Today), **Not Now** hides the question for the day, here and on Today. It only
comes for a day type with workouts in My Plan that isn't the plan's default, once per workout type
and day, never between 22:00 and 7:00 (it then waits for 7:00 – a late evening workout shows on
Today only, since 7:00 is already the next day). Nothing from Health is stored in Nina. How to turn it on and what it does: [HEALTH.md](HEALTH.md).

## Progress photos

Find them under **Progress → Body → Photos** (Mac: **Body** in the sidebar → Photos).

- **Taking them**: **Take Photos** (Mac: **Add Photos**) asks for front, side and back, one at a
  time; **Skip** leaves one out. On iPhone and iPad the camera shows your last photo of that pose
  faintly over the picture: line up with it (it shows while you hold the device the way you did for
  that photo, upright or sideways). Use the timer (3 or 10 seconds) and the back camera
  for the best photos. Or choose photos from your library (on the Mac also a file); they keep the
  day they were taken.
- **Photos you can compare**: the same spot and light, the same distance with the phone at chest
  height, the same clothing, ideally the morning of a full measurement before eating. After a full
  measurement Nina asks "Add progress photos?" – turn that off with **Then add progress photos** on
  the measurement's first page.
- **Compare**: pick a pose and two days, then **Side by Side**, **Fade** or **Slider**, with the days
  between, your 7-day average weight and your waist on each day.
- **One photo**: tap a photo for full screen. Swipe through that pose over time, change the pose,
  add a note, or delete it (with Undo). Deleted photos stay 30 days under Photos → All photos →
  Recently Deleted, and in Settings → Recently Deleted.
- **Privacy**: photos are stored in Nina's private iCloud only (not in iCloud Photos, never shared),
  shrunk to 2048 px, without location data. **Lock Photos with Face ID** (⋯ on the card) is set per
  device and blurs them until you unlock. On iPhone and iPad they lock again as soon as you leave
  Nina. On the Mac a quick look at another app doesn't ask again: they lock after five minutes in
  other apps (or with Nina hidden), and at once when the screen locks, the screen saver starts or
  the Mac goes to sleep. Each device has its own switch: turning it on on your iPhone doesn't lock
  the photos on your Mac or iPad.

## The measuring schedule

The foot of Today's summary card shows what is due, so you never have to remember it:

- **Weigh in**: every morning until the cutoff.
- **Waist** (the weekly sites): on the check-in weekday.
- **Full measurement** (every site) **plus body fat**: every 8 weeks on the check-in weekday, and
  also when the plan is set up (your starting point), when a phase starts or ends and when the
  review weight is reached. A full set counts as that week's waist too. With the body-fat method on
  Smart scale or Automatic, the body fat you type with your weigh-in counts as the body-fat
  measurement. **Later** on the baseline card asks again in a week.
- An item 3 days late says "overdue 3 days" once, then waits quietly for the check-in. Missing a
  week never moves the weekday.

## Day types and daily checks

- **Day types** give each kind of day its own targets (calorie cycling): Gym on fixed weekdays,
  Tennis when you pick it (with "1 of 2 this week" as a hint, never a nag), Rest on every other
  day. Tap the chip on Today's summary to change today's type, or touch and hold a day in the week
  strip to plan ahead. In the Plan tab each of the next 7 days shows its type's emoji on the
  right: tap it to change that day's type (filled = picked by hand). Back to Schedule undoes a pick,
  and every change shows Undo.
- **Changing a day type's weekdays** (Gym from Mon/Wed/Fri to Tue/Thu/Sat) works from today: the
  past days keep the type they had (they show as picked by hand), so last week's targets,
  adherence and check-ins stay as they were. Undo takes both back.
- **Back to Schedule**, opening a check again and switching **Not Everything Is Logged** off count as your newest
  decision, also against an older mark from a device that was offline. Nina keeps that decision
  while it is in the trash and hands it on when the trash is emptied, so the day stays as you left
  it.
- **Daily checks** are what your plan names – a supplement, for example. They sit at the foot of
  Today's summary card: a tap ticks one off, touch and hold gives Not Today. Nina never suggests one.
- **Protein per meal**: with a minimum per meal set (or 0.4 g per kg of body weight), each meal
  header shows "32 / 35 g", filled once it's reached.

## The weekly check-in

- **When**: on the check-in weekday a card appears on Today after the morning weigh-in (or from
  the morning cutoff) and stays for 3 days. File → Weekly Check-in… on the Mac, ⋯ → Create… → Check-in
  on iPhone and iPad, any time.
- **Four short steps** (about two minutes):
  1. **Your week**: the verdict first, with what Nina suggests, and **Skip to Next Week** straight to
     the decision. Then the pace as a gauge (the darker band is your phase's range, the lighter one
     the slack the check-in allows, the dot is your pace) and your 7-day average, its change and the
     mornings weighed.
  2. **Waist**: type it right there (Nina asks for a second reading when it moved more than 1 cm).
     Measured this morning already? Then the step is done. When a full set is due, **Full
     Measurement** takes your waist along with the other sites; your answers so far are kept.
  3. **How it went**: days logged and on plan, average calories against the targets of the day
     types you actually had, protein days and meals, fiber, water, checks; an optional 1–5 rating
     of hunger, energy, sleep, training, digestion, stress and mood, and a note.
  4. **Next week**: the verdict with its one reason and, only when the rules below call for it,
     a proposal.
- **Copy for My AI** (on the last step, and on a saved week): puts your plan, the last 4 weeks and
  your body numbers on the clipboard as plain text for your AI. Its answer is a settings block you
  import in My Plan, with a preview and Undo (see [IMPORT.md](IMPORT.md)). Nina sends nothing
  anywhere.
- **The rules**, in order:
  1. **Enough data**: at least 14 days and 10 morning weigh-ins since the phase start (or the last
     calorie change). Before that: "Gathering data – first adjustment check on …", or, when the
     weigh-ins are too few for the whole look-back: "the pace needs 10 morning weigh-ins in the
     last 3 weeks (9 so far) – weigh in on at least 4 mornings a week". In My Plan → Adjustments
     the look-back is always at least a week longer than the days it needs (and at least 14), so
     10 weigh-ins fit; an import with a shorter window is widened and says so. On a Mac, whose
     check-in can't see weigh-ins from Apple Health, a week that misses them says **Do this
     check-in on your iPhone** instead of saving.
  2. **You followed the plan**: at least 80 % of the days logged, and the average intake within
     150 kcal of the average target – over the same days the pace looks back on (up to 3 weeks),
     not just this week. Otherwise no change: "You logged 15 of the last 20 days – Nina needs 16 to
     judge your pace", and How it went shows those days next to the week.
  3. **In range**: keep it.
  4. **Outside the range**: a proposal only when the check-in before was outside on the same side
     too – one odd week never changes anything.
  5. **The step**: 100–150 kcal a day, the same for every day type, so their differences stay. While
     gaining it goes into carbs; while losing into carbs and some fat. Protein is never lowered.
  6. **Guard rails**: no new proposal within 14 days of a calorie change; "faster than planned" is held for
     28 days after starting creatine (it binds water) – also when you start again after a break of
     more than 28 days; a gain never goes more than 500 kcal above your measured maintenance; a cut
     never goes below a safe floor. When the next phase starts tomorrow (you decided it in the
     review), there is no proposal: it starts with its own targets.
- **Your choice**: **Apply from Tomorrow** (one message with Undo), **Keep as Is**, or **Edit Step**.
  After saving, a small "Week 4 done" card shows what changes tomorrow (once a day).
  Past days keep the targets they had, so your history stays right.
- **Measured maintenance** (what you really burn: your logged intake against your weight trend over
  4 weeks) never spans a pause: what you ate on holiday isn't logged, so the weight it put on
  doesn't count either. Right after a pause it waits until 2 weeks have been logged again.
- **When a change didn't stick**: your plan is saved as one piece. If two devices change it within
  a few minutes – say the Mac edits your plan right after waking up, before your iPhone's Apply has
  arrived – the later save wins, and the step you applied can get lost while the check-in still
  says Applied. Nina notices: once it is sure your latest check-in's change is missing (at the
  earliest an hour later), Today shows **Your +100 kcal didn't stick** under the coach card.
  **Apply Again** adds it from tomorrow (one message with Undo); **Dismiss** keeps your plan as it
  is and hides the card on that device. Nothing changes without your tap, and the card doesn't show
  once a newer check-in, a change to your targets or a restored plan has decided since.

## Phases and the review

- A **phase** has a goal (gain, maintain, lose), dates (an end can be "about"), a pace range, an
  optional review weight, target weight and body fat. A diet break is just a short maintain phase.
  Past its (soft) end date it says how far: "week 18 · 2 weeks past the end".
- **Pace range**: one slider with two handles in the phase sheet (0.05 to 1 kg a week, in steps of
  0.05) – drag the slow end and the fast end.
- **Body-fat ceiling** (optional, gain phases only): a body-fat percentage at which the phase should
  be reviewed. Nina compares it with your latest value of the body-fat method you track (the tape
  estimate counts). Leave it empty to switch it off.
- **Nothing switches by itself.** On the next phase's start date a card says "… starts today" with
  **Start**, **In a week** and Edit; the current phase runs on until you tap. An end date is soft:
  once it has passed, the weekly check-in still comes first on its days, and the end card waits
  behind it. Before your first phase starts, no measurement is due yet: the baseline comes on its
  start day.
- **Review**: when the 7-day average (never a single weigh-in) reaches the review weight – or in a
  gain phase the waist grew by the limit you set (4 cm unless you change it), waist-to-height
  rose to 0.5 since the start or body fat reached your ceiling – a card asks for a review: where you stand since the start (weight, lean and fat
  mass, waist, arm, chest, how well you followed the plan), then **Keep going**, **Hold my weight**
  until the next phase, **Start** the next phase **now** or **Change the end date**. If no full
  measurement was done in the last two weeks, it offers one first. **Decide Later** asks again in
  7 days. A decision answers what was reached when you made it: a decision on a waist or
  body-fat review doesn't use up the review weight (when the 7-day average reaches it later, that
  review still comes), and **Keep going** at the review weight doesn't use up the waist and
  body-fat limits (when one is reached later, the review comes again).
- **A maintenance bridge after a long gain**: when a gain phase has run for more than 12 weeks and a
  fat-loss phase comes next, the review (and the end of the phase) also offers **1 week at
  maintenance first** or **2 weeks at maintenance first**. Nina adds a short maintain phase from the
  switch day and moves the loss phase to start right after it – one message with Undo.
- **Pause** (holiday, ill): no checks, check-ins or coach reminders, and the paused days stay out of
  your pace, check-ins and adherence (and out of measured maintenance). Today and the Body page say
  *Paused · until 12 Feb* (or *since 3 Feb*), and **Resume** next to it on Today starts coaching
  again from that day; after two weeks of a pause without an end a calm card asks
  "Still on a break?" (**Later** asks again in a week). Afterwards "Welcome back – weigh in tomorrow
  morning" restarts your average.

## On Apple Watch

Once your plan is set up, the coach is on two of the watch's three pages (turn the Digital Crown:
Today, Log, Coach):

1. **Today**: the rings with today's day type in the middle. Tap the rings to pick another type for
   today; each type shows its calories, and flexible ones show "1 of 2 this week". **Back to
   Schedule** undoes a day you picked by hand. When your iPhone found a workout in Apple Health, Up
   next under the rings asks "Tennis day?" – one tap sets it, with Undo.
2. **Coach**: **Weigh in** as a wide button on top while this morning's weigh-in is open ("Last
   74.2 kg"), then your checks as round tiles with "2 of 4 done" above them – your weekly tape site
   such as **Waist** on its day and daily checks such as **Creatine**. Tick the last one and "All
   done today" shows.
   - Weigh in and Waist show a big number you set with the Digital Crown, 0.1 kg or 0.1 cm per
     click, starting from your last value; then tap **Save** (or double tap finger and thumb). If
     several weekly sites are due they come one after the other, and **Skip** moves on.
   - A check is ticked with one tap, and tapping again opens it again.
   - After every change a small **Undo** shows for a few seconds.
   - Under the tiles, your pace with the same words and numbers as on your iPhone: your 7-day
     average and weekly rate, including weigh-ins from your scale in Apple Health (your iPhone
     passes them on). If your scale already weighed you this morning, "♥ This morning 74.6 kg"
     shows and the weigh-in button goes away.

- Full measurements and body-fat checks stay on the iPhone.
- The watch shows your iPhone's numbers, Apple Health weigh-ins included, once Nina on your iPhone
  has read them (open it after weighing on the scale). Right after a weigh-in on the watch, it shows
  its own numbers until your iPhone has the new weigh-in.
- When you log on the watch, its Recent list follows the meal, like on the iPhone: the foods
  mostly logged at that meal first ("Mostly at breakfast"), then the rest.
- Weigh-ins from the watch reach Apple Health through your iPhone's next Health sync.

## Coach reminders

Settings → Reminders → Coach. All of them follow your plan and go away as soon as the task is done –
on any device.

| Reminder | When |
|---|---|
| Morning weigh-in | At your weigh-in time, until you've weighed in – and on a measuring day until the measurement is saved (a tap then opens it). Type your weight right in the notification (Weight…); on a day your weekly waist is due you can type it there too (Waist…); other measurements due that day get a Measure button (Body Fat when only body fat is due). A number that looks wrong comes back as "Is that right?"; tap it to check it in the sheet before it's saved. Checks timed for breakfast come along with a "done" button. |
| Daily checks | At the check's time or meal – only for checks with Remind on in My Plan (Taken / Not today). |
| Evening before a full measurement | 20:00 the day before. |
| Weekly check-in | 18:00 on the check-in day, until it's done. |
| Phase start, end and review | 09:00 on the day, and once at your review weight. |

- Nothing before 06:00 or after 21:00, and only one before 10:00.
- **Your iPhone sends them** by default (your Apple Watch shows them too). On iPad and Mac they are
  off unless you switch on "Also on this iPad" / "Also on this Mac".
- **"Turn on coach reminders?"** is asked once per device, right after a plan is first set up (in
  My Plan or with an import). Your iPhone also asks when the plan arrives from another device.
  Changing a coach reminder in Settings → Reminders → Coach counts as the answer, so it never asks
  again.
- Pausing coaching pauses them; meal reminders stay.
