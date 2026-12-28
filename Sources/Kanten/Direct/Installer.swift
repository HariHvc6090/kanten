import Foundation

/// Puts the app into the Applications folder when it was opened straight from the download.
enum Installer {
    /// The shared folder, or the one in the home folder for people without administrator rights.
    static var folder: URL {
        let shared = URL(fileURLWithPath: "/Applications"), files = FileManager.default
        guard !files.isWritableFile(atPath: shared.path) else { return shared }
        let own = files.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        try? files.createDirectory(at: own, withIntermediateDirectories: true)
        return own
    }

    /// Copies the app and returns the new place. An older version there is replaced.
    static func install(_ app: URL, into folder: URL) throws -> URL {
        let files = FileManager.default, target = folder.appendingPathComponent(app.lastPathComponent)
        let workspace = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: folder, create: true)
        defer { try? files.removeItem(at: workspace) }
        let copy = workspace.appendingPathComponent(app.lastPathComponent)
        try files.copyItem(at: app, to: copy)
        // The person has already allowed this very app to run, macOS would ask about the copy again.
        removexattr(copy.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        for case let file as URL in files.enumerator(at: copy, includingPropertiesForKeys: nil) ?? .init() {
            removexattr(file.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: target)
        }
        return target
    }
}
