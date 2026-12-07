import Foundation

public enum MatchStatus: String, Sendable, Equatable, Codable {
    case auto
    case ambiguous
    case none
}

public enum ParseWarning: Sendable, Equatable {
    case unitMismatch
}

public struct MatchCandidate: Sendable, Equatable {
    public let item: Item
    public let score: Double

    public init(item: Item, score: Double) {
        self.item = item
        self.score = score
    }
}

public struct ParsedLine: Sendable, Equatable {
    public let originalText: String
    public let quantity: Decimal
    public let quantityWasAssumed: Bool
    public let spokenUnit: MeasureUnit?
    public let candidates: [MatchCandidate]
    public let status: MatchStatus
    public let warnings: [ParseWarning]

    public init(
        originalText: String,
        quantity: Decimal,
        quantityWasAssumed: Bool,
        spokenUnit: MeasureUnit?,
        candidates: [MatchCandidate],
        status: MatchStatus,
        warnings: [ParseWarning] = []
    ) {
        self.originalText = originalText
        self.quantity = quantity
        self.quantityWasAssumed = quantityWasAssumed
        self.spokenUnit = spokenUnit
        self.candidates = candidates
        self.status = status
        self.warnings = warnings
    }
}
