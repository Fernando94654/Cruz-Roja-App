import Foundation

// Guarda la ultima ubicacion un minuto, asi al cargar alertas y reportes se pide una sola vez
// (CoreLocationService regresa nil si se le pide otra ubicacion mientras busca la primera)
actor RecentLocation {
    static let maxAge: TimeInterval = 60
    private var last: (coordinate: Coordinate, date: Date)?

    func coordinate(from provider: any LocationProviding & Sendable) async -> Coordinate? {
        if let last, Date().timeIntervalSince(last.date) < Self.maxAge { return last.coordinate }
        guard let coordinate = await provider.current()?.coordinate else { return nil }
        last = (coordinate, Date())
        return coordinate
    }
}
