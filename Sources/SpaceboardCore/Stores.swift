import Foundation

/// Saves a Codable value as JSON in ~/Library/Application Support/Spaceboard.
public struct JSONStore<Value: Codable> {
    public let url: URL

    public init(_ name: String) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Spaceboard", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent(name + ".json")
    }

    public func load() -> Value? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(Value.self, from: d)
    }

    public func save(_ value: Value) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(value) { try? d.write(to: url, options: .atomic) }
    }
}

/// "Always keep this": an item that is never marked to clean, even after a rescan.
public struct KeepRule: Codable, Hashable, Sendable, Identifiable {
    public var id: String { itemID }
    public var itemID: String
    public var title: String
    public var date: Date

    public init(itemID: String, title: String, date: Date = Date()) {
        self.itemID = itemID
        self.title = title
        self.date = date
    }
}
