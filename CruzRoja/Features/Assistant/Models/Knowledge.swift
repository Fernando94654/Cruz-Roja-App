import Foundation

// A first-aid text with its vector
struct KnowledgeChunk: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let topic: String
    // Optional because copies saved before topics existed don't have them
    var topicTitle: String? = nil
    var guideID: String? = nil
    let text: String
    let embedding: [Float]?
    let embeddingModel: String?

    enum CodingKeys: String, CodingKey {
        case id, topic, text, embedding
        case topicTitle = "topic_title"
        case guideID = "guide_id"
        case embeddingModel = "embedding_model"
    }
}

// The texts of one topic, best match first
struct KnowledgeTopic: Sendable {
    let id: String
    let title: String
    // Step-by-step guide shown next to the answer, if the topic has one
    let guideID: String?
    let chunks: [KnowledgeChunk]
}
