import Foundation

/// The on-device model sometimes falls into a loop, saying the same sentence (or pair of sentences)
/// over and over. The writer stops the request as soon as the text it streams ends in such a loop.
enum Repetition {
    /// How many times in a row a block of sentences has to come back to count as a loop.
    static let times = 3

    /// True when the finished sentences of `text` end with one block of 1–3 sentences said `times` times in a row.
    static func isLooping(_ text: String) -> Bool {
        let sentences = finishedSentences(text)
        for size in 1...3 where sentences.count >= size * times {
            let tail = Array(sentences.suffix(size * times))
            let block = Array(tail.prefix(size))
            // Short blocks like "Yes." can repeat on purpose.
            guard block.joined(separator: " ").split(separator: " ").count >= 4 else { continue }
            if (1..<times).allSatisfy({ Array(tail[($0 * size)..<($0 * size + size)]) == block }) { return true }
        }
        return false
    }

    /// Sentences that end in . ! ? or a line break, lowercased, without the unfinished last one.
    private static func finishedSentences(_ text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        for ch in text {
            if ch == "\n" {
                append(&current, to: &sentences)
            } else {
                current.append(ch)
                if ".!?…".contains(ch) { append(&current, to: &sentences) }
            }
        }
        return sentences
    }

    private static func append(_ current: inout String, to sentences: inout [String]) {
        let s = current.trimmingCharacters(in: .whitespaces).lowercased()
        if !s.isEmpty { sentences.append(s) }
        current = ""
    }
}
