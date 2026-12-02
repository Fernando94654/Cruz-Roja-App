import Foundation

// Saves the downloaded texts; the app also ships a copy in case there is no internet
struct KnowledgeCache: Sendable {
    private let store: JSONFileStore<[KnowledgeChunk]>
    let bundled: URL?

    init(directory: URL? = nil, bundled: URL? = Bundle.main.url(forResource: "knowledge", withExtension: "json")) {
        store = JSONFileStore(name: "knowledge.json", directory: directory)
        self.bundled = bundled
    }

    // Uses the downloaded copy, otherwise the one in the app
    func load() -> [KnowledgeChunk] {
        if let chunks = store.load(), !chunks.isEmpty { return chunks }
        if let bundled, let chunks = JSONFileStore<[KnowledgeChunk]>.decode(from: bundled), !chunks.isEmpty { return chunks }
        return []
    }

    // Doesn't save an empty list so it never deletes what was there
    func save(_ chunks: [KnowledgeChunk]) {
        guard !chunks.isEmpty else { return }
        store.save(chunks)
    }
}
