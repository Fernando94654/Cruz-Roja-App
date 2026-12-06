import Foundation

extension Coordinate {
    // Crea la coordenada solo si llegan latitud y longitud; si falta alguna regresa nil
    init?(latitude: Double?, longitude: Double?) {
        guard let latitude, let longitude else { return nil }
        self.init(latitude: latitude, longitude: longitude)
    }
}
