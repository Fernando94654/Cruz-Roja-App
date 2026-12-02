import SwiftUI

enum AppTab {
    case emergency, family, alerts, learn, profile
}

struct RootView: View {
    let container: AppContainer
    @Environment(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    @State private var tab: AppTab = {
        switch DemoMode.current {
        case "family": .family
        case "alerts": .alerts
        case "learn", "lesson": .learn
        case "profile", "login": .profile
        default: .emergency
        }
    }()

    @AppStorage(SimpleMode.storageKey) private var isSimpleMode = false
    // Simple mode has no Familia tab, so a fall push opens it as a sheet
    @State private var showsFamily = false

    var body: some View {
        Group {
            if isSimpleMode || DemoMode.isActive("simple") {
                SimpleHomeView(container: container)
            } else {
                tabs
            }
        }
        .task {
            async let guides: Void = container.refreshGuides()
            async let knowledge: Void = container.refreshKnowledge()
            _ = await (guides, knowledge)
        }
        .task(id: container.session.isSignedIn) {
            container.fallRelay.sessionChanged(isSignedIn: container.session.isSignedIn)
        }
        // Retries a fall that couldn't be sent
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { container.fallRelay.uploadPending() }
        }
        .onChange(of: appDelegate.opensFamily, initial: true) { _, opens in
            guard opens else { return }
            appDelegate.opensFamily = false
            if isSimpleMode || DemoMode.isActive("simple") {
                showsFamily = true
            } else {
                tab = .family
            }
        }
        .sheet(isPresented: $showsFamily) {
            FamilyView(container: container, onClose: { showsFamily = false })
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            EmergencyView(container: container)
                .tabItem { Label("Emergencia", systemImage: "sos") }
                .tag(AppTab.emergency)
            FamilyView(container: container)
                .tabItem { Label("Familia", systemImage: "person.2") }
                .tag(AppTab.family)
            AlertsView(viewModel: container.makeAlertsViewModel())
                .tabItem { Label("Alertas", systemImage: "bell") }
                .tag(AppTab.alerts)
            LearnView(container: container)
                .tabItem { Label("Aprende", systemImage: "play.rectangle") }
                .tag(AppTab.learn)
            MedicalProfileView(container: container)
                .tabItem { Label("Perfil", systemImage: "person.crop.circle") }
                .tag(AppTab.profile)
        }
        .tint(Color.brandRed)
    }
}

#Preview {
    RootView(container: .preview)
        .environment(AppDelegate())
}
