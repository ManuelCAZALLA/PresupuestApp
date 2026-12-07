import Foundation

/// Interpreta una descripción de trabajo en líneas de presupuesto candidatas.
/// Función pura: mismo texto + mismo catálogo + misma configuración = mismo resultado.
public struct RequestInterpreter: Sendable {
    private let synonyms: SynonymTable
    private let numberWords: NumberWords
    private let stopwords: Stopwords

    public init(
        synonyms: SynonymTable = SynonymTable(),
        numberWords: NumberWords = NumberWords(),
        stopwords: Stopwords = Stopwords()
    ) {
        self.synonyms = synonyms
        self.numberWords = numberWords
        self.stopwords = stopwords
    }

    /// Carga la configuración por defecto desde los recursos del paquete.
    public static func defaultSpanish() throws -> RequestInterpreter {
        RequestInterpreter(
            synonyms: try EngineResourceLoader.defaultSynonyms(),
            numberWords: try EngineResourceLoader.defaultNumberWords(),
            stopwords: try EngineResourceLoader.defaultStopwords()
        )
    }

    public func interpret(text: String, catalog: [Item]) -> [ParsedLine] {
        let segments = Segmenter.split(text) { parts in
            confidence(of: parts, catalog: catalog)
        }
        return segments.map { segment in
            interpretSegment(segment, catalog: catalog)
        }
    }

    private func confidence(of segments: [String], catalog: [Item]) -> Double {
        let scored = segments.map { segment -> Double in
            let extraction = QuantityExtractor.extract(from: segment, numberWords: numberWords, stopwords: stopwords)
            let candidates = Scorer.score(
                segment: segment,
                extraction: extraction,
                catalog: catalog,
                synonyms: synonyms,
                stopwords: stopwords
            )
            return candidates.first?.score ?? 0
        }
        guard !scored.isEmpty else { return 0 }
        return scored.reduce(0, +) / Double(scored.count)
    }

    private func interpretSegment(_ segment: String, catalog: [Item]) -> ParsedLine {
        let extraction = QuantityExtractor.extract(from: segment, numberWords: numberWords, stopwords: stopwords)
        let scored = Scorer.score(
            segment: segment,
            extraction: extraction,
            catalog: catalog,
            synonyms: synonyms,
            stopwords: stopwords
        )
        let decision = Matcher.decide(scored: scored)

        let warnings: [ParseWarning] = unitWarnings(spokenUnit: extraction.spokenUnit, decision: decision)

        return ParsedLine(
            originalText: segment.trimmingCharacters(in: .whitespacesAndNewlines),
            quantity: extraction.quantity,
            quantityWasAssumed: extraction.wasAssumed,
            spokenUnit: extraction.spokenUnit,
            candidates: decision.candidates,
            status: decision.status,
            warnings: warnings
        )
    }

    private func unitWarnings(spokenUnit: MeasureUnit?, decision: MatchDecision) -> [ParseWarning] {
        guard let spokenUnit, decision.status == .auto, let best = decision.candidates.first else { return [] }
        if spokenUnit != best.item.unit {
            return [.unitMismatch]
        }
        return []
    }
}
