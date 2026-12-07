import Foundation

struct ScoredCandidate: Sendable, Equatable {
    let item: Item
    let score: Double
    let hasNumberConflict: Bool
}

enum Scorer {
    static func score(
        segment: String,
        extraction: QuantityExtraction,
        catalog: [Item],
        synonyms: SynonymTable,
        stopwords: Stopwords
    ) -> [ScoredCandidate] {
        let segmentNorm = Normalizer.normalizeForScoring(extraction.remainder.isEmpty ? segment : extraction.remainder, stopwords: stopwords)
        let segmentTokens = tokens(segmentNorm)
        guard !segmentTokens.isEmpty else { return [] }

        let idf = idfMap(catalog: catalog, synonyms: synonyms, stopwords: stopwords)

        return catalog.compactMap { item in
            scoreItem(
                item: item,
                segmentNorm: segmentNorm,
                segmentTokens: segmentTokens,
                extraction: extraction,
                synonyms: synonyms,
                stopwords: stopwords,
                idf: idf
            )
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.item.name.localizedCaseInsensitiveCompare(rhs.item.name) == .orderedAscending
        }
    }

    private static func scoreItem(
        item: Item,
        segmentNorm: String,
        segmentTokens: [String],
        extraction: QuantityExtraction,
        synonyms: SynonymTable,
        stopwords: Stopwords,
        idf: [String: Double]
    ) -> ScoredCandidate? {
        let names = [item.name] + item.aliases
        let normalizedNames = names.map { Normalizer.normalizeForScoring($0, stopwords: stopwords) }.filter { !$0.isEmpty }
        guard !normalizedNames.isEmpty else { return nil }

        // Also consider synonym-expanded forms for matching.
        var bestOverlap = 0.0
        var bestTrigram = 0.0
        var bestAliasBonus = 0.0
        var hasNumberConflict = false

        for nameNorm in normalizedNames {
            let nameTokens = tokens(nameNorm)
            let overlap = wordOverlap(segmentTokens: segmentTokens, nameTokens: nameTokens, idf: idf, synonyms: synonyms)
            let trigramRaw = trigramSimilarity(segmentNorm, nameNorm)
            let trigramCanon = trigramSimilarity(
                canonicalizePhrase(segmentNorm, synonyms: synonyms),
                canonicalizePhrase(nameNorm, synonyms: synonyms)
            )
            let trigram = max(trigramRaw, trigramCanon)
            let alias = aliasBonus(segmentNorm: segmentNorm, nameNorm: nameNorm, synonyms: synonyms)
            if overlap > bestOverlap { bestOverlap = overlap }
            if trigram > bestTrigram { bestTrigram = trigram }
            if alias > bestAliasBonus { bestAliasBonus = alias }
        }

        // Synonym boost: if segment token is synonym of a name token, overlap already benefits via canonical match.
        // Also check direct full-name synonym match.
        let segmentCanon = canonicalizePhrase(segmentNorm, synonyms: synonyms)
        for name in names {
            let nameNorm = Normalizer.normalizeForScoring(name, stopwords: stopwords)
            let nameCanon = canonicalizePhrase(nameNorm, synonyms: synonyms)
            if !segmentCanon.isEmpty, segmentCanon == nameCanon {
                bestAliasBonus = 1.0
                bestOverlap = max(bestOverlap, 1.0)
                bestTrigram = max(bestTrigram, 1.0)
            }
        }

        // Bonus when every segment token is present in the item (strong semantic coverage).
        let fullCoverageBonus: Double = (bestOverlap >= 0.999) ? 0.15 : 0.0

        // Number conflict rule
        let conflict = hasNumericConflict(extraction: extraction, item: item, stopwords: stopwords)
        if conflict {
            hasNumberConflict = true
        }

        // Extra bonus when a numeric specification is present and matches the item.
        let specBonus: Double = (!extraction.specificationNumbers.isEmpty && !conflict && itemHasMatchingSpec(extraction: extraction, item: item)) ? 0.10 : 0.0
        let raw = 0.45 * bestOverlap + 0.35 * bestTrigram + 0.20 * bestAliasBonus + fullCoverageBonus + specBonus

        let final = conflict ? raw * 0.5 : raw
        guard final > 0 else { return nil }
        return ScoredCandidate(item: item, score: final, hasNumberConflict: hasNumberConflict)
    }

    private static func tokens(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init).filter { !$0.isEmpty }
    }

    private static func idfMap(catalog: [Item], synonyms: SynonymTable, stopwords: Stopwords) -> [String: Double] {
        var docFreq: [String: Int] = [:]
        let docs = catalog.map { item -> Set<String> in
            let names = ([item.name] + item.aliases).map { Normalizer.normalizeForScoring($0, stopwords: stopwords) }
            let allTokens = names.flatMap { tokens($0) }
            return Set(allTokens.map { synonyms.canonical(for: $0) })
        }
        for doc in docs {
            for token in doc { docFreq[token, default: 0] += 1 }
        }
        let n = Double(max(docs.count, 1))
        var idf: [String: Double] = [:]
        for (token, df) in docFreq {
            idf[token] = log((n + 1.0) / (Double(df) + 1.0)) + 1.0
        }
        return idf
    }

    private static func wordOverlap(segmentTokens: [String], nameTokens: [String], idf: [String: Double], synonyms: SynonymTable) -> Double {
        guard !segmentTokens.isEmpty else { return 0 }
        let nameCanon = Set(nameTokens.map { synonyms.canonical(for: $0) })
        var matchedWeight = 0.0
        var totalWeight = 0.0
        for token in segmentTokens {
            let canon = synonyms.canonical(for: token)
            let w = idf[canon] ?? 1.0
            totalWeight += w
            if nameCanon.contains(canon) {
                matchedWeight += w
            }
        }
        guard totalWeight > 0 else { return 0 }
        return matchedWeight / totalWeight
    }

    private static func trigramSimilarity(_ a: String, _ b: String) -> Double {
        let ta = trigrams(a)
        let tb = trigrams(b)
        if ta.isEmpty || tb.isEmpty { return a == b && !a.isEmpty ? 1.0 : 0.0 }
        let intersection = ta.intersection(tb).count
        let union = ta.union(tb).count
        guard union > 0 else { return 0 }
        return Double(intersection) / Double(union)
    }

    private static func trigrams(_ text: String) -> Set<String> {
        let padded = "  \(text)  "
        let chars = Array(padded)
        guard chars.count >= 3 else { return [] }
        var set: Set<String> = []
        for i in 0..<(chars.count - 2) {
            set.insert(String(chars[i...i+2]))
        }
        return set
    }

    private static func aliasBonus(segmentNorm: String, nameNorm: String, synonyms: SynonymTable) -> Double {
        guard !segmentNorm.isEmpty, !nameNorm.isEmpty else { return 0 }
        if segmentNorm == nameNorm { return 1.0 }
        let segCanon = canonicalizePhrase(segmentNorm, synonyms: synonyms)
        let nameCanon = canonicalizePhrase(nameNorm, synonyms: synonyms)
        if segCanon == nameCanon { return 1.0 }
        // Also accept when segment equals a token-level synonym expansion of name
        return 0.0
    }

    private static func canonicalizePhrase(_ text: String, synonyms: SynonymTable) -> String {
        tokens(text).map { synonyms.canonical(for: $0) }.joined(separator: " ")
    }

    private static func itemHasMatchingSpec(extraction: QuantityExtraction, item: Item) -> Bool {
        let itemText = ([item.name] + item.aliases).joined(separator: " ")
        let itemNorm = Normalizer.normalize(itemText)
        let itemNumbers = Set(QuantityExtractor.specificationNumbers(in: itemNorm.split(separator: " ").map(String.init)))
        let spec = Set(extraction.specificationNumbers)
        return !spec.isEmpty && !spec.isDisjoint(with: itemNumbers)
    }

    private static func hasNumericConflict(extraction: QuantityExtraction, item: Item, stopwords: Stopwords) -> Bool {
        guard !extraction.specificationNumbers.isEmpty else { return false }
        let itemText = ([item.name] + item.aliases).joined(separator: " ")
        let itemNorm = Normalizer.normalize(itemText)
        let itemNumbers = Set(QuantityExtractor.specificationNumbers(in: itemNorm.split(separator: " ").map(String.init)))
        guard !itemNumbers.isEmpty else { return false }

        let spec = Set(extraction.specificationNumbers)
        if spec.isSubset(of: itemNumbers) { return false }
        let unmatched = spec.subtracting(itemNumbers)
        return !unmatched.isEmpty
    }
}
