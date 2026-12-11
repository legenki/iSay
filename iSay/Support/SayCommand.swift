import Foundation

/// Builds the equivalent Terminal command, so people can reproduce a result with `say`.
enum SayCommand {
    static func make(text: String, voiceName: String?, wpm: Double, outputFile: String? = nil) -> String {
        var parts = ["say"]
        if let voiceName { parts += ["-v", quote(voiceName)] }
        parts += ["-r", String(Int(wpm.rounded()))]
        if let outputFile { parts += ["-o", quote(outputFile)] }
        parts.append(quote(text))
        return parts.joined(separator: " ")
    }

    /// POSIX single-quote escaping: 'it'\''s'
    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
