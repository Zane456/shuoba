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

    /// 口头禅 that are also real words. Removed only at a clause start, and not
    /// when the next character makes them part of something else (就是说明书,
    /// 反正弦, 吧台).
    private static let clauseStartFillers = [
        "就是说(?![明服话法不清得到完过了起笑])", "怎么说呢(?!$)", "你知道吧(?![台啦唧])",
        "我觉得吧(?![台啦唧])", "反正(?![弦切面比例两])", "其实吧(?![台啦唧])",
    ]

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

        // "就是" — filler at sentence start or after punctuation. Capture-free
        // lookbehind keeps the punctuation. `(?!说)` leaves "就是说" to the list
        // above. Kept where it answers or contrasts: "不是A，就是B", "要么…，就是…",
        // "好的，就是明天", "他说，就是他干的", "，就是最好的".
        result = replacePattern(result, pattern: "(?<!(?:不是|要么)[^，,。]{0,12}[，,])(?<!(?:好的|[他她]说)[，,])(?:(?<=[，,。.！!？?；;])|^)\\s*就是(?![说最])", with: "")

        // "其实" — only remove "其实" at the very start (filler usage)
        result = replacePattern(result, pattern: "^其实(?!吧)[，,]?", with: "")

        // "说实话"/"老实说" — 仅在句首或标点后（filler 位）删除；保留真实动词短语
        // 用法（"他说实话从不撒谎" / "你要老实说" 不能被砍成 "他" / "你要"）。
        // 与"就是"同一策略：捕获前导边界为 $1 把标点留住。
        result = replacePattern(result, pattern: "(^|[，,。.！!？?；;])[\\s]*(?:说实话(?![筒剧]|很难)|老实说(?![明话教法服]))[，,]?", with: "$1")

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

    /// "是吧"/"对吧" are filler mid-sentence ("对吧，我们继续"). At a sentence end
    /// they ask something; before 台/啦 they are part of a word ("是吧台"). After
    /// 不/就/真… the 是/对 belongs to that word (不是吧).
    private static func removeMiddleBaParticle(from text: String) -> String {
        replacePattern(text, pattern: "(?<![不就真也还可])[是对]吧(?=[^台啦唧啊呢。.！!？?\\n])", with: "")
    }

    /// Remove filler "啊" next to punctuation. Kept where it carries tone: "天啊"
    /// "好啊" "对啊", and as part of 啊哈/啊哟. An unpunctuated
    /// trailing "啊" ("漂亮啊") is kept too.
    private static func removeStandaloneA(from text: String) -> String {
        var result = text
        // After punctuation: "，啊xxx" → "，xxx"
        result = replacePattern(result, pattern: "([，,。.！!？?；;])啊+(?![啊哈哟呀？?])", with: "$1")
        // Before punctuation: "这个电流啊，" → "这个电流，"
        result = replacePattern(result, pattern: "(?<=[^天好对是行妈啊])啊+(?=[，,。.；;！!？?])", with: "")
        // At the start: "啊，xxx" → "xxx"
        result = replacePattern(result, pattern: "^啊+(?![啊哈哟呀？?])[，,。！!]?\\s*", with: "")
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
