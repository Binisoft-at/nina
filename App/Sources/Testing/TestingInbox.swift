import Foundation
import Security
import Observation
import BinisoftKit
import NinaCore

// Round 12: "Send to Claude" – the testing notes go to the owner's private GitHub repository
// (NinaCore `GitHubInbox`): one folder per sending on the branch `nina-inbox`, and a comment with
// the notes on the open pull request from it, which the Claude session follows. The token (a
// fine-grained one for that repository only) stays in this device's Keychain, never synced; the
// repository's name is a device setting. Nothing is sent to a public repository.

/// The token in this device's Keychain (not synchronizable, readable after the first unlock).
enum TestingInboxKeychain {
    static let service = "at.binisoft.nina.testing"
    static let account = "github.token"

    static func read() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data,
              let token = String(data: data, encoding: .utf8), !token.isEmpty else { return nil }
        return token
    }

    static var hasToken: Bool { read() != nil }

    @discardableResult
    static func save(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        delete()
        var attributes = baseQuery()
        attributes[kSecValueData as String] = Data(trimmed.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        attributes[kSecAttrLabel as String] = "Nina testing notes – GitHub token"
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status != errSecSuccess { AppLog.error("Testing inbox token not saved (\(status))", category: "testing") }
        return status == errSecSuccess
    }

    static func delete() {
        SecItemDelete(baseQuery() as CFDictionary)
    }

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
            kSecAttrSynchronizable as String: false,
        ]
    }
}

/// The inbox's settings on this device and its last sending.
@MainActor
@Observable
final class TestingInboxSettings {
    static let shared = TestingInboxSettings()

    static let repositoryKey = "nina.testing.inboxRepo"
    static let lastSentKey = "nina.testing.inboxLastSent"
    static let lastLinkKey = "nina.testing.inboxLastLink"

    var repositoryText: String {
        didSet { UserDefaults.standard.set(repositoryText, forKey: Self.repositoryKey) }
    }
    private(set) var hasToken: Bool
    private(set) var lastSent: Date?
    private(set) var lastLink: String?

    init() {
        let defaults = UserDefaults.standard
        repositoryText = defaults.string(forKey: Self.repositoryKey) ?? ""
        hasToken = TestingInboxKeychain.hasToken
        lastSent = defaults.object(forKey: Self.lastSentKey) as? Date
        lastLink = defaults.string(forKey: Self.lastLinkKey)
    }

    var repository: GitHubInbox.Repository? { GitHubInbox.Repository(parsing: repositoryText) }

    /// Both are there: "Send to Claude" is offered.
    var isSetUp: Bool { repository != nil && hasToken }

    func saveToken(_ token: String) -> Bool {
        let saved = TestingInboxKeychain.save(token)
        hasToken = TestingInboxKeychain.hasToken
        return saved
    }

    func removeToken() {
        TestingInboxKeychain.delete()
        hasToken = false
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

    /// Sends `notes`: commits their folder, finds or opens the pull request, comments the text.
    static func send(_ notes: [TestingNote], store: TestingNotesStore, settings: TestingInboxSettings) async throws -> Sent {
        guard let repository = settings.repository else { throw GitHubInbox.Problem.noRepository }
        guard let token = TestingInboxKeychain.read() else { throw GitHubInbox.Problem.noToken }
        let defaultBranch = try await check(repository, token: token)
        let now = Date()
        let zone = TimeZone.current
        let folder = GitHubInbox.folder(sentAt: now, timeZone: zone)

        // The files: text, JSON and the attachments that aren't too large.
        var files: [(path: String, data: Data)] = []
        var leftOut: [String] = []
        let appName = AppInfo.name
        for entry in TestingReport.zipEntries(notes, appName: appName, sentAt: now, timeZone: zone) {
            switch entry.content {
            case .text(let text):
                files.append((folder + "/" + entry.path, Data(text.utf8)))
            case .attachment(let fileName):
                guard let attachment = notes.flatMap(\.attachments).first(where: { $0.fileName == fileName }),
                      let url = store.fileURL(attachment) else { continue }
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                if size > GitHubInbox.maxFileBytes {
                    leftOut.append((entry.path as NSString).lastPathComponent)
                    continue
                }
                guard let data = try? Data(contentsOf: url) else { continue }
                files.append((folder + "/" + entry.path, data))
            }
        }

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
        let text = TestingReport.text(notes, appName: appName, sentAt: now, timeZone: zone, files: .links(base: base))
        let body = GitHubInbox.commentBody(text: text, folderURL: base, leftOut: leftOut)
        let (commentData, _) = try await call(GitHubInbox.commentCall(repository, pull: pull.number, body: body), token: token)
        let link = GitHubInbox.commentURL(commentData) ?? pull.url
        store.markSent(notes.map(\.id), at: now)
        settings.noteSent(link: link)
        AppLog.info("Testing notes sent to the inbox: \(notes.count) notes, \(files.count) files, \(leftOut.count) left out", category: "testing")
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
        guard (200..<300).contains(status) else { throw GitHubInbox.problem(status: status, body: data) }
        return (data, status)
    }
}
