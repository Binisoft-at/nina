import Foundation
import Security
import ImageIO
import Observation
import BinisoftKit
import NinaCore

// Round 12: "Send to Claude" – by the rules every Binisoft app shares (README.md of the private
// repository Binisoft-at/test-notes, NinaCore `GitHubInbox`): each sending is one commit on the
// branch `inbox-nina` (folder `nina/<stamp>/`) and one comment on that branch's draft pull request,
// which Claude's session for Nina follows. Repository and token are one keychain item for all apps
// (synchronizable, the shared group): entered once in any app, every app can send; disconnecting in
// one disconnects all. Nothing is sent to a public repository. Logs hold counts and status codes only.

/// The shared item: service `at.binisoft.test-notes`, account `github`, the Binisoft keychain group,
/// synchronizable, readable after the first unlock, value `{"repository":"…","token":"…"}`. Every
/// query uses the data-protection keychain (without it the shared group doesn't apply on the Mac).
enum TestingInboxKeychain {
    typealias Credential = GitHubInbox.Credential

    /// Build 89's item (this device only), removed once.
    private static let legacyService = "at.binisoft.nina.testing"

    /// The saved repository and token, or nil.
    static func read(identifiers: AppIdentifiers = .main) -> Credential? {
        if let group = identifiers.sharedKeychainGroup, let credential = copy(group: group) { return credential }
        return copy(group: nil)
    }

    /// Saves `credential` for every Binisoft app (or Nina alone when the shared group is missing:
    /// unsigned builds). False when the Keychain refused it.
    @discardableResult
    static func save(_ credential: Credential, identifiers: AppIdentifiers = .main) -> Bool {
        guard let data = credential.encoded(), !credential.token.isEmpty else { return false }
        deleteAll()
        if let group = identifiers.sharedKeychainGroup {
            let status = add(data, group: group)
            if status == errSecSuccess {
                AppLog.info("Test notes token saved (shared by all Binisoft apps)", category: "testing")
                return true
            }
            AppLog.notice("Test notes token: shared keychain group unavailable (\(status)) – saving for Nina only", category: "testing")
        }
        let status = add(data, group: nil)
        if status != errSecSuccess { AppLog.error("Test notes token not saved (\(status))", category: "testing") }
        return status == errSecSuccess
    }

    /// Disconnects every Binisoft app on every device (iCloud Keychain syncs the removal).
    static func delete() {
        deleteAll()
        AppLog.notice("Test notes token removed (all Binisoft apps)", category: "testing")
    }

    /// Removes Build 89's device-only token item and repository setting.
    static func removeLegacy() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: legacyService,
            kSecUseDataProtectionKeychain as String: true,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "nina.testing.inboxRepo")
    }

    private static func copy(group: String?) -> Credential? {
        var query = baseQuery(group: group)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else {
            if status != errSecItemNotFound, status != errSecMissingEntitlement {
                AppLog.warning("Test notes token: Keychain read failed (\(status))", category: "testing")
            }
            return nil
        }
        return Credential.decode(result as? Data)
    }

    private static func add(_ data: Data, group: String?) -> OSStatus {
        var attributes = baseQuery(group: group)
        attributes[kSecValueData as String] = data
        attributes[kSecAttrSynchronizable as String] = true
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        attributes[kSecAttrLabel as String] = "Binisoft test notes – GitHub"
        return SecItemAdd(attributes as CFDictionary, nil)
    }

    private static func deleteAll() {
        var query = baseQuery(group: nil)
        query[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess, status != errSecItemNotFound {
            AppLog.warning("Test notes token: Keychain delete failed (\(status))", category: "testing")
        }
    }

    private static func baseQuery(group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Credential.keychainService,
            kSecAttrAccount as String: Credential.keychainAccount,
            kSecUseDataProtectionKeychain as String: true,
        ]
        if let group { query[kSecAttrAccessGroup as String] = group }
        return query
    }
}

/// The inbox's state on this device and its last sending.
@MainActor
@Observable
final class TestingInboxSettings {
    static let shared = TestingInboxSettings()

    static let lastSentKey = "nina.testing.inboxLastSent"
    static let lastLinkKey = "nina.testing.inboxLastLink"

    /// The saved item's repository (the shared one when nothing is saved).
    private(set) var repositoryText: String
    private(set) var hasToken: Bool
    private(set) var lastSent: Date?
    private(set) var lastLink: String?

    init() {
        TestingInboxKeychain.removeLegacy()
        let saved = TestingInboxKeychain.read()
        repositoryText = saved?.repository ?? GitHubInbox.defaultRepository
        hasToken = saved != nil
        let defaults = UserDefaults.standard
        lastSent = defaults.object(forKey: Self.lastSentKey) as? Date
        lastLink = defaults.string(forKey: Self.lastLinkKey)
    }

    var repository: GitHubInbox.Repository? { GitHubInbox.Repository(parsing: repositoryText) }

    /// Both are there: "Send to Claude" is offered.
    var isSetUp: Bool { repository != nil && hasToken }

    /// Reads the item again – another Binisoft app may have saved or removed it.
    func refresh() {
        let saved = TestingInboxKeychain.read()
        repositoryText = saved?.repository ?? GitHubInbox.defaultRepository
        hasToken = saved != nil
    }

    func save(repository: String, token: String) -> Bool {
        let saved = TestingInboxKeychain.save(.init(repository: repository, token: token))
        refresh()
        return saved
    }

    /// Disconnects all Binisoft apps.
    func disconnect() {
        TestingInboxKeychain.delete()
        refresh()
    }

    func noteSent(link: String?) {
        let now = Date()
        lastSent = now
        lastLink = link
        UserDefaults.standard.set(now, forKey: Self.lastSentKey)
        UserDefaults.standard.set(link, forKey: Self.lastLinkKey)
    }
}

/// Sends the notes through GitHub's REST API.
@MainActor
enum TestingInboxSender {
    struct Sent {
        let commentURL: String?
        let leftOut: [String]
    }

    /// The repository can be used: it's private and the token may write. Returns its default branch.
    static func check(_ repository: GitHubInbox.Repository, token: String) async throws -> String {
        let (data, _) = try await call(GitHubInbox.repositoryCall(repository), token: token)
        guard let info = GitHubInbox.repositoryInfo(data) else { throw GitHubInbox.Problem.unexpected("no repository details") }
        if let problem = GitHubInbox.check(info) { throw problem }
        return info.defaultBranch
    }

    /// Sends `notes`: asks whether the repository is private, commits their folder (`notes.md`,
    /// `notes.json`, `log.txt`, the pictures as JPEG of about 2,000 px, videos as they are), finds the
    /// mailbox pull request (or opens it as a draft), then comments the text.
    static func send(_ notes: [TestingNote], store: TestingNotesStore, settings: TestingInboxSettings, log: String) async throws -> Sent {
        settings.refresh()
        guard let credential = TestingInboxKeychain.read() else { throw GitHubInbox.Problem.noToken }
        guard let repository = credential.parsedRepository else { throw GitHubInbox.Problem.noRepository }
        let token = credential.token
        let defaultBranch = try await check(repository, token: token)
        let now = Date()
        let zone = TimeZone.current
        let folder = GitHubInbox.folder(sentAt: now, timeZone: zone)

        // The files: text, JSON, the log and the attachments that aren't too large. The text names
        // the pictures as the JPEGs they become.
        let sendable = GitHubInbox.sendable(notes)
        let originals = Dictionary(notes.flatMap(\.attachments).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var files: [(path: String, data: Data)] = []
        var leftOut: [String] = []
        let appName = AppInfo.name
        for entry in TestingReport.zipEntries(sendable, appName: appName, sentAt: now, timeZone: zone) {
            switch entry.content {
            case .text(let text):
                files.append((folder + "/" + entry.path, Data(text.utf8)))
            case .attachment(let fileName):
                guard let sent = sendable.flatMap(\.attachments).first(where: { $0.fileName == fileName }),
                      let original = originals[sent.id], let url = store.fileURL(original) else { continue }
                let data: Data?
                if original.isPicture {
                    data = await TestingInboxPictures.jpeg(url)
                } else {
                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    data = size > GitHubInbox.maxFileBytes ? nil : try? Data(contentsOf: url, options: .mappedIfSafe)
                }
                guard let data, data.count <= GitHubInbox.maxFileBytes else {
                    leftOut.append((entry.path as NSString).lastPathComponent)
                    continue
                }
                files.append((folder + "/" + entry.path, data))
            }
        }
        files.append((folder + "/" + GitHubInbox.logFile, Data(log.utf8)))

        // The branch: there already, or made from the default branch (an empty repository gets a README first).
        let head = try await branchHead(repository, token: token, defaultBranch: defaultBranch)
        let (commitData, _) = try await call(GitHubInbox.commitCall(repository, sha: head), token: token)
        guard let baseTree = GitHubInbox.treeSHA(ofCommit: commitData) else { throw GitHubInbox.Problem.unexpected("no tree") }
        var blobs: [(path: String, sha: String)] = []
        for file in files {
            let (data, _) = try await call(GitHubInbox.blobCall(repository, data: file.data), token: token)
            guard let sha = GitHubInbox.sha(data) else { throw GitHubInbox.Problem.unexpected("no file id") }
            blobs.append((file.path, sha))
        }
        let (treeData, _) = try await call(GitHubInbox.treeCall(repository, baseTree: baseTree, files: blobs), token: token)
        guard let tree = GitHubInbox.sha(treeData) else { throw GitHubInbox.Problem.unexpected("no tree id") }
        let (newCommit, _) = try await call(GitHubInbox.newCommitCall(repository, message: GitHubInbox.commitMessage(notes), tree: tree, parent: head), token: token)
        guard let commit = GitHubInbox.sha(newCommit) else { throw GitHubInbox.Problem.unexpected("no commit id") }
        _ = try await call(GitHubInbox.updateRefCall(repository, branch: GitHubInbox.branch, sha: commit), token: token)

        // The pull request: the open one, or a new one.
        let (pullsData, _) = try await call(GitHubInbox.openPullsCall(repository), token: token)
        var pull = GitHubInbox.pull(pullsData)
        if pull == nil {
            let (created, _) = try await call(GitHubInbox.createPullCall(repository, base: defaultBranch), token: token)
            pull = GitHubInbox.pull(created)
        }
        guard let pull else { throw GitHubInbox.Problem.unexpected("no pull request") }

        let base = GitHubInbox.folderWebBase(repository, folder: folder)
        let text = TestingReport.text(sendable, appName: appName, sentAt: now, timeZone: zone, files: .links(base: base))
        let body = GitHubInbox.commentBody(text: text, folderURL: base, leftOut: leftOut)
        let (commentData, _) = try await call(GitHubInbox.commentCall(repository, pull: pull.number, body: body), token: token)
        let link = GitHubInbox.commentURL(commentData) ?? pull.url
        store.markSent(notes.map(\.id), at: now)
        settings.noteSent(link: link)
        AppLog.info("Test notes sent: \(notes.count) notes, \(files.count) files, \(leftOut.count) left out", category: "testing")
        return Sent(commentURL: link, leftOut: leftOut)
    }

    /// The inbox branch's commit, the branch made first when it isn't there.
    private static func branchHead(_ repository: GitHubInbox.Repository, token: String, defaultBranch: String) async throws -> String {
        do {
            let (data, _) = try await call(GitHubInbox.refCall(repository, branch: GitHubInbox.branch), token: token)
            if let sha = GitHubInbox.refSHA(data) { return sha }
        } catch GitHubInbox.Problem.notFound {
            // Not made yet.
        }
        var start: String
        do {
            let (data, _) = try await call(GitHubInbox.refCall(repository, branch: defaultBranch), token: token)
            guard let sha = GitHubInbox.refSHA(data) else { throw GitHubInbox.Problem.unexpected("no default branch") }
            start = sha
        } catch let problem as GitHubInbox.Problem where problem == .emptyRepository || problem == .notFound {
            // An empty repository: its first file makes the default branch.
            _ = try await call(GitHubInbox.readmeCall(repository), token: token)
            let (data, _) = try await call(GitHubInbox.refCall(repository, branch: defaultBranch), token: token)
            guard let sha = GitHubInbox.refSHA(data) else { throw GitHubInbox.Problem.emptyRepository }
            start = sha
        }
        _ = try await call(GitHubInbox.createRefCall(repository, branch: GitHubInbox.branch, sha: start), token: token)
        return start
    }

    /// One request; an unsuccessful answer becomes its problem.
    private static func call(_ call: GitHubInbox.Call, token: String) async throws -> (Data, Int) {
        guard let url = call.url else { throw GitHubInbox.Problem.unexpected("bad address") }
        var request = URLRequest(url: url, timeoutInterval: 60)
        request.httpMethod = call.method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue(GitHubInbox.apiVersion, forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue(AppInfo.name, forHTTPHeaderField: "User-Agent")
        if let body = call.body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost].contains(error.code) {
            throw GitHubInbox.Problem.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            AppLog.notice("Test notes: GitHub answered \(status)", category: "testing")
            throw GitHubInbox.problem(status: status, body: data)
        }
        return (data, status)
    }
}

/// Pictures as they go to GitHub: JPEG, longest side about 2,000 px, written anew (no place, time
/// or camera details come along).
enum TestingInboxPictures {
    static func jpeg(_ url: URL) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = BodyPhotoImages.downscaled(source, maxPixels: GitHubInbox.picturePixels) else { return nil }
            return BodyPhotoImages.jpeg(image, quality: 0.85)
        }.value
    }
}
