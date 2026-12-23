import Foundation

public struct ShelfRecord: Codable, Equatable, Identifiable {
    public var id: UUID
    public var items: [ShelfItem]
    public var isOpen: Bool
    public var topLeft: CGPoint?
    public var isTucked: Bool?
    public var updatedAt: Date

    public init(id: UUID, items: [ShelfItem], isOpen: Bool, topLeft: CGPoint?, isTucked: Bool? = nil, updatedAt: Date) {
        self.id = id
        self.items = items
        self.isOpen = isOpen
        self.topLeft = topLeft
        self.isTucked = isTucked
        self.updatedAt = updatedAt
    }
}

public struct ShelfStorage {
    public let directory: URL
    public var filesDirectory: URL { directory.appending(path: "Files", directoryHint: .isDirectory) }
    private var index: URL { directory.appending(path: "shelves.json") }

    public init(directory: URL) throws {
        try FileManager.default.createDirectory(
            at: directory.appending(path: "Files"), withIntermediateDirectories: true)
        self.directory = directory.resolvingSymlinksInPath()
    }

    public func load() throws -> [ShelfRecord] {
        guard FileManager.default.fileExists(atPath: index.path) else { return [] }
        return try JSONDecoder().decode([ShelfRecord].self, from: Data(contentsOf: index))
    }

    public func save(_ records: [ShelfRecord]) throws {
        try JSONEncoder().encode(records).write(to: index, options: .atomic)
    }

    private static let unreadablePrefix = "shelves-unreadable-"

    public func setAsideIndex() throws {
        let name = "\(Self.unreadablePrefix)\(Int(Date().timeIntervalSince1970)).json"
        try FileManager.default.moveItem(at: index, to: directory.appending(path: name))
    }

    public func owns(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().path.hasPrefix(filesDirectory.path + "/")
    }

    public func makeDropDirectory() throws -> URL {
        let url = filesDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public func removeOrphans(keeping records: [ShelfRecord], olderThan age: TimeInterval = 7 * 86400) {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: directory.path),
              !names.contains(where: { $0.hasPrefix(Self.unreadablePrefix) }),
              let drops = try? manager.contentsOfDirectory(
                at: filesDirectory, includingPropertiesForKeys: [.creationDateKey]) else { return }
        let used = Set(records.flatMap(\.items).flatMap { item -> [String] in
            guard case let .file(path, _) = item.content else { return [] }
            return path.components(separatedBy: "/")
        })
        for drop in drops where !used.contains(drop.lastPathComponent) {
            guard let created = try? drop.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  Date.now.timeIntervalSince(created) >= age else { continue }
            try? manager.removeItem(at: drop)
        }
    }
}
