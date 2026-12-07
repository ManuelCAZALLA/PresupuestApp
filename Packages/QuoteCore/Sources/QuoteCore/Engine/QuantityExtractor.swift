import Foundation

struct QuantityExtraction: Sendable, Equatable {
    let quantity: Decimal
    let wasAssumed: Bool
    let spokenUnit: MeasureUnit?
    /// Text with the leading quantity/unit removed (kept as normalized original spacing).
    let remainder: String
    /// Numeric specifications found outside the leading quantity (e.g. "80", "90", "20").
    let specificationNumbers: [String]
}

enum QuantityExtractor {
    static func extract(from text: String, numberWords: NumberWords, stopwords: Stopwords = Stopwords()) -> QuantityExtraction {
        let normalized = Normalizer.normalize(text)
        let tokens = normalized.split(separator: " ").map(String.init)
        guard !tokens.isEmpty else {
            return QuantityExtraction(quantity: 1, wasAssumed: true, spokenUnit: nil, remainder: "", specificationNumbers: [])
        }

        var working = tokens
        var leadingSkipped: [String] = []

        // Allow one leading order verb/stopword before quantity: "cambiar un sifón..."
        if let first = working.first,
           parseDigitToken(first) == nil,
           numberWords.parse(tokens: working) == nil,
           stopwords.contains(first) {
            leadingSkipped.append(first)
            working = Array(working.dropFirst())
        }

        // Leading numeric digit (including decimal comma/point)
        if let first = working.first, let digit = parseDigitToken(first) {
            let afterQuantity = Array(working.dropFirst())
            return buildResult(quantity: digit, wasAssumed: false, afterQuantity: afterQuantity, leadingSkipped: leadingSkipped)
        }

        if let parsed = numberWords.parse(tokens: working) {
            let afterQuantity = Array(working.dropFirst(parsed.consumed))
            return buildResult(quantity: parsed.value, wasAssumed: false, afterQuantity: afterQuantity, leadingSkipped: leadingSkipped)
        }

        // No quantity found: assume 1. Keep original tokens (including any skipped) as remainder.
        let all = leadingSkipped + working
        return QuantityExtraction(
            quantity: 1,
            wasAssumed: true,
            spokenUnit: nil,
            remainder: all.joined(separator: " "),
            specificationNumbers: specificationNumbers(in: all)
        )
    }

    private static func buildResult(quantity: Decimal, wasAssumed: Bool, afterQuantity: [String], leadingSkipped: [String]) -> QuantityExtraction {
        var remainderTokens = afterQuantity
        var spokenUnit: MeasureUnit?

        if let (unit, unitConsumed) = parseUnit(tokens: remainderTokens) {
            spokenUnit = unit
            remainderTokens = Array(remainderTokens.dropFirst(unitConsumed))
        }

        // Drop connector "de" after quantity/unit: "dos grifos de lavabo", "10 metros de tubo"
        if remainderTokens.first == "de" {
            remainderTokens = Array(remainderTokens.dropFirst())
        }

        let fullRemainder = (leadingSkipped + remainderTokens).joined(separator: " ")
        return QuantityExtraction(
            quantity: quantity,
            wasAssumed: wasAssumed,
            spokenUnit: spokenUnit,
            remainder: fullRemainder,
            specificationNumbers: specificationNumbers(in: remainderTokens)
        )
    }

    private static func parseDigitToken(_ token: String) -> Decimal? {
        let normalized = token.replacingOccurrences(of: ",", with: ".")
        guard normalized.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: normalized)
    }

    private static func parseUnit(tokens: [String]) -> (MeasureUnit, Int)? {
        guard let first = tokens.first else { return nil }
        switch first {
        case "m3":
            return (.cubicMeter, 1)
        case "m2":
            return (.squareMeter, 1)
        case "m":
            return (.meter, 1)
        case "h":
            return (.hour, 1)
        case "ud":
            return (.unit, 1)
        default:
            return nil
        }
    }

    static func specificationNumbers(in tokens: [String]) -> [String] {
        var result: [String] = []
        for token in tokens {
            let normalized = token.replacingOccurrences(of: ",", with: ".")
            if normalized.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil {
                if let dec = Decimal(string: normalized) {
                    let ns = NSDecimalNumber(decimal: dec)
                    let intValue = ns.intValue
                    if Decimal(intValue) == dec {
                        result.append(String(intValue))
                    } else {
                        result.append(ns.stringValue)
                    }
                }
                continue
            }
            // Tokens like "40a", "16a"
            if let match = normalized.range(of: #"^\d+(\.\d+)?"#, options: .regularExpression) {
                let numberPart = String(normalized[match])
                if let dec = Decimal(string: numberPart) {
                    let ns = NSDecimalNumber(decimal: dec)
                    let intValue = ns.intValue
                    if Decimal(intValue) == dec {
                        result.append(String(intValue))
                    } else {
                        result.append(ns.stringValue)
                    }
                }
            }
        }
        return result
    }
}
