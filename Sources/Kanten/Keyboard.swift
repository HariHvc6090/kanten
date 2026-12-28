import Carbon.HIToolbox
import CoreGraphics
import KantenCore

/// Presses ordinary keys. macOS only lets this through with the permission "Accessibility".
enum Keyboard {
    static func press(code: CGKeyCode, with flags: CGEventFlags) {
        for isDown in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown)
            e?.flags = flags  // otherwise a held ⇧ would count too
            e?.post(tap: .cgSessionEventTap)
        }
    }
    /// Shortcuts go by the letter on the key, and that is somewhere else on every layout (Z and Y in German).
    static func press(_ letter: Character, with flags: CGEventFlags) {
        if let code = code(for: letter) { press(code: code, with: flags) }
    }
    static func code(for letter: Character) -> CGKeyCode? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            guard let layout = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return nil }
            return (0..<50).first { code in
                var dead: UInt32 = 0, length = 0, text = [UniChar](repeating: 0, count: 4)
                let rc = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &text)
                return rc == noErr && length == 1 && String(utf16CodeUnits: text, count: 1) == String(letter)
            }.map { CGKeyCode($0) }
        }
    }

    /// One step of a slider that works with shortcuts.
    static func step(_ control: Control, forward: Bool) {
        switch control {
        case .tabs: press(code: CGKeyCode(kVK_Tab), with: forward ? .maskControl : [.maskControl, .maskShift])
        // The keys of the number pad are the same on every layout.
        case .zoom: press(code: CGKeyCode(forward ? kVK_ANSI_KeypadPlus : kVK_ANSI_KeypadMinus), with: [.maskCommand, .maskNumericPad])
        case .undo: press("z", with: forward ? [.maskCommand, .maskShift] : .maskCommand)
        default: break
        }
    }
}
