import Foundation

/// Pure parsing of what the camera read on a medicine box (no Vision here,
/// so it can be tested on its own).
enum BoxText {
    struct GS1 {
        var gtin: String?
        var expiry: Date?
        var batch: String?
        var serial: String?
    }

    /// Parses a GS1 DataMatrix payload: (01) GTIN, (17) expiry YYMMDD,
    /// (10) batch, (21) serial. Fields are separated by GS (0x1D) or given
    /// in "(01)…(17)…" human form.
    static func parseGS1(_ raw: String) -> GS1? {
        var s = raw
        for prefix in ["]d2", "]C1", "]Q3", "\u{1D}"] where s.hasPrefix(prefix) {
            s.removeFirst(prefix.count)
        }
        if s.hasPrefix("(") {
            // "(01)0123...(17)270331(10)AB12" -> GS separated
            s = s.replacingOccurrences(of: "(", with: "\u{1D}").replacingOccurrences(of: ")", with: "")
            if s.hasPrefix("\u{1D}") { s.removeFirst() }
        }
        let fixed: [String: Int] = ["00": 18, "01": 14, "02": 14, "11": 6, "13": 6, "15": 6, "16": 6, "17": 6]
        let variable: Set<String> = ["10", "21", "22", "240", "710", "711", "712", "713", "714", "715"]
        var out = GS1()
        var i = s.startIndex
        var found = false
        while i < s.endIndex {
            if s[i] == "\u{1D}" { i = s.index(after: i); continue }
            let rest = s[i...]
            var ai: String?
            for len in [2, 3] where rest.count >= len {
                let cand = String(rest.prefix(len))
                if (len == 2 && fixed[cand] != nil) || variable.contains(cand) { ai = cand; break }
            }
            guard let ai else { break }
            let start = s.index(i, offsetBy: ai.count)
            let value: String
            if let n = fixed[ai] {
                guard s.distance(from: start, to: s.endIndex) >= n else { break }
                let end = s.index(start, offsetBy: n)
                value = String(s[start..<end])
                i = end
            } else {
                let end = s[start...].firstIndex(of: "\u{1D}") ?? s.endIndex
                value = String(s[start..<end])
                i = end
            }
            found = true
            switch ai {
            case "01": out.gtin = value
            case "17": out.expiry = gs1Date(value)
            case "10": out.batch = value
            case "21": out.serial = value
            default: break
            }
        }
        return found && (out.gtin != nil || out.expiry != nil) ? out : nil
    }

    /// YYMMDD; DD = 00 means the end of the month.
    static func gs1Date(_ v: String) -> Date? {
        guard v.count == 6, let yy = Int(v.prefix(2)), let mm = Int(v.dropFirst(2).prefix(2)),
              let dd = Int(v.suffix(2)), (1...12).contains(mm) else { return nil }
        let year = 2000 + yy
        if dd == 0 { return Date.endOfMonth(year: year, month: mm) }
        var c = DateComponents(); c.year = year; c.month = mm; c.day = dd
        return Calendar.current.date(from: c)
    }

    // MARK: Expiry from printed text

    private static let expiryWords = ["exp", "per", "pér", "peremp", "péremp", "use by", "utiliser avant",
                                      "à utiliser", "a utiliser", "val", "صالح", "انتهاء", "ينتهي"]
    private static let makeWords = ["fab", "mfg", "mfd", "manuf", "prod", "تاريخ الصنع", "صنع"]
    private static let monthNames: [String: Int] = [
        "jan": 1, "janv": 1, "feb": 2, "fev": 2, "fév": 2, "févr": 2, "mar": 3, "mars": 3,
        "apr": 4, "avr": 4, "may": 5, "mai": 5, "jun": 6, "juin": 6, "jul": 7, "juil": 7,
        "aug": 8, "aou": 8, "aoû": 8, "août": 8, "sep": 9, "sept": 9, "oct": 10, "nov": 11, "dec": 12, "déc": 12,
    ]

    /// Finds the expiry month on the box. Prefers dates on a line with an
    /// expiry word (EXP, PER…), skips manufacturing dates, else the latest date.
    static func expiry(in lines: [String], now: Date = .now) -> Date? {
        let cal = Calendar.current
        let thisYear = cal.component(.year, from: now)
        var tagged: [Date] = []
        var untagged: [Date] = []
        // "FAB 01/2025 PER 01/2027" -> two segments, each judged on its own word.
        let words = (expiryWords + makeWords).sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let splitter = try? NSRegularExpression(pattern: "(?<![\\p{L}])(\(words))", options: [.caseInsensitive])
        let segments: [String] = lines.flatMap { line -> [String] in
            guard let splitter else { return [line] }
            let ns = line as NSString
            let marked = splitter.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length),
                                                           withTemplate: "\n$1")
            return marked.split(separator: "\n").map(String.init)
        }
        for (idx, line) in segments.enumerated() {
            let low = line.lowercased()
            let isMake = makeWords.contains { low.contains($0) }
            var isExp = expiryWords.contains { low.contains($0) }
            // "EXP" alone on the line before the date
            if !isExp, idx > 0 {
                let prev = segments[idx - 1].lowercased().trimmingCharacters(in: .whitespaces)
                isExp = expiryWords.contains { prev.hasSuffix($0) || prev.hasSuffix($0 + ".") || prev.hasSuffix($0 + ":") }
            }
            for d in dates(in: low) {
                let y = cal.component(.year, from: d)
                guard y >= thisYear - 6, y <= thisYear + 10 else { continue }
                if isExp && !isMake { tagged.append(d) } else if !isMake { untagged.append(d) }
            }
        }
        if let t = tagged.max() { return t }
        return untagged.count >= 1 ? untagged.max() : nil
    }

    /// All month-level dates in a line, returned as the end of that month
    /// (or the exact day when a day is printed).
    static func dates(in line: String) -> [Date] {
        var out: [Date] = []
        func add(_ y: Int, _ m: Int, _ d: Int? = nil) {
            var year = y
            if year < 100 { year += 2000 }
            guard (1...12).contains(m) else { return }
            if let d, (1...31).contains(d) {
                var c = DateComponents(); c.year = year; c.month = m; c.day = d
                if let date = Calendar.current.date(from: c) { out.append(date) }
            } else if let date = Date.endOfMonth(year: year, month: m) {
                out.append(date)
            }
        }
        let sep = "[/.\\-\\s]"
        // DD/MM/YYYY
        for m in matches("(?<!\\d)(\\d{1,2})\(sep)(\\d{1,2})\(sep)(20\\d{2})(?!\\d)", line) {
            add(m[2], m[1], m[0])
        }
        // YYYY-MM(-DD)
        for m in matches("(?<!\\d)(20\\d{2})\(sep)(\\d{1,2})(?:\(sep)(\\d{1,2}))?(?!\\d)", line) {
            add(m[0], m[1], m.count > 2 ? m[2] : nil)
        }
        // MM/YYYY (not part of DD/MM/YYYY)
        for m in matches("(?<![\\d/.\\-])(\\d{1,2})\(sep)(20\\d{2})(?!\\d)", line) {
            add(m[1], m[0])
        }
        // MM/YY
        for m in matches("(?<![\\d/.\\-])(\\d{2})[/.\\-](\\d{2})(?![\\d/.\\-])", line) where m[0] <= 12 {
            add(m[1], m[0])
        }
        // "MAR 2027", "mars 27"
        for (name, month) in monthNames {
            for m in matches("(?<![a-zé])\(name)\\.?\\s?(20\\d{2}|\\d{2})(?!\\d)", line) {
                add(m[0], month)
            }
        }
        return out
    }

    private static func matches(_ pattern: String, _ s: String) -> [[Int]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { r in
            (1..<r.numberOfRanges).compactMap { i in
                let rg = r.range(at: i)
                return rg.location == NSNotFound ? nil : Int(ns.substring(with: rg))
            }
        }
    }

    // MARK: Name

    private static let skipWords = ["exp", "lot", "fab", "per", "mfg", "batch", "ppv", "prix", "dh", "mad",
                                    "boîte", "boite", "voie orale", "oral", "comprimés", "comprimes", "tablets",
                                    "gélules", "gelules", "capsules", "sirop", "syrup", "laboratoire", "laboratoires",
                                    "médicament", "medicament", "lire la notice", "notice", "adultes", "enfants",
                                    "flacon", "tube", "sachets", "www", "@", "®", "sanofi", "pfizer", "bayer", "novartis", "maroc"]

    /// Line candidates for the medicine name: the biggest text on the box
    /// first, without dates, prices and common packaging words.
    static func nameCandidates(_ lines: [(text: String, height: Double)]) -> [String] {
        var seen = Set<String>()
        return lines
            .filter { line in
                let t = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let low = t.lowercased()
                let letters = t.filter(\.isLetter).count
                let digits = t.filter(\.isNumber).count
                return letters >= 3 && digits <= letters && t.count <= 40
                    && !skipWords.contains { low.contains($0) } && dates(in: low).isEmpty
            }
            .sorted { $0.height > $1.height }
            .map { tidy($0.text) }
            .filter { seen.insert($0.lowercased()).inserted }
            .prefix(4)
            .map { $0 }
    }

    /// "DOLIPRANE 1000 mg" -> "Doliprane 1000 mg"
    static func tidy(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let units: Set<String> = ["mg", "ml", "g", "µg", "mcg", "ui", "%"]
        let letters = t.split(separator: " ").filter { !units.contains($0.lowercased()) }
            .joined().filter(\.isLetter)
        guard !letters.isEmpty, letters == letters.uppercased() else { return t }
        return t.split(separator: " ").map { w in
            let lw = w.lowercased()
            if units.contains(lw) { return lw }
            return lw.prefix(1).uppercased() + lw.dropFirst()
        }.joined(separator: " ")
    }
}
