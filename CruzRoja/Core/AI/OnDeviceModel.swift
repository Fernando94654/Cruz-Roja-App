import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Who wrote a result: Apple's on-device model or the keyword rules.
enum AISource: Equatable, Sendable {
    case ai
    case rules
}

/// Who filled the fields; rules carry the reason the AI wasn't used, if any.
enum ExtractionSource: Equatable, Sendable {
    case ai
    case rules(reason: String?)
}

/// The model answered, but not with the JSON that was asked for.
struct InvalidModelAnswer: LocalizedError {
    var errorDescription: String? { "respuesta en formato inválido" }
}

/// Apple's on-device model: whether it can be used, and why not in words the user understands.
enum OnDeviceModel {
    static var isAvailable: Bool { unavailableReason == nil }

    // User-facing reason the model can't be used, or nil when it can
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return nil
            case .unavailable(.deviceNotEligible):
                return "este dispositivo no soporta Apple Intelligence"
            case .unavailable(.appleIntelligenceNotEnabled):
                return "activa Apple Intelligence en Ajustes"
            case .unavailable(.modelNotReady):
                return "el modelo se está descargando"
            case .unavailable:
                return "Apple Intelligence no está disponible"
            }
        }
        return "requiere iOS 26"
        #else
        return "esta versión de Xcode no incluye la IA de Apple"
        #endif
    }

    // Raw availability value for the logs
    static var availabilityDescription: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return String(describing: SystemLanguageModel.default.availability)
        }
        return "iOS < 26"
        #else
        return "FoundationModels not in SDK"
        #endif
    }

    // User-facing reason for a generation error, naming the error kind to ease debugging
    static func reason(for error: Error) -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation: return "el filtro de seguridad de Apple rechazó el texto"
            case .unsupportedLanguageOrLocale: return "el idioma del dispositivo no está soportado por la IA"
            case .assetsUnavailable: return "el modelo no está listo en este dispositivo"
            case .exceededContextWindowSize: return "el texto es demasiado largo"
            case .unsupportedGuide: return "el formato pedido al modelo no es compatible"
            case .decodingFailure: return "la IA respondió en un formato inválido"
            default: return "la IA no pudo procesar el texto (\(String(describing: error)))"
            }
        }
        #endif
        return "la IA no pudo procesar el texto (\(error.localizedDescription))"
    }

    // Decodes the first {...} in a plain-text answer, for when guided generation isn't used
    static func decodeJSONObject<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let value = try? JSONDecoder().decode(T.self, from: Data(text[start...end].utf8))
        else { throw InvalidModelAnswer() }
        return value
    }
}
