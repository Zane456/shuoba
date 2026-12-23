import Foundation

/// Layer 2: Inverse Text Normalization — convert spoken forms to written forms.
///
/// Handles: Chinese numbers → Arabic, dates, percentages, currency, time,
/// phone numbers, and simple math expressions.
enum ITNProcessor {

    // MARK: - Public API

    /// Apply all ITN transformations.
    static func process(_ text: String) -> String {
        var result = text

        // 0. Revert ASR artifacts: "1个" → "一个" (runs first so downstream converters re-convert where needed)
        result = revertASRArtifacts(result)

        // Order matters: specific patterns before generic number conversion
        // 1. Math expressions (before number conversion to preserve operator context)
        result = convertMathExpressions(result)
        // 2. Percentages ("百分之十五" → "15%")
        result = convertPercentages(result)
        // 3. Dates ("三月二十九号" → "3月29日")
        result = convertDates(result)
        // 4. Time ("下午三点半" → "下午3:30")
        result = convertTime(result)
        // 5. Decimals ("三点五" → "3.5")
        result = convertDecimals(result)
        // 6. Currency ("两百块钱" → "200元")
        result = convertCurrency(result)
        // 7. Phone numbers / digit sequences ("零二一" → "021")
        result = convertPhoneNumbers(result)
        // 8. Generic standalone numbers ("一千二百三十四" → "1234")
        result = convertStandaloneNumbers(result)

        return result
    }

    // MARK: - ASR Artifact Revert

    /// Revert ASR-originated "1" back to "一" when followed by a CJK character.
    /// ASR engines often output "1个" instead of "一个" — these are indefinite articles,
    /// not numbers. Runs before other ITN converters so they can re-convert where appropriate
    /// (e.g. "一元" → "1元" by currency converter).
    private static func revertASRArtifacts(_ text: String) -> String {
        var chars = Array(text)
        guard chars.count >= 2 else { return text }
        for i in 0..<(chars.count - 1) {
            guard chars[i] == "1" else { continue }
            // Check next char is CJK (U+4E00–U+9FFF)
            let next = chars[i + 1]
            guard let scalar = next.unicodeScalars.first else { continue }
            let v = scalar.value
            guard (0x4E00...0x9FFF).contains(v) else { continue }
            // Don't revert inside a larger number, or a designator (L1的电流, M1芯片)
            if i > 0 {
                let prev = chars[i - 1]
                if prev.isNumber || prev == "." || (prev.isASCII && prev.isLetter) { continue }
            }
            chars[i] = "一"
        }
        return String(chars)
    }

    // MARK: - Chinese Number Parsing

    /// Map single Chinese digit characters to their numeric values.
    private static let digitMap: [Character: Int] = [
        "零": 0, "〇": 0, "一": 1, "幺": 1, "二": 2, "两": 2,
        "三": 3, "四": 4, "五": 5, "六": 6, "七": 7,
        "八": 8, "九": 9,
    ]

    /// Characters that form Chinese numbers (digits + units).
    private static let numberChars: Set<Character> = {
        var chars = Set(digitMap.keys)
        chars.formUnion(["十", "百", "千", "万", "亿"])
        return chars
    }()

    /// Parse a Chinese number string to an integer.
    /// Returns nil if the string cannot be parsed.
    ///
    /// Handles patterns like:
    /// - "十五" → 15
    /// - "二十" → 20
    /// - "一百二十三" → 123
    /// - "一千二百三十四" → 1234
    /// - "三百万" → 3_000_000
    /// - "一亿两千万" → 120_000_000
    static func parseChineseNumber(_ text: String) -> Int? {
        guard !text.isEmpty else { return nil }

        let chars = Array(text)

        // Single digit
        if chars.count == 1, let d = digitMap[chars[0]] {
            return d
        }

        // Split by 亿, parse each part
        let yiParts = text.components(separatedBy: "亿")
        if yiParts.count == 2 {
            let high = parseBelowYi(yiParts[0])
            let low = yiParts[1].isEmpty ? 0 : parseBelowYi(yiParts[1])
            guard let h = high, let l = low else { return nil }
            // "三亿五" → 五 takes the 千万 place
            if yiParts[1].count == 1 { return h * 100_000_000 + l * 10_000_000 }
            return h * 100_000_000 + l
        }

        return parseBelowYi(text)
    }

    /// Parse number below 亿 (handles 万 as the highest unit).
    private static func parseBelowYi(_ text: String) -> Int? {
        guard !text.isEmpty else { return nil }

        let wanParts = text.components(separatedBy: "万")
        if wanParts.count == 2 {
            let high = parseBelowWan(wanParts[0])
            let low = wanParts[1].isEmpty ? 0 : parseBelowWan(wanParts[1])
            guard let h = high, let l = low else { return nil }
            // "一万五" → 五 takes the 千 place (15000, not 10005)
            if wanParts[1].count == 1 { return h * 10_000 + l * 1000 }
            return h * 10_000 + l
        }

        return parseBelowWan(text)
    }

    /// Parse number below 万 (千/百/十/个).
    private static func parseBelowWan(_ text: String) -> Int? {
        guard !text.isEmpty else { return nil }

        var total = 0
        var current = 0
        var hasUnit = false
        var lastUnitValue = 0          // value of the most recent 千/百/十 unit
        var zeroSinceLastUnit = false  // an explicit 零 appeared after that unit
        let chars = Array(text)

        for (i, ch) in chars.enumerated() {
            if let d = digitMap[ch] {
                // Two digits in a row before a unit is an approximation
                // ("三四十" = 30~40), not a number.
                if current != 0 { return nil }
                current = d
                if d == 0 { zeroSinceLastUnit = true } // explicit 零 placeholder
            } else {
                let unit: Int
                switch ch {
                case "十": unit = 10
                case "百": unit = 100
                case "千": unit = 1000
                default: return nil // unexpected character
                }
                // Units must descend: "五十千" is not a number (it's 五十 + 千瓦).
                if hasUnit && unit >= lastUnitValue { return nil }
                if current == 0 {
                    // Only 十 may omit its digit: "十五", "一百零十五" no; "千万" no.
                    guard unit == 10, i == 0 else { return nil }
                    current = 1
                }
                total += current * unit
                current = 0
                hasUnit = true
                lastUnitValue = unit
                zeroSinceLastUnit = false
            }
        }

        // Colloquial trailing digit drops the unit one level below the last
        // spoken unit: "七百二" → 二 takes the 十 place → 720 (not 702);
        // "一千二" → 二 takes the 百 place → 1200. An explicit 零 pins the
        // digit to the 个 place ("七百零二" → 702). Only 百/千 are ambiguous;
        // after 十 (or no unit) the trailing digit is already the 个 place.
        if current != 0 && lastUnitValue >= 100 && !zeroSinceLastUnit {
            total += current * (lastUnitValue / 10)
        } else {
            total += current
        }

        // Must have at least one unit for multi-char strings, or be a single digit
        if chars.count > 1 && !hasUnit && current == total {
            // This is just consecutive digits with no units — not a standard Chinese number
            return nil
        }

        return total
    }

    /// Format a parsed number as a string.
    private static func formatNumber(_ n: Int) -> String {
        String(n)
    }

    // MARK: - "点" that is not a number

    /// "这两点", "第一点", "有一点", "快一点": 点 means "point" or "a bit" there, not
    /// an o'clock or a decimal point. A 点 right before means a dotted chain (IP).
    private static func isWordDian(_ text: NSString, numberAt location: Int, number: String) -> Bool {
        guard location > 0 else { return false }
        let before = text.substring(with: NSRange(location: location - 1, length: 1))
        if "第这那哪点".contains(before) { return true }
        return (number == "一" || number == "两") && "差有多少快好大小慢早晚高低".contains(before)
    }

    /// The character after `range`, or "" at the end.
    private static func character(after range: NSRange, in text: NSString) -> String {
        let end = range.location + range.length
        return end < text.length ? text.substring(with: NSRange(location: end, length: 1)) : ""
    }

    private static func isOne(of set: String, _ s: String) -> Bool {
        !s.isEmpty && set.contains(s)
    }

    // MARK: - Percentages

    /// "百分之十五" → "15%", "百分之三十点五" → "30.5%"
    private static func convertPercentages(_ text: String) -> String {
        // Match 百分之 followed by Chinese number (with optional decimal)
        let pattern = "百分之([零一二两三四五六七八九十百千]+)(?:点([零一二两三四五六七八九]+))?"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let nsText = text as NSString

        var result = text
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

        // Process in reverse to preserve indices
        for match in matches.reversed() {
            let intPart = nsText.substring(with: match.range(at: 1))
            guard let intValue = intPart == "百" ? 100 : parseChineseNumber(intPart) else { continue }

            var replacement = "\(intValue)"

            if match.range(at: 2).location != NSNotFound {
                let decPart = nsText.substring(with: match.range(at: 2))
                let decimals = decPart.compactMap { digitMap[$0] }.map(String.init).joined()
                replacement += ".\(decimals)"
            }

            replacement += "%"
            result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
        }

        return result
    }

    // MARK: - Dates

    /// "三月二十九号" → "3月29日", "二零二六年" → "2026年"
    private static func convertDates(_ text: String) -> String {
        var result = text

        // Year: "二零二六年" → "2026年" (digit-by-digit)
        let yearPattern = "([零〇一二三四五六七八九]{4})年"
        if let regex = try? NSRegularExpression(pattern: yearPattern) {
            let nsText = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let yearStr = nsText.substring(with: match.range(at: 1))
                let digits = yearStr.compactMap { digitMap[$0] }
                if digits.count == 4 {
                    let year = digits.map(String.init).joined()
                    result = (result as NSString).replacingCharacters(
                        in: match.range,
                        with: "\(year)年"
                    )
                }
            }
        }

        // Month + Day: "三月二十九号/日" → "3月29日"
        let mdPattern = "([一二三四五六七八九十]+)月([一二三四五六七八九十]+)[号日]"
        if let regex = try? NSRegularExpression(pattern: mdPattern) {
            let nsText = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let monthStr = nsText.substring(with: match.range(at: 1))
                let dayStr = nsText.substring(with: match.range(at: 2))
                guard let month = parseChineseNumber(monthStr),
                      let day = parseChineseNumber(dayStr),
                      (1...12).contains(month), (1...31).contains(day) else { continue }
                result = (result as NSString).replacingCharacters(
                    in: match.range,
                    with: "\(month)月\(day)日"
                )
            }
        }

        // Standalone month: "三月" → "3月" (only if not already converted)
        let monthOnlyPattern = "(?<![0-9])([一二三四五六七八九十]+)月(?![0-9])"
        if let regex = try? NSRegularExpression(pattern: monthOnlyPattern) {
            let nsText = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let monthStr = nsText.substring(with: match.range(at: 1))
                guard let month = parseChineseNumber(monthStr), (1...12).contains(month) else { continue }
                result = (result as NSString).replacingCharacters(
                    in: match.range,
                    with: "\(month)月"
                )
            }
        }

        return result
    }

    // MARK: - Time

    /// "下午三点半" → "下午3:30", "十一点四十五分" → "11:45"
    /// "三点五" → skipped (decimal, handled by convertDecimals)
    /// "三点过五分" → "3:05"
    private static func convertTime(_ text: String) -> String {
        // Group 1: time prefix (上午/下午 etc., may be empty)
        // Group 2: hour digits
        // Group 3: 过 (optional, marks clear time intent)
        // Group 4: minute digits (optional)
        // Group 5: 分 (optional)
        // Group 6: 半
        // Group 7: 整
        let timePattern = "((?:上午|下午|早上|晚上|中午|凌晨)?)([一二三四五六七八九十两]+)点" +
                          "(?:(过)?([零一二三四五六七八九十两]+)(分)?|(半)|(整)(?=$|[^\\u4e00-\\u9fff]|[了开到的见吧呢啊左出就去来]))?"
        guard let regex = try? NSRegularExpression(pattern: timePattern) else { return text }
        let nsText = text as NSString
        var result = text

        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        for match in matches.reversed() {
            let hourStr = nsText.substring(with: match.range(at: 2))
            guard let hour = parseChineseNumber(hourStr), (1...24).contains(hour) else { continue }

            let hasPrefix = match.range(at: 1).length > 0
            let prefix = hasPrefix ? nsText.substring(with: match.range(at: 1)) : ""

            // Skip bare "X点" without time context — "一点" likely means "a little", not "1 o'clock"
            let hasMinuteInfo = match.range(at: 6).location != NSNotFound ||
                                match.range(at: 7).location != NSNotFound ||
                                match.range(at: 4).location != NSNotFound
            if !hasMinuteInfo && !hasPrefix {
                continue
            }

            let next = character(after: match.range, in: nsText)
            if isWordDian(nsText, numberAt: match.range(at: 2).location, number: hourStr) { continue }
            // "三点半径", "两点半天"; "早上一点都不想起"
            if match.range(at: 6).location != NSNotFound, isOne(of: "信径球天导价数路途", next) { continue }
            if !hasMinuteInfo, hourStr == "一", isOne(of: "也都儿", next) { continue }

            var minute = 0

            if match.range(at: 6).location != NSNotFound {
                // "半"
                minute = 30
            } else if match.range(at: 7).location != NSNotFound {
                // "整"
                minute = 0
            } else if match.range(at: 4).location != NSNotFound {
                let minStr = nsText.substring(with: match.range(at: 4))
                // "零五分": the 零 is a placeholder, not part of the number
                let digits = minStr.count > 1 && "零〇".contains(minStr.prefix(1)) ? String(minStr.dropFirst()) : minStr
                guard let m = parseChineseNumber(digits), (0...59).contains(m) else { continue }
                minute = m

                let hasFen = match.range(at: 5).location != NSNotFound
                let hasGuo = match.range(at: 3).location != NSNotFound
                let startsWithZero = minStr.hasPrefix("零") || minStr.hasPrefix("〇")

                // "版本二点零", "评分四点零" are decimals
                if m == 0 && !hasFen { continue }
                // "十分重要"
                if m == 10 && hasFen && !hasPrefix && next.range(of: "\\p{Han}", options: .regularExpression) != nil
                    && !"开到的出见左了钟集结".contains(next) { continue }
                // "一刻", "一线", "三点五公里", "点一定", "三点五分钟"
                if m <= 9 && !hasFen && !hasGuo && isOne(of: "公米个倍万亿元块度吨斤刻线", next) { continue }
                if minStr.hasSuffix("一") && !hasFen && isOne(of: "定下些起样直般旦共滴", next) { continue }
                if hasFen && !hasPrefix && next == "钟" { continue }
                if next == "点" { continue }

                // "三点五" (single-digit minute, no 分, no 过, no leading 零, no time prefix)
                // → ambiguous, skip and let decimal converter handle it as 3.5
                if m >= 1 && m <= 9 && !hasFen && !hasGuo && !startsWithZero && !hasPrefix {
                    continue
                }
            }

            let timeStr = minute == 0
                ? "\(prefix)\(hour)点"
                : "\(prefix)\(hour):\(String(format: "%02d", minute))"

            result = (result as NSString).replacingCharacters(in: match.range, with: timeStr)
        }

        return result
    }

    // MARK: - Decimals

    /// "三点五" → "3.5", "一百二十三点四五" → "123.45"
    private static func convertDecimals(_ text: String) -> String {
        let pattern = "([零一二两三四五六七八九十百千万亿]+)点([零一二三四五六七八九]+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let nsText = text as NSString
        var result = text

        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        for match in matches.reversed() {
            let intPart = nsText.substring(with: match.range(at: 1))
            let decPart = nsText.substring(with: match.range(at: 2))

            guard let intValue = parseChineseNumber(intPart) else { continue }
            let next = character(after: match.range, in: nsText)
            if isWordDian(nsText, numberAt: match.range.location, number: intPart) { continue }
            if next == "点" || isOne(of: "刻线", next) { continue }
            if decPart.hasSuffix("一") && isOne(of: "定下些起样直般旦共滴", next) { continue }
            let decimals = decPart.compactMap { digitMap[$0] }.map(String.init).joined()
            guard !decimals.isEmpty else { continue }

            result = (result as NSString).replacingCharacters(
                in: match.range, with: "\(intValue).\(decimals)"
            )
        }

        return result
    }

    // MARK: - Currency

    /// "两百块钱" → "200元", "一千五百万元" → "1500万元", "三块五" → "3.5元"
    private static func convertCurrency(_ text: String) -> String {
        var result = text

        // Pattern: Chinese number + 块钱/块/元
        // 裸"元"加负向前瞻：后面跟数字 / 组运表方函 / 件素 时不当货币——
        // 这些是数学 / 编程 / 固定词，不是钱。挡住：
        //   一元二次方程 二元一次方程（元+数字）、三元组 三元运算符 三元表达式
        //   一元方程 一元函数、元件 元素。真货币的"元"后面只跟标点/的/了/整/结尾，
        //   绝不跟这些字，所以排除它们对货币转换零损失。
        let currencyPattern = "(?<![统唯单几数])([零一二两三四五六七八九十百千万亿]+)(?:块钱|块([一二三四五六七八九])(?:[毛角](?!形|度|落|色))?钱?(?=$|[^\\u4e00-\\u9fff]|[的了吧吗呢左上])|元(?![零一二两三四五六七八九十组运表件素方函锂正材前电聚数论凶复次老旦首宝]))"
        if let regex = try? NSRegularExpression(pattern: currencyPattern) {
            let nsText = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let numStr = nsText.substring(with: match.range(at: 1))
                guard let value = parseChineseNumber(numStr) else { continue }

                var replacement = "\(value)"
                // Handle "三块五" → "3.5元"
                if match.range(at: 2).location != NSNotFound {
                    let decimal = nsText.substring(with: match.range(at: 2))
                    if let d = digitMap[Character(decimal)] {
                        replacement += ".\(d)"
                    }
                }
                replacement += "元"
                result = (result as NSString).replacingCharacters(in: match.range, with: replacement)
            }
        }

        return result
    }

    // MARK: - Phone Numbers / Digit Sequences

    /// "零二一" → "021", "一三八零零零零五六七八" → "13800005678"
    /// Also handles mixed sequences: "070幺54325幺七" → "07015432517"
    private static func convertPhoneNumbers(_ text: String) -> String {
        // Step 1: Pure Chinese digit sequences (3+ chars)
        let digitChars = "零〇一幺二三四五六七八九"
        let purePattern = "([\(digitChars)]{3,}+)(?![十百千])"
        if let regex = try? NSRegularExpression(pattern: purePattern) {
            var nsText = text as NSString
            var result = text
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let seq = nsText.substring(with: match.range)
                let digits = seq.compactMap { digitMap[$0] }.map(String.init).joined()
                if !digits.isEmpty {
                    result = (result as NSString).replacingCharacters(in: match.range, with: digits)
                }
            }
            // Step 2: Mixed sequences — Arabic digits interleaved with Chinese digits
            // Pattern: a sequence that contains both [0-9] and Chinese digit chars, total 3+ chars
            // e.g. "070幺54325幺七"
            let mixedPattern = "([0-9零〇一幺二三四五六七八九]{3,}+)(?![十百千])"
            nsText = result as NSString
            if let mixedRegex = try? NSRegularExpression(pattern: mixedPattern) {
                let mixedMatches = mixedRegex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
                for match in mixedMatches.reversed() {
                    let seq = nsText.substring(with: match.range)
                    // Only process if it contains at least one Chinese digit
                    let hasChinese = seq.contains(where: { digitMap[$0] != nil })
                    guard hasChinese else { continue }
                    // Convert each char: Arabic stays, Chinese → Arabic
                    let converted = seq.map { ch -> String in
                        if let d = digitMap[ch] { return "\(d)" }
                        return String(ch) // already Arabic digit
                    }.joined()
                    result = (result as NSString).replacingCharacters(in: match.range, with: converted)
                }
            }
            return result
        }

        return text
    }

    // MARK: - Standalone Numbers

    /// Convert remaining Chinese number expressions (3+ chars with units) to Arabic.
    /// Avoids converting single digits or short patterns that might be idiomatic.
    /// Skips ordinals: "第十一" stays as-is (preceded by 第).
    private static func convertStandaloneNumbers(_ text: String) -> String {
        // Match Chinese number sequences that contain at least one unit (十百千万亿)
        let pattern = "([零一二两三四五六七八九十百千万亿]{2,})"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let nsText = text as NSString

        var result = text
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        for match in matches.reversed() {
            var range = match.range
            var numStr = nsText.substring(with: range)
            // "五十万一台": the trailing 一 is the article of "一台", not a digit.
            let end = range.location + range.length
            if numStr.range(of: "[百千万亿][一两]$", options: .regularExpression) != nil, end < nsText.length,
               nsText.substring(with: NSRange(location: end, length: 1)).range(of: "\\p{Han}", options: .regularExpression) != nil {
                numStr.removeLast()
                range.length -= 1
            }
            // Only convert if it contains a unit character (十百千万亿) — avoids converting
            // bare digit sequences that should have been handled by phone number pattern
            let hasUnit = numStr.contains(where: { "十百千万亿".contains($0) })
            guard hasUnit else { continue }
            // "十万火急", "百万富翁", "几十亿", "二十几个" stay as words.
            if numStr.allSatisfy({ "十百千万亿".contains($0) }) { continue }
            if range.location > 0, "几数".contains(nsText.substring(with: NSRange(location: range.location - 1, length: 1))) { continue }
            if character(after: range, in: nsText) == "几" { continue }
            // "五十千瓦": the 千 belongs to the measurement unit — keep it.
            let unitPrefix: String
            let value: Int
            if let v = parseChineseNumber(numStr) {
                (value, unitPrefix) = (v, "")
            } else if numStr.hasSuffix("千"), let v = parseChineseNumber(String(numStr.dropLast())) {
                (value, unitPrefix) = (v, "千")
            } else {
                continue
            }

            // Skip ordinals: don't convert numbers preceded by "第"
            let beforeIdx = range.location - 1
            if beforeIdx >= 0 {
                let charBefore = nsText.substring(with: NSRange(location: beforeIdx, length: 1))
                if charBefore == "第" { continue }
            }

            result = (result as NSString).replacingCharacters(in: range, with: "\(value)\(unitPrefix)")
        }

        return result
    }

    // MARK: - Math Expressions

    /// Convert spoken math to symbols.
    private static func convertMathExpressions(_ text: String) -> String {
        var result = text

        // Only enter math mode if text contains math trigger words
        let mathTriggers = ["加", "减", "乘", "除", "等于", "大于", "小于", "不等于",
                            "平方", "立方", "次方", "分之", "根号", "正负"]
        let hasMath = mathTriggers.contains(where: { result.contains($0) })
        guard hasMath else { return result }

        // Operators convert only between operands — the same words are everyday
        // Chinese ("范围扩大于是…", "这等于浪费时间", "排除以上"). Longer first.
        // "正负面" / "纠正负载" are not "±".
        result = replacePattern(result, pattern: "正负(?=[0-9零点十百千]|[一二两三四五六七八九](?![面极方者号]))", with: "±")
        for (word, symbol) in [("约等于", "≈"), ("大于等于", "≥"), ("小于等于", "≤"), ("不等于", "≠"),
                               ("不大于", "≤"), ("不小于", "≥"), ("大于", ">"), ("小于", "<"),
                               ("等于", "="), ("乘以", "×"), ("除以", "÷")] {
            result = replacePattern(result, pattern: "(?<=\(leftOperand)\\s{0,2})\(word)(?=\\s{0,2}\(rightOperand))", with: symbol)
            // A comparison may follow a noun ("功率因数大于零点九"), but then the
            // right side has to be unmistakably a number.
            if word.hasSuffix("大于") || word.hasSuffix("小于") {
                result = replacePattern(result, pattern: "(?<![扩放重长胆缩庞巨强伟盛壮增加广宽远自妄尊老弱渺幼瘦矮])\(word)(?=\\s{0,2}\(clearNumber))", with: symbol)
            }
        }
        // "加"/"减" only between numbers — avoid corrupting words like "添加"/"减少"/"加一个"
        result = replacePattern(result, pattern: "(?<=[0-9零一二两三四五六七八九十百千万亿])\\s*加\\s*(?=[0-9零一二两三四五六七八九十百千万亿])", with: "+")
        result = replacePattern(result, pattern: "(?<=[0-9零一二两三四五六七八九十百千万亿])\\s*减\\s*(?=[0-9零一二两三四五六七八九十百千万亿])", with: "-")

        // Powers: "X的平方" → "X²", "X的立方" → "X³", "X的N次方" → "Xⁿ"
        result = convertPowers(result)

        // Fractions: "N分之M" → "M/N" (note the reversal)
        result = convertFractions(result)

        // Square root: "根号X" → "√X" (not "他根号称第一")
        result = replacePattern(result, pattern: "根号(?=\\s{0,2}\(rightOperand))", with: "√")

        // Convert Chinese digits adjacent to math symbols to Arabic
        result = convertMathAdjacentDigits(result)

        return result
    }

    /// A letter variable such as x, R1 or Vout — not an English word.
    private static let variable = "(?<![A-Za-z])[A-Za-z][A-Za-z0-9]{0,3}"
    private static let leftOperand = "(?:[0-9%²³零一二两三四五六七八九十百千万亿)）]|平方|立方|次方|\(variable))"
    private static let rightOperand = "(?:[0-9√±]|[A-Za-z][A-Za-z0-9]{0,3}(?![A-Za-z0-9])|百分之|负|根号|(?![一万][切起般些样直定旦致律同共]|千万别)[零一二两三四五六七八九十百千万亿])"
    private static let clearNumber = "(?:[0-9]|百分之|[零一二两三四五六七八九十百千]+点[零一二三四五六七八九]|(?!万一|千万)[零一二两三四五六七八九十百千万亿]{2,})"

    /// What a power applies to. A number needs "的" ("三平方" is an area), a
    /// variable doesn't ("x平方").
    private static let powerBase = "(?:(?<=[0-9零一二两三四五六七八九十百千万亿)）])的|(?<=(?<![A-Za-z])[A-Za-z][0-9]{0,2})的?)"

    /// Convert power expressions.
    private static func convertPowers(_ text: String) -> String {
        var result = text

        // "平方" → "²", not before area units or words that merely start this way
        // (平方根, 立方体, "x平方向"). 和/差 are ambiguous and left alone.
        result = replacePattern(result, pattern: "\(powerBase)平方(?!米|千米|公里|厘米|分米|毫米|根|体|和|差|向|面|案|式)", with: "²")
        result = replacePattern(result, pattern: "\(powerBase)立方(?!米|千米|公里|厘米|分米|毫米|根|体|向|面|案|式)", with: "³")

        // "N次方" — "的" is optional; convert known small exponents to superscript
        let superscripts: [String: String] = [
            "零": "⁰", "一": "¹", "二": "²", "三": "³", "四": "⁴",
            "五": "⁵", "六": "⁶", "七": "⁷", "八": "⁸", "九": "⁹",
        ]

        let powerPattern = "\(powerBase)([零一二三四五六七八九十百千]+)次方(?![程案向法面式言便])"
        if let regex = try? NSRegularExpression(pattern: powerPattern) {
            let nsText = result as NSString
            let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let numStr = nsText.substring(with: match.range(at: 1))
                if numStr.count == 1, let sup = superscripts[numStr] {
                    result = (result as NSString).replacingCharacters(in: match.range, with: sup)
                } else if let n = parseChineseNumber(numStr) {
                    // Multi-digit exponent: use ^n notation
                    result = (result as NSString).replacingCharacters(in: match.range, with: "^\(n)")
                }
            }
        }

        return result
    }

    /// Convert Chinese digits that are adjacent to math symbols (operators, superscripts, etc.)
    /// "三+三" → "3+3", "十²" → "10²", "九" after "=" → "9"
    private static func convertMathAdjacentDigits(_ text: String) -> String {
        let mathSymbols: Set<Character> = ["+", "-", "×", "÷", "=", "≈", "±", ">", "<", "≥", "≤", "≠",
                                           "²", "³", "⁰", "¹", "⁴", "⁵", "⁶", "⁷", "⁸", "⁹",
                                           "√", "/", "^", "(", ")"]

        var result = Array(text)
        var changed = true

        // Iterate until no more changes (cascading conversions)
        while changed {
            changed = false
            let str = String(result)

            // Find Chinese number segments adjacent to math symbols
            let pattern = "([零一二两三四五六七八九十百千万亿]+)"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { break }
            let nsStr = str as NSString
            let matches = regex.matches(in: str, range: NSRange(location: 0, length: nsStr.length))

            for match in matches.reversed() {
                let range = match.range
                let numStr = nsStr.substring(with: range)

                // Check if adjacent to a math symbol (before or after)
                let beforeIdx = range.location - 1
                let afterIdx = range.location + range.length

                let adjacentBefore = beforeIdx >= 0 && mathSymbols.contains(Character(nsStr.substring(with: NSRange(location: beforeIdx, length: 1))))
                let adjacentAfter = afterIdx < nsStr.length && mathSymbols.contains(Character(nsStr.substring(with: NSRange(location: afterIdx, length: 1))))

                guard adjacentBefore || adjacentAfter else { continue }
                // "大于零点九": leave the decimal whole for convertDecimals
                if afterIdx < nsStr.length, nsStr.substring(with: NSRange(location: afterIdx, length: 1)) == "点" { continue }

                // Try to parse and convert
                if let value = parseChineseNumber(numStr) {
                    let replacement = "\(value)"
                    if replacement != numStr {
                        result = Array((String(result) as NSString).replacingCharacters(in: range, with: replacement))
                        changed = true
                        break // restart since indices shifted
                    }
                }
            }
        }

        return String(result)
    }

    /// Regex helper for math expressions.
    private static func replacePattern(_ text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
    }

    /// Convert fraction expressions: "N分之M" → "M/N".
    private static func convertFractions(_ text: String) -> String {
        let fractionPattern = "([零一二两三四五六七八九十百千万]+)分之([零一二两三四五六七八九十百千万]+)"
        guard let regex = try? NSRegularExpression(pattern: fractionPattern) else { return text }
        let nsText = text as NSString
        var result = text

        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        for match in matches.reversed() {
            let denomStr = nsText.substring(with: match.range(at: 1))
            let numerStr = nsText.substring(with: match.range(at: 2))
            guard let denom = parseChineseNumber(denomStr),
                  let numer = parseChineseNumber(numerStr),
                  denom != 0 else { continue }
            result = (result as NSString).replacingCharacters(in: match.range, with: "\(numer)/\(denom)")
        }

        return result
    }
}
