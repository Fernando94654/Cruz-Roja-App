import SwiftUI

/// A screen or section that couldn't load, with a retry button.
struct LoadErrorView: View {
    var title = "Sin conexión"
    let message: String
    var systemImage = "wifi.exclamationmark"
    let retry: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            Button("Reintentar") { Task { await retry() } }
                .buttonStyle(.bordered)
        }
    }
}

/// Shown while the screen falls back to the copy saved on the phone.
struct OfflineCopyNotice: View {
    var body: some View {
        Label("Sin conexión. Se muestra la última copia guardada.", systemImage: "wifi.slash")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
