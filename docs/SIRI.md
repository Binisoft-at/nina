# Nina – Siri, Shortcuts, controls and the coach widget

Nothing needs setting up: Siri knows the phrases as soon as Nina is installed, and the controls
and widgets are in the usual galleries. Open Nina once after installing (and after changing your
plan): that is when Siri learns your plan's day types and checks, and when the Coach widget gets
its numbers.

## Say it to Siri

Siri understands these in English and in German (whatever language Siri speaks on the device).
"Nina" is always part of the phrase.

| What | English | German |
|---|---|---|
| Log food (the same text as quick add: "2 eggs and a toast") | "Log food in Nina" | "Essen in Nina eintragen" |
| A glass of water (your glass size) | "Log water in Nina" | "Wasser in Nina eintragen" |
| What's left today | "How many calories are left in Nina" | "Wie viele Kalorien habe ich noch in Nina" |
| Weigh-in in kg | "Log weight in Nina" | "Gewicht in Nina eintragen" |
| Today's day type | "Today is a Tennis day in Nina" | "Heute ist ein Tennistag in Nina" |
| Tick off a daily check | "Mark Creatine done in Nina" | "Creatine in Nina abhaken" |

- **Day types and checks** are the ones in your plan (My Plan), said with the name they have there.
  Siri learns the names when Nina opens after a change; a day type also works as "Tennis day" or
  "Tennistag". "Back to Schedule" lets the plan's schedule pick the day type again.
- **Weight**: Siri asks "How much do you weigh, in kilograms?" – say "74,2" or "74.2". It goes
  through the same check as the weigh-in sheet: more than 3 kg from your 7-day average asks
  "Save it anyway?", and something like "742" offers 74.2 kg instead. Outside 25–300 kg nothing is
  saved.
- **What Siri answers** stays English (Nina's texts are English); only the phrases you say have a
  German version.
- When Nina is open, a Siri request shows the usual message with **Undo** – food and water too.
- **Food** goes to the meal that fits now: the meal of the hour, or one whose time has passed with
  nothing logged yet (a late breakfast still goes to breakfast). A saved meal already planned there
  (a routine) is eaten as planned, not logged a second time.
- **Water**: 1 to 5,000 ml at a time; anything else adds nothing and Siri says so.
- **Locked iPhone**: "Log weight" asks you to unlock first, because Siri's answer says your
  7-day average.

## Shortcuts and the Action button

All of the above are actions in the Shortcuts app (search "Nina"), plus three that open Nina:
**Open Log Food**, **Open Weigh-In** and **Open Nina and Add Water**. On an iPhone with an Action
button: Settings → Action Button → Controls → Nina → *Log Food*, *Weigh In* or *Add Water* – or
choose Shortcut → Nina → *Log Water* to add a glass without opening the app.

## Controls (Control Center and Lock Screen, iPhone)

Open Control Center → tap **+** (top left) → **Add a Control** → search "Nina":

| Control | What it does |
|---|---|
| Log Food | Opens Nina at Log Food for the meal that fits the time |
| Weigh In | Opens Nina at the weigh-in |
| Add Water | Adds a glass of water (your glass size, Settings → Diary → Water glass) **without opening Nina**, and shows today's water |
| Scan Barcode | Opens Nina straight at the barcode scanner |
| Quick Calories | Opens Nina at Quick Calories, to log a number of calories |

On the Lock Screen: touch and hold it → **Customize** → Lock Screen → tap one of the two buttons
at the bottom → choose a Nina control. On the Action button: Settings → Action Button → Controls
→ Nina → *Scan Barcode* goes straight into the camera.

**On the Apple Watch** (watchOS 26): the iPhone's controls show up in the watch's Control Center
and Smart Stack by themselves. Add Water works there too – the glass lands in Nina on the iPhone.

When Nina comes to the front within ten minutes of a glass added from Control Center, the
message at the bottom says so ("From Control Center: +250 ml water") with **Undo**.

## The Today and Water widgets (iPhone, iPad)

Touch and hold the Home Screen → **Edit** → **Add Widget** → Nina → **Today** (small, medium or
large) or **Water** (small); on the Lock Screen → Customize → the widget row → Nina.

Buttons on the widgets work **without opening Nina**:

| Widget | Button | What it does |
|---|---|---|
| Today, medium | ⊕ next to "Lunch – your usual" | Logs your usual for that meal (a saved meal, or a food at its usual amount) |
| Today, medium | ✓ next to "Eaten as planned?" | Marks the planned food as eaten |
| Today, medium | ○ next to a check | Ticks the check off; the next open check takes its place |
| Today, medium | 💧 + | Adds a glass of water |
| Today, large | ✓ / ⊕ on a meal | The same for every meal of the day; + opens Log Food on that meal |
| Today, large | − / + next to the water | Takes the last glass back / adds a glass |
| Water | − / +250 ml | Takes the last glass back / adds a glass (your glass size) |
| Water, Lock Screen | the round gauge | Adds a glass |

After ⊕ or ✓ the widget shows "Added Usual breakfast · 456 kcal" with **Undo** for two minutes;
the Undo moves what was logged to Recently Deleted (Settings → Recently Deleted). When Nina comes
to the front within ten minutes, the message at the bottom says what the widget did
("From the widget: …"), again with Undo.

A tap anywhere else on a widget opens Nina: the small Today widget and the round Lock Screen one
open Log Food on the meal that fits the time, the others open Today. Before Nina was opened once,
the Today widget says "Open Nina to start today" instead of showing made-up numbers.

**Smart Stack**: in a stack the Today widget comes up around your main meals while nothing is
logged there, and in the evening while water is under half the goal; the Coach widget during the
morning weigh-in, on measurement days and in the evening while checks are open.

**StandBy and clear glass**: the faces work without their green background (StandBy at night,
iOS 26's clear widgets) – the rings stay readable on black and on glass.

If iOS doesn't start Nina for a tap (rare, e.g. right after a restart), the tap is kept and shown
on the widget at once, and Nina adds it the next time it opens – never twice.

## The coach widget (iPhone)

Touch and hold the Home Screen → **Edit** → **Add Widget** → Nina → **Coach** (small or medium),
or on the Lock Screen → Customize → the widget row → Nina → Coach.

It shows:
- the **day type** with today's calories ("🏋️ Gym · 2,500 kcal"),
- the **7-day average** and the **weekly rate** with the status words ("+0.15 kg/wk · In range",
  green, orange or red like in the app),
- **Weigh in** until the morning cutoff of your plan, as long as there's no morning weigh-in,
- the **next measurement** ("Waist · today", "Full measurement · Thu"),
- the **checks** still open today (the medium widget lists them; a tap ticks one off).

A tap opens the right place: the weigh-in, the measurement, the check, or the Body page. Without a
plan the widget offers "Set up your plan in Nina". It changes to the next day by itself at the
time your day starts (Settings → Day starts at).

**Privacy**: the widget's numbers come from a small file on this iPhone only (never in iCloud and
not in device backups), because the 7-day average can include weigh-ins from Apple Health. The
weight is hidden on the Lock Screen while the iPhone is locked. What goes where:
[HEALTH.md](HEALTH.md). All of it in the tour's "What's new": [TOUR.md](TOUR.md).

## Links

The widgets, the controls and the reminders use Nina's links, which also work in your own
Shortcuts (action "Open URL"). All of them open Nina; the ones marked ✎ also write something, with
Undo in the message.

| Link | What it opens or does |
|---|---|
| `nina://today` | Today (`?day=2030-03-14`: that day) |
| `nina://add` | Log Food for the meal that fits now (`?meal=lunch`, `&day=2030-03-14`: that meal and day, up to today; `&text=2%20eggs`: typed into the search, ready to add) |
| `nina://log?item=<food>` | Log Food straight at one food's amount page, or a saved meal's Adjust & Log (`&meal=lunch`) |
| `nina://quick` | Quick Calories |
| `nina://scan` | The barcode scanner |
| `nina://water` ✎ | Adds a glass of water (`?ml=250`: that amount, 1 to 5,000 ml) |
| `nina://weigh` ✎ | The weigh-in (`?value=74.2`: saves it when it looks right, else asks; `&check=1`: always asks) |
| `nina://measure` | The tape measurement that is due (`?mode=weekly`, `full`, `assessment` or a site like `waist`) |
| `nina://checkin` | The weekly check-in |
| `nina://daytype/<id>` ✎ | Today's day type (without an id: back to the schedule) |
| `nina://check/<id>` ✎ | Ticks a daily check (`?state=skipped`: not today, `?state=open`: open again) |
| `nina://import` | Import CSV |
| `nina://plan` | My Plan |
| `nina://progress` | Progress → Body |
| `nina://review/<phase id>` | A phase's review |
| `nina://foods` | Foods |
| `nina://settings` | Settings |

Day type and check ids are the ones in your plan (My Plan). A link Nina doesn't know opens Today.

## German phrases and the app language

So that Siri can understand German phrases, Nina now tells iOS that it supports German as well as
English. Nina's own screens stay English, but on an iPhone, iPad or Mac set to German, the parts
the system draws for Nina follow German (for example "Abbrechen" in system dialogs, the photo
picker, and dates written as "Mo., 10. Nov."). To have everything in English: Settings → Apps →
Nina → Language → English.
