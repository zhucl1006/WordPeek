import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public enum VocabularyFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case learning = "生词"
    case familiar = "熟悉中"
    case mastered = "已掌握"

    public var id: String { rawValue }
}

public enum VocabularySort: String, CaseIterable, Identifiable {
    case newest = "最新收录"
    case alphabetical = "字母顺序"
    case leastReviewed = "最少复习"

    public var id: String { rawValue }
}

@MainActor
public final class VocabularyStore: ObservableObject {
    @Published public private(set) var entries: [VocabularyEntry] = []
    @Published public private(set) var lastError: String?

    nonisolated(unsafe) private var db: OpaquePointer?
    public let databaseURL: URL

    public init(databaseURL: URL? = nil) {
        let resolvedURL = databaseURL ?? Self.defaultDatabaseURL()
        self.databaseURL = resolvedURL
        openDatabase(at: resolvedURL)
        createTableIfNeeded()
        reload()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    public static func defaultDatabaseURL() -> URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let dir = appSupport.appendingPathComponent("WordPeek", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("vocabulary.sqlite")
    }

    private func openDatabase(at url: URL) {
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if sqlite3_open(url.path, &db) != SQLITE_OK {
            lastError = "无法打开本地生词本数据库"
            if let db {
                sqlite3_close(db)
                self.db = nil
            }
        }
    }

    private func createTableIfNeeded() {
        guard let db else { return }
        let sql = """
        CREATE TABLE IF NOT EXISTS words (
            id TEXT PRIMARY KEY,
            word TEXT NOT NULL,
            word_key TEXT NOT NULL UNIQUE,
            phonetic TEXT NOT NULL DEFAULT '',
            chinese_meaning TEXT NOT NULL DEFAULT '',
            english_definition TEXT NOT NULL DEFAULT '',
            example_sentence TEXT NOT NULL DEFAULT '',
            source_app TEXT NOT NULL DEFAULT '',
            notes TEXT NOT NULL DEFAULT '',
            mastery_level INTEGER NOT NULL DEFAULT 0,
            review_count INTEGER NOT NULL DEFAULT 0,
            created_at REAL NOT NULL,
            updated_at REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_words_updated_at ON words(updated_at DESC);
        CREATE INDEX IF NOT EXISTS idx_words_word_key ON words(word_key);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            if let errMsg {
                lastError = String(cString: errMsg)
                sqlite3_free(errMsg)
            }
        }
    }

    public func reload() {
        guard let db else { return }
        let sql = """
        SELECT id, word, word_key, phonetic, chinese_meaning, english_definition,
               example_sentence, source_app, notes, mastery_level, review_count,
               created_at, updated_at
        FROM words
        ORDER BY updated_at DESC;
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            lastError = String(cString: sqlite3_errmsg(db))
            return
        }

        var loaded: [VocabularyEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let entry = VocabularyEntry(
                id: columnString(stmt, 0),
                word: columnString(stmt, 1),
                wordKey: columnString(stmt, 2),
                phonetic: columnString(stmt, 3),
                chineseMeaning: columnString(stmt, 4),
                englishDefinition: columnString(stmt, 5),
                exampleSentence: columnString(stmt, 6),
                sourceApp: columnString(stmt, 7),
                notes: columnString(stmt, 8),
                masteryLevel: MasteryLevel(rawValue: Int(sqlite3_column_int(stmt, 9))) ?? .learning,
                reviewCount: Int(sqlite3_column_int(stmt, 10)),
                createdAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 11)),
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(stmt, 12))
            )
            loaded.append(entry)
        }
        self.entries = loaded
    }

    public func contains(word: String) -> Bool {
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.contains { $0.wordKey == key }
    }

    public func entry(forWord word: String) -> VocabularyEntry? {
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return entries.first { $0.wordKey == key }
    }

    @discardableResult
    public func save(from result: LookupResult, sourceApp: String = "") -> VocabularyEntry? {
        let trimmed = result.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let now = Date()

        if var existing = entry(forWord: trimmed) {
            if !result.displayPhonetic.isEmpty { existing.phonetic = result.displayPhonetic }
            if !result.primaryChineseMeaning.isEmpty { existing.chineseMeaning = result.primaryChineseMeaning }
            if !result.englishDefinition.isEmpty { existing.englishDefinition = result.englishDefinition }
            if !result.exampleSentence.isEmpty { existing.exampleSentence = result.exampleSentence }
            if !sourceApp.isEmpty && existing.sourceApp.isEmpty { existing.sourceApp = sourceApp }
            existing.updatedAt = now
            upsert(existing)
            return existing
        } else {
            let newEntry = VocabularyEntry(
                word: trimmed,
                phonetic: result.displayPhonetic,
                chineseMeaning: result.primaryChineseMeaning,
                englishDefinition: result.englishDefinition,
                exampleSentence: result.exampleSentence,
                sourceApp: sourceApp,
                createdAt: now,
                updatedAt: now
            )
            upsert(newEntry)
            return newEntry
        }
    }

    public func upsert(_ entry: VocabularyEntry) {
        guard let db else { return }
        let sql = """
        INSERT INTO words (
            id, word, word_key, phonetic, chinese_meaning, english_definition,
            example_sentence, source_app, notes, mastery_level, review_count,
            created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(word_key) DO UPDATE SET
            word = excluded.word,
            phonetic = excluded.phonetic,
            chinese_meaning = excluded.chinese_meaning,
            english_definition = excluded.english_definition,
            example_sentence = excluded.example_sentence,
            source_app = excluded.source_app,
            notes = excluded.notes,
            mastery_level = excluded.mastery_level,
            review_count = excluded.review_count,
            updated_at = excluded.updated_at;
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            lastError = String(cString: sqlite3_errmsg(db))
            return
        }

        bindString(stmt, 1, entry.id)
        bindString(stmt, 2, entry.word)
        bindString(stmt, 3, entry.wordKey)
        bindString(stmt, 4, entry.phonetic)
        bindString(stmt, 5, entry.chineseMeaning)
        bindString(stmt, 6, entry.englishDefinition)
        bindString(stmt, 7, entry.exampleSentence)
        bindString(stmt, 8, entry.sourceApp)
        bindString(stmt, 9, entry.notes)
        sqlite3_bind_int(stmt, 10, Int32(entry.masteryLevel.rawValue))
        sqlite3_bind_int(stmt, 11, Int32(entry.reviewCount))
        sqlite3_bind_double(stmt, 12, entry.createdAt.timeIntervalSince1970)
        sqlite3_bind_double(stmt, 13, entry.updatedAt.timeIntervalSince1970)

        if sqlite3_step(stmt) != SQLITE_DONE {
            lastError = String(cString: sqlite3_errmsg(db))
        }
        reload()
    }

    public func remove(word: String) {
        let key = word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let db else { return }
        let sql = "DELETE FROM words WHERE word_key = ?;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        bindString(stmt, 1, key)
        sqlite3_step(stmt)
        reload()
    }

    public func remove(id: String) {
        guard let db else { return }
        let sql = "DELETE FROM words WHERE id = ?;"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        bindString(stmt, 1, id)
        sqlite3_step(stmt)
        reload()
    }

    public func updateNotes(id: String, notes: String) {
        guard var entry = entries.first(where: { $0.id == id }) else { return }
        entry.notes = notes
        entry.updatedAt = Date()
        upsert(entry)
    }

    public func updateMastery(id: String, level: MasteryLevel, incrementReview: Bool = false) {
        guard var entry = entries.first(where: { $0.id == id }) else { return }
        entry.masteryLevel = level
        if incrementReview {
            entry.reviewCount += 1
        }
        entry.updatedAt = Date()
        upsert(entry)
    }

    public func filteredEntries(
        searchText: String,
        filter: VocabularyFilter,
        sort: VocabularySort
    ) -> [VocabularyEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let filtered = entries.filter { item in
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .learning: matchesFilter = item.masteryLevel == .learning
            case .familiar: matchesFilter = item.masteryLevel == .familiar
            case .mastered: matchesFilter = item.masteryLevel == .mastered
            }

            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }

            return item.wordKey.contains(query)
                || item.chineseMeaning.lowercased().contains(query)
                || item.notes.lowercased().contains(query)
                || item.sourceApp.lowercased().contains(query)
        }

        switch sort {
        case .newest:
            return filtered.sorted { $0.updatedAt > $1.updatedAt }
        case .alphabetical:
            return filtered.sorted { $0.wordKey < $1.wordKey }
        case .leastReviewed:
            return filtered.sorted {
                if $0.reviewCount != $1.reviewCount { return $0.reviewCount < $1.reviewCount }
                return $0.updatedAt < $1.updatedAt
            }
        }
    }

    /// Exports entries as UTF-8 CSV (compatible with Excel, Numbers, Notion, and Anki).
    public func exportCSV(items: [VocabularyEntry]? = nil) -> String {
        let rows = items ?? entries
        let iso = ISO8601DateFormatter()
        var lines: [String] = [
            "Word,Phonetic,ChineseMeaning,EnglishDefinition,Example,Notes,SourceApp,Mastery,ReviewCount,SavedAt"
        ]
        for item in rows {
            let cols = [
                item.word,
                item.phonetic,
                item.chineseMeaning,
                item.englishDefinition,
                item.exampleSentence,
                item.notes,
                item.sourceApp,
                item.masteryLevel.title,
                String(item.reviewCount),
                iso.string(from: item.createdAt)
            ].map(csvEscape)
            lines.append(cols.joined(separator: ","))
        }
        // UTF-8 BOM ensures Excel opens Chinese text cleanly without mojibake
        return "\u{FEFF}" + lines.joined(separator: "\n")
    }

    private func csvEscape(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") || escaped.contains("\r") {
            return "\"\(escaped)\""
        }
        return escaped
    }

    private func bindString(_ stmt: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, (value as NSString).utf8String, -1, SQLITE_TRANSIENT)
    }

    private func columnString(_ stmt: OpaquePointer?, _ index: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cStr)
    }
}
