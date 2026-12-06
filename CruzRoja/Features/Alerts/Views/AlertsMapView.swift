import MapKit
import SwiftUI

// US-29: muestra las alertas oficiales y los reportes de vecinos como pines en un mapa.
// Usa los mismos datos y filtros que la lista; al tocar un pin aparece su detalle abajo.
struct AlertsMapView: View {
    @Bindable var viewModel: AlertsViewModel
    // .automatic acomoda la camara para que se vean todos los pines
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position, selection: $viewModel.selectedPinID) {
            UserAnnotation()
            ForEach(viewModel.mapPins) { pin in
                if let location = pin.location {
                    Marker(pin.title, systemImage: pin.icon, coordinate: CLLocationCoordinate2D(location))
                        .tint(color(of: pin))
                        .tag(pin.id)
                }
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                if let error = viewModel.errorMessage {
                    notice(error, icon: "exclamationmark.triangle.fill", color: .orange)
                }
                legend
                if viewModel.itemsWithoutLocation > 0 {
                    notice("\(viewModel.itemsWithoutLocation) sin ubicación: solo aparecen en la lista",
                           icon: "location.slash", color: .secondary)
                }
            }
            .padding(.horizontal)
        }
        .safeAreaInset(edge: .bottom) {
            if let pin = viewModel.selectedPin {
                detailCard(pin)
                    .padding(.horizontal)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay {
            // Sin pines no hay nada que ver en el mapa; se explica en lugar de dejarlo vacio
            if viewModel.hasLoaded && viewModel.mapPins.isEmpty {
                ContentUnavailableView("No hay alertas en el mapa",
                                       systemImage: "map",
                                       description: Text("Cuando haya alertas o reportes con ubicación aparecerán aquí."))
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(40)
            }
        }
        .animation(.default, value: viewModel.selectedPinID)
    }

    // Color del pin: las alertas oficiales usan el color de su severidad; los reportes,
    // morado mientras no se confirman y verde cuando ya los confirmaron 3 vecinos
    private func color(of pin: AlertMapPin) -> Color {
        switch pin.kind {
        case .official(let alert): alert.severity.color
        case .report(let report): report.isConfirmed ? .green : .purple
        }
    }

    // Explica que significa cada color de pin
    private var legend: some View {
        HStack(spacing: 12) {
            legendItem("Oficial", colors: [.yellow, .orange, .red])
            legendItem("Vecinos", colors: [.purple])
            legendItem("Confirmado", colors: [.green])
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Pines rojos, naranjas o amarillos son alertas oficiales, morados son reportes de vecinos y verdes reportes confirmados")
    }

    private func legendItem(_ title: String, colors: [Color]) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: -3) {
                ForEach(colors, id: \.self) { color in
                    Circle().fill(color).frame(width: 10, height: 10)
                }
            }
            Text(title)
        }
    }

    private func notice(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.caption)
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
    }

    // Tarjeta con el detalle del pin seleccionado; en los reportes se puede confirmar o marcar como falso
    private func detailCard(_ pin: AlertMapPin) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Image(systemName: pin.icon)
                    .font(.title2)
                    .foregroundStyle(color(of: pin))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(pin.title).font(.headline)
                    switch pin.kind {
                    case .official(let alert):
                        Text("\(alert.severity.label) · \(alert.source) · \(alert.areaName)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let message = alert.message {
                            Text(message).font(.subheadline)
                        }
                    case .report(let report):
                        Text("\(report.category.label) · confirmado por \(report.confirmations) vecinos")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Ubicación aproximada (100 m)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    viewModel.selectedPinID = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar detalle")
            }
            if case .report(let report) = pin.kind, !report.isMine {
                HStack {
                    Button {
                        Task { await viewModel.toggleConfirmation(report) }
                    } label: {
                        Label(report.confirmedByMe ? "Confirmaste" : "Confirmar",
                              systemImage: report.confirmedByMe ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .tint(report.confirmedByMe ? .green : .primary)
                    Button {
                        Task { await viewModel.toggleFalseFlag(report) }
                    } label: {
                        Label(report.flaggedByMe ? "Quitar marca" : "Es falso",
                              systemImage: report.flaggedByMe ? "flag.slash" : "flag")
                    }
                    .tint(report.flaggedByMe ? .orange : .primary)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

#Preview {
    let viewModel = AppContainer.preview.makeAlertsViewModel()
    AlertsMapView(viewModel: viewModel)
        .task { await viewModel.load() }
}
