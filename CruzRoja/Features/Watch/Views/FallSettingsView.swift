import SwiftUI

// Falls from my family, shown at the top of Familia
struct FallAlertRows: View {
    let alerts: [FallAlert]

    var body: some View {
        if !alerts.isEmpty {
            Section("Avisos de caídas") {
                ForEach(alerts) { alert in
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Posible caída de \(alert.senderName)", systemImage: "exclamationmark.triangle")
                            .font(.headline)
                            .foregroundStyle(Color.brandRed)
                        Text(alert.resolution == .confirmed
                             ? "Confirmó la caída en su Apple Watch."
                             : "Su Apple Watch registró una caída sin respuesta.")
                        Text(alert.date, format: .dateTime.day().month().hour().minute())
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}

struct FallSettingsView: View {
    @State private var viewModel: FallSettingsViewModel

    init(container: AppContainer) {
        _viewModel = State(initialValue: container.makeFallSettingsViewModel())
    }

    var body: some View {
        Form {
            Section {
                Toggle("Permitir avisos desde mi reloj", isOn: $viewModel.isSharing)
                if let status = viewModel.statusMessage {
                    Text(status).font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Abre Enlace Vital en tu Apple Watch y toca Dar permiso. Los avisos llegan a tu círculo familiar a través de este iPhone.")
            }
            Section {
                Button("Activar notificaciones en este iPhone") { Task { await viewModel.enablePush() } }
                if let message = viewModel.pushMessage {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Detección de caídas")
        .navigationBarTitleDisplayMode(.inline)
    }
}
