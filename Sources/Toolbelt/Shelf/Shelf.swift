import AppKit
import ToolbeltCore

@MainActor
final class Shelf: ObservableObject, Identifiable {
    let id: UUID
    @Published private(set) var items: [ShelfItem]
    @Published var selection: Set<UUID> = []
    @Published var isExpanded = false
    @Published var isTucked = false
    @Published var isDropTarget = false
    @Published private var pendingFiles = 0
    var isReceiving: Bool { pendingFiles > 0 }
    @Published var message: String?
    var topLeft: CGPoint?
    private(set) var updatedAt: Date
    var onChange: () -> Void = {}

    private let storage: ShelfStorage
    private let promiseQueue = OperationQueue()

    init(storage: ShelfStorage, record: ShelfRecord? = nil) {
        self.storage = storage
        id = record?.id ?? UUID()
        items = record?.items ?? []
        topLeft = record?.topLeft
        isTucked = record?.isTucked ?? false
        updatedAt = record?.updatedAt ?? .now
    }

    func record(isOpen: Bool) -> ShelfRecord {
        ShelfRecord(id: id, items: items, isOpen: isOpen, topLeft: topLeft, isTucked: isTucked, updatedAt: updatedAt)
    }

    func add(_ new: [ShelfItem]) {
        for item in new where !items.contains(where: { $0.hasSameContent(as: item) }) { items.append(item) }
        changed()
    }

    func remove(_ ids: Set<UUID>) {
        items.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        if items.isEmpty { isExpanded = false }
        changed()
    }

    func group(for item: ShelfItem) -> [ShelfItem] {
        selection.contains(item.id) ? items.filter { selection.contains($0.id) } : [item]
    }

    func add(files: [URL]) { add(PasteboardReader(storage: storage).read(files: files)) }

    @discardableResult
    func add(from pasteboard: NSPasteboard, isDrop: Bool = true) -> Bool {
        add(PasteboardReader(storage: storage).read(pasteboard, allowsPromises: isDrop))
    }

    @discardableResult
    private func add(_ contents: PasteboardReader.Contents) -> Bool {
        message = contents.error?.localizedDescription
        if !contents.items.isEmpty { add(contents.items) }
        contents.promises.forEach(receive)
        return !contents.items.isEmpty || !contents.promises.isEmpty
    }

    private func receive(_ promise: NSFilePromiseReceiver) {
        let directory: URL
        do { directory = try storage.makeDropDirectory() } catch {
            message = error.localizedDescription
            return
        }
        promise.receivePromisedFiles(atDestination: directory, options: [:], operationQueue: promiseQueue) { url, error in
            Task { @MainActor in
                self.pendingFiles = max(0, self.pendingFiles - 1)
                if let error { self.message = error.localizedDescription } else { self.add([.file(url)]) }
            }
        }
        pendingFiles += max(1, promise.fileNames.count)
    }

    private func changed() {
        updatedAt = .now
        onChange()
    }
}
