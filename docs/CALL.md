# Talk to Nina – the check-in

Since 1.9.0 you can **tell Nina what you ate**, out loud. Nina reads what is still open in your
diary, you answer in your own words – "breakfast was two eggs and a toast, for lunch a schnitzel,
dinner a pizza and an apple as a snack" – and Nina shows what she understood. Nothing goes into
your diary until you say **yes** or tap **Add**, and you can change anything first.

It is not a phone call: no phone number, no server. It runs in the Nina app on your iPhone (and
iPad). It needs Ask Nina set up (docs/AI.md), because the AI turns your words into meals.

## Where it is

- **Talk to Nina** (🎙 in Today's bar at the bottom) starts a check-in right away.
- **The evening check-in**: a notification at the evening time (Settings → Check-ins with Nina, off
  until you switch it on). **Talk to Nina** in it starts the check-in; tapping the notification
  itself opens the Start screen.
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
- **When little is logged** – also ring when less than half of the day's target is logged.
- **Quiet hours** – no check-in in between (22:00–07:00). If the time falls into them, Settings
  says so.
- **Spoken language** – Automatic (like your food names), English or German.
- **Nina's voice** – this device's voice or ElevenLabs (below), and **Hear Nina** to try it.
- **Ask before adding: Always** – Nina reads back what she understood and adds it only after your
  yes or a tap on **Add**, every time. It is not a switch.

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
**ElevenLabs** instead – the same key Maria and Hera use:

1. Create a key at [elevenlabs.io → API Keys](https://elevenlabs.io/app/settings/api-keys) with
   *Text to Speech*, *Voices*, *Models* and *User* access (or use the one you already have).
2. Settings → Check-ins with Nina → **Voice: ElevenLabs**.
3. Switch on **Send Nina's sentences to ElevenLabs** and read what is sent (it is listed right
   there, and below). It is off until you switch it on, even when another app already has the key.
4. If you pasted the key into Hera or Maria already, Nina finds it (the shared Binisoft Keychain
   item: **Key: Saved**). Otherwise paste it and tap **Save Key**.
5. Pick a **Voice** and a **Speech model** from your ElevenLabs account – the lists come from your
   account, nothing is fixed in the app. Nina picks the first fitting ones for you; change them
   any time and tap **Hear Nina**.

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
- **To ElevenLabs** (only with Nina's voice switched on): the sentences Nina says – including the
  meal names, foods and kcal she reads back – and the voice you picked. Never your voice, Apple
  Health values or photos.
- **Nothing else.** The words of your last check-in (what you and Nina said) are kept on this
  device only – not in iCloud, not in device backups, and never in the app log, which only counts
  lines. The next check-in replaces them. With Nina's ElevenLabs voice, the sound of her sentences
  is kept on this device for a day (so a sentence isn't paid for twice) and goes at once when you
  remove the key, switch off sending to ElevenLabs or pick the device's voice.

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
