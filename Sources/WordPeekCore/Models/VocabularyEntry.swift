import Foundation

public enum MasteryLevel: Int, CaseIterable, Codable, Identifiable {
    case learning = 0
    case familiar = 1
    case mastered = 2

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .learning: return "生词"
        case .familiar: return "熟悉中"
        case .mastered: return "已掌握"
        }
    }
}

public struct VocabularyEntry: Identifiable, Codable, Equatable, Hashable {
    public let id: String
    public var word: String
    public var wordKey: String
    public var phonetic: String
    public var chineseMeaning: String
    public var englishDefinition: String
    public var exampleSentence: String
    public var sourceApp: String
    public var notes: String
    public var masteryLevel: MasteryLevel
    public var reviewCount: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        word: String,
        wordKey: String? = nil,
        phonetic: String = "",
        chineseMeaning: String = "",
        englishDefinition: String = "",
        exampleSentence: String = "",
        sourceApp: String = "",
        notes: String = "",
        masteryLevel: MasteryLevel = .learning,
        reviewCount: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.word = trimmed
        self.wordKey = wordKey ?? trimmed.lowercased()
        self.phonetic = phonetic
        self.chineseMeaning = chineseMeaning
        self.englishDefinition = englishDefinition
        self.exampleSentence = exampleSentence
        self.sourceApp = sourceApp
        self.notes = notes
        self.masteryLevel = masteryLevel
        self.reviewCount = reviewCount
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
