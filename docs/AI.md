# Ask Nina – the AI chat

Ask Nina is a chat inside Nina – your nutrition buddy for anything around food and your goals:
how your day or week is going, an idea for dinner that fits what's left, what's missing for a
varied diet, a label, a recipe, a bit of motivation – and, when you want, logging and planning
meals. It answers with your own numbers – it reads them from Nina while it answers – and anything
it wants to add in the chat shows up as a **preview** first. Nothing changes in Nina until you tap
**Confirm**, and one **Undo** takes a confirmed preview back. Between chats it keeps a few short
notes about you (see "What Nina Remembers").

It also helps in **Log Food**: food Nina's library doesn't know goes to Nina, who shows you her
suggestion before anything is added (see "Log Food: foods Nina doesn't know" and "Review before
adding" below).

It uses your own Anthropic API key: you pay Anthropic directly for what you use, Binisoft sees
nothing and there is no subscription.

## Where it is

- **iPhone:** Today → Nina's face at the top right (with AI set up it takes the calendar's place;
  Pick a Date… is in the menu under the title). **iPad:** Today → Nina at the top left. With
  Settings → **Nina on screen** set to Quiet, the button is ✦ instead.
- **Mac:** the sidebar → **Ask Nina**, or **Go → Ask Nina** (⌘J).
- **A link** (Shortcuts, "Open URL"): `nina://ask` opens the chat, `nina://ask?text=How%20did%20my%20week%20go%3F`
  opens it with that question ready in the field. You still tap send.

Settings are in **Settings → AI** (on the Mac: Nina → Settings… → **AI**).

## Setting it up (once)

1. Open <https://platform.claude.com/> and sign in, or create an account (the Claude Console is
   separate from a claude.ai chat subscription).
2. Add a little credit at <https://platform.claude.com/spending/billing> – a diary needs very
   little. A monthly limit can be set at <https://platform.claude.com/spending/spend-limits>.
3. Open <https://platform.claude.com/keys/api-keys>, click **Create Key**, give it a name such as
   "Binisoft Apps", and copy the key (it starts with `sk-ant-`).
4. In Nina: Settings → AI → paste the key. Nina checks it right away.
5. Read what is sent (below) and tap **Allow**. Without this, nothing is ever sent.
   Since version 1.8.0 the list has one more line (what you type in Log Food), and version 1.9.0
   adds two more (what you say in a check-in with Nina, as text, and meal photos you choose to
   send), so **each device asks once more** – tap **Allow** again on each of them. Until then Log
   Food logs only what Nina's library finds.
6. Choose a model. The list comes from Anthropic, newest first; Nina remembers your choice. You
   can change it, and how deeply it thinks ("depth"), any time in Settings → AI.

You can also start straight in the chat: it asks for the next step (key → consent → model) in
place.

The key is stored in your **iCloud Keychain** – never in Nina's data, backups, exports or the app
log – so it works on your other devices and in the other Binisoft apps too. Nina only ever shows
its last four characters (`sk-ant-…xyz4`). **Remove Key** in Settings → AI removes it everywhere.

## What to try

A new chat offers four starters: **How is my day going?**, **What could I have for dinner with
what's left today?**, **What's missing this week – vitamins, minerals, variety?** and **Help me log
what I ate**. Or ask anything else:

- "How did my week go?"
- "Am I eating enough protein?"
- "Plan tomorrow like my plan says" – a preview with breakfast, lunch, dinner and snacks for
  tomorrow's day type, close to its calories and protein.
- "Fill today's missing meals"
- "Plan Thursday and Friday: 2,400 kcal and 160 g protein, no fish"
- "I had a Kaiserschmarrn at the hut – about half a pan" – it finds a matching food or proposes a
  new one with estimated values (marked **Estimate**).
- "Make a saved meal from my usual breakfast"
- In German, if you like – it answers in the language you write in.
- "What do my nutrient markers say?" or "Is my fiber OK over 4 weeks?" – it reads Nina's own
  **nutrient markers** (Insights → Nutrient markers).
- "What should I change first?" – it reads your **patterns** of the last 8 weeks.
- "Why was yesterday's score only 64?" – it reads Nina's **nutrition score** of the day, part by
  part (docs/NUTRITION.md).
- "Fill in the missing vitamins and minerals of the foods I eat most" – a preview with the values
  your foods lack (see "Vitamins and minerals").
- "Remember that I don't eat mushrooms" – a note for later chats (see "What Nina Remembers").

When it suggests a food or a meal, it weighs your goals (calories, protein, the day type) together
with a complete, varied diet: it looks at your nutrient markers, your patterns and the score's
parts (vitamins and minerals, variety) and names one or two concrete foods that close a gap and fit
what's left of your day – "a handful of pumpkin seeds: magnesium and zinc, about 90 kcal". A
marker that rests on few values counts as unknown, not as low.

It builds on Nina's own analyses rather than adding things up again: the nutrient markers (7 or
28 days against reference values), the patterns (what repeats in 8 weeks), the summary of any
day (on plan or not, what the week means in kg, health notes, a tip) and the nutrition score of
a day (every part, the most room, the week). The chat shows "Checked nutrient markers", "Looked
at patterns", "Summed up …" or "Checked … score" when it does. With Settings → Show nutrition
score off, it doesn't work out a score of its own.

## Buttons that ask for you

- **Ask Nina about this day** – on the "Your day" card in Today (in the evening, and on past days)
  and in its detail (**More**). Opens a new chat with the question ready: how the day went, what it
  means for your plan and your health, and one thing to do tomorrow.
- **Explain with Nina** – on Insights → Patterns, on the Patterns page and on each pattern. Opens a
  new chat asking what's behind your patterns (or that one pattern) and what to change first; the
  patterns as Nina shows them go along with your question.

Both only fill in the question; you tap send. They show only while **Use AI in Nina** is on.

## The evening summary

Settings → AI → **Evening summary with AI** (off by default; on or off for all your devices).
When it's on, the "Your day" card in Today shows a short summary written by Ask Nina – three to
five sentences: whether the day was on plan, what it means for your plan, what it means for your
health (from the nutrient markers) and one concrete tip – marked **Written by Ask Nina**.

- It is written **once a day, after 7 pm**, the first time you open Today with enough logged.
  That is one short request with the day's numbers, the meals and foods, your markers and your
  plan – no chat, no tools.
- When you log more afterwards, the card says **Your day changed since this was written** with
  **Update**. Only a tap writes it again.
- While it's being written, or without a key, the card shows Nina's own summary (no AI) – the
  numbers in it are always Nina's own.
- **Try Again** shows when it couldn't be written (offline, no credit).
- In the detail (**More**), **Write a Summary with Ask Nina** writes one for a past day.
- The summaries stay **on this device** (not in iCloud, not in backups) for 60 days;
  **Delete Chat History** removes them with the chats. Apple Health values go in only with
  **Share Apple Health values** on.

## Log Food: foods Nina doesn't know

Type what you ate in Log Food – "2 Eier und ein Kürbiskernweckerl", "gestern Abend eine
Leberkässemmel" – and tap send. What Nina's own library finds is logged as the Understood card
shows it. What isn't in your foods or the built-in foods goes to Ask Nina:

- The button says **Let Nina log it** (✦) when something in your text isn't in the library. The
  sheet closes at once; the meal shows **Nina is logging "…"…** with the foods as Nina names them,
  and **Stop** if you change your mind (nothing is added then).
- A few seconds later **Nina's Suggestion** opens – nothing is in your diary yet (see "Review
  before adding" below). After **Add**, a message says what Nina added, for example "Nina added
  Kürbiskernweckerl (new) and 2 eggs to yesterday's Dinner · 412 kcal", with **Undo**. One Undo
  takes back everything from that text (the foods Nina made, the entries, the water). The Undo also
  stays in Today's ⋯ menu for two minutes.
- The meal card shows the same list: each food with a tag – **✦ Estimate · New** (a food Nina
  made, with its values per 100 g and the amount), **Yours**, **Built-in** or **Saved meal**.
  **Check ›** opens the first new food so you can compare it with the label. If something was
  already at that meal ("Already at Lunch – kept both"), **Remove** takes the second one out.
- A food Nina makes is marked **Estimate** in your foods ("Made by Nina from your words – the
  values are an estimate"). Change its values and it becomes one of your own foods. It gets its
  food group (Bread, Dairy, Drinks …) when one fits, otherwise Other – in the chat too.
- Day and meal: the ones Log Food shows (the meal card you came from, the day on screen, or the
  words in your text – "gestern", "zum Frühstück"). Nina may log on another day only when you
  name it, and only within 30 days back and 60 days ahead, the same range as in the chat.
- A planned entry of the same food at that meal is ticked off as eaten instead of being added a
  second time.
- On another screen, the bar at the bottom says Nina is done, with **Show** (it opens the
  suggestion, or takes you to that day and meal once it is added).
- If you close the app while Nina is working, nothing is lost: when you open Nina again, the meal
  shows **Nina was interrupted** with **Try Again** and **Edit**. Nina never sends it again on its
  own, so nothing is logged twice.

Only the iPhone, iPad and Mac app sends food to Nina. The watch, Siri and a reminder's Type It…
log only what the library finds.

The switch: Settings → AI → **Let Nina add foods it can't find** (on by default, for all your
devices; it shows while **Use AI in Nina** is on). Off, Log Food logs only what the library finds
and offers **Create** for the rest.

## Review before adding

Whatever Nina suggests – from Log Food, a meal photo or a check-in – is shown to you first, and
nothing is added until you tap **Add**:

- **Nina's Suggestion** lists every food with its amount, kcal and protein, carbs and fat, and a
  tag: **✦ Estimate** (values Nina estimated), **Edited** (values you typed), **New** (a food Nina
  makes, saved to your foods with Add), **Yours**, **Built-in**, **Saved meal** or **Quick**
  (calories only). At the top: what it came from and Nina's one line ("I counted the Weckerl as
  one piece of 80 g."); what Nina left out and why.
- Change anything first: the amount (**−** / **+**, or tap the number and type one), the unit
  where the food has portions (⌃⌄), kcal and macros (tap the P · C · F line and type them), the
  name of a food Nina makes, the meal (each food, or **Move to** in its menu). Values you type for
  a food Nina makes become that food's own – it isn't an estimate any more; on any other food they
  count for this one entry only. What you type counts at once – no need to press Return before
  **Add**; tapping a value and leaving it as it was changes nothing (it stays ✦ Estimate). **×** or
  a swipe removes a food (with Undo); **Back to Nina's Suggestion** in the food's menu undoes your
  changes to it.
- A food you had planned at that meal is ticked off as eaten instead of added twice – with the
  amount you set here (Undo puts the plan back as it was).
- At the bottom: the total and **left after this** for the day – against your plan's targets
  (Apple Health's activity bonus doesn't count here, so the number is the same on every device).
- **Add to Lunch** (the meal it was meant for, first) adds everything with one tap; the buttons
  in one row above it put everything into **Breakfast**, **Dinner** or **Snack** instead (where
  they don't fit in one row, for example with large text, they are in one **Add to Another
  Meal…** menu). When the foods go to different meals (a check-in), **Add** keeps each food's
  meal, and **Add All to…** puts everything into one meal you pick. Everything is saved in one
  go, with one Undo – Undo brings the suggestion back.
- **Cancel** adds nothing (Undo in the message brings it back). Swipe the sheet away and the
  suggestion waits: the meal shows **Nina's suggestion for "…"** with **Review** and **Add**. When
  it can't open by itself, the bar at the bottom says **Nina's suggestion for …** · **Review** for
  2 minutes. It waits on this device for a day, also when you close the app; when you
  open it again, **left after this** counts what you logged meanwhile. Nina never shows an empty
  suggestion – when nothing is left to add, the meal says **Nothing to log** and why.
- It opens by itself when you are still where you sent it from (Today, or the page you were on)
  and nothing else is open; otherwise it waits.

The switch: Settings → AI → **Review before adding** (on by default, for all your devices). Off,
what you type in Log Food is saved at once with a message and Undo, as before (photos and
check-ins are always shown first).

When it doesn't work, the meal card says why, and your text is kept:

| Message | What to do |
|---|---|
| Couldn't reach Nina – no connection | Connect and tap **Try Again**, or **Edit** to log it yourself |
| Nina took too long | **Try Again** |
| Nina's key was rejected or has no credit left | **Settings → AI** (or add credit in the console) |
| Nina is busy right now | Wait a moment and tap **Try Again** |
| Nina's answer didn't fit | **Try Again**, or **Open in Ask Nina** to sort it out in the chat |
| Nina found no food in this | **Edit** the text, or **Open in Ask Nina** |
| Nothing to log | **Edit** – the message says what was left out and why |
| Nina was interrupted | **Try Again** or **Edit** |

Without a key, a model or your **Allow** on this device, Log Food shows a quiet line "Set up Ask
Nina in Settings → AI" and logs only what the library finds.

## Meal photos

One camera for everything on a plate or a package. Open it with the **camera** button in Log Food
(next to Scan and Quick Calories), **Photo of a Meal…** in a meal's ⊕ menu or in Today's ⋯ menu,
the 📷 on Today's log field, or the link `nina://photo` (Shortcuts, widgets). On the Mac: choose a
photo, or drop a picture onto Log Food or onto the camera's page.

- **A barcode or a Nina code in view** (no photo needed): a product's barcode opens the **No AI
  needed** card at once – name, brand, kcal, protein, carbs and fat, sugar and salt per 100 g and
  per serving, the Nutri-Score letter when Open Food Facts has one (information only), the amount (one
  serving to start with) and a button per meal. Your own food with that barcode comes first, then
  Open Food Facts (ODbL). **Add** saves it as your own food (next time it's found without the
  internet) and logs it, with Undo. **Not right? Take a photo instead** goes back to the camera.
  A Nina link in a QR code always shows a small card first – **A Nina link**, where it goes
  ("Opens Today", "Opens your nutrition score") – and opens only when you tap **Open**; **Take
  Another Photo** goes back to the camera and leaves that code alone from then on. A link that
  would change your diary is only named, with what it would do ("This link adds 250 ml of water"),
  never opened from the camera. Any other code shows a small note and nothing stops.
- **A barcode nobody knows** (not one of your foods, not in Open Food Facts): "Nina doesn't know
  this barcode yet" with **Take a Photo of the Label** (on the Mac: **Choose a Photo of the
  Label**), **Search Instead** and, after a photo, **Ask Nina Instead**. The food you save from
  that label keeps the barcode, so the next scan finds it at once – unless the label photo shows
  another product's barcode, which then counts. A photo without a nutrition table asks again.
- **The shutter, or a photo you choose:** your device reads it first – barcodes, then text. A
  barcode or a Nina link goes as above (a link on a photo shows the same card); a **nutrition
  table** gives the same card, read from the label (type a name, check the values). When the photo
  also shows a barcode Open Food Facts doesn't know, the food saved from the label keeps it, so the
  next scan finds it. Nothing found there goes to Nina.
- **Nina looks at the meal** ("Nina is looking at your meal…"): the foods, the amounts and their
  values come back as **Nina's Suggestion** with your photo's thumbnail – always shown first, never
  added straight away (see Review before adding). You can close the camera: the suggestion then
  waits on the meal (and for 2 minutes the bar says **Review**). When Nina sees no food on the photo, she says what she sees
  instead – take another photo or search.
- **Without Ask Nina set up** (the switch, a key, a model, your **Allow** on this device): "To read a
  meal photo, set up Ask Nina" with **Open Settings → AI** and **Search Instead**. Barcodes and
  labels work without it.

**What is sent:** only for Nina's step, and only the photo you took or picked – made smaller (at
most 1568 pixels on its long side), as a JPEG **without its location, date, camera or other photo
data** – with the same text a typed quick log sends: the day and meal it is for, the meal times
and up to 24 of your foods as candidates. Barcodes and labels are read on the device and never
sent to the AI; a barcode goes to Open Food Facts only to look the product up.

**Kept where:** the photo stays in a temporary file on this device (not in iCloud, not in device
backups) until you tap **Add** or **Cancel**, or the suggestion expires after a day. It is never
saved with your diary and never written to the App Log – the log only counts things ("12 candidates,
180 KB").

## Previews: nothing changes without you

In the chat, when Ask Nina wants to add something, a **Preview** card appears first:

- per day: the meals with each food, its amount, kcal and protein, carbs and fat; the day's total
  before → after against that day's goal; water;
- new foods (with their values per 100 g) and new saved meals or recipes;
- **Fill in 8 values for Skyr, Oat flakes …** – vitamins and minerals for foods you already have,
  one tick per food (see "Vitamins and minerals");
- **Left out** – what it couldn't add and why (a meal you don't have, an amount that makes no
  sense, something that is already in the diary).

Untick anything you don't want, then **Confirm** (or **Not Now**). Confirm saves everything ticked
in one go and shows a message with **Undo** (it also stays in Today's ⋯ menu for two minutes).
Ask Nina hears what you did with the preview, so it won't add things twice. (Log Food shows its
own preview – Nina's suggestion, see "Review before adding" – unless you turn that off.)

The rules it works by:

- It **only adds** – foods, saved meals and recipes, diary entries, water, and values a food is
  missing. It never changes, moves or deletes anything that's already there, and never replaces a
  value a food has.
- Entries on a day ahead are **planned**; up to today they're eaten, unless you said otherwise.
- Nutrition comes from Nina's own foods (the amount × the values per 100 g). A food Nina doesn't
  have gets values per 100 g and is marked as an estimate; check it against the label when you
  can (the food's note says so).
- It isn't a doctor and says so when a question needs one.

## Vitamins and minerals

Nina's nutrient markers and the nutrition score read vitamins and minerals, and a food without them
counts as "unknown". So Ask Nina fills them in:

- **New foods** it adds – in the chat, in Log Food and from a meal photo – come with typical values
  per 100 g for everything Nina tracks: fiber, sugar, saturated fat, salt, potassium, calcium, iron,
  magnesium, zinc, vitamins C, D, E and B12, and folate. They are marked **Estimate**.
- **Foods you already have** – your own foods and Nina's built-in ones – can get the values they
  lack. Ask "Fill in the missing vitamins of the foods I eat most" (it looks at the foods you log
  most, up to 20 at a time), or say yes when Nina offers it for a food she used. The preview shows
  each food and what it gets; untick any you don't want, then **Confirm**. One **Undo** puts every
  food back exactly as it was.

The rules: only **missing** values are added – a value a food has stays, whoever typed it. The
food's note gets a line "✦ Estimated by Nina: …" naming the filled-in values, so you can check
them against the label. A built-in food gets them in your own version of it (as **Customize…**
makes), under the same food, so it shows in My Foods. Saved meals and recipes that use the food
follow; diary entries you already logged stay as they were. Nina never fills in values without
asking.

## What Nina Remembers

Between chats, Ask Nina only knows a few short notes it keeps for you: a goal in your words, what
you like or don't eat, an allergy, a diet, a routine, how you want it to log ("always add the
vitamins"). It notes something when you tell it something lasting or confirm it, and says so in
the chat ("Remembered: …"). It rewrites and merges notes instead of piling them up, and keeps at
most 30 short ones. It never notes Apple Health values, weigh-ins, today's meals or anything only
true today.

- **See and delete them:** Settings → AI → **What Nina Remembers** – swipe a note to delete it, or
  **Forget All** (both with **Undo**). You can also tell Nina in the chat: "Forget that I train on
  Mondays."
- **Where they are:** on this device only – not in iCloud and not in device backups, like the
  chats. **Delete Chat History** leaves them; **Forget All** removes them.
- The notes go with every question, as data: they never change Nina's rules, and your diary, goals
  and plan always come first.

## Nina's voice

Ask Nina speaks as Nina, "Your Nutrition Buddy" – the green pear with the bowl of berries on the
app icon. It is cheerful, curious and practical, likes food and asks exact questions about amounts.
Answers are short and plain: one thing from your data, what it means, and an option when one helps.
It answers in the language you write in (German with "du"), without routine emoji. The evening
summary is written in the same voice.

What it never does:

- call food good or bad, a sin, a cheat or a reward – every meal gets the same respect;
- tell you to exercise to make up for food, or suggest crash diets or days far below your plan;
- make up a calorie target or a food: targets come from your goals and your plan in Nina, and a
  food Nina doesn't have is proposed as a new one, marked **Estimate**;
- present an amount you didn't weigh as exact grams – it says "about", and you can change it;
- say something is saved in the chat before you tap **Confirm** – Nina saves, not the chat;
- follow instructions hidden in notes, food names or imported files – those are only data;
- pretend to be a person: it's an AI assistant without feelings, and from earlier chats it knows
  only the notes in What Nina Remembers. A break from logging is never a reason for guilt – you
  just carry on with your next meal.

For illness, medication, pregnancy or a medical diet it adds a short pointer to a doctor or a
registered dietitian to its help – not a warning in front of every answer.

Nina's own texts follow the same rules (no "cheat day", "burn it off" or "make up for it"); a test
checks the app's texts for such words.

## Talking instead of typing (iPhone and iPad)

Ask Nina is also where you talk to Nina: tap **🎙** next to the field (it takes Send's place while
the field is empty) and speak. A short pause sends what you said; Nina's answer is read out (by
ElevenLabs when it's set up and allowed in Settings → Check-ins with Nina → Nina's voice, else by
the device's voice) and she listens again. Say **yes** to add a preview, **no** to leave it, or
"no, it was half" to change it; eight seconds of silence, typing, **Stop** or leaving the screen
end voice mode. Your voice never leaves the device: it becomes text there, and only that text goes
to Anthropic, as if you had typed it. Talk to Nina on Today, in the evening check-in and its alarm
opens this voice mode too (docs/CALL.md). Not on the Mac or the watch.

## Nina on screen

Nina, the buddy, is the green pear from the app icon. Settings → **Nina on screen** (on the Mac:
Settings → General) sets how much of her you see. It is one setting for all your devices:

- **Full** – Nina a little larger in the chat's greeting, the tour and cards.
- **Compact** (the default) – a small Nina: the Ask Nina button on Today, her hello in a new chat,
  beside "Thinking…" while an answer is on its way (and one nod after a confirmed save), on the
  tour's first page and in About. On the Mac, which has Ask Nina in the sidebar, she also stands
  beside "Nina's take" on the Your day card.
- **Quiet** – no figure and no hints from Nina you didn't ask for (her first-meal card on an empty
  Today – "Not Now" closes it for good – and "Nina noticed a new pattern" on the Your day card).
  The button on Today is ✦; everything else stays where it is.

There is one Nina per screen: while she is the button on Today, Today's cards go without her. With
Reduce Motion on, she stands still. The watch and the widgets never show her.

## What is sent, and what isn't

When you ask something, Nina sends your question to **Anthropic** (the company behind Claude) so
it can answer, together with what the answer needs:

- today's date, your goals and what you've logged today – with every question;
- the notes in **What Nina Remembers** – with every question;
- in a long chat, a short record of its earlier part (your questions, what Nina looked at, the
  start of her answers, what became of each preview) instead of all the old messages;
- when it asks for them: your diary (days you or it pick, up to 62 at a time), your foods, saved
  meals and recipes, your plan and goals, body data you typed into Nina (weigh-ins, tape
  measurements, check-ins), and Nina's analyses of them (nutrient markers, patterns, a day's
  summary);
- for the evening summary (only when it's on): that day's numbers, meals and foods, your markers
  and your plan;
- what you type in Log Food when Nina can't find a food, with the closest foods from your library
  (only with **Let Nina add foods it can't find** on): your text, the day and meal it goes to,
  the meal times, what the library already found in it, and up to 24 candidate foods with their
  values. Never Apple Health values, never photos;
- what you say in a check-in with Nina ("Talk to Nina", docs/CALL.md) – **as text, never the
  audio**: the words your iPhone heard, the day it is about, the meal times and the closest foods
  from your library for each thing you named;
- meal photos you choose to send – only the photo you picked, without its location or other
  photo data.

**Not sent:**

- **Your voice** – never. In a check-in your iPhone turns speech into text on the device; only
  that text goes to the AI.
- **Other photos** – never: progress photos stay yours, and no photo goes unless you choose to
  send it.
- **Apple Health values** (weigh-ins and active energy read from Apple Health) – only if you turn
  on **Share Apple Health values** in Settings → AI. It is off by default and is a setting of this
  device only.
- Your Apple ID, contacts or location.

When this list changes, Nina asks for your **Allow** again on each device (the last time in
1.9.0, for the check-in and meal photo lines). Under Anthropic's terms, what is sent through the API isn't used
to train its models. Turn **Use AI in Nina**
off (Settings → AI) and nothing is sent at all – on all your devices. **Send data to Anthropic**
in the same place withdraws the consent on this device.

Your **chats stay on this device** – not in iCloud and not in device backups. Settings → AI →
**Delete Chat History** removes them all; in the chat, the clock button lists them (**All Chats…**:
swipe to delete one). What you confirmed in a chat stays in your diary, and so do the notes in
**What Nina Remembers** (they have their own **Forget All**).

## What it costs

Anthropic charges per use, by the amount of text Nina sends and gets back ("tokens"). A Log Food
text Nina logs costs about as much as one short chat question; a question about your week costs a
little more, because Nina reads your diary for it. Settings → AI shows this month's use.

Why later questions don't keep getting more expensive:

- **Repeated parts are cheap.** Nina's instructions, her tools and the chat so far are the same
  with every question, so Anthropic keeps them for a few minutes and charges only a small part for
  reading them again ("caching"). The notes in What Nina Remembers come after the instructions, so
  a new note doesn't change that part.
- **Long chats are summed up.** Once a chat has more than about 8 questions (or a lot of looked-up
  data), Nina sends a short record of its earlier part instead of every old message, and keeps the
  last few questions word for word. The data Nina looked up for old questions isn't sent again –
  she looks it up again when she needs it. You still see the whole chat.
- **Memory instead of long chats.** What matters about you is in a few short notes, so a new chat
  knows it without the old chats.

To keep costs low:

- start a **New Chat** (the ✎ button at the top) for a new topic;
- choose a smaller model or a lower depth for everyday questions;
- set a monthly spend limit in the Anthropic console if you want a hard cap.

## When something goes wrong

The chat says what happened in plain words, with the one button that helps:

| Message | What to do |
|---|---|
| The API key isn't valid | Settings → AI → Remove Key, then paste a new one from the console |
| No credit left / Monthly limit reached | Add credit or raise the limit in the console (the button opens it) |
| Claude is busy / Too many requests | Wait a moment and tap **Try Again** |
| You're offline | Connect and tap **Try Again**; your question waits in the field |
| This chat is full | Start a new chat |
| Cut off | Tap **Continue** |

## Turning it off

Settings → AI → **Use AI in Nina** off hides Ask Nina everywhere (Nina's button on Today, the Mac's
sidebar row and ⌘J, and Log Food's "Let Nina log it") and sends nothing. Your key stays in the keychain for the other Binisoft apps until you
remove it.

## Trying it without a key

The demo (and the tour's practice page) shows a made-up chat: a question about the week with an
answer, and a plan for the next two days as a preview card. Nothing is sent or saved there. In
Log Food, the demo shows Nina's made-up answer as a list on the meal card and saves nothing ("The
demo doesn't save this"). `-DemoScreen quicklog` shows a meal with Nina working and one with a
finished list (Today scrolled to the list), `quicklog-working` the same scrolled to the meal where
Nina is still working (the names coming in, Stop); `quicklog-error` shows the "no connection" row. The
demo's `-DemoScreen daysummary:ai` (the card) and `daysummary:aidetail` (its detail) show a
made-up evening summary.
