import Foundation

// A fall the Apple Watch detected, sent from the Watch to the iPhone and then to the server
struct FallEvent: Codable, Equatable, Sendable {
    enum Resolution: String, Codable, Sendable {
        case confirmed, unresponsive
    }

    // In milliseconds, the server uses it to ignore a fall it already has, like after a retry
    let detectedAtMS: Int64
    let resolution: Resolution

    // Key used to pass it from the Watch to the iPhone
    static let messageKey = "fall-event"

    enum CodingKeys: String, CodingKey {
        case detectedAtMS = "detected_at_ms"
        case resolution
    }
}
