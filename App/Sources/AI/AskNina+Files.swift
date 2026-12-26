import Foundation
import BinisoftKit
import NinaCore

/// Ask Nina's chats on this device: Application Support/Nina/Device only/Ask Nina – one file per
/// chat and a small list (newest first). Kept out of iCloud and of device backups
/// (`DeviceOnlyFile`); Settings → AI → Delete Chat History removes the folder. The demo keeps
/// nothing.
///
/// Build 85: what Nina remembers (NinaCore `AIMemory`) is one more device-only file, in a folder of
/// its own (Device only/Nina Memory), so Delete Chat History leaves it; Settings → AI → What Nina
/// remembers deletes notes.
struct AskNinaFiles {
    /// Older chats beyond this are deleted.
    static let keep = 50
    static let folderName = "Ask Nina"
    static let memoryFolderName = "Nina Memory"

    let isDemo: Bool

    private var list: DeviceOnlyFile<[AIChatSummary]> { DeviceOnlyFile(name: Self.folderName + "/chats.json") }

    private func file(_ id: UUID) -> DeviceOnlyFile<AIChat> {
        DeviceOnlyFile(name: Self.folderName + "/" + id.uuidString + ".json")
    }

    private var memoryFile: DeviceOnlyFile<AIMemory> { DeviceOnlyFile(name: Self.memoryFolderName + "/memory.json") }

    /// What Nina Remembers (empty in the demo, which shows its own).
    func memory() -> AIMemory {
        guard !isDemo else { return AIMemory() }
        return memoryFile.read() ?? AIMemory()
    }

    /// Kept also when empty: the note ids go on counting.
    func save(memory: AIMemory) {
        guard !isDemo else { return }
        memoryFile.write(memory)
        AppLog.info("Ask Nina: memory saved, \(memory.notes.count) notes", category: "ai")
    }

    /// The chats, newest first.
    func index() -> [AIChatSummary] {
        guard !isDemo else { return [] }
        return (list.read() ?? []).sorted { $0.updated > $1.updated }
    }

    func chat(_ id: UUID) -> AIChat? {
        guard !isDemo else { return nil }
        return file(id).read()
    }

    /// Saves the chat and puts it first in the list (the oldest beyond `keep` go).
    func save(_ chat: AIChat) {
        guard !isDemo, !chat.isEmpty else { return }
        file(chat.id).write(chat)
        var chats = index().filter { $0.id != chat.id }
        chats.insert(chat.summary, at: 0)
        if chats.count > Self.keep {
            for old in chats[Self.keep...] { file(old.id).write(nil) }
            chats = Array(chats.prefix(Self.keep))
        }
        list.write(chats)
    }

    func delete(_ id: UUID) {
        guard !isDemo else { return }
        file(id).write(nil)
        list.write(index().filter { $0.id != id })
    }

    /// Every chat, and the folder.
    func deleteAll() {
        guard !isDemo, let folder = DeviceOnlyFile<[AIChatSummary]>.folder?.appendingPathComponent(Self.folderName, isDirectory: true) else { return }
        do {
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
            AppLog.notice("Ask Nina: chat history deleted", category: "ai")
        } catch {
            AppLog.warning("Ask Nina: chat history not deleted: \(error.localizedDescription)", category: "ai")
        }
    }
}

/// The demo's transport: nothing ever leaves the device (the demo doesn't send, this is the
/// belt to those braces).
struct AskNinaDemoTransport: AITransport {
    func send(_ request: AIHTTPRequest) async throws -> AIHTTPResponse {
        throw AIError.offline
    }

    func stream(_ request: AIHTTPRequest) async throws -> AIStreamingResponse {
        throw AIError.offline
    }
}
