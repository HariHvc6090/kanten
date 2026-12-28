import Foundation

/// Something that can be set from 0 to 1.
protocol Adjustable {
    /// `nil` if there is nothing to adjust right now.
    func read() -> Double?
    func set(_ value: Double)
    var hint: String { get }
}

/// Something that only knows brighter and darker and does not tell where it stands. macOS shows its own indicator for it.
protocol StepAdjustable: Adjustable {
    /// 1 = all the way from dark to bright.
    func move(by fraction: Double)
}

/// What is playing right now.
struct NowPlaying: Decodable, Equatable {
    var isPlaying: Bool?
    var title: String?
    var duration: Double?
    var time: Double?
    var rate: Double?
    /// Scrubbing only works step by step with the arrow keys here.
    var usesArrowKeys: Bool?
    /// Why it does not work.
    var hint: String?
}
enum MediaCommand { case playPause, nextTrack, previousTrack }
