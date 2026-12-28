import AppKit

/// Almost everything works without a permission. Only what presses keys, scrolls or moves windows needs one.
enum Permissions {
    static var keysMissing: String { tr("Allow Kanten under “Accessibility” first", "Erlaub Kanten erst unter „Bedienungshilfen“") }
    static var keys: Bool { AXIsProcessTrusted() }

    /// The first time macOS asks by itself, after that only the page in System Settings helps.
    static func requestKeys() {
        guard !AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary),
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
