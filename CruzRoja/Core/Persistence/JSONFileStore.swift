import Foundation

/// One Codable value kept as a JSON file in Application Support; tests pass a temporary folder.
struct JSONFileStore<Value: Codable>: Sendable {
    let file: URL
    // Encrypts the file while the phone is locked, for medical data
    let isProtected: Bool

    init(name: String, directory: URL? = nil, isProtected: Bool = false) {
        let folder = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        file = folder.appending(path: name)
        self.isProtected = isProtected
    }

    func load() -> Value? {
        Self.decode(from: file)
    }

    static func decode(from url: URL) -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    func save(_ value: Value) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: file, options: isProtected ? [.atomic, .completeFileProtection] : .atomic)
        } catch {
            Log.cache.error("Could not save \(file.lastPathComponent, privacy: .public): \(String(reflecting: error), privacy: .public)")
        }
    }

    func clear() {
        try? FileManager.default.removeItem(at: file)
    }
}
