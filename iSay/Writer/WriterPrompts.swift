import Foundation

/// What the writer tells the model.
enum WriterPrompts {
    static let common = """
        You edit text that will be read aloud. Reply with the edited text only: no comments, no quotes, no headings. \
        Keep the language of the text. Keep names, numbers and facts. Do not add new claims.
        """

    static let rewrite = common + " " + """
        Rewrite the text so it is easy to follow by ear: sentences of at most 20 words; no parentheses, links, \
        footnotes or list markers (turn lists into sentences); spell out abbreviations that are hard to say. \
        Keep the meaning.
        """

    static let fit = common + " " + """
        Rewrite the text to the requested length. To shorten it, leave out secondary details. \
        To lengthen it, explain what is already said more fully, without new facts.
        """

    static let abbreviations = """
        You prepare text for a speech synthesizer. Reply with the text only. Expand abbreviations and symbols \
        into the words a speaker would say (for example e.g., Dr., etc., &, /). Change nothing else.
        """

    static func text(_ passage: String) -> String { "Text:\n\(passage)" }

    /// `previous` is the word count of the last attempt that missed.
    static func fit(_ passage: String, words: Int, previous: Int?) -> String {
        var p = "Rewrite this text in about \(words) words."
        if let previous {
            p += " A previous attempt had \(previous) words, which is too \(previous > words ? "long" : "short")."
        }
        return p + "\n\n" + text(passage)
    }
}
