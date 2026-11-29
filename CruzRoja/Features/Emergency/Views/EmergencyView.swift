import MapKit
import SwiftUI

/// Main emergency screen with the report button.
struct EmergencyView: View {
    let container: AppContainer
    // False in simple mode: a tap starts the report instead of a 3-second hold
    let requiresHold: Bool
    @State private var path: [EmergencyRoute]
    @State private var reportViewModel: EmergencyReportViewModel
    @State private var showsCountdown = DemoMode.isActive("countdown")
    @State private var isPressing = false
    @State private var showsConfirmation = DemoMode.isActive("confirm")
    @State private var showsCalm = false
    @Environment(\.dynamicTypeSize) private var typeSize

    init(container: AppContainer, requiresHold: Bool = true) {
        self.container = container
        self.requiresHold = requiresHold
        _path = State(initialValue: Self.demoPath)
        let prefilled = DemoMode.isActive("report", "vitals", "summary", "sent", "firstaid", "guide")
        _reportViewModel = State(initialValue: container.makeEmergencyReportViewModel(
            report: prefilled ? container.demoReport() : EmergencyReport(),
            shareURL: DemoMode.isActive("sent") ? "http://localhost:8000/r/demo" : nil
        ))
        // These demos open the first-aid screens without sending a report
        if DemoMode.isActive("firstaid", "guide") { container.ambulance.request() }
    }

    private static var demoPath: [EmergencyRoute] {
        switch DemoMode.current {
        case "report", "vitals": [.report]
        case "summary", "sent": [.report, .summary]
        case "firstaid": [.report, .summary, .firstAid]
        case "guide": [.report, .summary, .firstAid, .guide(FirstAidGuide.bundled[0])]
        default: []
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let location = reportViewModel.location {
                            Label("Ubicación exacta, ±\(location.accuracyMeters) m", systemImage: "location.fill")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.gray.opacity(0.12), in: Capsule())

                            Map(initialPosition: .region(MKCoordinateRegion(
                                center: CLLocationCoordinate2D(location.coordinate),
                                span: MKCoordinateSpan(latitudeDelta: 0.006, longitudeDelta: 0.006)))) {
                                Marker("Tú", coordinate: CLLocationCoordinate2D(location.coordinate))
                                    .tint(.black)
                            }
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Mapa con tu ubicación")

                            Text(location.address)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Label(reportViewModel.isLocating ? "Obteniendo ubicación…" : "Ubicación no disponible",
                                  systemImage: "location.slash")
                                .font(.subheadline.weight(.medium))
                            Text("Activa la ubicación del teléfono antes de enviar el reporte.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    reportButton

                    Label("Antes de enviar te pediremos confirmar y tendrás 5 segundos para cancelar.", systemImage: "hand.raised")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    quickHelp
                }
                .padding()
            }
            .navigationTitle("Emergencia")
            .task { await reportViewModel.locate() }
            .emergencyDestinations(report: reportViewModel, container: container)
        }
        .alert("¿Reportar una emergencia?", isPresented: $showsConfirmation) {
            Button("Cancelar", role: .cancel) {}
            Button("Sí, reportar", role: .destructive) { showsCountdown = true }
        } message: {
            Text("Se enviará tu ubicación exacta a Cruz Roja.")
        }
        .fullScreenCover(isPresented: $showsCalm) { CalmView() }
        // Abre Calma cuando se pide desde Siri o Atajos
        .onChange(of: CalmLauncher.shared.isPending, initial: true) {
            if CalmLauncher.shared.consume() { showsCalm = true }
        }
        .fullScreenCover(isPresented: $showsCountdown) {
            CountdownView {
                showsCountdown = false
                path = [.report]
            }
        }
    }

    // What helps right now without sending a report: the guides, the CPR coach and guided breathing (Features/Calm).
    // Side by side so they show without scrolling, stacked when the text is large
    private var quickHelp: some View {
        let isCompact = typeSize < .xLarge
        let layout = isCompact ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
        return layout {
            NavigationLink(value: EmergencyRoute.firstAid) {
                QuickHelpLabel(title: "Primeros auxilios", systemImage: "bandage", isCompact: isCompact)
            }
            NavigationLink(value: EmergencyRoute.cprCoach) {
                QuickHelpLabel(title: "Coach de RCP", systemImage: "camera.viewfinder", isCompact: isCompact)
            }
            Button { showsCalm = true } label: {
                QuickHelpLabel(title: "Necesito calmarme", systemImage: "wind", isCompact: isCompact)
            }
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
    }

    // Held down for 3 seconds to avoid accidental reports, or tapped in simple mode;
    // both open the confirmation and the 5-second countdown
    private var reportButton: some View {
        Group {
            if requiresHold {
                reportButtonLabel
                    .onLongPressGesture(minimumDuration: 3, maximumDistance: 40) {
                        isPressing = false
                        showsConfirmation = true
                    } onPressingChanged: { pressing in
                        withAnimation(pressing ? .linear(duration: 3) : .easeOut(duration: 0.2)) {
                            isPressing = pressing
                        }
                    }
            } else {
                Button { showsConfirmation = true } label: { reportButtonLabel }
                    .buttonStyle(.plain)
            }
        }
        // VoiceOver and Switch Control users can't hold for 3 seconds; their activation opens the same confirmation
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Reportar emergencia")
        .accessibilityHint("Te pediremos confirmar y tendrás 5 segundos para cancelar antes de enviar tu ubicación.")
        .accessibilityAction { showsConfirmation = true }
        .sensoryFeedback(.warning, trigger: showsConfirmation)
    }

    private var reportButtonLabel: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
            Text("Reportar emergencia")
                .font(.brand(24))
            Text(requiresHold ? (isPressing ? "Sigue presionando…" : "Mantén presionado 3 segundos") : "Toca para reportar")
                .font(.subheadline)
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 200)
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                Color.brandRed
                GeometryReader { geo in
                    Color.black.opacity(0.25)
                        .frame(width: isPressing ? geo.size.width : 0)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .scaleEffect(isPressing ? 0.97 : 1)
    }
}

/// Shortcut on the emergency screen: icon over the title, or icon beside it when stacked.
private struct QuickHelpLabel: View {
    let title: String
    let systemImage: String
    let isCompact: Bool

    var body: some View {
        let layout = isCompact ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(Color.brandRed)
            Text(title)
                .font(isCompact ? .footnote.weight(.medium) : .body.weight(.medium))
                .multilineTextAlignment(isCompact ? .center : .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity, alignment: isCompact ? .center : .leading)
        .background(.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// Five-second countdown to cancel before reporting.
struct CountdownView: View {
    var onFinish: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var seconds = 5

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Text("Enviando reporte en")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text("\(seconds)")
                .font(.brand(110))
                .foregroundStyle(.white)
                .frame(width: 210, height: 210)
                .background(Color.brandRed, in: Circle())
                .contentTransition(.numericText())
                .accessibilityLabel("\(seconds) segundos")
                .accessibilityAddTraits(.updatesFrequently)
            Text("Se compartirá tu ubicación con Cruz Roja")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                dismiss()
            } label: {
                Text("Cancelar")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            Text("¿Fue un error? Cancela antes de que termine.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
        .task {
            if DemoMode.isActive("countdown") { seconds = 3; return } // fixed for the screenshot
            while seconds > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                withAnimation { seconds -= 1 }
            }
            onFinish()
        }
    }
}

#Preview {
    EmergencyView(container: .preview)
}
