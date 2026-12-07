import Foundation

public enum EngineResourceLoader {
    public static func defaultSynonyms() throws -> SynonymTable {
        let groups: [[String]] = try loadJSON(named: "synonyms_es")
        return SynonymTable(groups: groups)
    }

    public static func defaultStopwords() throws -> Stopwords {
        let words: [String] = try loadJSON(named: "stopwords_es")
        return Stopwords(words)
    }

    public static func defaultNumberWords() throws -> NumberWords {
        let raw: [String: Int] = try loadJSON(named: "number_words_es")
        var values: [String: Decimal] = [:]
        for (k, v) in raw { values[k] = Decimal(v) }
        return NumberWords(values)
    }

    private static func loadJSON<T: Decodable>(named name: String) throws -> T {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw DomainError.importFailed("Missing resource \(name).json")
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(T.self, from: data)
    }
}
