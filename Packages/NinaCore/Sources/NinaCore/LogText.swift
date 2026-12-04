import Foundation

/// App log lines without what could name the person – file and folder names, paths – since the log
/// is copied for support (Settings → Diagnostics → Copy log). Error descriptions of file errors
/// name files and folders ("The file “Anna’s diary.csv” couldn’t be opened", on the Mac a folder
/// under /Users/anna), so the log keeps the error's domain and code only.
public enum LogText {
    /// "NSCocoaErrorDomain 260", with the underlying error's ("… (NSPOSIXErrorDomain 2)").
    public static func error(_ error: Error) -> String {
        let error = error as NSError
        var text = "\(error.domain) \(error.code)"
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += " (\(underlying.domain) \(underlying.code))"
        }
        return text
    }

    /// A file by its kind and size, never its name: "CSV, 12 KB", "text, 1 KB".
    public static func file(name: String, bytes: Int) -> String {
        var ext = ""
        if let dot = name.lastIndex(of: "."), dot != name.startIndex {
            ext = String(name[name.index(after: dot)...]).lowercased()
        }
        let kind: String
        switch ext {
        case "csv": kind = "CSV"
        case "tsv": kind = "TSV"
        case "txt", "text", "": kind = "text"
        case "json": kind = "JSON"
        default: kind = "file"
        }
        return "\(kind), \(size(bytes))"
    }

    /// "1 KB" (anything up to 1 KB), "12 KB", "1.4 MB".
    static func size(_ bytes: Int) -> String {
        let kilobytes = Double(max(0, bytes)) / 1024
        if kilobytes < 1024 { return "\(max(1, Int(kilobytes.rounded(.up)))) KB" }
        return "\(NumberText.plain(kilobytes / 1024, decimals: 1)) MB"
    }
}
