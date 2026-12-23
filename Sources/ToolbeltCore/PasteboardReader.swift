import AppKit
import UniformTypeIdentifiers

public struct PasteboardReader {
    public struct Contents {
        public var items: [ShelfItem] = []
        public var promises: [NSFilePromiseReceiver] = []
        public var error: Error?
    }

    public static let acceptedTypes: [NSPasteboard.PasteboardType] =
        [.fileURL, .URL, .png, .tiff, .string]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    private static let linkFileTypes: Set<String> = ["com.apple.web-internet-location", "webloc"]

    let storage: ShelfStorage

    public init(storage: ShelfStorage) { self.storage = storage }

    public func read(_ pasteboard: NSPasteboard, allowsPromises: Bool = true) -> Contents {
        let files = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        var contents = read(files: files)

        var others = (pasteboard.pasteboardItems ?? []).filter { !$0.types.contains(.fileURL) }
        if allowsPromises {
            let promiseTypes = Set(NSFilePromiseReceiver.readableDraggedTypes)
            let isPromise = { (item: NSPasteboardItem) in item.types.contains { promiseTypes.contains($0.rawValue) } }
            let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
            let useful = receivers.filter { !Set($0.fileTypes).isSubset(of: Self.linkFileTypes) }
            if !useful.isEmpty, files.isEmpty || others.contains(where: isPromise) {
                contents.promises = useful
                others.removeAll(where: isPromise)
            }
        }
        for item in others {
            do {
                if let new = try read(item) { contents.items.append(new) }
            } catch {
                contents.error = contents.error ?? error
            }
        }
        return contents
    }

    public func read(files: [URL]) -> Contents {
        var contents = Contents()
        for file in files {
            do { contents.items.append(try fileItem(file)) } catch { contents.error = contents.error ?? error }
        }
        return contents
    }

    private func read(_ item: NSPasteboardItem) throws -> ShelfItem? {
        let link = item.string(forType: .URL).flatMap { URL(string: $0) }.flatMap { $0.scheme == nil ? nil : $0 }
        let text = item.string(forType: .string) ?? ""
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if link != nil || !hasText, let png = pngData(item) {
            let url = try storage.makeDropDirectory().appending(path: "Image.png")
            try png.write(to: url)
            return .file(url)
        }
        if let link {
            return ShelfItem(content: .link(link, title: item.string(forType: .init("public.url-name"))))
        }
        return hasText ? ShelfItem(content: .text(text)) : nil
    }

    private func fileItem(_ url: URL) throws -> ShelfItem {
        guard isTemporary(url) else { return .file(url) }
        let copy = try storage.makeDropDirectory().appending(path: url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: copy)
        return .file(copy)
    }

    private func isTemporary(_ url: URL) -> Bool {
        guard !storage.owns(url) else { return false }
        let path = url.resolvingSymlinksInPath().path
        return path.hasPrefix("/var/folders/") || path.hasPrefix("/private/var/folders/")
            || path.contains("/Library/Containers/") && path.contains("/Data/tmp/")
    }

    private func pngData(_ item: NSPasteboardItem) -> Data? {
        if let png = item.data(forType: .png) { return png }
        guard let type = item.types.first(where: { UTType($0.rawValue)?.conforms(to: .image) == true }),
              let data = item.data(forType: type) else { return nil }
        return NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])
    }
}
