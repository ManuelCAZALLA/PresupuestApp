import Foundation

/// Mapa de palabras-número en español a su valor Decimal.
/// Coincidencia exacta (nunca aproximada): "cuarenta" no es "cuatro".
public struct NumberWords: Sendable, Equatable {
    private let values: [String: Decimal]

    public init(_ values: [String: Decimal] = [:]) {
        var normalized: [String: Decimal] = [:]
        for (key, value) in values {
            let k = Normalizer.normalize(key)
            if !k.isEmpty { normalized[k] = value }
        }
        self.values = normalized
    }

    public func value(for normalizedWord: String) -> Decimal? {
        values[normalizedWord]
    }

    /// Intenta parsear una secuencia de tokens (ya normalizados) como número en palabras.
    /// Devuelve (valor, tokensConsumidos) o nil.
    public func parse(tokens: [String]) -> (value: Decimal, consumed: Int)? {
        guard !tokens.isEmpty else { return nil }

        // Coloquiales compuestos primero
        if tokens.count >= 3 {
            let three = tokens[0...2].joined(separator: " ")
            if three == "un par de" { return (2, 3) }
            if three == "una docena de" { return (12, 3) }
        }
        if tokens.count >= 2 {
            let two = tokens[0...1].joined(separator: " ")
            if two == "media docena" { return (6, 2) }
            if two == "una docena" { return (12, 2) }
            if two == "un par" { return (2, 2) }
        }
        if tokens.first == "docena" { return (12, 1) }

        // "dos coma cinco" / "dos coma 5" / "tres y medio" / "tres y media"
        if tokens.count >= 3, let whole = value(for: tokens[0]) {
            if tokens[1] == "coma" {
                if let decimalPart = decimalFraction(from: Array(tokens.dropFirst(2))) {
                    return (whole + decimalPart.value, 1 + 1 + decimalPart.consumed)
                }
            }
            if tokens[1] == "y", tokens[2] == "medio" || tokens[2] == "media" {
                return (whole + Decimal(string: "0.5")!, 3)
            }
        }

        // Número compuesto: "veintiuno", "treinta y dos", "noventa y nueve", etc.
        if let direct = value(for: tokens[0]) {
            // "treinta y cuatro" (3 tokens)
            if tokens.count >= 3, tokens[1] == "y", let unit = value(for: tokens[2]), isTensWord(tokens[0]), isUnitWord(tokens[2]) {
                return (direct + unit, 3)
            }
            return (direct, 1)
        }

        // "treinta y cuatro" where first token not in map alone? shouldn't happen with our map
        return nil
    }

    private func decimalFraction(from tokens: [String]) -> (value: Decimal, consumed: Int)? {
        guard let first = tokens.first else { return nil }
        // "coma cinco" (word) or "coma 5" (digit token handled elsewhere, but just in case)
        if let digit = Int(first), digit >= 0 {
            let digits = String(digit)
            if let dec = Decimal(string: "0." + digits) { return (dec, 1) }
        }
        if let wordVal = value(for: first), wordVal >= 0, wordVal < 100 {
            // single word decimal like "cinco" -> 0.5
            let intVal = NSDecimalNumber(decimal: wordVal).intValue
            if let dec = Decimal(string: "0." + String(intVal)) { return (dec, 1) }
        }
        return nil
    }

    private func isTensWord(_ token: String) -> Bool {
        ["veinte", "treinta", "cuarenta", "cincuenta", "sesenta", "setenta", "ochenta", "noventa"].contains(token)
    }

    private func isUnitWord(_ token: String) -> Bool {
        ["uno", "una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho", "nueve"].contains(token)
    }
}
