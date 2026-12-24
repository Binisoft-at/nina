#if os(iOS)
import Foundation
import BinisoftKit
import NinaCore

// Round 10, "Nina calls you" (docs/CALL.md): the last check-in's words on this device only –
// Application Support/Nina/last-check-in.json, left out of iCloud and device backups, replaced by
// the next check-in. Nothing else keeps them: not iCloud, not the App Log (counts only). (The sound
// of Nina's ElevenLabs sentences stays a day in Caches/NinaVoice – CallVoice.sweepCache.)

enum CallTranscriptFile {
    static var url: URL? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return support.appendingPathComponent("Nina", isDirectory: true).appendingPathComponent(CallTranscript.fileName)
    }

    /// Replaces the last check-in's words (an empty check-in leaves no file).
    static func save(_ transcript: CallTranscript) {
        guard let url else { return }
        guard !transcript.isEmpty, let data = transcript.encoded else {
            delete()
            return
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var file = url
            try file.setResourceValues(values)
            let counts = transcript.counts
            AppLog.info("Check-in: transcript kept on this device (\(counts.nina) lines from Nina, \(counts.person) from you)",
                        category: "call")
        } catch {
            AppLog.warning("Check-in: transcript not kept (\((error as NSError).code))", category: "call")
        }
    }

    static func load() -> CallTranscript? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return CallTranscript(data: data)
    }

    static func delete() {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
#endif
