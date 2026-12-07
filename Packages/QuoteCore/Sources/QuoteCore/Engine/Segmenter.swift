import Foundation

enum Segmenter {
    /// Divide el texto en segmentos candidatos a línea.
    /// Separadores fuertes: coma, punto y coma, salto de línea, '+', " más ".
    /// " y " se resuelve por hipótesis usando `confidence` (media de confianza de los segmentos).
    static func split(_ text: String, confidence: ([String]) -> Double) -> [String] {
        let strong = splitStrong(text)
        var result: [String] = []
        for segment in strong {
            result.append(contentsOf: resolveY(segment, confidence: confidence))
        }
        return result.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func splitStrong(_ text: String) -> [String] {
        // Protect decimal commas: digit,digit should not split
        let protected = protectDecimalCommas(text)
        // Also handle " más " as word separator
        let withMas = protected.replacingOccurrences(
            of: #"(?<=\s)más(?=\s)"#,
            with: "\n",
            options: .regularExpression
        )
        let parts = withMas.components(separatedBy: CharacterSet(charactersIn: ";\n+"))
            .flatMap { $0.components(separatedBy: ",") }
            .map { restoreDecimalCommas($0) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts
    }

    private static func resolveY(_ segment: String, confidence: ([String]) -> Double) -> [String] {
        // Only split on " y " surrounded by spaces.
        let parts = splitOnY(segment)
        guard parts.count > 1 else { return [segment] }

        let joinedScore = confidence([segment])
        let splitScore = confidence(parts)
        // En empate, separado.
        if splitScore >= joinedScore {
            return parts
        }
        return [segment]
    }

    private static func splitOnY(_ segment: String) -> [String] {
        // Split on " y " (case insensitive) but not inside numbers like "tres y medio"/"treinta y dos"
        // We handle numeric "y" by checking: if the "y" joins two number-words, don't split.
        let tokens = segment.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard tokens.count >= 3 else { return [segment] }

        var result: [String] = []
        var current: [String] = []

        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            if token.lowercased() == "y", !current.isEmpty, i + 1 < tokens.count {
                let left = current.last!.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es_ES"))
                let right = tokens[i + 1].lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "es_ES"))
                if isNumericConnector(left: left, right: right) {
                    current.append(token)
                    i += 1
                    continue
                }
                // split here
                result.append(current.joined(separator: " "))
                current = []
                i += 1
                continue
            }
            current.append(token)
            i += 1
        }
        if !current.isEmpty { result.append(current.joined(separator: " ")) }
        return result.count > 1 ? result : [segment]
    }

    private static func isNumericConnector(left: String, right: String) -> Bool {
        let tens: Set<String> = ["veinte", "treinta", "cuarenta", "cincuenta", "sesenta", "setenta", "ochenta", "noventa"]
        let units: Set<String> = ["uno", "una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve"]
        let fraction: Set<String> = ["medio", "media"]
        // "treinta y dos"
        if tens.contains(left) && units.contains(right) { return true }
        // "tres y medio" / "dos y media"
        let numberWords: Set<String> = tens.union(units).union(["diez", "once", "doce", "trece", "catorce", "quince", "dieciseis", "diecisiete", "dieciocho", "diecinueve", "cien", "ciento"])
        if numberWords.contains(left) && fraction.contains(right) { return true }
        return false
    }

    private static let decimalCommaPlaceholder = "\u{0000}DECIMAL_COMMA\u{0000}"

    private static func protectDecimalCommas(_ text: String) -> String {
        text.replacingOccurrences(of: #"(\d),(\d)"#, with: "$1\(decimalCommaPlaceholder)$2", options: .regularExpression)
    }

    private static func restoreDecimalCommas(_ text: String) -> String {
        text.replacingOccurrences(of: decimalCommaPlaceholder, with: ",")
    }
}
