import SwiftUI

extension View {
    /// Shows `message` in an alert with a single Aceptar button; dismissing calls `onDismiss` to clear it.
    func errorAlert(_ title: String, message: String?, isEnabled: Bool = true, onDismiss: @escaping () -> Void) -> some View {
        alert(title, isPresented: Binding(get: { isEnabled && message != nil }, set: { if !$0 { onDismiss() } })) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }
}
