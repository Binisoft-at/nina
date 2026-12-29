import Foundation

/// Sending testing notes to Claude's chat: Nina commits them to the branch `nina-inbox` of the
/// owner's **private** GitHub repository (one folder per sending: `inbox/2026-12-29-153012/` with
/// `notes.md`, `notes.json` and `attachments/`) and writes the text as a comment on the open pull
/// request from that branch. The Claude session that follows the pull request gets the comment in
/// its chat and reads the files from the branch.
///
/// This file holds what can be checked without a network: the repository name, every call (method,
/// path, JSON body), what the answers say, and the problems in plain words. The app sends the calls
/// (`TestingInboxSender`) with a fine-grained token kept in the Keychain on this device only.
/// Nina refuses a public repository: the notes hold screenshots of the diary.
public enum GitHubInbox {
    public static let branch = "nina-inbox"
    public static let api = "https://api.github.com"
    public static let apiVersion = "2022-11-28"
    /// A file larger than this isn't sent (the zip export still has it); GitHub takes up to 100 MB,
    /// and the request carries it in base64 (a third larger).
    public static let maxFileBytes = 40 * 1_024 * 1_024
    /// Comments hold up to 65,536 characters; the rest of a longer text is in `notes.md`.
    public static let maxCommentCharacters = 60_000

    // MARK: The repository

    public struct Repository: Equatable, Sendable {
        public let owner: String
        public let name: String

        public init?(owner: String, name: String) {
            guard Self.isValidOwner(owner), Self.isValidName(name) else { return nil }
            self.owner = owner
            self.name = name
        }

        /// "owner/name", "https://github.com/owner/name", "github.com/owner/name.git",
        /// "git@github.com:owner/name.git" – nil for anything else.
        public init?(parsing raw: String) {
            var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            for prefix in ["https://", "http://"] where text.lowercased().hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
            }
            if text.lowercased().hasPrefix("www.") { text = String(text.dropFirst(4)) }
            if text.lowercased().hasPrefix("git@github.com:") {
                text = String(text.dropFirst("git@github.com:".count))
            } else if text.lowercased().hasPrefix("github.com/") {
                text = String(text.dropFirst("github.com/".count))
            }
            while text.hasSuffix("/") { text.removeLast() }
            if text.lowercased().hasSuffix(".git") { text = String(text.dropLast(4)) }
            let parts = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            // Owner and name, or a page of the repository (".../tree/main").
            guard parts.count >= 2 else { return nil }
            self.init(owner: parts[0], name: parts[1])
        }

        public var fullName: String { "\(owner)/\(name)" }
        public var webURL: String { "https://github.com/\(fullName)" }

        /// Letters, digits and single hyphens, at most 39, not starting or ending with a hyphen.
        static func isValidOwner(_ text: String) -> Bool {
            guard (1...39).contains(text.count), !text.hasPrefix("-"), !text.hasSuffix("-"), !text.contains("--") else { return false }
            return text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }

        /// Letters, digits, ".", "-" and "_", at most 100; not "." or "..".
        static func isValidName(_ text: String) -> Bool {
            guard (1...100).contains(text.count), text != ".", text != ".." else { return false }
            return text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_") }
        }
    }

    // MARK: Calls

    /// One request: method, path below `api`, and the JSON body.
    public struct Call: Equatable, Sendable {
        public let method: String
        public let path: String
        public let body: Data?

        init(_ method: String, _ path: String, json: [String: Any]? = nil) {
            self.method = method
            self.path = path
            body = json.flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
        }

        public var url: URL? { URL(string: GitHubInbox.api + path) }

        /// The body as a dictionary (tests).
        public var json: [String: Any]? {
            body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
    }

    private static func base(_ repository: Repository) -> String {
        "/repos/\(repository.owner)/\(repository.name)"
    }

    /// The repository: private or not, its default branch, whether the token may write.
    public static func repositoryCall(_ repository: Repository) -> Call {
        Call("GET", base(repository))
    }

    public static func refCall(_ repository: Repository, branch: String) -> Call {
        Call("GET", base(repository) + "/git/ref/heads/" + branch)
    }

    public static func createRefCall(_ repository: Repository, branch: String, sha: String) -> Call {
        Call("POST", base(repository) + "/git/refs", json: ["ref": "refs/heads/" + branch, "sha": sha])
    }

    public static func updateRefCall(_ repository: Repository, branch: String, sha: String) -> Call {
        Call("PATCH", base(repository) + "/git/refs/heads/" + branch, json: ["sha": sha, "force": false])
    }

    public static func commitCall(_ repository: Repository, sha: String) -> Call {
        Call("GET", base(repository) + "/git/commits/" + sha)
    }

    public static func blobCall(_ repository: Repository, data: Data) -> Call {
        Call("POST", base(repository) + "/git/blobs", json: ["content": data.base64EncodedString(), "encoding": "base64"])
    }

    /// A tree on top of `baseTree` with the files added (path → blob sha).
    public static func treeCall(_ repository: Repository, baseTree: String, files: [(path: String, sha: String)]) -> Call {
        let entries: [[String: Any]] = files.map { ["path": $0.path, "mode": "100644", "type": "blob", "sha": $0.sha] }
        return Call("POST", base(repository) + "/git/trees", json: ["base_tree": baseTree, "tree": entries])
    }

    public static func newCommitCall(_ repository: Repository, message: String, tree: String, parent: String) -> Call {
        Call("POST", base(repository) + "/git/commits", json: ["message": message, "tree": tree, "parents": [parent]])
    }

    /// The first file of an empty repository (it has no branch to start from before).
    public static func readmeCall(_ repository: Repository) -> Call {
        Call("PUT", base(repository) + "/contents/README.md",
             json: ["message": "Start the testing inbox", "content": Data(readme.utf8).base64EncodedString()])
    }

    /// The open pull requests from the inbox branch.
    public static func openPullsCall(_ repository: Repository) -> Call {
        Call("GET", base(repository) + "/pulls?state=open&head=\(repository.owner):\(branch)")
    }

    public static func createPullCall(_ repository: Repository, base defaultBranch: String) -> Call {
        Call("POST", base(repository) + "/pulls",
             json: ["title": pullTitle, "head": branch, "base": defaultBranch, "body": pullBody])
    }

    public static func commentCall(_ repository: Repository, pull: Int, body: String) -> Call {
        Call("POST", base(repository) + "/issues/\(pull)/comments", json: ["body": body])
    }

    // MARK: Words in the repository

    public static let pullTitle = "Testing notes from Nina"
    public static let pullBody = """
        Nina's testing notes arrive here: each sending is a folder under `inbox/` on this branch \
        (`notes.md`, `notes.json`, `attachments/`) and a comment with the notes below. \
        Keep this pull request open – Nina writes to it. Never merge it.
        """
    public static let readme = """
        # Nina testing inbox

        Private. Nina (TestFlight) sends testing notes here: the branch `nina-inbox` holds one folder \
        per sending under `inbox/`, and the open pull request from it gets each sending as a comment.
        """

    /// "inbox/2026-12-29-153012"
    public static func folder(sentAt: Date, timeZone: TimeZone) -> String {
        "inbox/" + TestingReport.stamp(sentAt, timeZone: timeZone, format: "yyyy-MM-dd-HHmmss")
    }

    /// The web address of a sending's folder on the branch ("…/blob/nina-inbox/inbox/…"), which
    /// the comment's pictures link below.
    public static func folderWebBase(_ repository: Repository, folder: String) -> String {
        "\(repository.webURL)/blob/\(branch)/\(folder)"
    }

    public static func commitMessage(_ notes: [TestingNote]) -> String {
        "Testing notes: " + TestingNotebook.countText(notes)
    }

    /// The comment: the notes with their pictures, the folder, and what was left out.
    public static func commentBody(text: String, folderURL: String, leftOut: [String]) -> String {
        var tail = "\n\nFiles: [\(folderURL.components(separatedBy: "/blob/\(branch)/").last ?? folderURL)](\(folderURL.replacingOccurrences(of: "/blob/", with: "/tree/")))"
        if !leftOut.isEmpty {
            tail += "\nNot sent (too large – export the notes as a file for these): " + leftOut.joined(separator: ", ")
        }
        let room = maxCommentCharacters - tail.count
        guard text.count > room else { return text + tail }
        let cut = String(text.prefix(max(0, room - 60)))
        return cut + "\n\n… (the rest is in notes.md in the folder below)" + tail
    }

    // MARK: Answers

    public struct RepositoryInfo: Equatable, Sendable {
        public let isPrivate: Bool
        public let defaultBranch: String
        /// The token may push (nil when the answer doesn't say).
        public let canPush: Bool?
    }

    public static func repositoryInfo(_ data: Data) -> RepositoryInfo? {
        guard let object = jsonObject(data), let isPrivate = object["private"] as? Bool else { return nil }
        let branch = (object["default_branch"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "main"
        let push = (object["permissions"] as? [String: Any])?["push"] as? Bool
        return RepositoryInfo(isPrivate: isPrivate, defaultBranch: branch, canPush: push)
    }

    /// A ref's commit: `{"object": {"sha": …}}`.
    public static func refSHA(_ data: Data) -> String? {
        (jsonObject(data)?["object"] as? [String: Any])?["sha"] as? String
    }

    /// A commit's tree: `{"tree": {"sha": …}}`.
    public static func treeSHA(ofCommit data: Data) -> String? {
        (jsonObject(data)?["tree"] as? [String: Any])?["sha"] as? String
    }

    /// A new blob's, tree's or commit's `sha`.
    public static func sha(_ data: Data) -> String? {
        jsonObject(data)?["sha"] as? String
    }

    /// The first open pull request of a list, or a new one: its number and page.
    public static func pull(_ data: Data) -> (number: Int, url: String)? {
        let object: [String: Any]?
        if let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] {
            object = list.first
        } else {
            object = jsonObject(data)
        }
        guard let object, let number = object["number"] as? Int else { return nil }
        return (number, object["html_url"] as? String ?? "")
    }

    /// The comment's page.
    public static func commentURL(_ data: Data) -> String? {
        jsonObject(data)?["html_url"] as? String
    }

    private static func jsonObject(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: Problems

    public enum Problem: Error, Equatable, Sendable {
        case noRepository
        case noToken
        case notFound
        case unauthorized
        case forbidden(String?)
        case publicRepository
        case cannotPush
        case emptyRepository
        case rateLimited
        case server(Int)
        case offline
        case unexpected(String)

        public var message: String {
            switch self {
            case .noRepository:
                "Enter the repository as owner/name, for example Binisoft-at/nina-testing."
            case .noToken:
                "Paste a GitHub token for the repository first."
            case .notFound:
                "GitHub doesn't know this repository – or the token may not use it. Check the name, and that the token has access to just this repository."
            case .unauthorized:
                "GitHub didn't accept the token. It may have expired or been deleted – make a new one and paste it here."
            case .forbidden(let detail):
                "The token may not write here. Give it \"Contents\" and \"Pull requests\": Read and write." + (detail.map { " (GitHub: \($0))" } ?? "")
            case .publicRepository:
                "This repository is public. Testing notes hold screenshots of your diary, so Nina sends them only to a private repository."
            case .cannotPush:
                "The token may read this repository but not write to it. Give it \"Contents\" and \"Pull requests\": Read and write."
            case .emptyRepository:
                "The repository is empty and Nina couldn't add its first file. Add a README on GitHub and try again."
            case .rateLimited:
                "GitHub asks to wait a little. Try again in a few minutes."
            case .server(let status):
                "GitHub didn't answer as expected (error \(status)). Try again later."
            case .offline:
                "No connection to GitHub. The notes stay here – send them when you're online."
            case .unexpected(let detail):
                "Something unexpected came back from GitHub: \(detail)"
            }
        }
    }

    /// What an unsuccessful answer means.
    public static func problem(status: Int, body: Data?) -> Problem {
        let detail = body.flatMap { jsonObject($0)?["message"] as? String }
        switch status {
        case 401: return .unauthorized
        case 403:
            if let detail, detail.lowercased().contains("rate limit") { return .rateLimited }
            return .forbidden(detail)
        case 404: return .notFound
        case 409: return .emptyRepository
        case 429: return .rateLimited
        case 500...599: return .server(status)
        default: return .unexpected("error \(status)" + (detail.map { ": \($0)" } ?? ""))
        }
    }

    /// The repository's answer checked: private, and the token may write.
    public static func check(_ info: RepositoryInfo) -> Problem? {
        guard info.isPrivate else { return .publicRepository }
        if info.canPush == false { return .cannotPush }
        return nil
    }
}
