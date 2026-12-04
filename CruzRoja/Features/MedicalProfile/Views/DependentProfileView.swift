import SwiftUI

// Sección de familiares en la pestaña Perfil
struct DependentsSection: View {
    let viewModel: DependentProfilesViewModel
    let onAdd: () -> Void

    var body: some View {
        Section {
            switch viewModel.state {
            case .loading:
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }

            case .failed(let message):
                VStack(alignment: .leading, spacing: 8) {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Button("Reintentar") {
                        Task { await viewModel.load() }
                    }
                }

            case .ready:
                if viewModel.dependents.isEmpty {
                    Text("Agrega el perfil médico de quien cuidas, aunque no tenga la app, para reportar por esa persona con su información.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(viewModel.dependents) { dependent in
                    NavigationLink(value: DependentRoute(id: dependent.id)) {
                        DependentRow(dependent: dependent)
                    }
                }
                if viewModel.canAddMore {
                    Button("Agregar familiar", systemImage: "person.badge.plus", action: onAdd)
                }
            }
        } header: {
            Text("Familiares")
        } footer: {
            if viewModel.isShowingCachedCopy {
                OfflineCopyNotice()
            }
        }
    }
}

struct DependentRow: View {
    let dependent: DependentProfile

    var body: some View {
        HStack(spacing: 12) {
            InitialsAvatar(initials: String(dependent.fullName.prefix(1)).uppercased(), style: .filled)
            VStack(alignment: .leading, spacing: 2) {
                Text(dependent.fullName)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var subtitle: String {
        var parts = [dependent.relationship]
        if dependent.profile.bloodType != .unknown {
            parts.append("Sangre \(dependent.profile.bloodType.label)")
        }
        if !dependent.profile.allergies.isEmpty {
            parts.append("Alergias: \(dependent.profile.allergies.joined(separator: ", "))")
        }
        return parts.joined(separator: " · ")
    }
}

// Perfil de un familiar
struct DependentProfileView: View {
    let dependentID: UUID
    let viewModel: DependentProfilesViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("qrIncludesContacts") private var qrIncludesContacts = false
    @State private var isEditing = false
    @State private var showsQR = false
    @State private var confirmsDelete = false
    @State private var choosesAccount = false

    var body: some View {
        Group {
            if let dependent = viewModel.dependent(id: dependentID) {
                List {
                    MedicalProfileDetailSections(profile: dependent.profile, relationship: dependent.relationship)
                    MedicalProfileQRSection(profile: dependent.profile, includesContacts: $qrIncludesContacts) {
                        showsQR = true
                    }
                    if !viewModel.familyMembers.isEmpty {
                        Section {
                            Button("Pasar a su cuenta", systemImage: "person.crop.circle.badge.checkmark") {
                                choosesAccount = true
                            }
                        } footer: {
                            Text("Si ya usa la app y está en tu familia, el perfil pasa a ser suyo. Lo sigues viendo en Familia, sin copias.")
                        }
                    }
                    Section {
                        Button("Eliminar familiar", role: .destructive) { confirmsDelete = true }
                    }
                }
                .navigationTitle(dependent.fullName)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Editar") { isEditing = true }
                    }
                }
                .sheet(isPresented: $isEditing) {
                    EditDependentView(dependent: dependent, viewModel: viewModel)
                }
                .fullScreenCover(isPresented: $showsQR) {
                    QRCodeView(name: dependent.fullName, text: dependent.profile.qrText(includeContacts: qrIncludesContacts))
                }
                .confirmationDialog(
                    "¿Eliminar el perfil de \(dependent.fullName)?",
                    isPresented: $confirmsDelete,
                    titleVisibility: .visible
                ) {
                    Button("Eliminar", role: .destructive) {
                        Task {
                            if await viewModel.delete(dependent) { dismiss() }
                        }
                    }
                } message: {
                    Text("Se borrarán sus datos médicos y contactos.")
                }
                .confirmationDialog("¿Quién es \(dependent.fullName) en tu familia?", isPresented: $choosesAccount,
                                    titleVisibility: .visible) {
                    ForEach(viewModel.familyMembers) { member in
                        Button(member.name) {
                            Task {
                                if await viewModel.transfer(dependent, to: member) { dismiss() }
                            }
                        }
                    }
                } message: {
                    Text("Solo si esa persona aún no llena su propio perfil.")
                }
            } else {
                ContentUnavailableView("Familiar no encontrado", systemImage: "person.crop.circle.badge.questionmark")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.loadFamilyMembers() }
        .errorAlert("Algo salió mal", message: viewModel.errorMessage, isEnabled: !isEditing) { viewModel.errorMessage = nil }
    }

}

// Formulario para agregar o editar un familiar
struct EditDependentView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: DependentProfile
    @State private var hasDateOfBirth: Bool
    private let isNew: Bool
    let viewModel: DependentProfilesViewModel

    init(dependent: DependentProfile? = nil, viewModel: DependentProfilesViewModel) {
        _draft = State(initialValue: dependent ?? DependentProfile())
        _hasDateOfBirth = State(initialValue: dependent?.profile.dateOfBirth != nil)
        isNew = dependent == nil
        self.viewModel = viewModel
    }

    var body: some View {
        ProfileEditorScaffold(
            title: isNew ? "Nuevo familiar" : "Editar familiar",
            isSaving: viewModel.isSaving,
            canSave: canSave,
            errorMessage: viewModel.errorMessage,
            clearError: { viewModel.errorMessage = nil },
            onSave: save
        ) {
            ProfileDictationSection(draft: $draft.profile, hasDateOfBirth: $hasDateOfBirth)
            MedicalProfileFormSections(
                draft: $draft.profile,
                hasDateOfBirth: $hasDateOfBirth,
                relationship: $draft.relationship
            )
        }
    }

    private var canSave: Bool {
        !draft.profile.fullName.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.relationship.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func save() {
        var dependent = draft
        dependent.profile = MedicalProfileFormSections.applyingDateChoice(to: draft.profile, hasDateOfBirth: hasDateOfBirth)
        Task {
            if await viewModel.save(dependent) { dismiss() }
        }
    }
}

#Preview("Familiar") {
    let viewModel = AppContainer.preview.makeDependentProfilesViewModel()
    NavigationStack {
        DependentProfileView(dependentID: DependentProfile.sample.id, viewModel: viewModel)
    }
    .task { await viewModel.load() }
}

#Preview("Nuevo familiar") {
    EditDependentView(viewModel: AppContainer.preview.makeDependentProfilesViewModel())
}
