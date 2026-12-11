import Foundation

/// The arithmetic behind Fit to Time.
enum FitToTime {
    /// How far off the word count may be, as a share of the target.
    static let tolerance = 0.1
    static let maxRetries = 2

    static func targetWords(seconds: Int, wpm: Double) -> Int {
        max(1, Int((Double(seconds) / 60 * wpm).rounded()))
    }

    /// Shares the target between chunks in proportion to their word counts.
    static func split(target: Int, chunkWords: [Int]) -> [Int] {
        let total = max(1, chunkWords.reduce(0, +))
        return chunkWords.map { max(1, Int((Double(target) * Double($0) / Double(total)).rounded())) }
    }

    static func isClose(_ words: Int, to target: Int) -> Bool {
        abs(Double(words - target)) <= Double(target) * tolerance
    }

    /// The popover's starting value: now, rounded down to 15 seconds, at least 0:15.
    static func defaultTarget(currentSeconds: Int) -> Int { max(15, currentSeconds / 15 * 15) }

    /// Reads "m:ss" or plain seconds.
    static func parse(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1: return Int(parts[0]).flatMap { $0 > 0 ? $0 : nil }
        case 2:
            guard let m = Int(parts[0]), let s = Int(parts[1]), m >= 0, (0..<60).contains(s), parts[1].count == 2 else { return nil }
            let total = m * 60 + s
            return total > 0 ? total : nil
        default: return nil
        }
    }
}
