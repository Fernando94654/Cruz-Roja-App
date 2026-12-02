import Foundation

// A fall from someone in my family circle
struct FallAlert: Decodable, Identifiable, Sendable {
    let id: UUID
    let senderName: String
    let detectedAtMS: Int64
    let resolution: FallEvent.Resolution

    var date: Date { Date(timeIntervalSince1970: Double(detectedAtMS) / 1000) }

    enum CodingKeys: String, CodingKey {
        case id, resolution
        case senderName = "sender_name"
        case detectedAtMS = "detected_at_ms"
    }
}
