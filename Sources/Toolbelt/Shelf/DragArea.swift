import AppKit
import SwiftUI
import ToolbeltCore

struct DragArea: NSViewRepresentable {
    let items: () -> [ShelfItem]
    let menu: ([ShelfItem]) -> NSMenu?
    let onClick: (NSEvent.ModifierFlags) -> Void
    let onDoubleClick: () -> Void
    let onMovedOut: (Set<UUID>) -> Void

    func makeNSView(context: Context) -> DragAreaView { DragAreaView(area: self) }
    func updateNSView(_ view: DragAreaView, context: Context) { view.area = self }
}

final class DragAreaView: NSView, NSDraggingSource {
    var area: DragArea
    private var mouseDownEvent: NSEvent?
    private var draggedIDs: Set<UUID> = []

    init(area: DragArea) {
        self.area = area
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? { area.menu(area.items()) }

    override func mouseDown(with event: NSEvent) { mouseDownEvent = event }

    override func mouseUp(with event: NSEvent) {
        guard mouseDownEvent != nil else { return }
        mouseDownEvent = nil
        if event.clickCount == 2 { area.onDoubleClick() } else { area.onClick(event.modifierFlags) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownEvent else { return }
        let from = start.locationInWindow, to = event.locationInWindow
        guard hypot(to.x - from.x, to.y - from.y) > 3 else { return }
        mouseDownEvent = nil

        let origin = convert(from, from: nil)
        var dragged: Set<UUID> = []
        let draggingItems = area.items().compactMap { item -> NSDraggingItem? in
            guard let writer = item.pasteboardWriter else { return nil }
            let offset = CGFloat(min(dragged.count, 4)) * 4
            dragged.insert(item.id)
            let dragging = NSDraggingItem(pasteboardWriter: writer)
            dragging.setDraggingFrame(NSRect(x: origin.x - 24 + offset, y: origin.y - 24 - offset, width: 48, height: 48),
                                      contents: item.icon)
            return dragging
        }
        guard !draggingItems.isEmpty else { return NSSound.beep() }
        draggedIDs = dragged
        beginDraggingSession(with: draggingItems, event: start, source: self).draggingFormation = .pile
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .copy : [.copy, .move, .link, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        if !operation.isDisjoint(with: [.move, .generic]) { area.onMovedOut(draggedIDs) }
        draggedIDs = []
    }
}

extension ShelfItem {
    var icon: NSImage {
        let symbol: String
        switch content {
        case .file:
            if let url = fileURL { return NSWorkspace.shared.icon(forFile: url.path) }
            symbol = "questionmark.square.dashed"
        case .link: symbol = "link"
        case .text: symbol = "text.alignleft"
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: 30, weight: .regular)
            .applying(.init(paletteColors: [.controlAccentColor]))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) ?? NSImage()
    }
}
