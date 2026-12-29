import SwiftUI
import UniformTypeIdentifiers
import BinisoftKit
import NinaCore

// Round 12: the ways testing notes leave the device by hand – a zip (notes.md for reading,
// notes.json, attachments/), the text with its pictures through the share sheet, or the text alone
// on the clipboard. Each marks the notes as sent (they stay in "Sent" for 30 days, "Send Again"
// puts them back). The automatic way is `TestingInboxSender`.

@MainActor
enum TestingExport {
    static var zipsFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Testing Notes Zips", isDirectory: true)
    }

    /// The zip of `notes` in a folder of its own (so it keeps its name); earlier zips are removed.
    static func zip(_ notes: [TestingNote], store: TestingNotesStore) async throws -> URL {
        let now = Date()
        let zone = TimeZone.current
        var files: [String: URL] = [:]
        for note in notes {
            for attachment in note.attachments {
                if let url = store.fileURL(attachment) { files[attachment.fileName] = url }
            }
        }
        try? FileManager.default.removeItem(at: zipsFolder)
        let folder = zipsFolder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let name = TestingReport.zipName(appName: AppInfo.name, date: now, timeZone: zone)
        let appName = AppInfo.name
        let url = try await Task.detached(priority: .userInitiated) { () throws -> URL in
            let entries = TestingReport.zipEntries(notes, appName: appName, sentAt: now, timeZone: zone)
            return try writeZip(entries, files: files, to: folder.appendingPathComponent(name), created: now)
        }.value
        AppLog.info("Testing notes zip made: \(notes.count) notes", category: "testing")
        return url
    }

    nonisolated static func writeZip(_ entries: [TestingReport.Entry], files: [String: URL], to url: URL, created: Date) throws -> URL {
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard manager.createFile(atPath: url.path(percentEncoded: false), contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let writer = ZipWriter(modified: created) { (data: Data) throws in
            try handle.write(contentsOf: data)
        }
        for entry in entries {
            switch entry.content {
            case .text(let text):
                try writer.add(entry.path, data: Data(text.utf8))
            case .attachment(let fileName):
                // A file that went missing is left out, not the whole zip.
                guard let file = files[fileName], let data = try? Data(contentsOf: file) else { continue }
                try writer.add(entry.path, data: data)
            }
        }
        try writer.finish()
        return url
    }

    /// The text that goes with the pictures shared alongside it, in the same order.
    static func sharedText(_ notes: [TestingNote]) -> String {
        TestingReport.text(notes, appName: AppInfo.name, sentAt: Date(), timeZone: .current, files: .sharedAlongside)
    }

    /// The files to share with the text: every attachment, in order.
    static func sharedFiles(_ notes: [TestingNote], store: TestingNotesStore) -> [URL] {
        notes.flatMap(\.attachments).compactMap { attachment in
            guard let url = store.fileURL(attachment), FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
            return url
        }
    }

    /// The text alone (the files named by their place in the zip), for pasting into the chat.
    static func copyText(_ notes: [TestingNote], store: TestingNotesStore) {
        let text = TestingReport.text(notes, appName: AppInfo.name, sentAt: Date(), timeZone: .current, files: .paths)
        ImportClipboard.copy(text)
        store.markSent(notes.map(\.id), at: Date())
        AppLog.info("Testing notes copied: \(notes.count) notes", category: "testing")
    }
}

/// The zip for ShareLink: written when the share sheet asks for it; the notes are marked sent then.
struct TestingNotesShareFile: Transferable {
    let notes: [TestingNote]
    let store: TestingNotesStore

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .zip) { (file: TestingNotesShareFile) in
            let url = try await TestingExport.zip(file.notes, store: file.store)
            await MainActor.run { file.store.markSent(file.notes.map(\.id), at: Date()) }
            return SentTransferredFile(url)
        }
    }
}

#if os(iOS)
import UIKit

/// The share sheet with the text and the pictures (Messages, Mail, AirDrop, Claude); the notes are
/// marked sent once something took them.
struct TestingShareSheet: UIViewControllerRepresentable {
    let text: String
    let files: [URL]
    let done: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [text as NSString] + files.map { $0 as NSURL }, applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in done(completed) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
