import Foundation

public struct Stopwords: Sendable, Equatable {
    private let words: Set<String>

    public init(_ words: [String] = []) {
        self.words = Set(words.map { Normalizer.normalize($0) }.filter { !$0.isEmpty })
    }

    public func contains(_ normalizedWord: String) -> Bool {
        words.contains(normalizedWord)
    }
}
