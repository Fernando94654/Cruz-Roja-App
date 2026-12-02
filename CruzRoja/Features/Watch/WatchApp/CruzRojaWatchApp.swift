import CoreMotion
import Observation
import SwiftUI
import WatchConnectivity
import WatchKit

@main
struct CruzRojaWatchApp: App {
    @WKApplicationDelegateAdaptor private var detector: FallDetector

    var body: some Scene {
        WindowGroup {
            FallWatchView(detector: detector)
        }
    }
}

// Gets falls from the Watch and passes them to the iPhone, which decides if the family gets them
@MainActor
@Observable
final class FallDetector: NSObject, WKApplicationDelegate, CMFallDetectionDelegate, WCSessionDelegate {
    private(set) var isAvailable = false
    private(set) var authorization = CMAuthorizationStatus.notDetermined
    @ObservationIgnored private var manager: CMFallDetectionManager?
    // Falls waiting for the connection to the iPhone
    @ObservationIgnored private var pending: [FallEvent] = []

    func applicationDidFinishLaunching() {
        WCSession.default.delegate = self
        WCSession.default.activate()

        // Only builds signed with Apple's fall detection entitlement
        #if FALL_DETECTION
        if CMFallDetectionManager.isAvailable {
            let manager = CMFallDetectionManager()
            manager.delegate = self
            self.manager = manager
            isAvailable = true
            authorization = manager.authorizationStatus
        }
        #endif
    }

    func authorize() {
        manager?.requestAuthorization { status in
            Task { @MainActor in self.authorization = status }
        }
    }

    nonisolated func fallDetectionManagerDidChangeAuthorization(_ manager: CMFallDetectionManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorization = status }
    }

    nonisolated func fallDetectionManager(
        _ manager: CMFallDetectionManager, didDetect event: CMFallDetectionEvent,
        completionHandler handler: @escaping @Sendable () -> Void
    ) {
        // Only falls the person confirmed or didn't answer
        let resolution: FallEvent.Resolution? = switch event.resolution {
        case .confirmed: .confirmed
        case .unresponsive: .unresponsive
        default: nil
        }
        guard let resolution else {
            handler()
            return
        }
        let fall = FallEvent(detectedAtMS: Int64(event.date.timeIntervalSince1970 * 1000), resolution: resolution)
        Task { @MainActor in
            pending.append(fall)
            sendPending()
            handler()
        }
    }

    // Fake fall to try the whole flow without Apple's entitlement
    func simulateFall() {
        pending.append(FallEvent(detectedAtMS: Int64(Date.now.timeIntervalSince1970 * 1000), resolution: .confirmed))
        sendPending()
        WKInterfaceDevice.current().play(.success)
    }

    private func sendPending() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        for fall in pending {
            guard let data = try? JSONEncoder().encode(fall) else { continue }
            // A message wakes the iPhone app right away but needs the iPhone nearby; otherwise it waits in a queue
            if session.isReachable {
                // Apple calls this off the main thread
                session.sendMessageData(data, replyHandler: nil) { @Sendable _ in
                    WCSession.default.transferUserInfo([FallEvent.messageKey: data])
                }
            } else {
                session.transferUserInfo([FallEvent.messageKey: data])
            }
        }
        pending = []
    }

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        Task { @MainActor in sendPending() }
    }
}

private struct FallWatchView: View {
    let detector: FallDetector

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Detección de caídas")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if detector.isAvailable && detector.authorization == .notDetermined {
                    Button("Dar permiso") { detector.authorize() }
                        .buttonStyle(.borderedProminent)
                }
                Button("Simular caída") { detector.simulateFall() }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .tint(Color(red: 1, green: 0.27, blue: 0.24))
    }

    private var status: LocalizedStringKey {
        guard detector.isAvailable else { return "La detección de caídas no está disponible para Enlace Vital." }
        switch detector.authorization {
        case .authorized: return "Listo. Activa los avisos en Familia en tu iPhone para avisar a tu círculo."
        case .notDetermined: return "Permite que Enlace Vital reciba los avisos de caídas de tu reloj."
        default: return "Revisa Privacidad > Detección de caídas en el reloj."
        }
    }
}
