import AppKit
import Combine
import QuickLookUI
import SwiftUI
import ToolbeltCore

final class ShelfPanel: NSPanel, NSWindowDelegate {
    static let compactSize = NSSize(width: 190, height: 210)
    static let expandedSize = NSSize(width: 320, height: 380)
    static let tabSize = NSSize(width: 32, height: 210)

    let shelf: Shelf
    var onClose: () -> Void = {}
    var onMovedOut: (Set<UUID>) -> Void = { _ in }
    private var observer: AnyCancellable?
    private var previewURLs: [URL] = []

    init(shelf: Shelf) {
        self.shelf = shelf
        super.init(contentRect: NSRect(origin: .zero, size: Self.compactSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        delegate = self

        let container = ShelfDropView(shelf: shelf)
        let hosting = FirstMouseHostingView(rootView: ShelfView(shelf: shelf, actions: actions))
        hosting.sizingOptions = []
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        contentView = container

        observer = shelf.$isExpanded.combineLatest(shelf.$isTucked).dropFirst().receive(on: DispatchQueue.main).sink { [weak self] in
            self?.layout(isExpanded: $0, isTucked: $1)
        }
    }

    override var canBecomeKey: Bool { true }

    private var actions: ShelfActions {
        ShelfActions(close: { [weak self] in self?.onClose() },
                     open: { [weak self] in self?.open($0) },
                     share: { [weak self] in self?.share($0) },
                     menu: { [weak self] in self?.menu(for: $0) },
                     movedOut: { [weak self] in self?.onMovedOut($0) },
                     finishMove: { [weak self] in self?.finishMove() })
    }

    func show() {
        if let topLeft = shelf.topLeft { setFrameTopLeftPoint(topLeft) } else { moveToPointer() }
        layout(isExpanded: shelf.isExpanded, isTucked: shelf.isTucked, animated: false)
        appear()
    }

    private var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func appear() {
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            animator().alphaValue = 1
        }
        guard !reducesMotion, let layer = contentView?.layer else { return }
        let spring = CASpringAnimation(keyPath: "transform")
        spring.fromValue = scaled(0.8, in: layer.bounds)
        spring.toValue = CATransform3DIdentity
        spring.mass = 1
        spring.stiffness = 320
        spring.damping = 22
        spring.duration = spring.settlingDuration
        layer.add(spring, forKey: "appear")
    }

    func dismiss() {
        ignoresMouseEvents = true
        if QLPreviewPanel.sharedPreviewPanelExists(), let preview = QLPreviewPanel.shared(), preview.dataSource === self {
            preview.dataSource = nil
            preview.orderOut(nil)
        }
        if !reducesMotion, let layer = contentView?.layer {
            let shrink = CABasicAnimation(keyPath: "transform")
            shrink.toValue = scaled(0.88, in: layer.bounds)
            shrink.duration = 0.16
            shrink.timingFunction = CAMediaTimingFunction(name: .easeIn)
            shrink.fillMode = .forwards
            shrink.isRemovedOnCompletion = false
            layer.add(shrink, forKey: "dismiss")
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.16
            animator().alphaValue = 0
        }, completionHandler: { self.orderOut(nil) })
    }

    private func scaled(_ scale: CGFloat, in bounds: CGRect) -> CATransform3D {
        let move = CATransform3DMakeTranslation(bounds.midX * (1 - scale), bounds.midY * (1 - scale), 0)
        return CATransform3DScale(move, scale, scale, 1)
    }

    func moveToPointer() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
        let fitsRight = mouse.x + 24 + frame.width <= (screen?.visibleFrame.maxX ?? .infinity) - 8
        setFrameTopLeftPoint(NSPoint(x: fitsRight ? mouse.x + 24 : mouse.x - 24 - frame.width,
                                     y: mouse.y + frame.height / 2))
        keepOnScreen(screen)
    }

    private func layout(isExpanded: Bool, isTucked: Bool, animated: Bool = true) {
        let size = isTucked ? Self.tabSize : isExpanded ? Self.expandedSize : Self.compactSize
        let screen = currentScreen
        var target = frame
        target.origin.y += target.height - size.height
        target.size = size
        contentView?.layer?.maskedCorners = isTucked
            ? [.layerMinXMinYCorner, .layerMinXMaxYCorner]
            : [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        if let area = screen?.visibleFrame {
            target.origin = origin(for: target, in: area)
            if isTucked { target.origin.x = area.maxX - size.width }
        }
        guard animated, isVisible, !reducesMotion else {
            setFrame(target, display: true)
            invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            animator().setFrame(target, display: true)
        }, completionHandler: { [weak self] in self?.invalidateShadow() })
    }

    private var currentScreen: NSScreen? {
        let point = NSPoint(x: frame.minX + 1, y: frame.midY)
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? screen ?? NSScreen.main
    }

    func finishMove() {
        guard !shelf.isTucked, let screen = currentScreen else { return }
        let area = screen.visibleFrame
        if frame.maxX > area.maxX + frame.width / 4, NSMouseInRect(NSEvent.mouseLocation, screen.frame, false) {
            shelf.isTucked = true
        } else if frame.maxY > area.maxY {
            setFrameOrigin(NSPoint(x: frame.minX, y: area.maxY - frame.height))
        }
    }

    private func keepOnScreen(_ screen: NSScreen?) {
        guard let area = screen?.visibleFrame else { return }
        setFrameOrigin(origin(for: frame, in: area))
    }

    private func origin(for frame: NSRect, in visibleFrame: NSRect) -> NSPoint {
        let area = visibleFrame.insetBy(dx: 8, dy: 8)
        return NSPoint(x: min(max(frame.minX, area.minX), area.maxX - frame.width),
                       y: min(max(frame.minY, area.minY), area.maxY - frame.height))
    }

    func windowDidMove(_ notification: Notification) {
        shelf.topLeft = NSPoint(x: frame.minX, y: frame.maxY)
    }

    func open(_ items: [ShelfItem]) {
        for item in items {
            switch item.content {
            case .file: if let url = item.fileURL { NSWorkspace.shared.open(url) } else { NSSound.beep() }
            case let .link(url, _): NSWorkspace.shared.open(url)
            case .text: copy([item])
            }
        }
    }

    func copy(_ items: [ShelfItem]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(items.compactMap(\.pasteboardWriter))
    }

    func quickLook(_ items: [ShelfItem]) {
        previewURLs = items.compactMap(\.fileURL)
        guard !previewURLs.isEmpty, let preview = QLPreviewPanel.shared() else { return NSSound.beep() }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        if preview.isVisible { preview.reloadData() } else { preview.makeKeyAndOrderFront(nil) }
    }

    func share(_ items: [ShelfItem]) {
        let shared = items.compactMap(\.pasteboardWriter)
        guard !shared.isEmpty, let view = contentView else { return NSSound.beep() }
        NSSharingServicePicker(items: shared).show(relativeTo: view.bounds, of: view, preferredEdge: .maxY)
    }

    func menu(for items: [ShelfItem]) -> NSMenu {
        let menu = NSMenu()
        let files = items.compactMap(\.fileURL)
        menu.addItem(ActionMenuItem("Open", symbol: "arrow.up.forward.app") { [weak self] in self?.open(items) })
        if !files.isEmpty {
            menu.addItem(ActionMenuItem("Quick Look", symbol: "eye") { [weak self] in self?.quickLook(items) })
            menu.addItem(ActionMenuItem("Show in Finder", symbol: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting(files)
            })
        }
        menu.addItem(ActionMenuItem("Copy", symbol: "doc.on.doc") { [weak self] in self?.copy(items) })
        menu.addItem(ActionMenuItem("Share…", symbol: "square.and.arrow.up") { [weak self] in self?.share(items) })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Remove from Shelf", symbol: "minus.circle") { [weak self] in
            self?.shelf.remove(Set(items.map(\.id)))
        })
        return menu
    }

    private var target: [ShelfItem] {
        shelf.selection.isEmpty ? shelf.items : shelf.items.filter { shelf.selection.contains($0.id) }
    }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers {
        case " ": quickLook(target)
        case "\u{1B}": onClose()
        case "\u{7F}" where !shelf.selection.isEmpty: shelf.remove(shelf.selection)
        default: super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.keyCode {
        case 0:
            shelf.isExpanded = !shelf.items.isEmpty
            shelf.selection = Set(shelf.items.map(\.id))
        case 8: copy(target)
        case 9: if !shelf.add(from: .general, isDrop: false) { NSSound.beep() }
        case 13: onClose()
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

extension ShelfPanel: QLPreviewPanelDataSource {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewURLs.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        previewURLs[index] as NSURL
    }
}

extension ShelfItem {
    var pasteboardWriter: (any NSPasteboardWriting)? {
        switch content {
        case .file: fileURL.map { $0 as NSURL }
        case let .link(url, _): url as NSURL
        case let .text(text): text as NSString
        }
    }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class ShelfDropView: NSVisualEffectView {
    private let shelf: Shelf
    private var tucksAfterDrag = false

    init(shelf: Shelf) {
        self.shelf = shelf
        super.init(frame: NSRect(origin: .zero, size: ShelfPanel.compactSize))
        material = .popover
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        registerForDraggedTypes(PasteboardReader.acceptedTypes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if let source = sender.draggingSource as? NSView, source.window === window { return [] }
        shelf.isDropTarget = true
        if shelf.isTucked {
            tucksAfterDrag = true
            shelf.isTucked = false
        }
        return sender.acceptedOperation
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { finishDrag() }
    override func draggingEnded(_ sender: NSDraggingInfo) { finishDrag() }

    private func finishDrag() {
        shelf.isDropTarget = false
        guard tucksAfterDrag else { return }
        tucksAfterDrag = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self else { return }
            if self.shelf.isDropTarget { self.tucksAfterDrag = true } else { self.shelf.isTucked = true }
        }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        shelf.add(from: sender.draggingPasteboard)
    }
}
