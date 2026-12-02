import Foundation

extension String {
    /// Lowercase without accents, so "Quemó" matches the keyword "quemo".
    var foldedForMatching: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_MX")).lowercased()
    }
}
