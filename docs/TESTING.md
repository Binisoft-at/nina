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

Nina writes each sending into a **private** GitHub repository: a folder on the branch
`nina-inbox`, plus a comment with the notes on the open pull request from that branch. The Claude
session working on Nina follows that pull request and gets every comment in the chat. Nina refuses
a public repository.

1. Create a private repository, e.g. `Binisoft-at/nina-testing` (Claude can open the form for you).
2. Make a token: https://github.com/settings/personal-access-tokens/new
   - Token name: Nina testing notes. Expiration: as you like.
   - Repository access: **Only select repositories** → the repository from step 1.
   - Permissions → Repository permissions: **Contents: Read and write**, **Pull requests: Read and
     write**.
   - Generate token, and copy it.
3. On each device you test with: Nina → Settings → Testing → Send to Claude (the Mac: the Testing
   Notes window → toolbar → Sending to Claude…). Enter the repository, paste the token, Save
   Token. Nina checks the connection.
4. Tell Claude in the chat that it's set up. Claude then follows the pull request.

The token stays in this device's Keychain, never in iCloud or a backup, and is never shown again.
Remove it there any time, or delete it on GitHub.

What Claude gets: the comment (your words, where you were, links to the pictures) and the files in
the folder. Videos and files over 40 MB aren't sent this way – the list says which; send those as
a zip. The Claude session has to be running to get the comments.

## For developers

NinaCore `TestingNotes/`: `TestingNote` (+`TestingAttachment`, `TestingContext`, `TestingNotebook`),
`TestingReport` (the text in three styles, the zip's files, `notes.json`), `GitHubInbox` (every
REST call, the answers, the problems in plain words), `TestingButtonPlace`; tests in
`TestingNotesTests`. App `App/Sources/Testing/`: `TestingNotesStore` (Application
Support/Nina/Device only/Testing Notes, out of backups), `TestingCapture` (+`TestingContextReader`),
`TestingSession` (+`TestingBuild`: `AppTransaction.environment != .production`), `TestingOverlay`
(iOS: a window of its own above Nina's, which takes touches only on the button), `TestingNoteEditor`,
`TestingNotesView`, `TestingExport`, `TestingInbox` (Keychain service `at.binisoft.nina.testing`,
device-only; `nina.testing.inboxRepo`), `TestingSettings` (+ the Mac window `testing-notes`),
`TestingNotesDemo`. Device settings: `nina.testing.showsButton`, `nina.testing.buttonPlace`. Screens:
`testing-button`, `testing-note`, `testing-notes`. Not in the tour (TestFlight only).
