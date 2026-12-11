import Foundation

struct TextStats: Equatable {
    let characters: Int
    let words: Int

    init(_ text: String) {
        characters = text.count
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        words = count
    }

    /// Estimated reading time in seconds at the given words-per-minute rate.
    func duration(atWPM wpm: Double) -> TimeInterval {
        guard wpm > 0 else { return 0 }
        return Double(words) / wpm * 60
    }

    static func format(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
