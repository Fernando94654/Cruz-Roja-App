import os

// Filter in Xcode's console or Console.app by subsystem "mx.cruzroja.enlacevital"
enum Log {
    static let ai = Logger(subsystem: "mx.cruzroja.enlacevital", category: "AI")
    static let cache = Logger(subsystem: "mx.cruzroja.enlacevital", category: "Cache")
}
