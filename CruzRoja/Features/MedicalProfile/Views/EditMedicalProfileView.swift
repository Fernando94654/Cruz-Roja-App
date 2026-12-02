import SwiftUI

// Formulario para editar mi perfil
struct EditMedicalProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MedicalProfile
    @State private var hasDateOfBirth: Bool
    let viewModel: MedicalProfileViewModel

    init(profile: MedicalProfile, viewModel: MedicalProfileViewModel) {
        _draft = State(initialValue: profile)
        _hasDateOfBirth = State(initialValue: profile.dateOfBirth != nil)
        self.viewModel = viewModel
    }

    var body: some View {
        ProfileEditorScaffold(
            title: viewModel.profile == nil ? "Nuevo perfil" : "Editar perfil",
            isSaving: viewModel.isSaving,
            canSave: !draft.fullName.trimmingCharacters(in: .whitespaces).isEmpty,
            errorMessage: viewModel.errorMessage,
            clearError: { viewModel.errorMessage = nil },
            onSave: save
        ) {
            ProfileDictationSection(draft: $draft, hasDateOfBirth: $hasDateOfBirth)
            MedicalProfileFormSections(draft: $draft, hasDateOfBirth: $hasDateOfBirth)
        }
    }

    private func save() {
        let profile = MedicalProfileFormSections.applyingDateChoice(to: draft, hasDateOfBirth: hasDateOfBirth)
        Task {
            if await viewModel.save(profile) { dismiss() }
        }
    }
}

#Preview {
    EditMedicalProfileView(profile: .sample, viewModel: AppContainer.preview.makeMedicalProfileViewModel())
}
