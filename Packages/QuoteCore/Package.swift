// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuoteCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "QuoteCore", targets: ["QuoteCore"])
    ],
    targets: [
        .target(
            name: "QuoteCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "QuoteCoreTests",
            dependencies: ["QuoteCore"],
            resources: [
                .copy("Fixtures/quote_calculator_vectors.tsv"),
                .copy("Fixtures/catalog_fontaneria.sample.json"),
                .copy("Fixtures/parser_cases_fontaneria.json"),
                .copy("Fixtures/catalog_albanileria.sample.json"),
                .copy("Fixtures/parser_cases_albanileria.json"),
                .copy("Fixtures/catalog_electricidad.sample.json"),
                .copy("Fixtures/parser_cases_electricidad.json")
            ]
        )
    ]
)
