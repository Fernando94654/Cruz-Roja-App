import Foundation

protocol FallAlertsServicing: Sendable {
    // Sends my fall, returns how many family members got it
    func send(_ fall: FallEvent) async throws -> Int
    // Falls from my family in the last week
    func fetchAlerts() async throws -> [FallAlert]
    // Lets the server send fall pushes to this iPhone
    func registerDevice(token: Data) async throws
}

struct FallAlertsAPIService: FallAlertsServicing {
    var client = APIClient()

    private struct Receipt: Decodable {
        let recipientCount: Int

        enum CodingKeys: String, CodingKey {
            case recipientCount = "recipient_count"
        }
    }

    private struct DeviceBody: Encodable {
        let token: String
    }

    func send(_ fall: FallEvent) async throws -> Int {
        let receipt: Receipt = try await client.post("family/fall-alerts", body: fall)
        return receipt.recipientCount
    }

    func fetchAlerts() async throws -> [FallAlert] {
        try await client.get("family/fall-alerts", as: [FallAlert].self) ?? []
    }

    func registerDevice(token: Data) async throws {
        // Apple gives the token as bytes, the server wants it as hex text
        let hex = token.map { String(format: "%02x", $0) }.joined()
        try await client.put("family/fall-push-device", body: DeviceBody(token: hex))
    }
}

// Previews and tests, works without the server
struct MockFallAlertsService: FallAlertsServicing {
    func send(_ fall: FallEvent) async throws -> Int { 0 }
    func fetchAlerts() async throws -> [FallAlert] { [] }
    func registerDevice(token: Data) async throws {}
}
