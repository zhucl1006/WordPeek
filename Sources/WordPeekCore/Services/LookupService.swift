import Foundation
#if canImport(CoreServices)
import CoreServices
#endif

public final class LookupService {
    public static let shared = LookupService()

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 6
            config.timeoutIntervalForResource = 8
            self.session = URLSession(configuration: config)
        }
    }

    /// Synchronous offline lookup using macOS built-in system dictionary (DCSCopyTextDefinition).
    public func lookupSystemDictionary(for rawQuery: String) -> LookupResult {
        let cleaned = TextNormalizer.clean(rawQuery)
        let isWord = TextNormalizer.isSingleEnglishWord(cleaned)
        var result = LookupResult(query: cleaned, isSingleWord: isWord)

        guard isWord else { return result }

        #if canImport(CoreServices)
        let cfWord = cleaned as CFString
        let range = CFRangeMake(0, CFStringGetLength(cfWord))
        if let rawDef = DCSCopyTextDefinition(nil, cfWord, range)?.takeRetainedValue() as String? {
            let trimmed = rawDef.trimmingCharacters(in: .whitespacesAndNewlines)
            result.systemDictionaryText = trimmed
            if let extractedPhonetic = Self.extractPhonetic(fromSystemDict: trimmed) {
                result.phoneticUS = extractedPhonetic
            }
            if !trimmed.isEmpty {
                result.sourceName = "macOS 系统词典"
            }
        }
        #endif

        return result
    }

    /// Enriches a lookup result with online Chinese meanings, IPA phonetics, examples, and human audio URLs.
    public func lookupOnline(for rawQuery: String, base: LookupResult? = nil) async -> LookupResult {
        let cleaned = TextNormalizer.clean(rawQuery)
        let isWord = TextNormalizer.isSingleEnglishWord(cleaned)
        var result = base ?? lookupSystemDictionary(for: cleaned)
        guard !cleaned.isEmpty else { return result }

        // Prepare reliable Youdao voice URLs for words and short phrases
        if cleaned.count <= 120,
           let encoded = cleaned.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            result.audioURLUS = URL(string: "https://dict.youdao.com/dictvoice?audio=\(encoded)&type=2")
            result.audioURLUK = URL(string: "https://dict.youdao.com/dictvoice?audio=\(encoded)&type=1")
        }

        async let youdaoTask = isWord ? fetchYoudaoSuggest(word: cleaned) : nil
        async let googleTask = fetchGoogleTranslate(text: cleaned)
        async let freeDictTask = isWord ? fetchFreeDictionary(word: cleaned) : nil

        let youdao = await youdaoTask
        let google = await googleTask
        let freeDict = await freeDictTask

        // 1. Merge IPA phonetics & English definition / example from FreeDictionaryAPI
        if let freeDict {
            if !freeDict.phoneticUS.isEmpty { result.phoneticUS = freeDict.phoneticUS }
            if !freeDict.phoneticUK.isEmpty { result.phoneticUK = freeDict.phoneticUK }
            if !freeDict.englishDefinition.isEmpty { result.englishDefinition = freeDict.englishDefinition }
            if !freeDict.exampleSentence.isEmpty { result.exampleSentence = freeDict.exampleSentence }
            if let audioUS = freeDict.audioURLUS { result.audioURLUS = audioUS }
            if let audioUK = freeDict.audioURLUK { result.audioURLUK = audioUK }
        }

        // 2. Merge Chinese meanings: prefer Youdao for single words (very natural Chinese dictionary style),
        //    combined with Google Translate senses & sentence translation.
        var sources: [String] = []
        if let youdao, !youdao.explain.isEmpty {
            result.chineseSummary = youdao.explain
            sources.append("有道词典")
        }

        if let google {
            if result.chineseSummary.isEmpty && !google.translation.isEmpty {
                result.chineseSummary = google.translation
            } else if !isWord && !google.translation.isEmpty {
                result.chineseSummary = google.translation
            }
            if !google.senses.isEmpty {
                result.senses = google.senses
            }
            if !google.translation.isEmpty {
                sources.append("在线翻译")
            }
        }

        // 3. Fallback to MyMemory if Chinese translation is still empty (useful when Google endpoint is unreachable)
        if result.chineseSummary.isEmpty {
            if let fallback = await fetchMyMemory(text: cleaned), !fallback.isEmpty {
                result.chineseSummary = fallback
                sources.append("MyMemory")
            }
        }

        if !sources.isEmpty {
            result.sourceName = sources.joined(separator: " + ")
        } else if !result.systemDictionaryText.isEmpty {
            result.sourceName = "macOS 系统词典 (离线)"
        }

        return result
    }

    // MARK: - Network Fetchers

    private struct YoudaoParsed {
        let explain: String
    }

    private func fetchYoudaoSuggest(word: String) async -> YoudaoParsed? {
        guard let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://dict.youdao.com/suggest?num=3&ver=3.0&doctype=json&cache=false&le=en&q=\(encoded)") else {
            return nil
        }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        guard let explain = Self.parseYoudaoSuggestJSON(data, targetWord: word) else {
            return nil
        }
        return YoudaoParsed(explain: explain)
    }

    private struct GoogleParsed {
        let translation: String
        let senses: [DictionarySense]
    }

    private func fetchGoogleTranslate(text: String) async -> GoogleParsed? {
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t&dt=bd&q=\(encoded)") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: req),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        guard let parsed = Self.parseGoogleTranslateJSON(data) else {
            return nil
        }
        return GoogleParsed(translation: parsed.translation, senses: parsed.senses)
    }

    private struct FreeDictParsed {
        let phoneticUS: String
        let phoneticUK: String
        let englishDefinition: String
        let exampleSentence: String
        let audioURLUS: URL?
        let audioURLUK: URL?
    }

    private func fetchFreeDictionary(word: String) async -> FreeDictParsed? {
        guard let encoded = word.lowercased().addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encoded)") else {
            return nil
        }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        guard let parsed = Self.parseFreeDictionaryJSON(data) else { return nil }
        return FreeDictParsed(
            phoneticUS: parsed.phoneticUS,
            phoneticUK: parsed.phoneticUK,
            englishDefinition: parsed.englishDefinition,
            exampleSentence: parsed.exampleSentence,
            audioURLUS: parsed.audioURLUS,
            audioURLUK: parsed.audioURLUK
        )
    }

    private func fetchMyMemory(text: String) async -> String? {
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.mymemory.translated.net/get?q=\(encoded)&langpair=en%7Czh-CN") else {
            return nil
        }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            return nil
        }
        return Self.parseMyMemoryJSON(data)
    }

    // MARK: - Pure Testable Parsers

    public static func parseYoudaoSuggestJSON(_ data: Data, targetWord: String) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataObj = root["data"] as? [String: Any],
              let entries = dataObj["entries"] as? [[String: Any]] else {
            return nil
        }
        let target = targetWord.lowercased()
        if let exact = entries.first(where: { ($0["entry"] as? String)?.lowercased() == target }),
           let explain = exact["explain"] as? String, !explain.isEmpty {
            return explain.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let first = entries.first,
           let explain = first["explain"] as? String, !explain.isEmpty {
            return explain.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    public static func parseGoogleTranslateJSON(_ data: Data) -> (translation: String, senses: [DictionarySense])? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [Any], !root.isEmpty else {
            return nil
        }
        var translatedChunks: [String] = []
        if let segments = root[0] as? [Any] {
            for seg in segments {
                if let pair = seg as? [Any], let translated = pair.first as? String {
                    translatedChunks.append(translated)
                }
            }
        }
        let translation = translatedChunks.joined().trimmingCharacters(in: .whitespacesAndNewlines)

        var senses: [DictionarySense] = []
        if root.count > 1, let dictBlocks = root[1] as? [Any] {
            for block in dictBlocks {
                guard let arr = block as? [Any], arr.count >= 2,
                      let pos = arr[0] as? String,
                      let terms = arr[1] as? [String],
                      !terms.isEmpty else { continue }
                senses.append(DictionarySense(partOfSpeech: localizePOS(pos), meanings: Array(terms.prefix(5))))
            }
        }

        if translation.isEmpty && senses.isEmpty { return nil }
        return (translation, senses)
    }

    public static func parseFreeDictionaryJSON(_ data: Data) -> (
        phoneticUS: String,
        phoneticUK: String,
        englishDefinition: String,
        exampleSentence: String,
        audioURLUS: URL?,
        audioURLUK: URL?
    )? {
        guard let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = entries.first else {
            return nil
        }

        var phoneticUS = ""
        var phoneticUK = ""
        var fallbackPhonetic = (first["phonetic"] as? String) ?? ""
        var audioURLUS: URL?
        var audioURLUK: URL?

        if let phonetics = first["phonetics"] as? [[String: Any]] {
            for p in phonetics {
                let text = (p["text"] as? String) ?? ""
                let audio = (p["audio"] as? String) ?? ""
                if fallbackPhonetic.isEmpty && !text.isEmpty {
                    fallbackPhonetic = text
                }
                if audio.contains("-us") {
                    if !text.isEmpty { phoneticUS = text }
                    if let url = URL(string: audio), audio.hasPrefix("https://") { audioURLUS = url }
                } else if audio.contains("-uk") {
                    if !text.isEmpty { phoneticUK = text }
                    if let url = URL(string: audio), audio.hasPrefix("https://") { audioURLUK = url }
                }
            }
        }
        if phoneticUS.isEmpty { phoneticUS = fallbackPhonetic }
        if phoneticUK.isEmpty { phoneticUK = fallbackPhonetic }

        var englishDef = ""
        var example = ""
        if let meanings = first["meanings"] as? [[String: Any]] {
            for meaning in meanings {
                let pos = (meaning["partOfSpeech"] as? String) ?? ""
                if let defs = meaning["definitions"] as? [[String: Any]] {
                    for def in defs {
                        if englishDef.isEmpty, let d = def["definition"] as? String, !d.isEmpty {
                            englishDef = pos.isEmpty ? d : "(\(pos)) \(d)"
                        }
                        if example.isEmpty, let ex = def["example"] as? String, !ex.isEmpty {
                            example = ex
                        }
                        if !englishDef.isEmpty && !example.isEmpty { break }
                    }
                }
                if !englishDef.isEmpty && !example.isEmpty { break }
            }
        }

        return (phoneticUS, phoneticUK, englishDef, example, audioURLUS, audioURLUK)
    }

    public static func parseMyMemoryJSON(_ data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let responseData = root["responseData"] as? [String: Any],
              let translated = responseData["translatedText"] as? String else {
            return nil
        }
        let cleaned = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    public static func extractPhonetic(fromSystemDict text: String) -> String? {
        guard let range = text.range(of: #"\|[^\|\n]{1,40}\|"#, options: .regularExpression) else {
            return nil
        }
        let raw = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: "| "))
        return raw.isEmpty ? nil : "/\(raw)/"
    }

    private static func localizePOS(_ pos: String) -> String {
        switch pos.lowercased() {
        case "noun": return "n."
        case "verb": return "v."
        case "adjective": return "adj."
        case "adverb": return "adv."
        case "preposition": return "prep."
        case "conjunction": return "conj."
        case "pronoun": return "pron."
        case "interjection": return "int."
        default: return pos
        }
    }
}
