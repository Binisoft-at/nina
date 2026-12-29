import Foundation
import Testing
@testable import NinaCore

// Round 12: testing notes – the notebook, the text for the chat, the zip's files, the GitHub
// inbox's calls and answers, and the floating button's place. Every note, name and number is made up.

@Suite("Testing notes")
struct TestingNotesTests {
    let start = Date(timeIntervalSince1970: 1_900_000_000)
    let vienna = TimeZone(identifier: "Europe/Vienna")!

    func context(screen: String = "Today tab", app: String = "1.9.0 (88)", device: String = "iPhone17,1") -> TestingContext {
        TestingContext(screen: screen, day: "2030-03-17 (today)", app: app, device: device, system: "iOS 26.2",
                       appearance: "Dark", textSize: "Large (default)")
    }

    func note(_ text: String, minutes: Double = 0, attachments: [TestingAttachment] = [],
              context: TestingContext? = nil) -> TestingNote {
        TestingNote(created: start.addingTimeInterval(minutes * 60), text: text, attachments: attachments,
                    context: context ?? self.context())
    }

    // MARK: The notebook

    @Test func emptyNotesAreNotKeptAndSavingReplaces() {
        var book = TestingNotebook()
        let empty = note("   \n ")
        let emptySaved = book.save(empty, now: start)
        #expect(emptySaved == false)
        #expect(book.notes.isEmpty)
        var first = note("The breakfast row is cut off")
        let firstSaved = book.save(first, now: start)
        #expect(firstSaved)
        first.text = "The breakfast row is cut off at large text"
        book.save(first, now: start.addingTimeInterval(30))
        #expect(book.notes.count == 1)
        #expect(book.notes[0].text.hasSuffix("large text"))
        #expect(book.notes[0].changed == start.addingTimeInterval(30))
        // Emptied, it goes.
        first.text = ""
        let emptiedSaved = book.save(first, now: start)
        #expect(emptiedSaved == false)
        #expect(book.notes.isEmpty)
    }

    @Test func aScreenshotAloneIsANote() {
        var book = TestingNotebook()
        let shot = TestingAttachment(kind: .screen, fileExtension: "PNG", bytes: 1_200)
        let shotSaved = book.save(note("", attachments: [shot]), now: start)
        #expect(shotSaved)
        #expect(book.notes[0].title() == "Screenshot")
        #expect(book.notes[0].attachments[0].fileExtension == "png")
    }

    @Test func notesStayInTheOrderTheyWereMade() {
        var book = TestingNotebook()
        book.save(note("second", minutes: 5), now: start)
        book.save(note("first", minutes: 1), now: start)
        #expect(book.notes.map(\.text) == ["first", "second"])
    }

    @Test func removingAndUndoingPutsNotesBack() {
        var book = TestingNotebook()
        let a = note("a", minutes: 1), b = note("b", minutes: 2), c = note("c", minutes: 3)
        for item in [a, b, c] { book.save(item, now: start) }
        let removed = book.remove([b.id])
        #expect(book.notes.map(\.text) == ["a", "c"])
        book.restore(removed)
        #expect(book.notes.map(\.text) == ["a", "b", "c"])
        // Restoring twice doesn't double it.
        book.restore(removed)
        #expect(book.notes.count == 3)
    }

    @Test func sentNotesLeaveTheWaitingListAndCanComeBack() {
        var book = TestingNotebook()
        let a = note("a", minutes: 1), b = note("b", minutes: 2)
        book.save(a, now: start)
        book.save(b, now: start)
        book.markSent([a.id], at: start.addingTimeInterval(600))
        #expect(book.waiting.map(\.text) == ["b"])
        #expect(book.sentNotes.map(\.text) == ["a"])
        book.markWaiting([a.id])
        #expect(book.waiting.map(\.text) == ["a", "b"])
    }

    @Test func oldSentNotesAreSweptWaitingOnesNever() {
        var book = TestingNotebook()
        let old = note("old"), fresh = note("fresh", minutes: 1), waiting = note("waiting", minutes: 2)
        for item in [old, fresh, waiting] { book.save(item, now: start) }
        book.markSent([old.id], at: start)
        book.markSent([fresh.id], at: start.addingTimeInterval(20 * 86_400))
        let swept = book.sweepSent(now: start.addingTimeInterval(31 * 86_400))
        #expect(swept.map(\.text) == ["old"])
        #expect(book.notes.map(\.text) == ["fresh", "waiting"])
    }

    @Test func attachmentsAreCappedAndLeftoversFound() {
        var book = TestingNotebook()
        let many = (0..<15).map { _ in TestingAttachment(kind: .image, fileExtension: "jpg", bytes: 10) }
        book.save(note("many", attachments: many), now: start)
        #expect(book.notes[0].attachments.count == TestingNotebook.maxAttachments)
        let kept = book.notes[0].attachments[0]
        let editing = TestingAttachment(kind: .screen, fileExtension: "png", bytes: 5)
        let files = [kept.fileName, kept.thumbnailName, "gone.png", "gone-thumb.jpg", editing.fileName, ".DS_Store"]
        let left = TestingNotebook.leftovers(files: files, notebook: book, keeping: [editing.fileName])
        #expect(left == ["gone-thumb.jpg", "gone.png"])
    }

    @Test func theNotebookSurvivesItsFile() throws {
        var book = TestingNotebook()
        book.save(note("Ask Nina answered in German", attachments: [TestingAttachment(kind: .video, fileExtension: "mov", bytes: 99)]), now: start)
        let again = TestingNotebook.decode(try book.encoded())
        #expect(again == book)
        #expect(TestingNotebook.decode(Data("nonsense".utf8)).notes.isEmpty)
        #expect(TestingNotebook.decode(nil).notes.isEmpty)
    }

    @Test func titlesAndCounts() {
        let long = note(String(repeating: "word ", count: 40) + "\nsecond line")
        #expect(long.title(maxCharacters: 20).count <= 20)
        #expect(long.title(maxCharacters: 20).hasSuffix("…"))
        #expect(note("Short\nmore").title() == "Short")
        let notes = [note("a", attachments: [TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1),
                                             TestingAttachment(kind: .video, fileExtension: "mov", bytes: 1)]),
                     note("b", attachments: [TestingAttachment(kind: .image, fileExtension: "jpg", bytes: 1)])]
        #expect(TestingNotebook.countText(notes) == "2 notes · 2 pictures · 1 video")
        #expect(TestingNotebook.countText([note("x")]) == "1 note")
    }

    @Test func screenAndDayWords() {
        #expect(TestingContext.screenText(place: "Today tab") == "Today tab")
        #expect(TestingContext.screenText(place: "Progress tab", page: "nutrition", sheet: "nutritionScore", tour: true)
                == "Progress tab (nutrition) · sheet: nutritionScore · tour")
        let today = DayKey(year: 2030, month: 3, day: 17)
        #expect(TestingContext.dayText(today, today: today) == "2030-03-17 (today)")
        #expect(TestingContext.dayText(today.adding(days: -1), today: today) == "2030-03-16 (yesterday)")
        #expect(TestingContext.dayText(today.adding(days: -5), today: today) == "2030-03-12")
        #expect(context().summary == "Today tab · Dark · 1.9.0 (88)")
    }

    // MARK: The text for the chat

    @Test func theTextReadsAsIfTyped() {
        let shot = TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1)
        let photo = TestingAttachment(kind: .image, fileExtension: "jpg", bytes: 1)
        let notes = [note("The breakfast row is cut off", minutes: 2, attachments: [shot, photo]),
                     note("Ask Nina should know my training days", minutes: 9,
                          context: context(screen: "Today tab · sheet: aiChat"))]
        let text = TestingReport.text(notes, appName: "Nina", sentAt: start.addingTimeInterval(3_600), timeZone: vienna, files: .paths)
        let lines = text.components(separatedBy: "\n")
        #expect(lines[0] == "Testing notes from Nina 1.9.0 (88) – 2 notes · 2 pictures")
        #expect(lines[1].hasPrefix("iPhone17,1 · iOS 26.2 · sent 2030-03-17"))
        #expect(lines[1].hasSuffix("(UTC+01:00)"))
        #expect(text.contains("1) 2030-03-17 "))
        #expect(text.contains("Today tab · day 2030-03-17 (today) · Dark · text Large (default)"))
        #expect(text.contains("The breakfast row is cut off\nFiles: attachments/note-1-1.png (screenshot), attachments/note-1-2.jpg (picture)"))
        #expect(text.contains("2) 2030-03-17 "))
        #expect(text.contains("sheet: aiChat"))
        #expect(!text.contains("build "))
    }

    @Test func aNoteFromAnotherBuildOrDeviceSaysSo() {
        let notes = [note("old build", context: context(app: "1.9.0 (87)", device: "iPad16,3")),
                     note("new build", minutes: 1)]
        let text = TestingReport.text(notes, appName: "Nina", sentAt: start, timeZone: vienna, files: .paths)
        #expect(text.contains("build 1.9.0 (87) · iPad16,3 iOS 26.2"))
        #expect(text.hasPrefix("Testing notes from Nina 1.9.0 (88)"))
    }

    @Test func picturesLinkedForGitHubAndNumberedWhenShared() {
        let shot = TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1)
        let video = TestingAttachment(kind: .video, fileExtension: "mov", bytes: 1)
        let notes = [note("one", attachments: [shot]), note("two", minutes: 1, attachments: [shot, video]), note("three", minutes: 2)]
        let base = "https://github.com/owner/repo/blob/inbox-nina/nina/2030-03-17-093320"
        let linked = TestingReport.text(notes, appName: "Nina", sentAt: start, timeZone: vienna, files: .links(base: base))
        #expect(linked.contains("![note-1-1 (screenshot)](\(base)/attachments/note-1-1.png?raw=true)"))
        #expect(linked.contains("[note-2-2 (video)](\(base)/attachments/note-2-2.mov)"))
        let shared = TestingReport.text(notes, appName: "Nina", sentAt: start, timeZone: vienna, files: .sharedAlongside)
        #expect(shared.contains("one\nFile 1 (shared with this text, in order)"))
        #expect(shared.contains("two\nFiles 2–3 (shared with this text, in order)"))
        #expect(shared.hasSuffix("three"))
    }

    @Test func aScreenshotWithoutWordsSaysSo() {
        let text = TestingReport.text([note("", attachments: [TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1)])],
                                      appName: "Nina", sentAt: start, timeZone: vienna, files: .paths)
        #expect(text.contains("(no words – see the files)"))
        #expect(TestingReport.text([], appName: "Nina", sentAt: start, timeZone: vienna, files: .paths) == "Testing notes from Nina: none.")
    }

    @Test func theZipHasTheTextTheJSONAndEveryFile() throws {
        let shot = TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1_234)
        let notes = [note("a", attachments: [shot]), note("b", minutes: 1)]
        let entries = TestingReport.zipEntries(notes, appName: "Nina", sentAt: start, timeZone: vienna)
        #expect(entries.map(\.path) == ["notes.md", "notes.json", "attachments/note-1-1.png"])
        #expect(entries[2].content == .attachment(fileName: shot.fileName))
        guard case .text(let json) = entries[1].content else {
            Issue.record("notes.json should be text")
            return
        }
        let decoded = try JSONDecoder().decode(TestingReport.JSONFile.self, from: Data(json.utf8))
        #expect(decoded.notes.count == 2)
        #expect(decoded.notes[0].files == [.init(path: "attachments/note-1-1.png", kind: "screen", bytes: 1_234)])
        #expect(decoded.notes[0].created.hasSuffix("+01:00"))
        #expect(decoded.notes[1].context.screen == "Today tab")
        #expect(TestingReport.zipName(appName: "Nina", date: start, timeZone: vienna).hasPrefix("Nina Testing Notes 2030-03-17 "))
    }

    @Test func offsets() {
        #expect(TestingReport.offsetText(TimeZone(identifier: "UTC")!, at: start) == "UTC")
        #expect(TestingReport.offsetText(TimeZone(secondsFromGMT: -5 * 3_600)!, at: start) == "UTC−05:00")
        #expect(TestingReport.offsetText(TimeZone(secondsFromGMT: 5 * 3_600 + 1_800)!, at: start) == "UTC+05:30")
    }

    // MARK: The GitHub inbox

    @Test func repositoryNamesInEveryUsualForm() {
        let expected = GitHubInbox.Repository(owner: "Binisoft-at", name: "nina-testing")
        for raw in ["Binisoft-at/nina-testing", " https://github.com/Binisoft-at/nina-testing ", "github.com/Binisoft-at/nina-testing.git",
                    "git@github.com:Binisoft-at/nina-testing.git", "https://github.com/Binisoft-at/nina-testing/tree/main",
                    "https://www.github.com/Binisoft-at/nina-testing/"] {
            #expect(GitHubInbox.Repository(parsing: raw) == expected, "\(raw)")
        }
        for raw in ["", "nina-testing", "-bad/name", "owner/..", "own er/name", "owner/na me", "a--b/name"] {
            #expect(GitHubInbox.Repository(parsing: raw) == nil, "\(raw)")
        }
        #expect(expected?.webURL == "https://github.com/Binisoft-at/nina-testing")
    }

    @Test func theCallsGitHubGets() throws {
        let repo = try #require(GitHubInbox.Repository(owner: "owner", name: "repo"))
        #expect(GitHubInbox.repositoryCall(repo).path == "/repos/owner/repo")
        #expect(GitHubInbox.repositoryCall(repo).url?.absoluteString == "https://api.github.com/repos/owner/repo")
        #expect(GitHubInbox.refCall(repo, branch: "inbox-nina").path == "/repos/owner/repo/git/ref/heads/inbox-nina")
        let create = GitHubInbox.createRefCall(repo, branch: "inbox-nina", sha: "abc")
        #expect(create.method == "POST")
        #expect(create.json?["ref"] as? String == "refs/heads/inbox-nina")
        let update = GitHubInbox.updateRefCall(repo, branch: "inbox-nina", sha: "def")
        #expect(update.method == "PATCH")
        #expect(update.json?["force"] as? Bool == false)
        let blob = GitHubInbox.blobCall(repo, data: Data("hi".utf8))
        #expect(blob.json?["content"] as? String == "aGk=")
        #expect(blob.json?["encoding"] as? String == "base64")
        let tree = GitHubInbox.treeCall(repo, baseTree: "t0", files: [(path: "nina/x/notes.md", sha: "b1")])
        let entries = tree.json?["tree"] as? [[String: Any]]
        #expect(tree.json?["base_tree"] as? String == "t0")
        #expect(entries?.first?["mode"] as? String == "100644")
        #expect(entries?.first?["path"] as? String == "nina/x/notes.md")
        let commit = GitHubInbox.newCommitCall(repo, message: "m", tree: "t1", parent: "p0")
        #expect(commit.json?["parents"] as? [String] == ["p0"])
        #expect(GitHubInbox.openPullsCall(repo).path == "/repos/owner/repo/pulls?state=open&head=owner:inbox-nina")
        let pull = GitHubInbox.createPullCall(repo, base: "main")
        #expect(pull.json?["head"] as? String == "inbox-nina")
        #expect(pull.json?["base"] as? String == "main")
        #expect(pull.json?["draft"] as? Bool == true)
        #expect(pull.json?["title"] as? String == "Nina: Testnotizen")
        #expect(GitHubInbox.branch == "inbox-nina")
        let comment = GitHubInbox.commentCall(repo, pull: 7, body: "hello")
        #expect(comment.path == "/repos/owner/repo/issues/7/comments")
        #expect(GitHubInbox.readmeCall(repo).method == "PUT")
    }

    @Test func answersAreRead() {
        let repo = Data(#"{"private": true, "default_branch": "trunk", "permissions": {"push": true}}"#.utf8)
        #expect(GitHubInbox.repositoryInfo(repo) == .init(isPrivate: true, defaultBranch: "trunk", canPush: true))
        let open = Data(#"{"private": false, "default_branch": "main"}"#.utf8)
        let info = GitHubInbox.repositoryInfo(open)
        #expect(info?.canPush == nil)
        #expect(info.flatMap(GitHubInbox.check) == .publicRepository)
        let readOnly = GitHubInbox.RepositoryInfo(isPrivate: true, defaultBranch: "main", canPush: false)
        #expect(GitHubInbox.check(readOnly) == .cannotPush)
        #expect(GitHubInbox.check(.init(isPrivate: true, defaultBranch: "main", canPush: true)) == nil)
        #expect(GitHubInbox.refSHA(Data(#"{"object": {"sha": "abc"}}"#.utf8)) == "abc")
        #expect(GitHubInbox.treeSHA(ofCommit: Data(#"{"sha": "c", "tree": {"sha": "t"}}"#.utf8)) == "t")
        #expect(GitHubInbox.sha(Data(#"{"sha": "s"}"#.utf8)) == "s")
        #expect(GitHubInbox.pull(Data(#"[{"number": 3, "html_url": "u"}]"#.utf8))?.number == 3)
        #expect(GitHubInbox.pull(Data(#"[]"#.utf8)) == nil)
        #expect(GitHubInbox.pull(Data(#"{"number": 4, "html_url": "v"}"#.utf8))?.url == "v")
        #expect(GitHubInbox.repositoryInfo(Data("{}".utf8)) == nil)
    }

    @Test func problemsInPlainWords() {
        #expect(GitHubInbox.problem(status: 401, body: nil) == .unauthorized)
        #expect(GitHubInbox.problem(status: 404, body: nil) == .notFound)
        #expect(GitHubInbox.problem(status: 409, body: nil) == .emptyRepository)
        #expect(GitHubInbox.problem(status: 403, body: Data(#"{"message": "API rate limit exceeded"}"#.utf8)) == .rateLimited)
        #expect(GitHubInbox.problem(status: 403, body: Data(#"{"message": "Resource not accessible"}"#.utf8))
                == .forbidden("Resource not accessible"))
        #expect(GitHubInbox.problem(status: 502, body: nil) == .server(502))
        #expect(GitHubInbox.problem(status: 422, body: Data(#"{"message": "Invalid"}"#.utf8)) == .unexpected("error 422: Invalid"))
        #expect(GitHubInbox.Problem.publicRepository.message.contains("private"))
    }

    @Test func theCommentFitsAndNamesTheFolder() {
        let base = "https://github.com/o/r/blob/inbox-nina/nina/2030-03-17-093320"
        let short = GitHubInbox.commentBody(text: "Notes", folderURL: base, leftOut: [])
        #expect(short == "<!-- binisoft-test-notes v1 app=nina -->\nNotes\n\nFiles: [nina/2030-03-17-093320](https://github.com/o/r/tree/inbox-nina/nina/2030-03-17-093320)")
        let long = GitHubInbox.commentBody(text: String(repeating: "x", count: 70_000), folderURL: base, leftOut: ["note-2-1.mov"])
        #expect(long.count <= GitHubInbox.maxCommentCharacters)
        #expect(long.contains("the rest is in notes.md"))
        #expect(long.hasSuffix("Not sent (too large – export the notes as a file for these): note-2-1.mov"))
        #expect(GitHubInbox.folder(sentAt: start, timeZone: vienna).hasPrefix("nina/2030-03-17-"))
        // Nobody gets called: an invisible character follows every "@".
        let mention = GitHubInbox.commentBody(text: "Ask @someone and me@example", folderURL: base, leftOut: [])
        #expect(!mention.contains("@s"))
        #expect(mention.contains("@\u{200B}someone"))
        #expect(mention.hasPrefix(GitHubInbox.commentHeader + "\n"))
    }

    @Test func picturesGoAsJPEGVideosUnchanged() {
        let shot = TestingAttachment(kind: .screen, fileExtension: "png", bytes: 1)
        let video = TestingAttachment(kind: .video, fileExtension: "mov", bytes: 1)
        let sent = GitHubInbox.sendable([note("a", attachments: [shot, video])])
        #expect(sent[0].attachments.map(\.fileExtension) == ["jpg", "mov"])
        #expect(sent[0].attachments[0].id == shot.id)
        let text = TestingReport.text(sent, appName: "Nina", sentAt: start, timeZone: vienna, files: .paths)
        #expect(text.contains("attachments/note-1-1.jpg (screenshot)"))
    }

    @Test func theSharedKeychainItem() throws {
        let credential = GitHubInbox.Credential(token: " github_pat_example \n")
        let data = try #require(credential.encoded())
        #expect(String(decoding: data, as: UTF8.self) == #"{"repository":"Binisoft-at/test-notes","token":"github_pat_example"}"#)
        #expect(GitHubInbox.Credential.decode(data) == credential)
        #expect(GitHubInbox.Credential.decode(Data(#"{"repository":"","token":"t"}"#.utf8))?.repository == "Binisoft-at/test-notes")
        #expect(GitHubInbox.Credential.decode(Data(#"{"repository":"a/b","token":""}"#.utf8)) == nil)
        #expect(GitHubInbox.Credential.decode(Data("github_pat_plain".utf8)) == nil)
        #expect(credential.parsedRepository == GitHubInbox.Repository(owner: "Binisoft-at", name: "test-notes"))
        #expect(GitHubInbox.Credential.keychainService == "at.binisoft.test-notes")
        #expect(GitHubInbox.Credential.keychainAccount == "github")
    }

    // MARK: The floating button

    @Test func theButtonSnapsToTheNearerSideAndKeepsItsHeight() {
        let area = TestingButtonPlace.Area(width: 400, height: 800, top: 50, leading: 0, bottom: 30, trailing: 0)
        let left = TestingButtonPlace.dropped(x: 120, y: 300, in: area, diameter: 50, margin: 10)
        #expect(left.side == .leading)
        let center = left.center(in: area, diameter: 50, margin: 10)
        #expect(center.x == 35)
        #expect(abs(center.y - 300) < 0.001)
        let right = TestingButtonPlace.dropped(x: 390, y: 2_000, in: area, diameter: 50, margin: 10)
        #expect(right == TestingButtonPlace(side: .trailing, height: 1))
        #expect(right.center(in: area, diameter: 50, margin: 10).y == 800 - 30 - 10 - 25)
        #expect(TestingButtonPlace(side: .leading, height: .nan).height == TestingButtonPlace.standard.height)
        #expect(TestingButtonPlace.decode(left.encoded()) == left)
        #expect(TestingButtonPlace.decode(Data("x".utf8)) == .standard)
    }
}
