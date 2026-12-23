import AppKit
import ToolbeltCore

final class StatusDropView: NSView {
    var onDrop: (NSPasteboard) -> Bool = { _ in false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes(PasteboardReader.acceptedTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        (superview as? NSButton)?.highlight(true)
        return sender.acceptedOperation
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { (superview as? NSButton)?.highlight(false) }
    override func draggingEnded(_ sender: NSDraggingInfo) { (superview as? NSButton)?.highlight(false) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { onDrop(sender.draggingPasteboard) }
}

extension NSDraggingInfo {
    var acceptedOperation: NSDragOperation {
        [.copy, .generic, .link].first { draggingSourceOperationMask.contains($0) } ?? []
    }
}
