import Foundation

public struct ShelfItem: Codable, Identifiable, Equatable {
    public enum Content: Codable, Equatable {
        case file(path: String, bookmark: Data?)
        case link(URL, title: String?)
        case text(String)
    }

    public let id: UUID
    public let content: Content

    public init(content: Content) {
        id = UUID()
        self.content = content
    }

    public static func file(_ url: URL) -> ShelfItem {
        ShelfItem(content: .file(path: url.path, bookmark: try? url.bookmarkData()))
    }

    public var fileURL: URL? {
        guard case let .file(path, bookmark) = content else { return nil }
        if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
        guard let bookmark else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    public var isFile: Bool {
        if case .file = content { return true }
        return false
    }

    public var title: String {
        switch content {
        case let .file(path, _): (fileURL?.path ?? path as String).components(separatedBy: "/").last ?? path
        case let .link(url, title): title ?? url.host() ?? url.absoluteString
        case let .text(text): String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        }
    }

    public func hasSameContent(as other: ShelfItem) -> Bool {
        switch (content, other.content) {
        case let (.file(a, _), .file(b, _)): a == b
        case let (.link(a, _), .link(b, _)): a == b
        case let (.text(a), .text(b)): a == b
        default: false
        }
    }
}
