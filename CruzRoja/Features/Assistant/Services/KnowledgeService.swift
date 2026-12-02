import Foundation

protocol KnowledgeServicing: Sendable {
    func fetchKnowledge() async throws -> [KnowledgeChunk]
}

struct KnowledgeAPIService: KnowledgeServicing {
    var client = APIClient()

    func fetchKnowledge() async throws -> [KnowledgeChunk] {
        try await client.getRequired("knowledge", as: [KnowledgeChunk].self)
    }
}

// Returns nothing so the saved copy is used
struct MockKnowledgeService: KnowledgeServicing {
    func fetchKnowledge() async throws -> [KnowledgeChunk] { [] }
}
