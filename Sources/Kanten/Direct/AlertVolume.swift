import AudioToolbox

/// Volume of notification sounds and alerts, separate from everything else.
struct AlertVolume: Adjustable {
    /// "ssvl", the same value as the slider in the sound settings.
    private static let property = AudioServicesPropertyID(0x7373_766C)
    var hint: String { tr("The alert volume cannot be changed", "Warntöne lassen sich nicht regeln") }

    func read() -> Double? {
        var value: Float32 = 0, n = UInt32(4)
        return AudioServicesGetProperty(Self.property, 0, nil, &n, &value) == noErr ? Double(value) : nil
    }
    func set(_ value: Double) {
        var v = Float32(value)
        AudioServicesSetProperty(Self.property, 0, nil, 4, &v)
    }
}
