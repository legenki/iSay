import Foundation

/// A word-level comparison of two texts, for the Before / After columns.
enum TextDiff {
    struct Token: Equatable {
        let text: String     // the word with the whitespace after it
        let changed: Bool    // removed (in Before) or inserted (in After)
    }

    static func compare(_ before: String, _ after: String) -> (before: [Token], after: [Token]) {
        let a = tokens(before), b = tokens(after)
        let diff = b.map(word).difference(from: a.map(word))
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in diff {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        return (a.enumerated().map { Token(text: $1, changed: removed.contains($0)) },
                b.enumerated().map { Token(text: $1, changed: inserted.contains($0)) })
    }

    /// Words with the whitespace that follows each; leading whitespace is its own token.
    static func tokens(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "^\\s+|\\S+\\s*")
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    private static func word(_ token: String) -> String { token.trimmingCharacters(in: .whitespacesAndNewlines) }
}
