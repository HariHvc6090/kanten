import Foundation

/// For testing only: `open -a Kanten --args -log /path/file.txt`. Without it nothing is written.
enum Log {
    private static let file = UserDefaults.standard.string(forKey: "log")
    static func write(_ text: String) {
        guard let file else { return }
        if !FileManager.default.fileExists(atPath: file) { FileManager.default.createFile(atPath: file, contents: nil) }
        guard let h = FileHandle(forWritingAtPath: file) else { return }
        h.seekToEndOfFile()
        h.write(Data("\(Date().formatted(date: .omitted, time: .standard)) \(text)\n".utf8))
        try? h.close()
    }
}
