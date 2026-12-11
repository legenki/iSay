import Foundation
import NaturalLanguage

/// A passage split into pieces small enough for the model's context.
struct ChunkPlan: Equatable {
    struct Chunk: Equatable {
        var text: String
        /// The whitespace that followed this chunk in the original text.
        var separator: String
    }

    var leading = ""
    var chunks: [Chunk] = []

    /// Puts the outputs (one per chunk) back together with the original spacing.
    func join(_ outputs: [String]) -> String {
        leading + zip(outputs, chunks).map { $0 + $1.separator }.joined()
    }
}

enum Chunker {
    /// A rough token count: about four characters per token.
    static func tokens(_ text: String) -> Int { (text.count + 3) / 4 }

    /// Splits by paragraphs (blank lines), and a paragraph longer than the budget by sentences.
    /// Neighbouring pieces are merged while they fit in `budgetTokens`.
    static func split(_ text: String, budgetTokens: Int) -> ChunkPlan {
        var plan = ChunkPlan()
        let body = text.drop(while: \.isWhitespace)
        plan.leading = String(text[..<body.startIndex])
        guard !body.isEmpty else { return plan }

        var pieces: [ChunkPlan.Chunk] = []
        for para in paragraphs(String(body)) {
            if tokens(para.text) > budgetTokens {
                var sentences = self.sentences(para.text)
                sentences[sentences.count - 1].separator += para.separator
                pieces += sentences
            } else {
                pieces.append(para)
            }
        }

        var current: ChunkPlan.Chunk?
        for piece in pieces {
            if var c = current {
                let merged = c.text + c.separator + piece.text
                if tokens(merged) <= budgetTokens {
                    c.text = merged
                    c.separator = piece.separator
                    current = c
                    continue
                }
                plan.chunks.append(c)
            }
            current = piece
        }
        if let c = current { plan.chunks.append(c) }
        return plan
    }

    /// Text that starts with a non-space character, cut at blank lines.
    private static func paragraphs(_ text: String) -> [ChunkPlan.Chunk] {
        cut(text, at: try! NSRegularExpression(pattern: "\\s*\\n[ \\t]*\\n\\s*"))
    }

    private static func sentences(_ text: String) -> [ChunkPlan.Chunk] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var result: [ChunkPlan.Chunk] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let s = text[range]
            let core = s.reversed().drop(while: \.isWhitespace).count
            let end = s.index(s.startIndex, offsetBy: core)
            result.append(.init(text: String(s[..<end]), separator: String(s[end...])))
            return true
        }
        if result.isEmpty { result = [.init(text: text, separator: "")] }
        return result
    }

    private static func cut(_ text: String, at regex: NSRegularExpression) -> [ChunkPlan.Chunk] {
        let ns = text as NSString
        var result: [ChunkPlan.Chunk] = []
        var start = 0
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            result.append(.init(text: ns.substring(with: NSRange(location: start, length: m.range.location - start)),
                                separator: ns.substring(with: m.range)))
            start = m.range.location + m.range.length
        }
        let tail = ns.substring(from: start)
        let core = tail.reversed().drop(while: \.isWhitespace).count
        let end = tail.index(tail.startIndex, offsetBy: core)
        result.append(.init(text: String(tail[..<end]), separator: String(tail[end...])))
        return result
    }
}
