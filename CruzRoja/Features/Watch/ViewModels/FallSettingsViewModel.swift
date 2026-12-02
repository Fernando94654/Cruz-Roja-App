import Observation
import UserNotifications

@MainActor
@Observable
final class FallSettingsViewModel {
    private(set) var pushMessage: String?

    private let relay: FallRelay

    init(relay: FallRelay) {
        self.relay = relay
    }

    var isSharing: Bool {
        get { relay.isSharing }
        set { relay.setSharing(newValue) }
    }

    // What happened with my last fall, hidden while sharing is off
    var statusMessage: String? {
        guard relay.isSharing else { return nil }
        return switch relay.status {
        case .sent(recipients: 0): "El aviso se guardó. Tu círculo todavía no tiene familiares."
        case .sent: "Aviso disponible para tu círculo familiar."
        case .late: "Este aviso quedó fuera del plazo de envío."
        case .waiting: "Aviso pendiente. Se reintentará al abrir Enlace Vital."
        case nil: nil
        }
    }

    // The push token is already sent when you sign in, this only asks permission to show them
    func enablePush() async {
        let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        pushMessage = allowed
            ? "Notificaciones activadas en este iPhone."
            : "Permite las notificaciones de Enlace Vital en Configuración."
    }
}
