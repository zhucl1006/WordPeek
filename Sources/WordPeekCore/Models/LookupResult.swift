import Foundation

public struct DictionarySense: Codable, Equatable, Identifiable, Hashable {
    public let id: String
    public let partOfSpeech: String
    public let meanings: [String]

    public init(partOfSpeech: String, meanings: [String]) {
        self.id = "\(partOfSpeech)-\(meanings.joined(separator: ","))"
        self.partOfSpeech = partOfSpeech
        self.meanings = meanings
    }
}

public struct LookupResult: Equatable {
    public let query: String
    public let isSingleWord: Bool
    public var phoneticUS: String
    public var phoneticUK: String
    public var chineseSummary: String
    public var senses: [DictionarySense]
    public var englishDefinition: String
    public var exampleSentence: String
    public var systemDictionaryText: String
    public var audioURLUS: URL?
    public var audioURLUK: URL?
    public var sourceName: String

    public init(
        query: String,
        isSingleWord: Bool,
        phoneticUS: String = "",
        phoneticUK: String = "",
        chineseSummary: String = "",
        senses: [DictionarySense] = [],
        englishDefinition: String = "",
        exampleSentence: String = "",
        systemDictionaryText: String = "",
        audioURLUS: URL? = nil,
        audioURLUK: URL? = nil,
        sourceName: String = ""
    ) {
        self.query = query
        self.isSingleWord = isSingleWord
        self.phoneticUS = phoneticUS
        self.phoneticUK = phoneticUK
        self.chineseSummary = chineseSummary
        self.senses = senses
        self.englishDefinition = englishDefinition
        self.exampleSentence = exampleSentence
        self.systemDictionaryText = systemDictionaryText
        self.audioURLUS = audioURLUS
        self.audioURLUK = audioURLUK
        self.sourceName = sourceName
    }

    public var displayPhonetic: String {
        if !phoneticUS.isEmpty { return phoneticUS }
        if !phoneticUK.isEmpty { return phoneticUK }
        return ""
    }

    public var primaryChineseMeaning: String {
        if !chineseSummary.isEmpty {
            return chineseSummary
        }
        if !senses.isEmpty {
            return senses.map { sense in
                let prefix = sense.partOfSpeech.isEmpty ? "" : "\(sense.partOfSpeech) "
                return prefix + sense.meanings.joined(separator: "；")
            }.joined(separator: "\n")
        }
        if !systemDictionaryText.isEmpty {
            return systemDictionaryText
        }
        return ""
    }
}
