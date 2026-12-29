# Testing notes

Test builds (TestFlight) have a way to collect what you notice while you use Nina – words,
screenshots, screen recordings – and send it all to Claude in one go. App Store builds don't show
any of it.

## Writing a note

- **iPhone and iPad:** a small round button with a speech bubble floats above Nina on every
  screen, also over sheets.
  - **Tap** it: a new note about the screen you're on. Nina adds a picture of that screen
    (without the button) and where you were: tab, page, open sheet, the day shown, build,
    device, light or dark, text size.
  - **Long-press** it: all notes.
  - **Drag** it to the other side or higher up. It snaps to the nearer side and stays there.
  - **After a screenshot** (side button + volume up), Nina offers "Add to a testing note" next
    to the button for a few seconds.
  - Hide it in Settings → Testing → Testing Button. A keyboard on the iPad has
    Help → Add Testing Note… (⌃⌘N) too.
- **Mac:** Help → Add Testing Note… (⌃⌘N) writes a note about the main window, with a picture of it
  (and of a sheet open on it). Help → Testing Notes opens the list in its own window. Settings →
  Data → Testing opens it too.
- In a note: add more pictures or videos from Photos (the Mac: from Files too), up to 12 per
  note. Pictures are kept without location or camera details, and videos without location.

Notes stay on this device only: not in iCloud, not in the device's backup. Swipe a note to delete
it (with Undo).

## Sending them

The list's **Send…** button:

- **Send to Claude:** straight into the chat, once it's set up (below).
- **Export as File (zip):** `notes.md` (the text), `notes.json` and the pictures and videos in
  `attachments/`. Send the zip in the chat with Claude.
- **Share Text & Pictures** (iPhone/iPad): the text and the pictures at once, e.g. into the chat
  in the Claude app.
- **Copy Text:** only the words. Paste them into the chat.

Each way marks the notes as sent. Sent notes stay in "Sent" for 30 days; swipe one and tap
"Send Again" to send it once more.

## Setting up "Send to Claude"

All Binisoft apps send their test notes to one **private** repository, `Binisoft-at/test-notes`
(its README.md holds the shared rules). Nina writes each sending as a folder `nina/<date-time>/`
(`notes.md`, the pictures as JPEG of about 2,000 px, `log.txt`) on the branch `inbox-nina`, then a
comment with the notes on that branch's draft pull request "Nina: Testnotizen". The Claude session
working on Nina follows that pull request and gets every comment in the chat. Before every sending
Nina asks GitHub whether the repository is private, and sends nothing if it isn't.

1. Make one token for all apps: https://github.com/settings/personal-access-tokens/new
   - Token name: Binisoft test notes. Resource owner: **Binisoft-at**. Expiration: as you like.
   - Repository access: **Only select repositories** → `test-notes`.
   - Permissions → Repository permissions: **Contents: Read and write**, **Pull requests: Read and
     write**.
   - Generate token, and copy it.
2. In any one Binisoft app – in Nina: Settings → Testing → Send to Claude (the Mac: the Testing
   Notes window → toolbar → Sending to Claude…). The repository is filled in; paste the token and
   tap Save for All Apps. Nina checks the connection.

The token and the repository are one item in your iCloud Keychain, shared by all Binisoft apps on
all your devices, and never shown again. "Disconnect All Apps…" there removes it for every app;
deleting the token on GitHub works too. If GitHub says the token has expired, Nina says so and links
to the page for a new one.

What Claude gets: the comment (your words, where you were, links to the pictures) and the files in
the folder. Files over 40 MB (long videos) aren't sent this way – the list says which; send those
as a zip. The Claude session has to be running to get the comments right away; otherwise they wait
on GitHub until it reads them. A file sent there stays in the repository's history.

## For developers

NinaCore `TestingNotes/`: `TestingNote` (+`TestingAttachment`, `TestingContext`, `TestingNotebook`),
`TestingReport` (the text in three styles, the zip's files, `notes.json`), `GitHubInbox` (every
REST call, the answers, the problems in plain words), `TestingButtonPlace`; tests in
`TestingNotesTests`. App `App/Sources/Testing/`: `TestingNotesStore` (Application
Support/Nina/Device only/Testing Notes, out of backups), `TestingCapture` (+`TestingContextReader`),
`TestingSession` (+`TestingBuild`: `AppTransaction.environment != .production`), `TestingOverlay`
(iOS: a window of its own above Nina's, which takes touches only on the button), `TestingNoteEditor`,
`TestingNotesView`, `TestingExport`, `TestingInbox` (the shared keychain item `at.binisoft.test-notes` /
`github`, synchronizable, value `GitHubInbox.Credential`; pictures sent as JPEG), `TestingSettings` (+ the Mac window `testing-notes`),
`TestingNotesDemo`. Device settings: `nina.testing.showsButton`, `nina.testing.buttonPlace`. Screens:
`testing-button`, `testing-note`, `testing-notes`. Not in the tour (TestFlight only).
