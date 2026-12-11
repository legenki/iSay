import Foundation

/// Writes numbers, dates, times, money and units as words in the voice's language (en, es or it),
/// so the voice reads them the way a person would. Rules only: no model.
enum SpokenFormatter {
    static func spellOut(_ text: String, language: String) -> String {
        let lang = Language(code: String(language.prefix(2)))
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        // Parts that must stay as written: links, e-mail, versions, product names, codes.
        var protected: [NSRange] = []
        for p in protectedPatterns {
            for m in p.matches(in: text, range: all) where !protected.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) {
                protected.append(m.range)
            }
        }
        protected.sort { $0.location < $1.location }

        var out = ""
        var cursor = 0
        for r in protected {
            out += lang.apply(ns.substring(with: NSRange(location: cursor, length: r.location - cursor)))
            out += ns.substring(with: r)
            cursor = r.location + r.length
        }
        out += lang.apply(ns.substring(from: cursor))
        return out
    }

    private static let protectedPatterns: [NSRegularExpression] = [
        "\\b(?:https?://|www\\.)\\S+",                 // links
        "[\\w.+-]+@[\\w-]+(?:\\.[\\w-]+)+",            // e-mail
        "\\b\\d+(?:\\.\\d+){2,}\\b",                   // versions: 2.1.3
        "\\b[a-z]+[A-Z][A-Za-z]*\\s+\\d+(?:\\.\\d+)*", // iOS 26, macOS 15.1, iPhone 17
        "\\b[A-Za-z]+\\d[\\w-]*",                      // A4, mp3, H2O
    ].map { try! NSRegularExpression(pattern: $0) }

    /// A noun with its forms; `feminine` picks "una" over "un" in Spanish and Italian.
    struct Noun {
        let one: String, many: String, feminine: Bool
        init(_ one: String, _ many: String, feminine: Bool = false) {
            self.one = one; self.many = many; self.feminine = feminine
        }
    }

    struct Language {
        let code: String
        let locale: Locale
        let number: String          // regex for a number written in this language
        let group: String, decimal: String
        let percent: String
        let dollar: Noun, euro: Noun, cent: Noun, dollarCent: Noun
        let moneyJoin: String
        let units: [(String, Noun)] // longest symbols first

        init(code: String) {
            switch code {
            case "es":
                self.code = "es"; locale = Locale(identifier: "es_ES")
                number = "\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d+(?:,\\d+)?"; group = "."; decimal = ","
                percent = "por ciento"
                dollar = Noun("dólar", "dólares"); euro = Noun("euro", "euros")
                cent = Noun("céntimo", "céntimos"); dollarCent = Noun("centavo", "centavos"); moneyJoin = " con "
                units = [("km/h", Noun("kilómetro por hora", "kilómetros por hora")), ("mph", Noun("milla por hora", "millas por hora", feminine: true)),
                         ("km", Noun("kilómetro", "kilómetros")), ("cm", Noun("centímetro", "centímetros")), ("mm", Noun("milímetro", "milímetros")),
                         ("kg", Noun("kilogramo", "kilogramos")), ("ml", Noun("mililitro", "mililitros")),
                         ("°C", Noun("grado Celsius", "grados Celsius")), ("°F", Noun("grado Fahrenheit", "grados Fahrenheit")), ("°", Noun("grado", "grados")),
                         ("m", Noun("metro", "metros")), ("g", Noun("gramo", "gramos")), ("l", Noun("litro", "litros")), ("L", Noun("litro", "litros"))]
            case "it":
                self.code = "it"; locale = Locale(identifier: "it_IT")
                number = "\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d+(?:,\\d+)?"; group = "."; decimal = ","
                percent = "per cento"
                dollar = Noun("dollaro", "dollari"); euro = Noun("euro", "euro")
                cent = Noun("centesimo", "centesimi"); dollarCent = cent; moneyJoin = " e "
                units = [("km/h", Noun("chilometro all'ora", "chilometri all'ora")), ("mph", Noun("miglio all'ora", "miglia all'ora")),
                         ("km", Noun("chilometro", "chilometri")), ("cm", Noun("centimetro", "centimetri")), ("mm", Noun("millimetro", "millimetri")),
                         ("kg", Noun("chilogrammo", "chilogrammi")), ("ml", Noun("millilitro", "millilitri")),
                         ("°C", Noun("grado Celsius", "gradi Celsius")), ("°F", Noun("grado Fahrenheit", "gradi Fahrenheit")), ("°", Noun("grado", "gradi")),
                         ("m", Noun("metro", "metri")), ("g", Noun("grammo", "grammi")), ("l", Noun("litro", "litri")), ("L", Noun("litro", "litri"))]
            default:
                self.code = "en"; locale = Locale(identifier: "en_US")
                number = "\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?"; group = ","; decimal = "."
                percent = "percent"
                dollar = Noun("dollar", "dollars"); euro = Noun("euro", "euros")
                cent = Noun("cent", "cents"); dollarCent = cent; moneyJoin = " and "
                units = [("km/h", Noun("kilometer per hour", "kilometers per hour")), ("mph", Noun("mile per hour", "miles per hour")),
                         ("km", Noun("kilometer", "kilometers")), ("cm", Noun("centimeter", "centimeters")), ("mm", Noun("millimeter", "millimeters")),
                         ("kg", Noun("kilogram", "kilograms")), ("ml", Noun("milliliter", "milliliters")),
                         ("°C", Noun("degree Celsius", "degrees Celsius")), ("°F", Noun("degree Fahrenheit", "degrees Fahrenheit")), ("°", Noun("degree", "degrees")),
                         ("m", Noun("meter", "meters")), ("g", Noun("gram", "grams")), ("l", Noun("liter", "liters")), ("L", Noun("liter", "liters"))]
            }
        }

        // MARK: Rules, applied in order to text outside the protected parts.

        func apply(_ text: String) -> String {
            guard text.contains(where: \.isNumber) else { return text }
            let n = "(?<![\\w.,])(\(number))"
            let unitAlternatives = units.map { NSRegularExpression.escapedPattern(for: $0.0) }.joined(separator: "|")
            let ordinal = code == "en" ? "(?<![\\w.,])(\\d+)(st|nd|rd|th)\\b" : "(?<![\\w.,])(\\d+)\\.?([ºª])"
            let rules: [(String, ([String?]) -> String?)] = [
                ("\\b(\\d{4})-(\\d{1,2})-(\\d{1,2})\\b", { g in date(year: g[1], month: g[2], day: g[3]) }),
                ("\\b(\\d{1,2})/(\\d{1,2})/(\\d{4})\\b", { g in
                    code == "en" ? date(year: g[3], month: g[1], day: g[2]) : date(year: g[3], month: g[2], day: g[1]) }),
                ("\\b([01]?\\d|2[0-3]):([0-5]\\d)\\b", { g in time(hour: Int(g[1]!)!, minute: Int(g[2]!)!) }),
                ("([$€])[ \u{00A0}]?" + n, { g in money(g[2]!, currency: g[1]!) }),
                (n + "[ \u{00A0}]?([$€])", { g in money(g[1]!, currency: g[2]!) }),
                (n + "[ \u{00A0}]?%", { g in value(g[1]!).map { "\(spell($0)) \(percent)" } }),
                (n + "[ \u{00A0}]?(\(unitAlternatives))(?![\\w/])", { g in
                    guard let v = value(g[1]!), let noun = units.first(where: { $0.0 == g[2]! })?.1 else { return nil }
                    return count(v, noun) }),
                (ordinal, { g in Int(g[1]!).map { self.ordinal($0, feminine: g[2] == "ª") } }),
                (n + "(?!\\w|[.,]\\d)", { g in value(g[1]!).map(spell) }),
            ]
            var result = text
            for (pattern, make) in rules {
                result = replace(result, pattern: pattern, with: make)
            }
            return result
        }

        private func replace(_ text: String, pattern: String, with make: ([String?]) -> String?) -> String {
            let regex = try! NSRegularExpression(pattern: pattern)
            let ns = NSMutableString(string: text)
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
                let groups = (0..<m.numberOfRanges).map { i -> String? in
                    let r = m.range(at: i)
                    return r.location == NSNotFound ? nil : (text as NSString).substring(with: r)
                }
                if let words = make(groups) { ns.replaceCharacters(in: m.range, with: words) }
            }
            return ns as String
        }

        // MARK: Pieces

        /// "1.000,5" (es/it) or "1,000.5" (en) as a number.
        private func value(_ written: String) -> Double? {
            Double(written.replacingOccurrences(of: group, with: "").replacingOccurrences(of: decimal, with: "."))
        }

        func spell(_ v: Double) -> String {
            let f = NumberFormatter()
            f.locale = locale
            f.numberStyle = .spellOut
            let number: NSNumber = v == v.rounded() && abs(v) < 1e15 ? NSNumber(value: Int(v)) : NSNumber(value: v)
            return (f.string(from: number) ?? "\(v)").replacingOccurrences(of: "\u{00AD}", with: "") // Italian has soft hyphens
        }

        /// "one kilometer", "una milla", "veintiún euros", "tres coma cinco kilómetros".
        private func count(_ v: Double, _ noun: Noun) -> String {
            if v == 1 { return code == "en" ? "one \(noun.one)" : "\(noun.feminine ? "una" : "un") \(noun.one)" }
            return "\(agree(spell(v), feminine: noun.feminine)) \(noun.many)"
        }

        /// Spanish "veintiuno euros" → "veintiún euros", "treinta y uno millas" → "treinta y una millas".
        private func agree(_ words: String, feminine: Bool) -> String {
            guard code == "es", words.hasSuffix("uno") else { return words }
            if feminine { return String(words.dropLast()) + "a" }
            return words.hasSuffix("veintiuno") ? String(words.dropLast(3)) + "ún" : String(words.dropLast())
        }

        private func money(_ written: String, currency: String) -> String? {
            guard let v = value(written) else { return nil }
            let main = currency == "$" ? dollar : euro
            let parts = written.components(separatedBy: decimal)
            guard parts.count == 2, parts[1].count <= 2 else { return count(v, main) }
            let whole = Double(Int(v))
            let cents = Int(parts[1].padding(toLength: 2, withPad: "0", startingAt: 0))!
            let centNoun = currency == "$" ? dollarCent : cent
            if cents == 0 { return count(whole, main) }
            if whole == 0 { return count(Double(cents), centNoun) }
            return count(whole, main) + moneyJoin + count(Double(cents), centNoun)
        }

        private func time(hour: Int, minute: Int) -> String {
            let h = agree(spell(Double(hour)), feminine: true)  // Spanish hours are feminine: "la una", "las veintiuna"
            switch code {
            case "es": return minute == 0 ? "\(h) en punto" : "\(h) y \(spell(Double(minute)))"
            case "it": return minute == 0 ? "\(hour == 1 ? "una" : h) in punto" : "\(hour == 1 ? "una" : h) e \(spell(Double(minute)))"
            default:
                if minute == 0 { return "\(h) o'clock" }
                return minute < 10 ? "\(h) oh \(spell(Double(minute)))" : "\(h) \(spell(Double(minute)))"
            }
        }

        private func date(year: String?, month: String?, day: String?) -> String? {
            guard let y = year.flatMap(Int.init), let m = month.flatMap(Int.init), let d = day.flatMap(Int.init),
                  (1...12).contains(m), (1...31).contains(d) else { return nil }
            let f = DateFormatter()
            f.locale = locale
            let name = f.monthSymbols[m - 1]
            switch code {
            case "es": return "\(d == 1 ? "primero" : spell(Double(d))) de \(name) de \(spell(Double(y)))"
            case "it": return "\(d == 1 ? "primo" : spell(Double(d))) \(name) \(spell(Double(y)))"
            default: return "\(name) \(ordinal(d, feminine: false)), \(spell(Double(y)))"
            }
        }

        func ordinal(_ n: Int, feminine: Bool) -> String {
            switch code {
            case "es":
                guard (1..<100).contains(n) else { return spell(Double(n)) }
                let units = ["primero", "segundo", "tercero", "cuarto", "quinto", "sexto", "séptimo", "octavo", "noveno"]
                let tens = ["décimo", "vigésimo", "trigésimo", "cuadragésimo", "quincuagésimo", "sexagésimo", "septuagésimo", "octogésimo", "nonagésimo"]
                let words = [n / 10 > 0 ? tens[n / 10 - 1] : nil, n % 10 > 0 ? units[n % 10 - 1] : nil].compactMap { $0 }
                return words.map { feminine && $0.hasSuffix("o") ? String($0.dropLast()) + "a" : $0 }.joined(separator: " ")
            case "it":
                let first = ["primo", "secondo", "terzo", "quarto", "quinto", "sesto", "settimo", "ottavo", "nono", "decimo"]
                var word: String
                if (1...10).contains(n) {
                    word = first[n - 1]
                } else {
                    let c = spell(Double(n))
                    if c.hasSuffix("tré") { word = String(c.dropLast()) + "eesimo" }
                    else if c.hasSuffix("sei") { word = c + "esimo" }
                    else { word = String(c.dropLast()) + "esimo" }
                }
                return feminine ? String(word.dropLast()) + "a" : word
            default:
                let c = spell(Double(n))
                let cut = c.lastIndex(where: { $0 == " " || $0 == "-" }).map { c.index(after: $0) } ?? c.startIndex
                let last = String(c[cut...])
                let special = ["one": "first", "two": "second", "three": "third", "five": "fifth",
                               "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
                let ord = special[last] ?? (last.hasSuffix("y") ? String(last.dropLast()) + "ieth" : last + "th")
                return String(c[..<cut]) + ord
            }
        }
    }
}
