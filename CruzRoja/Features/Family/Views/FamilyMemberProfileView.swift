import SwiftUI

// Medical profile a family member shares; read only, they keep the only copy
struct FamilyMemberProfileView: View {
    let member: FamilyMember
    let viewModel: FamilyViewModel
    @State private var profile: MedicalProfile?
    @State private var message: String?
    @State private var isLoading = true

    var body: some View {
        Group {
            if let profile {
                List {
                    MedicalProfileDetailSections(profile: profile, relationship: member.relationship)
                }
            } else if isLoading {
                ProgressView()
            } else {
                ContentUnavailableView(message ?? "\(member.firstName) aún no llena su perfil médico",
                                       systemImage: "heart.text.square")
            }
        }
        .navigationTitle(member.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        defer { isLoading = false }
        do {
            profile = try await viewModel.medicalProfile(of: member)
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }
}

#Preview {
    let viewModel = FamilyViewModel(service: MockFamilyService(), locationProvider: AppContainer.preview.locationProvider)
    NavigationStack {
        FamilyMemberProfileView(member: Family.sample().members[1], viewModel: viewModel)
    }
    .task { await viewModel.load() }
}
