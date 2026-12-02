import Observation
import UIKit
import WatchConnectivity

// Passes falls from my Apple Watch to my family, and turns on fall pushes for the signed-in account
@MainActor
@Observable
final class FallRelay: NSObject, WCSessionDelegate {
    // What happened with my last fall
    enum Status {
        case sent(recipients: Int)
        case late
        case waiting
    }

    private(set) var isSharing: Bool
    private(set) var status: Status?
    // Falls not sent yet, saved so they survive if the app closes
    @ObservationIgnored private var pending: [FallEvent]
    @ObservationIgnored private var uploadTask: Task<Void, Never>?
    @ObservationIgnored private let service: FallAlertsServicing
    @ObservationIgnored private let defaults: UserDefaults

    init(service: FallAlertsServicing, defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        isSharing = defaults.bool(forKey: Keys.sharing)
        pending = (try? JSONDecoder().decode([FallEvent].self, from: defaults.data(forKey: Keys.pending) ?? Data())) ?? []
        super.init()
    }

    // Starts listening to the Watch, called once at launch
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        uploadPending()
    }

    func setSharing(_ isSharing: Bool) {
        self.isSharing = isSharing
        defaults.set(isSharing, forKey: Keys.sharing)
        status = nil
        if !isSharing {
            uploadTask?.cancel()
            save([])
        }
    }

    // Pushes go to whoever is signed in; signing out also stops sharing my falls
    func sessionChanged(isSignedIn: Bool) {
        if isSignedIn {
            UIApplication.shared.registerForRemoteNotifications()
        } else {
            UIApplication.shared.unregisterForRemoteNotifications()
            setSharing(false)
        }
    }

    func registerPushToken(_ token: Data) {
        Task { try? await service.registerDevice(token: token) }
    }

    func uploadPending() {
        guard uploadTask == nil, isSharing, !pending.isEmpty else { return }
        let app = UIApplication.shared
        // Asks iOS for a few more seconds in case the phone is locked
        let background = app.beginBackgroundTask { [weak self] in self?.uploadTask?.cancel() }
        uploadTask = Task {
            defer {
                uploadTask = nil
                app.endBackgroundTask(background)
            }
            while isSharing, !Task.isCancelled, let fall = pending.first {
                do {
                    status = .sent(recipients: try await service.send(fall))
                } catch APIError.invalidData {
                    // The server only takes falls from the last 15 minutes
                    status = .late
                } catch {
                    status = .waiting
                    return
                }
                save(pending.filter { $0 != fall })
            }
        }
    }

    private func receive(_ fall: FallEvent) {
        guard isSharing else { return }
        save(pending + [fall])
        uploadPending()
    }

    private func save(_ falls: [FallEvent]) {
        pending = falls
        defaults.set(try? JSONEncoder().encode(falls), forKey: Keys.pending)
    }

    private enum Keys {
        static let sharing = "fall.sharing"
        static let pending = "fall.pending"
    }

    // MARK: - WCSessionDelegate

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {}

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    // Happens when the user switches to another Watch
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    // A fall sent right away, when the iPhone was nearby
    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        guard let fall = try? JSONDecoder().decode(FallEvent.self, from: messageData) else { return }
        Task { @MainActor in receive(fall) }
    }

    // A fall that waited in the queue
    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let data = userInfo[FallEvent.messageKey] as? Data else { return }
        self.session(session, didReceiveMessageData: data)
    }
}
