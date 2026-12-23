import AppKit
import ToolbeltCore

@MainActor
final class ShakeMonitor {
    var onShake: () -> Void = {}
    private var monitor: Any?
    private var detector = ShakeDetector()
    private var changeCountAtMouseDown = NSPasteboard(name: .drag).changeCount

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
            [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) {
        guard event.type == .leftMouseDragged else {
            detector.reset()
            changeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
            return
        }
        guard detector.add(x: NSEvent.mouseLocation.x, at: event.timestamp) else { return }
        let pasteboard = NSPasteboard(name: .drag)
        guard pasteboard.changeCount != changeCountAtMouseDown,
              pasteboard.availableType(from: PasteboardReader.acceptedTypes) != nil else {
            NSLog("Toolbelt: shake ignored, new drag: %d, types: %@",
                  pasteboard.changeCount != changeCountAtMouseDown ? 1 : 0,
                  (pasteboard.types ?? []).map(\.rawValue).joined(separator: ", "))
            return
        }
        onShake()
    }
}
