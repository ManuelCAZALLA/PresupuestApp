import Foundation

/// Tabla de sinónimos por grupos. Carga desde JSON (contrato del motor).
public struct SynonymTable: Sendable, Equatable {
    /// Palabra normalizada -> forma canónica (representante del grupo).
    private let canonicalByWord: [String: String]
    /// Forma canónica -> todas las palabras del grupo (normalizadas).
    private let groupByCanonical: [String: Set<String>]

    public init(groups: [[String]] = []) {
        var canonicalByWord: [String: String] = [:]
        var groupByCanonical: [String: Set<String>] = [:]
        for group in groups {
            let normalized = group.map { Normalizer.normalize($0) }.filter { !$0.isEmpty }
            guard let canonical = normalized.first else { continue }
            var members = Set(normalized)
            members.insert(canonical)
            groupByCanonical[canonical, default: []].formUnion(members)
            for word in members {
                canonicalByWord[word] = canonical
            }
        }
        self.canonicalByWord = canonicalByWord
        self.groupByCanonical = groupByCanonical
    }

    /// Devuelve la forma canónica de una palabra/frase normalizada, o ella misma si no tiene sinónimo.
    public func canonical(for normalized: String) -> String {
        canonicalByWord[normalized] ?? normalized
    }

    /// Indica si dos textos normalizados son sinónimos (misma forma canónica).
    public func areSynonyms(_ lhs: String, _ rhs: String) -> Bool {
        let a = canonical(for: lhs)
        let b = canonical(for: rhs)
        return a == b
    }

    /// Expande un token a sus sinónimos conocidos (incluyéndose).
    public func equivalents(for normalized: String) -> Set<String> {
        let canonical = canonical(for: normalized)
        return groupByCanonical[canonical] ?? [normalized]
    }
}
