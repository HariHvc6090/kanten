import Foundation

/// A value from 0 to 1 that follows the finger.
public struct Level: Equatable, Sendable {
    public private(set) var value: Double
    public let minimum: Double

    public init(value: Double, minimum: Double = 0) {
        self.minimum = minimum
        self.value = min(1, max(minimum, value.isFinite ? value : minimum))
    }

    /// Returns `true` if the value has just arrived at one end.
    /// Nothing is remembered beyond the end, so the slider reacts at once when the finger turns around.
    @discardableResult
    public mutating func move(by fraction: Double) -> Bool {
        let before = value
        value = min(1, max(minimum, value + fraction))
        return value != before && (value == minimum || value == 1)
    }
}

/// Position in a song or video that follows the finger.
public struct Scrubber: Equatable, Sendable {
    public private(set) var position: Double
    public let duration: Double
    private var lastTime: Double?

    /// From this length on a slow finger scrubs more finely, otherwise 1 mm would be almost a minute.
    static let longFrom = 600.0

    /// `nil` if there is nothing to scrub (nothing playing, live stream).
    public init?(position: Double, duration: Double) {
        guard duration.isFinite, duration > 1, position.isFinite else { return nil }
        self.duration = duration
        self.position = min(duration, max(0, position))
    }

    @discardableResult
    public mutating func move(by fraction: Double, time: Double) -> Bool {
        var factor = 1.0
        if duration > Self.longFrom, let lastTime, time > lastTime {
            // Speed in edge lengths per second: full range from 0.6 up, down to an eighth below that.
            let speed = abs(fraction) / (time - lastTime)
            factor = min(1, max(0.125, speed / 0.6))
        }
        lastTime = time
        let before = position
        position = min(duration, max(0, position + fraction * factor * duration))
        return position != before && (position == 0 || position == duration)
    }
}

/// 65 → “1:05”, 3725 → “1:02:05”
public func timecode(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.isFinite ? seconds : 0))
    let rest = String(format: "%02d", s % 60)
    return s >= 3600 ? "\(s / 3600):" + String(format: "%02d", s / 60 % 60) + ":" + rest : "\(s / 60):" + rest
}
