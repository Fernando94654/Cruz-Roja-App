import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// Uses the on-device model when available and falls back to keyword rules otherwise
@MainActor
final class FallbackReportExtractor: ReportExtracting {
    private let rules = RuleBasedReportExtractor()
    // Holds a FoundationModelReportExtractor; typed loosely because it only exists on iOS 26
    private var model: ReportExtracting?

    /// Loads the on-device model ahead of time when it is available.
    func prewarm() {
        Log.ai.info("Availability on prewarm: \(OnDeviceModel.availabilityDescription, privacy: .public)")
        if availableModel() != nil { model?.prewarm() }
    }

    /// Fills the report with the model, falling back to keyword rules.
    func extract(_ text: String) async throws -> ExtractedFields {
        var reason = OnDeviceModel.unavailableReason
        Log.ai.info("Availability: \(OnDeviceModel.availabilityDescription, privacy: .public)")
        if reason == nil, let model = availableModel() {
            do {
                return try await model.extract(text)
            } catch {
                Log.ai.error("Model failed: \(String(reflecting: error), privacy: .public)")
                reason = OnDeviceModel.reason(for: error)
            }
        } else {
            Log.ai.notice("Using rules: \(reason ?? "unknown", privacy: .public)")
        }
        var fields = rules.fields(from: text)
        fields.source = .rules(reason: reason)
        return fields
    }

    private func availableModel() -> ReportExtracting? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), OnDeviceModel.isAvailable {
            if model == nil { model = FoundationModelReportExtractor() }
            return model
        }
        #endif
        return nil
    }
}
