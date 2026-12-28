import Foundation

/// The language monitors speak over the cable (DDC/CI). Only what is needed for brightness.
public enum DDC {
    /// Address of the monitor and of the computer on the bus.
    public static let monitor: UInt32 = 0x37, computer: UInt32 = 0x51
    public static let brightness: UInt8 = 0x10

    /// "Set this value"
    public static func write(_ code: UInt8, _ value: UInt16) -> [UInt8] {
        let d: [UInt8] = [0x84, 0x03, code, UInt8(value >> 8), UInt8(value & 0xFF)]
        return d + [d.reduce(0x6E ^ 0x51, ^)]
    }
    /// "How does it stand?"
    public static func read(_ code: UInt8) -> [UInt8] {
        let d: [UInt8] = [0x82, 0x01, code]
        return d + [d.reduce(0x6E, ^)]
    }
    public static let answerLength = 11

    /// Value and maximum, `nil` if the answer is damaged or the monitor does not know the code.
    public static func parse(_ answer: [UInt8], for code: UInt8) -> (value: Double, maximum: Double)? {
        guard answer.count >= answerLength, answer[2] == 0x02, answer[3] == 0, answer[4] == code,
              answer[0..<10].reduce(0x50, ^) == answer[10] else { return nil }
        let maximum = Double(answer[6]) * 256 + Double(answer[7]), value = Double(answer[8]) * 256 + Double(answer[9])
        guard maximum > 0 else { return nil }
        return (min(value, maximum), maximum)
    }
}
