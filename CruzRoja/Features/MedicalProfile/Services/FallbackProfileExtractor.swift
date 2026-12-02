import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// Usa la IA del iPhone si está disponible; si no, las palabras clave (y dice por qué)
@MainActor
final class FallbackProfileExtractor: ProfileExtracting {
    private let rules = RuleBasedProfileExtractor()
    // Guarda un FoundationModelProfileExtractor; el tipo es general porque solo existe en iOS 26
    private var model: ProfileExtracting?

    func extract(_ text: String) async throws -> ProfileFields {
        var reason = OnDeviceModel.unavailableReason
        if reason == nil, let model = availableModel() {
            do {
                return try await model.extract(text)
            } catch {
                Log.ai.error("Profile model failed: \(String(reflecting: error), privacy: .public)")
                reason = OnDeviceModel.reason(for: error)
            }
        }
        var fields = rules.fields(from: text)
        fields.source = .rules(reason: reason)
        return fields
    }

    private func availableModel() -> ProfileExtracting? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), OnDeviceModel.isAvailable {
            if model == nil { model = FoundationModelProfileExtractor() }
            return model
        }
        #endif
        return nil
    }
}
