import XCTest
@testable import WordPeekCore

final class WordPeekCoreTests: XCTestCase {
    func testTextNormalizerCleansPDFLineBreaksAndPunctuation() {
        XCTAssertEqual(TextNormalizer.clean("  appli-\ncation  "), "application")
        XCTAssertEqual(TextNormalizer.clean("\"ephemeral,\""), "ephemeral")
        XCTAssertEqual(TextNormalizer.clean("Hello   world\nfrom   macOS"), "Hello world from macOS")
        XCTAssertTrue(TextNormalizer.isSingleEnglishWord("well-known"))
        XCTAssertTrue(TextNormalizer.isSingleEnglishWord("don't"))
        XCTAssertFalse(TextNormalizer.isSingleEnglishWord("two words"))
        XCTAssertFalse(TextNormalizer.isSingleEnglishWord("中文"))
    }

    func testYoudaoSuggestParser() {
        let json = """
        {
          "result": {"code": 200},
          "data": {
            "entries": [
              {"entry": "ephemeral", "explain": "adj. 短暂的，转瞬即逝的"}
            ]
          }
        }
        """.data(using: .utf8)!
        let parsed = LookupService.parseYoudaoSuggestJSON(json, targetWord: "Ephemeral")
        XCTAssertEqual(parsed, "adj. 短暂的，转瞬即逝的")
    }

    func testGoogleTranslateParser() {
        let json = """
        [
          [["短暂的", "ephemeral", null, null, 1]],
          [["adjective", ["短暂的", "转瞬即逝的"]]]
        ]
        """.data(using: .utf8)!
        let parsed = LookupService.parseGoogleTranslateJSON(json)
        XCTAssertEqual(parsed?.translation, "短暂的")
        XCTAssertEqual(parsed?.senses.first?.partOfSpeech, "adj.")
        XCTAssertEqual(parsed?.senses.first?.meanings, ["短暂的", "转瞬即逝的"])
    }

    func testFreeDictionaryParser() {
        let json = """
        [
          {
            "word": "ephemeral",
            "phonetic": "/ɪˈfɛm.ə.ɹəl/",
            "phonetics": [
              {"text": "/ɪˈfɛm.ə.ɹəl/", "audio": "https://api.dictionaryapi.dev/media/pronunciations/en/ephemeral-us.mp3"}
            ],
            "meanings": [
              {
                "partOfSpeech": "adjective",
                "definitions": [
                  {
                    "definition": "Lasting for a short period of time.",
                    "example": "Fashions are ephemeral."
                  }
                ]
              }
            ]
          }
        ]
        """.data(using: .utf8)!
        let parsed = LookupService.parseFreeDictionaryJSON(json)
        XCTAssertEqual(parsed?.phoneticUS, "/ɪˈfɛm.ə.ɹəl/")
        XCTAssertEqual(parsed?.exampleSentence, "Fashions are ephemeral.")
        XCTAssertEqual(parsed?.audioURLUS?.absoluteString, "https://api.dictionaryapi.dev/media/pronunciations/en/ephemeral-us.mp3")
    }

    @MainActor
    func testVocabularyStoreCRUDAndCSVExport() {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("WordPeekTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("test.sqlite")
        let store = VocabularyStore(databaseURL: dbURL)

        let lookup = LookupResult(
            query: "Resilient",
            isSingleWord: true,
            phoneticUS: "/rɪˈzɪl.jənt/",
            chineseSummary: "adj. 有弹性的；能迅速恢复的",
            englishDefinition: "(adjective) Able to withstand or recover quickly.",
            exampleSentence: "She is remarkably resilient."
        )

        let saved = store.save(from: lookup, sourceApp: "Safari")
        XCTAssertNotNil(saved)
        XCTAssertTrue(store.contains(word: "resilient"))
        XCTAssertEqual(store.entries.count, 1)

        // Saving same word again should deduplicate (upsert) instead of creating a second row
        store.save(from: lookup, sourceApp: "Chrome")
        XCTAssertEqual(store.entries.count, 1)

        if let id = store.entries.first?.id {
            store.updateNotes(id: id, notes: "很常用的高频词")
            store.updateMastery(id: id, level: .mastered, incrementReview: true)
            XCTAssertEqual(store.entries.first?.notes, "很常用的高频词")
            XCTAssertEqual(store.entries.first?.masteryLevel, .mastered)
            XCTAssertEqual(store.entries.first?.reviewCount, 1)
        }

        let filtered = store.filteredEntries(searchText: "高频", filter: .mastered, sort: .newest)
        XCTAssertEqual(filtered.count, 1)

        let csv = store.exportCSV()
        XCTAssertTrue(csv.contains("Resilient"))
        XCTAssertTrue(csv.contains("很常用的高频词"))

        store.remove(word: "RESILIENT")
        XCTAssertEqual(store.entries.count, 0)
    }

    func testAppSettingsDualHotkeys() {
        let suiteName = "wordpeek.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.hotkeyPreset, .optionD)
        XCTAssertEqual(settings.silentHotkeyPreset, .optionS)

        settings.hotkeyPreset = .optionQ
        settings.silentHotkeyPreset = .optionShiftD

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.hotkeyPreset, .optionQ)
        XCTAssertEqual(reloaded.silentHotkeyPreset, .optionShiftD)
    }
}
