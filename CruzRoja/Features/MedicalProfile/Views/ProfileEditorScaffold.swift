import SwiftUI

/// The sheet both profile editors share: form, Cancelar/Guardar, the saving spinner and the error alert.
struct ProfileEditorScaffold<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let isSaving: Bool
    let canSave: Bool
    let errorMessage: String?
    let clearError: () -> Void
    let onSave: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            Form { content }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancelar") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if isSaving {
                            ProgressView()
                        } else {
                            Button("Guardar", action: onSave)
                                .disabled(!canSave)
                        }
                    }
                }
                .errorAlert("No se pudo guardar", message: errorMessage, onDismiss: clearError)
                .interactiveDismissDisabled(isSaving)
        }
    }
}
