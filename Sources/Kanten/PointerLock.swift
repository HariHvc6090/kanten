import CoreGraphics

/// Holds the pointer where it was when the finger touched down, as long as the swipe lasts.
final class PointerLock {
    private var place: CGPoint?
    private(set) var isLocked = false

    func remember() { if !isLocked { place = CGEvent(source: nil)?.location } }

    func lock() {
        guard place != nil else { return }
        if !isLocked {
            isLocked = true
            CGAssociateMouseAndMouseCursorPosition(0)
        }
        putBack()
    }
    func putBack() { if isLocked, let place { CGWarpMouseCursorPosition(place) } }

    func unlock() {
        guard isLocked else { return }
        putBack()
        isLocked = false
        place = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
