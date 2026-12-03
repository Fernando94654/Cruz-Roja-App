import SwiftUI

/// Report review, sending and the call to Cruz Roja.
struct SummaryView: View {
    let viewModel: EmergencyReportViewModel
    @Environment(\.openURL) private var openURL
    @State private var showsCalm = false

    private var report: EmergencyReport { viewModel.report }

    var body: some View {
        List {
            if viewModel.isSent {
                Section("Seguimiento") {
                    trackingStep("Reporte recibido", "Guardado en Cruz Roja", done: true)
                    trackingStep("Llamada a Cruz Roja", PhoneNumber.formatted(viewModel.cruzRojaPhone), done: true)
                    trackingStep("Unidad en camino", "Ambulancia 214 · ≈ 8 min", done: false)
                }

                Section {
                    Button(action: callCruzRoja) {
                        Label("Llamar a Cruz Roja (\(PhoneNumber.formatted(viewModel.cruzRojaPhone)))", systemImage: "phone.fill")
                    }
                }

                Section {
                    NavigationLink(value: EmergencyRoute.firstAid) {
                        Label("Ver instrucciones de primeros auxilios", systemImage: "bandage")
                    }
                    NavigationLink(value: EmergencyRoute.cprCoach) {
                        Label("Coach de RCP con la cámara", systemImage: "camera.viewfinder")
                    }
                }

                // Quien pide ayuda suele estar en panico; se ofrece Calma mientras llega la ambulancia
                Section {
                    Button { showsCalm = true } label: {
                        Label("¿Nervioso? Respira conmigo mientras llega la ambulancia", systemImage: "wind")
                    }
                }
            }

            Section("Resumen para el operador") {
                Text(viewModel.summary)
                    .fontWeight(.medium)
            }

            Section {
                row("Para", viewModel.patientDescription)
                row("Motivo", report.reason)
                row("Lesionados", "\(report.injuredCount)")
                row("Lesión principal", report.injury)
                row("Lugar", report.place)
                row("Estado mental", report.mentalState)
                row("Respiración", report.breathing)
                row("Color de piel", report.skin)
                row("Referencia", report.reference)
                row("Ubicación", viewModel.location?.address ?? "Ubicación no disponible")
            } header: {
                Text("Detalle del reporte")
            } footer: {
                Text("Generado a partir de lo que escribiste o dictaste. Revisa que esté correcto.")
            }

            if !viewModel.isSent {
                Section {
                    Button {
                        Task {
                            // iOS asks to confirm the call, so the person taps Call; the simulator ignores it
                            if await viewModel.send() { callCruzRoja() }
                        }
                    } label: {
                        Text(viewModel.isSending ? "Enviando…" : "Enviar a Cruz Roja")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(viewModel.isSending || viewModel.location == nil)
                    .listRowBackground(Color.brandRed)
                    if viewModel.location == nil {
                        Text("Vuelve al reporte y activa la ubicación del teléfono para poder enviarlo.")
                            .font(.footnote)
                            .foregroundStyle(Color.brandRed)
                    }
                }
            }
        }
        .animation(.default, value: viewModel.isSent)
        .navigationTitle(viewModel.isSent ? "Reporte enviado" : "Revisar reporte")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showsCalm) { CalmView() }
        .errorAlert("No se pudo enviar", message: viewModel.errorMessage) { viewModel.errorMessage = nil }
    }

    private func callCruzRoja() {
        if let url = viewModel.callURL { openURL(url) }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value.isEmpty ? "—" : value)
    }

    private func trackingStep(_ title: String, _ detail: String, done: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle.dotted")
                .font(.title3)
                .foregroundStyle(done ? Color.primary : Color.brandRed)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(title).font(.body.weight(done ? .regular : .semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Listo" : "En curso")
    }
}

#Preview {
    let container = AppContainer.preview
    NavigationStack { SummaryView(viewModel: container.makeEmergencyReportViewModel(report: container.demoReport())) }
}
