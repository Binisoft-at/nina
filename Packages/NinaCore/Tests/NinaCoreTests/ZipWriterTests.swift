import Testing
import Foundation
@testable import NinaCore

@Suite struct ZipWriterTests {
    static let utc = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    /// 2030-01-07 08:15:30 UTC.
    static let monday = Date(timeIntervalSince1970: 1_894_004_130)

    @Test func crcOfTheCheckString() {
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(CRC32.checksum(Data()) == 0)
        #expect(CRC32.checksum(Data("a".utf8)) == 0xE8B7_BE43)
        #expect(CRC32.checksum(Data("The quick brown fox jumps over the lazy dog".utf8)) == 0x414F_A339)
    }

    @Test func roundTripThroughATinyReader() throws {
        let files: [(path: String, data: Data)] = [
            ("README-for-AI.md", Data("# Hello\nDo this.\n".utf8)),
            ("photos/01.jpg", Data((0..<70_000).map { UInt8(truncatingIfNeeded: $0 * 31) })),
            ("empty.txt", Data()),
            ("inventory/Müsli & Frühstück – Paradeiser.csv", Data("name\nMüsli\n".utf8)),
        ]
        let archive = try ZipWriter.archive(files, modified: Self.monday, timeZone: Self.utc)
        let entries = try TinyZipReader.read(archive)
        #expect(entries.map(\.name) == files.map(\.path))
        for (entry, file) in zip(entries, files) {
            #expect(entry.data == file.data, "\(entry.name)")
            #expect(entry.crc == CRC32.checksum(file.data))
            #expect(entry.method == 0)
            #expect(entry.flags & 0x0800 != 0, "UTF-8 names")
            #expect(entry.unixMode == 0o100644)
        }
        // 08:15:30 and 2030-01-07 as MS-DOS time and date.
        #expect(entries.first?.time == UInt16(8 << 11 | 15 << 5 | 15))
        #expect(entries.first?.date == UInt16(50 << 9 | 1 << 5 | 7))
    }

    @Test func emptyArchiveIsJustTheEndRecord() throws {
        let archive = try ZipWriter.archive([], modified: Self.monday, timeZone: Self.utc)
        #expect(archive.count == 22)
        #expect(try TinyZipReader.read(archive).isEmpty)
    }

    @Test func sameInputSameBytes() throws {
        let files: [(path: String, data: Data)] = [("a.txt", Data("one".utf8)), ("b/c.txt", Data("two".utf8))]
        let first = try ZipWriter.archive(files, modified: Self.monday, timeZone: Self.utc)
        let second = try ZipWriter.archive(files, modified: Self.monday, timeZone: Self.utc)
        #expect(first == second)
        // Streamed in pieces, the bytes are the same as in one go.
        var chunks: [Data] = []
        let writer = ZipWriter(modified: Self.monday, timeZone: Self.utc) { chunks.append($0) }
        for file in files { try writer.add(file.path, data: file.data) }
        try writer.finish()
        #expect(chunks.count > 2)
        #expect(chunks.reduce(Data(), +) == first)
        #expect(writer.bytesWritten == UInt64(first.count))
    }

    @Test func badNamesAndMisuseAreRefused() throws {
        let writer = ZipWriter(modified: Self.monday, timeZone: Self.utc) { _ in }
        for name in ["", "/etc/passwd", "a/../b", "a//b", "./a", "a\\b", "folder/"] {
            #expect(throws: ZipWriter.Failure.badName(name)) { try writer.add(name, data: Data()) }
        }
        try writer.add("a.txt", data: Data("x".utf8))
        #expect(throws: ZipWriter.Failure.duplicateName("a.txt")) { try writer.add("a.txt", data: Data()) }
        try writer.finish()
        #expect(throws: ZipWriter.Failure.finished) { try writer.add("b.txt", data: Data()) }
        #expect(throws: ZipWriter.Failure.finished) { try writer.finish() }
    }

    @Test func datesBefore1980AreTheFirstDosDay() {
        let old = ZipWriter.dosDateTime(Date(timeIntervalSince1970: 0), timeZone: Self.utc)
        #expect(old.time == 0)
        #expect(old.date == UInt16(1 << 5 | 1))
        // Local time: 23:59 in Vienna is 22:59 UTC in winter.
        let vienna = TimeZone(identifier: "Europe/Vienna") ?? Self.utc
        let late = ZipWriter.dosDateTime(Date(timeIntervalSince1970: 1_894_057_140), timeZone: vienna) // 2030-01-07 22:59 UTC
        #expect(late.time == UInt16(23 << 11 | 59 << 5))
    }
}

/// Reads a STORED zip the way an unzip tool does: the end record, the central directory, then
/// each local header and its bytes (with a CRC check).
enum TinyZipReader {
    struct Entry {
        let name: String
        let data: Data
        let crc: UInt32
        let method: UInt16
        let flags: UInt16
        let time: UInt16
        let date: UInt16
        let unixMode: UInt32
    }

    enum Problem: Error { case damaged(String) }

    static func read(_ zip: Data) throws -> [Entry] {
        let bytes = [UInt8](zip)
        func u16(_ at: Int) throws -> UInt16 {
            guard at + 2 <= bytes.count else { throw Problem.damaged("short at \(at)") }
            return UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8
        }
        func u32(_ at: Int) throws -> UInt32 {
            guard at + 4 <= bytes.count else { throw Problem.damaged("short at \(at)") }
            return UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24
        }
        guard bytes.count >= 22 else { throw Problem.damaged("too short") }
        var end = bytes.count - 22
        while end >= 0, try u32(end) != 0x0605_4B50 { end -= 1 }
        guard end >= 0 else { throw Problem.damaged("no end record") }
        let count = Int(try u16(end + 10))
        let directorySize = Int(try u32(end + 12))
        var at = Int(try u32(end + 16))
        guard at + directorySize == end else { throw Problem.damaged("directory size") }
        var entries: [Entry] = []
        for _ in 0..<count {
            guard try u32(at) == 0x0201_4B50 else { throw Problem.damaged("directory header") }
            let flags = try u16(at + 8)
            let method = try u16(at + 10)
            let time = try u16(at + 12)
            let date = try u16(at + 14)
            let crc = try u32(at + 16)
            let size = Int(try u32(at + 20))
            guard try u32(at + 24) == UInt32(size) else { throw Problem.damaged("sizes differ") }
            let nameLength = Int(try u16(at + 28))
            let extra = Int(try u16(at + 30))
            let comment = Int(try u16(at + 32))
            let mode = try u32(at + 38) >> 16
            let local = Int(try u32(at + 42))
            let nameBytes = Data(bytes[(at + 46)..<(at + 46 + nameLength)])
            // The local header says the same.
            guard try u32(local) == 0x0403_4B50, try u16(local + 6) == flags, try u32(local + 14) == crc,
                  try u32(local + 18) == UInt32(size), try u16(local + 26) == UInt16(nameLength) else { throw Problem.damaged("local header") }
            let start = local + 30 + nameLength + Int(try u16(local + 28))
            guard Data(bytes[(local + 30)..<(local + 30 + nameLength)]) == nameBytes, start + size <= bytes.count else {
                throw Problem.damaged("local name")
            }
            let data = Data(bytes[start..<(start + size)])
            guard CRC32.checksum(data) == crc else { throw Problem.damaged("crc") }
            entries.append(Entry(name: String(decoding: nameBytes, as: UTF8.self), data: data, crc: crc, method: method,
                                 flags: flags, time: time, date: date, unixMode: mode))
            at += 46 + nameLength + extra + comment
        }
        return entries
    }
}
