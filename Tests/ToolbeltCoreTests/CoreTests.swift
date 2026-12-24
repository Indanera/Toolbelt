import AppKit
import Testing
@testable import ToolbeltCore

private func makeStorage() throws -> ShelfStorage {
    try ShelfStorage(directory: FileManager.default.temporaryDirectory.appending(path: "toolbelt-\(UUID().uuidString)"))
}

private func shakes(strokes: Int, length: CGFloat, strokeTime: Double) -> Bool {
    var detector = ShakeDetector()
    var x: CGFloat = 500, time = 0.0, seen = false
    for stroke in 0..<strokes {
        for _ in 0..<10 {
            x += (stroke.isMultiple(of: 2) ? 1 : -1) * length / 10
            time += strokeTime / 10
            if detector.add(x: x, at: time) { seen = true }
        }
    }
    return seen
}

@Test func shakeIsRecognised() {
    #expect(shakes(strokes: 5, length: 100, strokeTime: 0.1))
    #expect(!shakes(strokes: 1, length: 900, strokeTime: 0.3))
    #expect(!shakes(strokes: 3, length: 100, strokeTime: 0.1))
    #expect(!shakes(strokes: 8, length: 100, strokeTime: 0.6))
    #expect(!shakes(strokes: 8, length: 15, strokeTime: 0.05))
}

@Test func readsLinksAndText() throws {
    let reader = PasteboardReader(storage: try makeStorage())
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }

    board.writeObjects([NSURL(string: "https://example.com/a")!])
    #expect(reader.read(board).items.map(\.content) == [.link(URL(string: "https://example.com/a")!, title: nil)])

    board.clearContents()
    board.setString("Hello", forType: .string)
    #expect(reader.read(board).items.map(\.content) == [.text("Hello")])

    board.clearContents()
    board.setString("  \n", forType: .string)
    #expect(reader.read(board).items.isEmpty)
}

@Test func storesImageData() throws {
    let storage = try makeStorage()
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
    board.setData(image.tiffRepresentation, forType: .tiff)
    let url = try #require(PasteboardReader(storage: storage).read(board).items.first?.fileURL)
    #expect(storage.owns(url))
    #expect(NSImage(contentsOf: url) != nil)
}

@Test func copiesTemporaryFilesAndRemovesOrphans() throws {
    let storage = try makeStorage()
    let source = FileManager.default.temporaryDirectory.appending(path: "shot-\(UUID().uuidString).txt")
    try Data("x".utf8).write(to: source)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.writeObjects([source as NSURL])

    let reader = PasteboardReader(storage: storage)
    let kept = try #require(reader.read(board).items.first)
    let dropped = try #require(reader.read(board).items.first)
    try FileManager.default.removeItem(at: source)
    #expect(kept.fileURL != nil)

    let record = ShelfRecord(id: UUID(), items: [kept], isOpen: true, topLeft: CGPoint(x: 1, y: 2), updatedAt: .now)
    try storage.save([record])
    #expect(try storage.load().first?.items == [kept])
    storage.removeOrphans(keeping: [record])
    #expect(dropped.fileURL != nil)
    storage.removeOrphans(keeping: [record], olderThan: 0)
    #expect(kept.fileURL != nil)
    #expect(dropped.fileURL == nil)
}

@Test func followsRenamedFile() throws {
    let directory = try makeStorage().directory
    let old = directory.appending(path: "old.txt"), new = directory.appending(path: "new.txt")
    try Data("x".utf8).write(to: old)
    let item = ShelfItem.file(old)
    try FileManager.default.moveItem(at: old, to: new)
    #expect(item.fileURL?.lastPathComponent == "new.txt")
    #expect(item.title == "new.txt")
}

@Test func mixedPasteboardKeepsEverything() throws {
    let storage = try makeStorage()
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let missing = FileManager.default.temporaryDirectory.appending(path: "gone-\(UUID().uuidString)")
    board.writeObjects([URL(fileURLWithPath: "/etc/hosts") as NSURL, missing as NSURL,
                        NSURL(string: "https://example.com")!, "one" as NSString, "two" as NSString])
    let contents = PasteboardReader(storage: storage).read(board)
    #expect(contents.items.map(\.title) == ["hosts", "example.com", "one", "two"])
    #expect(contents.error != nil)
}

@Test func ignoresEmptyLink() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    board.setString("", forType: .URL)
    #expect(PasteboardReader(storage: try makeStorage()).read(board).items.isEmpty)
}

@Test func unreadableIndexProtectsStoredFiles() throws {
    let storage = try makeStorage()
    let file = try storage.makeDropDirectory().appending(path: "a.txt")
    try Data("x".utf8).write(to: file)
    try Data("broken".utf8).write(to: storage.directory.appending(path: "shelves.json"))
    #expect(throws: (any Error).self) { try storage.load() }
    try storage.setAsideIndex()
    storage.removeOrphans(keeping: [], olderThan: 0)
    #expect(FileManager.default.fileExists(atPath: file.path))
}

@Test func globeTapIsRecognised() {
    func taps(_ inputs: [(GlobeTapDetector.Input, Double)]) -> Int {
        var detector = GlobeTapDetector()
        return inputs.filter { detector.handle($0.0, at: $0.1) }.count
    }
    let down = GlobeTapDetector.Input.globeDown(otherModifiers: false)
    #expect(taps([(down, 0), (.globeUp, 0.1)]) == 1)
    #expect(taps([(down, 0), (.globeUp, 0.1), (down, 0.2), (.globeUp, 0.3)]) == 2)
    #expect(taps([(.other, 0), (down, 0.01), (.globeUp, 0.1), (.other, 0.11)]) == 1)
    #expect(taps([(down, 0), (.other, 0.05), (.globeUp, 0.1)]) == 0)
    #expect(taps([(.globeDown(otherModifiers: true), 0), (.globeUp, 0.1)]) == 0)
    #expect(taps([(down, 0), (.globeUp, 2)]) == 0)
    #expect(taps([(.globeUp, 0)]) == 0)
}
