import Foundation

/// Layer 1: Enhanced filler-word removal with context awareness.
///
/// Processing order:
/// 1. Remove repeated fillers first (e.g. "那个那个那个")
/// 2. Remove context-aware fillers (only in filler position)
/// 3. Remove hesitation sounds (呃/嗯 anywhere; real-word characters only when isolated)
/// 4. Clean up punctuation artifacts
/// 5. Trim whitespace
enum FillerRemover {

    // MARK: - Filler definitions

    /// Pure hesitation sounds — never part of a word, removed anywhere.
    private static let hesitationSounds = "(?:[呃嗯诶]|哎(?![呀哟]))+"

    /// 口头禅 that are also real words (也就是说 / 反正). Removed only at a
    /// clause start, never mid-clause.
    private static let clauseStartFillers = ["就是说", "怎么说呢", "你知道吧", "我觉得吧", "反正", "其实吧"]

    /// Clause start = start of text or right after punctuation. Captured as $1.
    private static let clauseStart = "(^|[，,。.！!？?；;：:、])\\s*"

    // MARK: - Public API

    /// Remove filler words from text with context awareness.
    static func process(_ text: String) -> String {
        var result = text

        // 0. Collapse ASR repetition loops first.
        //    Qwen3-ASR (and most autoregressive ASR) occasionally enter a
        //    decoding death spiral on noisy / ambiguous audio, emitting strings
        //    like "我我我我我..." or "啥？啥？啥？..." hundreds of times per
        //    segment. We squash those down to a single occurrence so the rest
        //    of the pipeline operates on sane-length text.
        result = collapseRepetitions(result)

        // 1. Hesitation sounds first, so "那个，呃，那个" exposes its repeats.
        //    额 is also a real character (额度 金额) — only when isolated.
        result = replacePattern(result, pattern: Self.hesitationSounds, with: "")
        result = replacePattern(result, pattern: Self.clauseStart + "额+(?=[，,。.！!？?；;、]|$)", with: "$1")
        result = cleanPunctuation(result)

        // 2. Stuttered fillers. 然后 is a real connector → keep one copy.
        for filler in ["那个", "就是", "其实"] {
            result = replacePattern(result, pattern: "(?:\(filler)){2,}", with: "")
        }
        result = replacePattern(result, pattern: "然后(?:[，,]?\\s*然后)+", with: "然后")

        // 3. Context-aware removal
        result = removeContextFillers(from: result)
        for filler in Self.clauseStartFillers {
            result = replacePattern(result, pattern: Self.clauseStart + filler, with: "$1")
        }

        // 4. Clean punctuation artifacts
        result = cleanPunctuation(result)

        // 5. Trim
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Repetition collapse

    /// Collapse any 1–12-character substring that repeats 3+ times consecutively
    /// down to a single occurrence. Catches the full range of Qwen3-ASR loop
    /// patterns observed in real meetings:
    ///
    ///     "我我我我我"                  → "我"
    ///     "啥？啥？啥？啥？"             → "啥？"
    ///     "模型。模型。模型。"           → "模型。"
    ///     "啊，所以……啊，所以……啊，所以……" → "啊，所以……"
    ///     "西瓜的口感也挺不错的。西瓜的口感也挺不错的。西瓜的口感也挺不错的。" → "西瓜的口感也挺不错的。"
    ///     "そうそうそうそう"             → "そう"
    ///
    /// The non-greedy quantifier prefers the shortest repeating unit, which is
    /// what we want — "ababab" should become "ab" rather than "ababab"→"ababab".
    /// Patterns repeated only twice ("好好", "你好你好。") are intentionally
    /// preserved because they're often legitimate (reduplication, emphasis).
    ///
    /// Digits and Latin letters repeat legitimately (10000, www, 二零零零), so a
    /// unit made only of those needs 16+ copies to count as a loop.
    static func collapseRepetitions(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"(.{1,12}?)\1{2,}"#) else { return text }
        var result = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: result.length))
        for match in matches.reversed() {
            let unit = result.substring(with: match.range(at: 1))
            let copies = match.range.length / match.range(at: 1).length
            if copies < 16, unit.allSatisfy(isAlphanumeric) { continue }
            result = result.replacingCharacters(in: match.range, with: unit) as NSString
        }
        return result as String
    }

    static func isAlphanumeric(_ c: Character) -> Bool {
        (c.isASCII && (c.isLetter || c.isNumber)) || c == "." || "零〇一二三四五六七八九".contains(c)
    }

    // MARK: - Context-aware removal

    /// Remove context-sensitive fillers based on surrounding text.
    private static func removeContextFillers(from text: String) -> String {
        var result = text

        // "那个" — only when it stands alone between punctuation. Followed by any
        // noun it is a demonstrative ("点那个页面"), and nouns can't be enumerated.
        result = replacePattern(result, pattern: Self.clauseStart + "那个(?=[，,。.！!；;、])", with: "$1")

        // "就是" — remove when at sentence start or after punctuation (filler
        // usage). Capture the leading boundary as $1 so the punctuation is KEPT
        // (the old pattern consumed it, merging "好的。就是这个" → "好的这个").
        // `(?!说)` keeps the conjunction "就是说" intact. The lookbehind keeps
        // "不是A，就是B", where 就是 carries the meaning.
        result = replacePattern(result, pattern: "(?<!不是[^，,。]{0,12}[，,])(?:(?<=[，,。.！!？?；;])|^)\\s*就是(?!说)", with: "")

        // "其实" — only remove "其实" at the very start (filler usage)
        result = replacePattern(result, pattern: "^其实[，,]?", with: "")

        // "说实话"/"老实说" — 仅在句首或标点后（filler 位）删除；保留真实动词短语
        // 用法（"他说实话从不撒谎" / "你要老实说" 不能被砍成 "他" / "你要"）。
        // 与"就是"同一策略：捕获前导边界为 $1 把标点留住。
        result = replacePattern(result, pattern: "(^|[，,。.！!？?；;])[\\s]*(?:说实话|老实说)[，,]?", with: "$1")

        // 单字"啊" — context-aware：仅删贴着标点的（filler 用法），
        // 保留夹在字中间的（"漂亮啊"/"哎呀"中的"啊"是真感叹/复合词）。
        result = removeStandaloneA(from: result)

        // "是吧"/"对吧" — 句中 filler 删除，句尾语气词保留。
        // 句尾 = 紧跟句末标点（？。！）或字符串结尾。
        // 句中 = 后面还有内容（逗号、其他字），属于口头禅。
        result = removeMiddleBaParticle(from: result)

        // 单字"嘛" — 句末/句中语气词，作为 filler 删除；但用负向后顾保护固定词
        // "干嘛"（gàn má，"干什么 / 为什么"）。无条件删除会把"你干嘛？"砍成"你干？"。
        result = replacePattern(result, pattern: "(?<![干喇])嘛", with: "")

        return result
    }

    /// Context-aware removal of "是吧"/"对吧".
    /// Keep at sentence end (followed by sentence-ending punctuation or EOS) —
    /// legitimate question/confirmation particles ("对吧？", "是吧！").
    /// Remove in mid-sentence where they act as filler padding
    /// ("对吧，我们继续", "是吧，然后呢").
    /// Characters that, immediately before 是吧/对吧, fuse it into a verb phrase
    /// (不是吧 / 就是吧 / 真对吧 / 也是吧 / 还是吧). There the 是/对 belongs to the
    /// preceding word and only 吧 is the particle, so the span must NOT be
    /// stripped as filler.
    private static let compoundLeadChars: Set<Character> = ["不", "就", "真", "也", "还", "可"]

    private static func removeMiddleBaParticle(from text: String) -> String {
        let targets = ["是吧", "对吧"]
        var result = text
        // Sentence-ending punctuation — if "是吧/对吧" is followed by one of
        // these (or is at the very end), it's a real particle, keep it.
        let sentenceEnders: Set<Character> = ["？", "？", "！", "。", ".", "！", "\n"]
        // Mid-sentence marker: comma or other content after → filler.
        for target in targets {
            var output = ""
            var i = result.startIndex
            while i < result.endIndex {
                if result[i...].hasPrefix(target) {
                    let afterIdx = result.index(i, offsetBy: target.count, limitedBy: result.endIndex) ?? result.endIndex
                    if afterIdx == result.endIndex {
                        // End of string — keep (legitimate trailing particle)
                        output += target
                        i = afterIdx
                    } else if let nextChar = result[afterIdx...].first,
                              sentenceEnders.contains(nextChar) {
                        // Before sentence-ending punctuation — keep
                        output += target
                        i = afterIdx
                    } else if i > result.startIndex,
                              Self.compoundLeadChars.contains(result[result.index(before: i)]) {
                        // Preceded by 不/就/真… — the 是/对 belongs to that word
                        // (不是吧 / 就是吧 / 真对吧), only the trailing 吧 is a
                        // particle. Removing "是吧" here would maim "不是吧"→"不".
                        output += target
                        i = afterIdx
                    } else {
                        // Mid-sentence filler — remove
                        i = afterIdx
                    }
                } else {
                    output.append(result[i])
                    i = result.index(after: i)
                }
            }
            result = output
        }
        return result
    }

    /// Remove standalone filler "啊" only when it's adjacent to punctuation or at
    /// the start of input — typical filler positions like "啊，xxx" / "xxx啊，" /
    /// "xxx啊？". A trailing "啊" with no punctuation is kept (e.g. "漂亮啊"),
    /// since it's likely a legitimate sentence-final modal particle.
    private static func removeStandaloneA(from text: String) -> String {
        var result = text
        // 1. "啊"前贴着标点："，啊xxx" → "，xxx"
        result = replacePattern(result, pattern: "([，,。.！!？?；;])啊", with: "$1")
        // 2. "啊"后贴着标点："xxx啊，" → "xxx，"，含句末"啊。/啊？/啊！"
        result = replacePattern(result, pattern: "啊([，,。.！!？?；;])", with: "$1")
        // 3. 字符串开头的"啊"（可能后接逗号或空白）："啊，xxx" → "xxx"
        result = replacePattern(result, pattern: "^啊[，,。！!？?]?[\\s]*", with: "")
        return result
    }

    // MARK: - Punctuation cleanup

    /// Clean up punctuation artifacts left after filler removal.
    private static func cleanPunctuation(_ text: String) -> String {
        var result = text

        // Collapse duplicate commas
        result = replacePattern(result, pattern: "[，,]{2,}", with: "，")

        // Collapse duplicate periods
        result = replacePattern(result, pattern: "[。.]{2,}", with: "。")

        // Remove leading punctuation (but keep the dot of ".env")
        result = replacePattern(result, pattern: "^(?:[，,。、；;：:！!？?\\s]|\\.(?![0-9A-Za-z]))+", with: "")

        // "：，" → "：" after a filler between them is dropped
        result = replacePattern(result, pattern: "([：:、])[，,、。]+", with: "$1")

        // Remove comma right before period (e.g. "，。" → "。")
        result = replacePattern(result, pattern: "[，,][。.]", with: "。")

        // Remove comma right AFTER a sentence-ender (e.g. "？，" → "？")。删句中
        // 语气词后常残留——"真的吗？嗯，对"去掉"嗯"后留"？，"，清成"？"。
        result = replacePattern(result, pattern: "([。.！!？?；;])[，,]", with: "$1")

        // Remove trailing comma at end
        result = replacePattern(result, pattern: "[，,]+$", with: "")

        return result
    }

    // MARK: - Regex helper

    private static func replacePattern(_ text: String, pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
    }
}
