import SwiftUI

// Nivel de severidad de una alerta oficial, con el nombre y color que se muestran en la interfaz
enum AlertSeverity: String, CaseIterable, Hashable, Sendable {
    case info
    case moderate
    case high
    case extreme

    var label: String {
        switch self {
        case .info: "Informativa"
        case .moderate: "Precaución"
        case .high: "Alerta"
        case .extreme: "Peligro"
        }
    }

    var color: Color {
        switch self {
        case .info: .blue
        case .moderate: .yellow
        case .high: .orange
        case .extreme: .red
        }
    }
}

struct OfficialAlert: Identifiable, Hashable, Sendable {
    var id = UUID()
    var source: String
    var title: String
    var message: String?
    var areaName: String
    var issuedAt: Date
    var severity: AlertSeverity = .info
    var icon = "exclamationmark.triangle.fill"
    // Centro de la zona de la alerta para el mapa; nil si el servidor no la manda
    var location: Coordinate?
}

// Los rawValue coinciden con los tipos de reporte definidos en el backend
enum CommunityReportCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case flood
    case blockedStreet = "blocked_street"
    case fallenTree = "fallen_tree"
    case powerOutage = "power_outage"
    case fire
    case trafficLight = "traffic_light"
    case accident
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .flood: "Inundación"
        case .blockedStreet: "Calle bloqueada"
        case .fallenTree: "Árbol caído"
        case .powerOutage: "Apagón"
        case .fire: "Incendio"
        case .trafficLight: "Semáforo"
        case .accident: "Accidente"
        case .other: "Otro"
        }
    }

    // Icono del pin en el mapa
    var icon: String {
        switch self {
        case .flood: "drop.fill"
        case .blockedStreet: "xmark.octagon.fill"
        case .fallenTree: "tree.fill"
        case .powerOutage: "bolt.slash.fill"
        case .fire: "flame.fill"
        case .trafficLight: "lightbulb.slash.fill"
        case .accident: "car.fill"
        case .other: "exclamationmark.circle.fill"
        }
    }
}

struct CommunityReport: Identifiable, Hashable, Sendable {
    var id = UUID()
    var category: CommunityReportCategory
    var title: String
    var confirmations: Int
    var confirmedByMe = false
    var expiresAt: Date
    var flags = 0
    var flaggedByMe = false
    var isMine = false
    // Donde se publico (redondeado a ~100 m por el servidor); nil si no hay ubicacion
    var location: Coordinate?

    static let confirmationThreshold = 3
    static let flagThreshold = 3

    var isConfirmed: Bool {
        confirmations >= Self.confirmationThreshold
    }

    // Cada usuario tiene un solo voto: al confirmar se elimina su marca de falso y viceversa
    mutating func setConfirmed(_ value: Bool) {
        if value != confirmedByMe {
            confirmations += value ? 1 : -1
            confirmedByMe = value
        }
        if value { setFlagged(false) }
    }

    mutating func setFlagged(_ value: Bool) {
        if value != flaggedByMe {
            flags += value ? 1 : -1
            flaggedByMe = value
        }
        if value { setConfirmed(false) }
    }
}

// Datos de ejemplo que usan el servicio de prueba y los previews
extension OfficialAlert {
    static func samples(now: Date = Date()) -> [OfficialAlert] {
        [
            OfficialAlert(source: "Protección Civil NL",
                          title: "Lluvia intensa en tu zona",
                          message: "Evita cruzar calles inundadas y mantente en un lugar seguro.",
                          areaName: "Monterrey",
                          issuedAt: now.addingTimeInterval(-20 * 60),
                          severity: .high,
                          icon: "cloud.heavyrain.fill",
                          location: Coordinate(latitude: 25.6866, longitude: -100.3161)),
            OfficialAlert(source: "SMN",
                          title: "Lluvias intensas en el área metropolitana",
                          areaName: "San Nicolás",
                          issuedAt: now.addingTimeInterval(-2 * 3600),
                          severity: .moderate,
                          icon: "cloud.heavyrain.fill",
                          location: Coordinate(latitude: 25.7445, longitude: -100.2985)),
            OfficialAlert(source: "SMN",
                          title: "Tormenta eléctrica",
                          areaName: "Apodaca",
                          issuedAt: now.addingTimeInterval(-45 * 60),
                          severity: .extreme,
                          icon: "cloud.bolt.rain.fill",
                          location: Coordinate(latitude: 25.7810, longitude: -100.1880)),
        ]
    }
}

extension CommunityReport {
    static func samples(now: Date = Date()) -> [CommunityReport] {
        [
            CommunityReport(category: .flood, title: "Calle inundada a 400 m",
                            confirmations: 6, expiresAt: now.addingTimeInterval(3 * 3600),
                            location: Coordinate(latitude: 25.655, longitude: -100.293)),
            CommunityReport(category: .trafficLight, title: "Semáforo apagado en el cruce",
                            confirmations: 2, expiresAt: now.addingTimeInterval(2 * 3600),
                            location: Coordinate(latitude: 25.648, longitude: -100.282)),
            CommunityReport(category: .fallenTree, title: "Árbol bloqueando un carril",
                            confirmations: 1, expiresAt: now.addingTimeInterval(2 * 3600), flags: 2,
                            location: Coordinate(latitude: 25.660, longitude: -100.300)),
        ]
    }
}
