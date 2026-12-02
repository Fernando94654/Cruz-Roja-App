import Foundation

extension String {
    // "hace 2 minutos" -> "Hace 2 minutos"
    var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }
}
