# Talk to Nina – the check-in

Since 1.9.0 you can **tell Nina what you ate**, out loud. Nina reads what is still open in your
diary, you answer in your own words – "breakfast was two eggs and a toast, for lunch a schnitzel,
dinner a pizza and an apple as a snack" – and Nina shows what she understood. Nothing goes into
your diary until you say **yes** or tap **Add**, and you can change anything first.

It is not a phone call: no phone number, no server. It runs in the Nina app on your iPhone (and
iPad). It needs Ask Nina set up (docs/AI.md), because the AI turns your words into meals.

## One screen to type or talk (since round 11)

When Ask Nina is set up, **Talk to Nina opens Ask Nina** in voice mode (iPhone and iPad) – the
same screen where you type. Tap **🎙** next to the field (it takes the place of Send while the field
is empty) and just talk: a short pause sends what you said, Nina answers out loud and listens
again. Say **yes** to add a preview she shows, **no** to leave it, or "no, it was half" to change
it. Eight seconds of silence, typing in the field, **Stop**, or leaving the screen ends voice mode.

- The evening check-in's **Talk to Nina** (notification or alarm) starts a new chat: Nina says
  what is still open ("Dinner isn't logged yet – what did you have?") and listens.
- Today's 🎙 and Nina's own menu continue the chat you're in.
- A **`nina://call`** link opens Ask Nina and waits for your 🎙 tap – a link never starts the
  microphone by itself.
- Questions are fine – "how many calories do I have left?", "what should I eat tonight?" – Nina
  answers them like any other question in Ask Nina.

Without Ask Nina set up, Talk to Nina still opens the check-in screen below. There it answers the
day's questions from your diary on the device ("You have 743 kcal left today.", protein left,
what you ate, a meal, the meals still open) and says that logging by voice needs Ask Nina.

## Where it is

- **Talk to Nina** (🎙 in Today's bar at the bottom) starts a check-in right away.
- **The evening check-in**: a notification at the evening time (Settings → Check-ins with Nina, off
  until you switch it on), or an alarm with **Ring like an alarm**. **Talk to Nina** in it starts
  the check-in; tapping the notification itself opens the Start screen.
- **`nina://call`** (Shortcuts, a widget, another app) opens the check-in's **Start** screen. A link
  alone never starts the microphone – only your tap on **Start** does.

Not on the Mac or the Apple Watch in this version: on the Mac a check-in link opens **Log Food**,
where you can type the same words. A check-in notification that shows on the watch opens Nina's
Today there; answer it on the iPhone.

## The evening check-in

One notification a day, at the evening time (20:30 unless you change it), and only when it helps:

- a main meal (breakfast, lunch, dinner or your own meals – snacks don't count) has nothing
  logged by then, **or**
- less than half of the day's calorie target is logged – "is anything missing?" (switch this
  reason off with **When little is logged**; then only open meals ring).

Being over your target is never a reason: Nina only asks about what may be missing.

It does not come in the quiet hours (22:00–07:00 unless you change them), during a coach pause, or
when Ask Nina isn't set up. It follows your diary's day start: with the day starting at 3:00, a
1:00 check-in still belongs to the evening before. Log your meals on any device and it goes away
by itself – also from the Notification Center. When it comes, it takes the place of that evening's
"Dinner logged?" reminder, so you get one notification, not two.

Its buttons: **Talk to Nina**, **In 30 min** (it comes once more, 30 minutes later) and **Not
today**. If you open it after logging everything elsewhere, Nina just says it's all done – also
when you tap the notification itself.

The switch is a setting of **this device only**: switching it on on the iPhone doesn't make the
iPad ring too.

### Settings → Check-ins with Nina

- **Evening check-in** – on or off (off until you switch it on). Switching it on asks for
  notifications, the microphone and speech recognition, and checks that this iPhone can understand
  your language by itself. **Listening: Ready on this device** means it can; otherwise turn on
  Dictation for the language (iPhone Settings → General → Keyboard → Dictation) and tap **Set Up
  Listening**. You can always type instead.
- **Time** – when the evening check-in comes (20:30).
- **Ring like an alarm** – the evening check-in rings like an alarm instead of a notification
  (below). Off until you switch it on.
- **When little is logged** – also ring when less than half of the day's target is logged.
- **Quiet hours** – no check-in in between (22:00–07:00). If the time falls into them, Settings
  says so.
- **Spoken language** – Automatic (like your food names), English or German.
- **Nina's voice** – this device's voice or ElevenLabs (one step, below), and **Hear Nina** to try it.
- **Ask before adding: Always** – Nina reads back what she understood and adds it only after your
  yes or a tap on **Add**, every time. It is not a switch.

### Ring like an alarm

Switch on **Ring like an alarm** in Settings → Check-ins with Nina (iPhone and iPad), and the
evening check-in rings like an alarm clock instead of coming as a notification:

- it rings **also on silent and in a Focus**, shows on your **Lock Screen** and in StandBy, and on
  your **Apple Watch** when it is paired with the iPhone at that time;
- **Talk to Nina** on the alarm opens Nina straight into the check-in (unlock first if asked); the
  alarm's own stop control just stops it. There is no In 30 min or Not today on the alarm.

The first time you switch it on, the iPhone asks whether Nina may set alarms – tap **Allow**. If
you don't, the switch goes back off and Settings says where to allow it later: the Settings app →
Nina. While alarms aren't allowed, the check-in comes as a notification, as before.

Everything else stays the same: the same time, the same reasons, at most once a day, never in the
quiet hours or during a coach pause. Log the open meal on this iPhone before the time and the
alarm is cancelled. One limit: if you log it on another device (the Mac, the iPad, the watch) while
this iPhone is asleep, the alarm may still ring – Nina cancels it the next time she updates (when
the iPhone gets the change or you open Nina). If it rings anyway and you tap Talk to Nina, she just
says it's all done. The alarm is set for the next day and a half; a check-in further ahead stays a notification
until Nina updates again (at the latest when you open her), so a day you don't open Nina still gets
its check-in.

The switch belongs to this device only, like the other check-in settings.

## A check-in, step by step

1. Nina says what is open: "Lunch and dinner aren't logged yet. 820 kcal and 60 g protein left."
   If yesterday has an empty main meal, she mentions it too. "Left" is your target minus what you
   ate – without the activity bonus from Apple Health.
2. You talk. The captions show what Nina hears. Pause as long as you like between meals; the turn
   ends after a short silence, when you say "that's all" / "das war's", or when you tap **Done**.
   While Nina speaks, she doesn't listen – tap anywhere to stop her and talk.
3. Nina works it out (one request to the AI, a few seconds) and reads back what she understood,
   meal by meal, with the total: "That's 2,140 kcal – 260 kcal left after this. Shall I add it?"
4. Say **yes** (or tap **Add**): it goes into your diary in one go, with one **Undo**. Say **no**
   and what to change ("no, the pizza was only half"), or tap **Change** to fix it on screen.
   **Cancel** takes the suggestion away (with Undo). If you say nothing, the review just waits for
   your tap – Nina never adds on her own.
5. "Anything else?" – tell her, or say "no thanks" and she says goodbye.

**Keyboard** types instead of talking, any time – the words Nina heard so far wait in the field.
Leaving the app during a check-in does the same (the microphone can't listen there); tap **Talk**
to go on. **End** stops at once; nothing is added, and a suggestion that waits stays on Today
("Nina's suggestion … not added yet", with Review and Add).

Language: Nina speaks and listens in your food-name language (Settings → Food names) unless you
pick one under **Spoken language**. German food names: a German check-in, with Austrian words like
Paradeiser, Semmel or Topfen. Buttons and labels stay English.

## Nina's voice

Nina speaks with the iPhone's own voice. If you like, she can speak with a voice from
**ElevenLabs** instead – the same key Maria and Hera use. It is one step:

1. Settings → Check-ins with Nina → **Voice: ElevenLabs**.
2. Nina asks once, right there: **Send Nina's sentences to ElevenLabs?** – with what goes there
   (the sentences she says out loud, in a check-in and in Ask Nina's voice mode, with the meal
   names, foods and kcal she reads back) and what never does (your voice, Apple Health values,
   photos). Since round 11 this includes Ask Nina's spoken answers, so a yes from Build 85 is asked
   once more. While Settings → AI → Share Apple Health values is on, Ask Nina's answers are spoken
   by the device's voice, never ElevenLabs. Tap **Allow**. Nothing is sent before that, and
   a key that Hera or Maria saved doesn't switch it on by itself – only your **Allow** does.
   **Cancel** keeps the iPhone's voice.
3. If you saved the key in Hera or Maria, Nina takes it over (**Key: Saved**) – nothing to paste.
   Otherwise create one at ElevenLabs (Developers → API Keys,
   [elevenlabs.io/app/developers/api-keys](https://elevenlabs.io/app/developers/api-keys)), paste it
   and tap **Save Key**. A key with restrictions needs at least *Text to Speech* and *Voices* (Read);
   *Models* (Read) lets Nina pick the speech model, without it ElevenLabs' default model speaks.
   When a permission is missing, Settings names it under **Voices** or **Hear Nina** – allow it for
   the key at ElevenLabs, or make a new key without restrictions, then **Remove Key** and paste the
   new one (the key is shared, so Hera and Maria get it too).
4. Nina picks a **Voice** and a **Speech model** from your ElevenLabs account by herself as soon as
   the lists load – nothing to choose, nothing fixed in the app:
   - the voice: one that ElevenLabs lists for the check-in's language, a female one first (Nina is
     "she"), and one you added to your account (from the Voice Library, or designed) before
     ElevenLabs' standard ones. A clone (often your own voice) only when there is nothing else.
   - the speech model: one that speaks the check-in's language – the one ElevenLabs marks as
     quick first, else the cheapest (usually also the quickest).

   Both stay changeable underneath; tap **Hear Nina** to try them. A voice you picked stays as
   long as it's in your account; if you change **Spoken language** and the model doesn't speak it,
   Nina takes one that does.

If the lists can't load (the key is wrong, no connection), the iPhone's voice keeps speaking and
Settings says why in one line, with **Try Again**. If ElevenLabs has no speech model for the
language on your account, Settings says that too.

Switching back to **This device's voice** stops sending at once. Choosing ElevenLabs again later
doesn't ask again – unless what Nina sends has changed since your **Allow**: then she asks once
more, and until you allow it the iPhone's voice speaks (**Allow Sending to ElevenLabs** under
ElevenLabs).

Each sentence is fetched once and kept on the device, so lines Nina says often ("Done – it's in
your diary") cost nothing the second time. If ElevenLabs is slow, busy or used up for the month,
the iPhone's voice takes over at once. **Remove Key** removes it from every Binisoft app (with Undo
right after).

## What is sent where

- **Your voice** stays on your iPhone. Speech becomes text on the device (Apple's speech
  recognition); the sound is never recorded or sent.
- **To Anthropic** (the AI from Settings → AI, only with your **Allow**): the text of what you
  said, the day it's about, your meal times, and the closest foods from your library for each
  thing you named – the same as Log Food (docs/AI.md → What is sent). Never Apple Health values.
- **To ElevenLabs** (only with **Voice: ElevenLabs** and your **Allow**): the sentences Nina says –
  including the meal names, foods and kcal she reads back – and the voice and speech model she
  uses. Never your voice, Apple Health values or photos.
- **Nothing else.** The words of your last check-in (what you and Nina said) are kept on this
  device only – not in iCloud, not in device backups, and never in the app log, which only counts
  lines. The next check-in replaces them. With Nina's ElevenLabs voice, the sound of her sentences
  is kept on this device for a day (so a sentence isn't paid for twice) and goes at once when you
  remove the key or pick the device's voice.

Switching on the check-in checks that this iPhone can understand your language by itself (Apple's
on-device speech recognition). Nina never falls back to Apple's servers: without it, she offers the
keyboard.

## When something goes wrong

| What you see | What helps |
| --- | --- |
| Nina can't use the microphone | iPhone Settings → Nina → Microphone on – or use the keyboard |
| Speech recognition isn't available | iPhone Settings → Nina → Speech Recognition on – or use the keyboard |
| Set up AI to talk to Nina | Settings → AI (docs/AI.md) – typing needs it too |
| Nina didn't hear anything | Try Again, closer to the iPhone – or use the keyboard |
| Nina took too long / No connection | Try Again: your words are sent once more, no need to repeat them |
| Nina's key was rejected or has no credit left | Settings → AI – typing needs it too |
| Couldn't save – nothing was added | Try Again |

## Not in this version

Talking while Nina speaks (tap instead), the Mac and the watch, Siri, and a real phone call.
