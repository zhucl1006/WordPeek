import Foundation

public enum TextNormalizer {
    public static let maxQueryLength = 400

    /// Cleans raw text captured from web pages, PDFs, or native apps.
    public static func clean(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }

        // Join words split across PDF line breaks like "appli-\ncation" -> "application"
        text = text.replacingOccurrences(
            of: #"([A-Za-z])-\s*[\r\n]+\s*([A-Za-z])"#,
            with: "$1$2",
            options: .regularExpression
        )

        // Collapse whitespace and newlines into single spaces
        text = text.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        // If it looks like a single token wrapped in punctuation (e.g., `"ephemeral,"`), trim outer punctuation
        if !text.contains(" ") {
            let trimSet = CharacterSet(charactersIn: "\"'“”‘’()[]{}<>.,;:!?`~")
            let stripped = text.trimmingCharacters(in: trimSet)
            if !stripped.isEmpty {
                text = stripped
            }
        }

        if text.count > maxQueryLength {
            text = String(text.prefix(maxQueryLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return text
    }

    /// Returns true if the cleaned text is a single English word (allowing internal hyphen or apostrophe).
    public static func isSingleEnglishWord(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 45, !trimmed.contains(" ") else {
            return false
        }
        return trimmed.range(of: #"^[A-Za-z]+([\-'][A-Za-z]+)*$"#, options: .regularExpression) != nil
    }
}
