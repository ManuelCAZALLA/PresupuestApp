import Foundation
import Testing
@testable import QuoteCore

struct ParserEvaluationTests {

    // MARK: - Fixture models

    private struct CatalogFixture: Decodable {
        struct ItemFixture: Decodable {
            let id: String
            let name: String
            let aliases: [String]
            let unit: String
            let price: Decimal
            let kind: String
            let category: String?
        }
        let items: [ItemFixture]
        let synonyms: [[String]]
    }

    private struct CasesFixture: Decodable {
        let cases: [CaseFixture]
    }

    private struct CaseFixture: Decodable {
        let id: String
        let input: String
        let expect: [ExpectedLine]
    }

    private struct ExpectedLine: Decodable {
        let item: String?
        let qty: Decimal?
        let status: String?
        let statusIn: [String]?
        let candidatesInclude: [String]?
        let mustNotAuto: [String]?
        let assumedQuantity: Bool?
        let unit: String?
    }

    private struct Metrics {
        var autoCorrect = 0
        var autoTotal = 0
        var autoIncorrect = 0
        var ambiguousExpected = 0
        var ambiguousCorrect = 0
        var noneExpected = 0
        var noneCorrect = 0
        var totalExpectedLines = 0

        var autoPrecision: Double { autoTotal == 0 ? 1 : Double(autoCorrect) / Double(autoTotal) }
        var falseAutoRate: Double { totalExpectedLines == 0 ? 0 : Double(autoIncorrect) / Double(totalExpectedLines) }
        var ambiguousRecall: Double { ambiguousExpected == 0 ? 1 : Double(ambiguousCorrect) / Double(ambiguousExpected) }
        var noneAccuracy: Double { noneExpected == 0 ? 1 : Double(noneCorrect) / Double(noneExpected) }
    }

    // MARK: - Evaluation

    @Test func fontaneriaFixturesMeetM2Thresholds() throws {
        try assertMeetsThresholds(catalogName: "catalog_fontaneria.sample", casesName: "parser_cases_fontaneria", label: "fontaneria")
    }

    @Test func albanileriaFixturesMeetM2Thresholds() throws {
        try assertMeetsThresholds(catalogName: "catalog_albanileria.sample", casesName: "parser_cases_albanileria", label: "albanileria")
    }

    @Test func electricidadFixturesMeetM2Thresholds() throws {
        try assertMeetsThresholds(catalogName: "catalog_electricidad.sample", casesName: "parser_cases_electricidad", label: "electricidad")
    }

    private func assertMeetsThresholds(catalogName: String, casesName: String, label: String) throws {
        let metrics = try evaluate(catalogName: catalogName, casesName: casesName)

        print("Parser metrics (\(label)):")
        print("  autoPrecision:  \(pct(metrics.autoPrecision)) (\(metrics.autoCorrect)/\(metrics.autoTotal))")
        print("  falseAutoRate:  \(pct(metrics.falseAutoRate)) (\(metrics.autoIncorrect)/\(metrics.totalExpectedLines))")
        print("  ambiguousRecall:\(pct(metrics.ambiguousRecall)) (\(metrics.ambiguousCorrect)/\(metrics.ambiguousExpected))")
        print("  noneAccuracy:   \(pct(metrics.noneAccuracy)) (\(metrics.noneCorrect)/\(metrics.noneExpected))")

        #expect(metrics.autoPrecision >= 0.98)
        #expect(metrics.falseAutoRate <= 0.02)
        #expect(metrics.ambiguousRecall >= 0.90)
        #expect(metrics.noneAccuracy >= 1.0)
    }

    private func evaluate(catalogName: String, casesName: String) throws -> Metrics {
        let catalog = try loadCatalog(named: catalogName)
        let cases = try loadCases(named: casesName)
        let synonyms = SynonymTable(groups: catalog.synonyms)
        let numberWords = try EngineResourceLoader.defaultNumberWords()
        let stopwords = try EngineResourceLoader.defaultStopwords()
        let interpreter = RequestInterpreter(synonyms: synonyms, numberWords: numberWords, stopwords: stopwords)

        let items = catalog.items.map { fixture in
            Item(
                id: UUID(),
                name: fixture.name,
                aliases: fixture.aliases,
                unit: mapUnit(fixture.unit),
                unitPrice: fixture.price,
                vatRate: nil,
                kind: mapKind(fixture.kind),
                category: fixture.category
            )
        }
        // Keep a stable lookup by fixture id for expected matching.
        var itemByFixtureID: [String: Item] = [:]
        for (fixture, item) in zip(catalog.items, items) {
            itemByFixtureID[fixture.id] = item
        }

        var metrics = Metrics()

        for testCase in cases.cases {
            let actual = interpreter.interpret(text: testCase.input, catalog: items)
            // Evaluate by index when counts match; otherwise mark mismatches.
            let count = max(testCase.expect.count, actual.count)
            for i in 0..<count {
                guard i < testCase.expect.count else {
                    // Extra parsed line: counts as false auto if it came out auto.
                    if i < actual.count, actual[i].status == .auto {
                        metrics.autoIncorrect += 1
                        metrics.totalExpectedLines += 1
                        metrics.autoTotal += 1
                    }
                    continue
                }
                metrics.totalExpectedLines += 1
                let expected = testCase.expect[i]
                guard i < actual.count else {
                    // Missing output line
                    recordMissing(expected: expected, metrics: &metrics)
                    continue
                }
                evaluateLine(expected: expected, actual: actual[i], itemByFixtureID: itemByFixtureID, metrics: &metrics, caseID: testCase.id)
            }
        }

        return metrics
    }

    private func evaluateLine(expected: ExpectedLine, actual: ParsedLine, itemByFixtureID: [String: Item], metrics: inout Metrics, caseID: String) {
        let expectedStatus = expected.status
        let expectedStatuses = expected.statusIn ?? (expectedStatus.map { [$0] } ?? [])

        let qtyOK: Bool = {
            guard let qty = expected.qty else { return true }
            return actual.quantity == qty
        }()
        let unitOK: Bool = {
            guard let unit = expected.unit else { return true }
            return actual.spokenUnit == mapUnit(unit)
        }()
        let assumedOK: Bool = {
            guard let assumed = expected.assumedQuantity else { return true }
            return actual.quantityWasAssumed == assumed
        }()
        let baseMatch = qtyOK && unitOK && assumedOK

        // Auto expectation with specific item.
        if let expectedItemID = expected.item {
            let matchesItem = actual.candidates.first?.item.id == itemByFixtureID[expectedItemID]?.id
            if actual.status == .auto {
                metrics.autoTotal += 1
                if matchesItem && baseMatch && (expectedStatuses.isEmpty || expectedStatuses.contains("auto")) {
                    metrics.autoCorrect += 1
                } else {
                    metrics.autoIncorrect += 1
                    print("  [\(caseID)] auto incorrect: got \(actual.candidates.first?.item.name ?? "nil") qty=\(actual.quantity) assumed=\(actual.quantityWasAssumed) status=\(actual.status) expected=\(expectedItemID) qtyOK=\(qtyOK) unitOK=\(unitOK) assumedOK=\(assumedOK)")
                }
            } else if expectedStatuses.isEmpty || expectedStatuses.contains("auto") {
                // Conservative miss (not a false auto) — no increment to autoTotal.
                print("  [\(caseID)] missed auto: expected \(expectedItemID), got status=\(actual.status) top=\(actual.candidates.first?.item.name ?? "nil") score=\(String(format: "%.3f", actual.candidates.first?.score ?? 0)) qty=\(actual.quantity) assumed=\(actual.quantityWasAssumed)")
            }
            return
        }

        // Ambiguous expectation.
        if expectedStatus == "ambiguous" || (expectedStatuses.contains("ambiguous") && !expectedStatuses.contains("auto")) {
            metrics.ambiguousExpected += 1
            let candidateIDs = Set(actual.candidates.compactMap { candidate in
                itemByFixtureID.first(where: { $0.value.id == candidate.item.id })?.key
            })
            let required = expected.candidatesInclude ?? []
            let includesAll = required.allSatisfy { candidateIDs.contains($0) }
            let statusOK = expectedStatuses.isEmpty ? actual.status == .ambiguous : expectedStatuses.contains(actual.status.rawValue)
            if includesAll && statusOK && baseMatch {
                metrics.ambiguousCorrect += 1
            } else {
                print("  [\(caseID)] ambiguous miss: status=\(actual.status) candidates=\(actual.candidates.map { "\($0.item.name)(\(String(format: "%.2f", $0.score)))" }) qty=\(actual.quantity)")
            }
            if actual.status == .auto {
                metrics.autoTotal += 1
                metrics.autoIncorrect += 1
            }
            return
        }

        // None expectation.
        if expectedStatus == "none" {
            metrics.noneExpected += 1
            let acceptable = actual.status != .auto
            if acceptable && baseMatch {
                metrics.noneCorrect += 1
            } else {
                print("  [\(caseID)] none miss: status=\(actual.status) top=\(actual.candidates.first?.item.name ?? "nil") score=\(String(format: "%.3f", actual.candidates.first?.score ?? 0)) qty=\(actual.quantity)")
            }
            if actual.status == .auto {
                metrics.autoTotal += 1
                metrics.autoIncorrect += 1
            }
            return
        }

        // statusIn / mustNotAuto (e.g. c13).
        if let mustNotAuto = expected.mustNotAuto, actual.status == .auto {
            let topFixtureID = itemByFixtureID.first(where: { $0.value.id == actual.candidates.first?.item.id })?.key
            if let topFixtureID, mustNotAuto.contains(topFixtureID) {
                metrics.autoTotal += 1
                metrics.autoIncorrect += 1
                print("  [\(caseID)] mustNotAuto violated: got auto \(topFixtureID)")
            }
        } else if let statusIn = expected.statusIn, !statusIn.contains(actual.status.rawValue) {
            print("  [\(caseID)] statusIn miss: got \(actual.status.rawValue) expected one of \(statusIn)")
        }
    }

    private func recordMissing(expected: ExpectedLine, metrics: inout Metrics) {
        if expected.status == "ambiguous" { metrics.ambiguousExpected += 1 }
        if expected.status == "none" { metrics.noneExpected += 1 }
        if expected.status == "auto" || expected.item != nil {
            // missing expected auto line
        }
    }

    // MARK: - Loading

    private func loadCatalog(named name: String) throws -> CatalogFixture {
        try loadJSON(named: name)
    }

    private func loadCases(named name: String) throws -> CasesFixture {
        try loadJSON(named: name)
    }

    private func loadJSON<T: Decodable>(named name: String) throws -> T {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw NSError(domain: "ParserEvaluationTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing fixture \(name).json"])
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(T.self, from: data)
    }

    private func mapUnit(_ raw: String) -> MeasureUnit {
        switch raw {
        case "ud": return .unit
        case "m": return .meter
        case "m2": return .squareMeter
        case "m3": return .cubicMeter
        case "h": return .hour
        case "global": return .lumpSum
        default: return .unit
        }
    }

    private func mapKind(_ raw: String) -> ItemKind {
        ItemKind(rawValue: raw) ?? .other
    }

    private func pct(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100)
    }
}
