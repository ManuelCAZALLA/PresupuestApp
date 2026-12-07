import Foundation

struct MatchDecision: Sendable, Equatable {
    let candidates: [MatchCandidate]
    let status: MatchStatus
}

enum Matcher {
    static let autoThreshold: Double = 0.80
    static let ambiguityThreshold: Double = 0.45
    static let autoMargin: Double = 0.10
    static let maxCandidates = 3

    static func decide(scored: [ScoredCandidate]) -> MatchDecision {
        let top = Array(scored.prefix(maxCandidates))
        guard let best = top.first else {
            return MatchDecision(candidates: [], status: .none)
        }

        let secondScore = top.count > 1 ? top[1].score : 0.0
        let margin = best.score - secondScore
        let candidates = top.map { MatchCandidate(item: $0.item, score: $0.score) }

        if best.score >= autoThreshold, margin >= autoMargin, !best.hasNumberConflict {
            return MatchDecision(candidates: candidates, status: .auto)
        }

        if best.score >= ambiguityThreshold {
            return MatchDecision(candidates: candidates, status: .ambiguous)
        }

        return MatchDecision(candidates: candidates, status: .none)
    }
}
