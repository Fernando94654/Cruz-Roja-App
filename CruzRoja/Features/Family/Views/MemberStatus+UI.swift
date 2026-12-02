import SwiftUI

extension MemberStatus {
    var text: String {
        switch self {
        case .ok: "Está bien"
        case .needHelp: "Necesita ayuda"
        case .waiting: "Sin responder"
        case .unknown: "Sin noticias"
        }
    }

    var color: Color {
        switch self {
        case .ok: .green
        case .needHelp: .brandRed
        case .waiting: .orange
        case .unknown: Color(.systemGray3)
        }
    }
}
