import Foundation

// Last guides received from GET /guides; without them the bundled copy keeps the emergency flow working offline
struct GuideCache: Sendable {
    private let store: JSONFileStore<[FirstAidGuide]>

    init(directory: URL? = nil) {
        store = JSONFileStore(name: "guides.json", directory: directory)
    }

    // Returns the cached guides, or the bundled ones if there are none
    func load() -> [FirstAidGuide] {
        guard let guides = store.load(), !guides.isEmpty else { return FirstAidGuide.bundled }
        return guides
    }

    // An empty answer is ignored so a bad server response can never leave the app without guides
    func save(_ guides: [FirstAidGuide]) {
        guard !guides.isEmpty else { return }
        store.save(guides)
    }
}
