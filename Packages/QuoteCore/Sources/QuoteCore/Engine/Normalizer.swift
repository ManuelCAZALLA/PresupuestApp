import Foundation

public enum Normalizer {
    /// Normaliza texto para comparación: minúsculas, sin tildes, espacios unificados,
    /// coma decimal → punto, sin signos salvo '+' y ','.
    /// No elimina palabras vacías ni verbos (eso es solo para puntuar).
    public static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
        var result = folded.lowercased()
        result = normalizeUnitTokens(in: result)
        // Preservar dígitos, letras, espacios, + y coma y punto (punto/coma decimal los tratamos después por contexto)
        // Reemplazar cualquier otra cosa por espacio.
        result = result.replacingOccurrences(
            of: "[^\\p{L}\\p{N}+,. ]+",
            with: " ",
            options: .regularExpression
        )
        result = result.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Normaliza para puntuar: aplica `normalize` y además elimina palabras vacías y verbos de orden.
    public static func normalizeForScoring(_ text: String, stopwords: Stopwords) -> String {
        let base = normalize(text)
        let tokens = base.split(separator: " ").map(String.init)
        let filtered = tokens.filter { !stopwords.contains($0) }.map(singularize)
        return filtered.joined(separator: " ")
    }

    /// Singularización simple en español para mejorar coincidencias.
    static func singularize(_ token: String) -> String {
        if token.count <= 3 { return token }
        let invariant: Set<String> = ["tres", "seis", "dos", "mes", "gas", "pais", "mas", "res", "bus", "luz", "dies", "diez"]
        if invariant.contains(token) { return token }
        if token.hasSuffix("ces") && token.count > 4 {
            return String(token.dropLast(3)) + "z"
        }
        if token.hasSuffix("es") && token.count > 4 {
            // Drop "es" for common consonant+es plurals: interruptores, paredes, imanes, relojes...
            let dropEsEndings = ["ores", "ares", "eres", "ires", "ures", "ones", "anes", "enes", "ines", "unes", "ales", "eles", "iles", "oles", "ules", "rdes", "ntes", "ces", "jes"]
            if dropEsEndings.contains(where: { token.hasSuffix($0) }) {
                return String(token.dropLast(2))
            }
            // Otherwise drop just "s": enchufes->enchufe, simples->simple, dobles->doble
            return String(token.dropLast())
        }
        if token.hasSuffix("s") && token.count > 3 {
            return String(token.dropLast())
        }
        return token
    }

    /// Convierte formas de unidades escritas a tokens canónicos.
    static func normalizeUnitTokens(in text: String) -> String {
        var result = text
        // Orden importa: formas largas antes.
        let replacements: [(String, String)] = [
            ("metros cubicos", "m3"),
            ("metro cubico", "m3"),
            ("metros cuadrados", "m2"),
            ("metro cuadrado", "m2"),
            ("metros cuadrado", "m2"),
            ("metro cuadrados", "m2"),
            ("centimetros", "cm"),
            ("centimetro", "cm"),
            ("metros", "m"),
            ("metro", "m"),
            ("m³", "m3"),
            ("m3", "m3"),
            ("m²", "m2"),
            ("m2", "m2"),
            ("horas", "h"),
            ("hora", "h")
        ]
        for (from, to) in replacements {
            result = replaceWholeWord(from, with: to, in: result)
        }
        return result
    }

    private static func replaceWholeWord(_ word: String, with replacement: String, in text: String) -> String {
        let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }
}
