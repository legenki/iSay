import Foundation

/// Converts between words per minute (what `say -r` uses and what people understand)
/// and `AVSpeechUtterance.rate` (0…1, strongly non-linear).
/// The table was measured on macOS with the system English voice; other voices differ slightly,
/// so the UI always shows the value as approximate.
enum SpeechRate {
    static let minWPM: Double = 130
    static let maxWPM: Double = 360
    static let defaultWPM: Double = 190

    /// (words per minute, AVSpeechUtterance.rate) pairs, sorted by both columns.
    static let table: [(wpm: Double, rate: Double)] = [
        (130, 0.00), (167, 0.10), (177, 0.20), (188, 0.25), (209, 0.35),
        (227, 0.45), (250, 0.50), (254, 0.52), (307, 0.55), (357, 0.58),
        (375, 0.60), (527, 0.70),
    ]

    static func utteranceRate(forWPM wpm: Double) -> Float {
        let w = min(max(wpm, table.first!.wpm), table.last!.wpm)
        for i in 1..<table.count where w <= table[i].wpm {
            let a = table[i - 1], b = table[i]
            let t = (w - a.wpm) / (b.wpm - a.wpm)
            return Float(a.rate + t * (b.rate - a.rate))
        }
        return Float(table.last!.rate)
    }
}
