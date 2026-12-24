import AppKit
import Carbon.HIToolbox
import ToolbeltCore

@MainActor
final class GlobeKeyMonitor {
    var onTap: () -> Void = {}
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var detector = GlobeTapDetector()
    private static let globeKeyCode: Int64 = 179

    func start() -> Bool {
        guard tap == nil else { return true }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mediaKeys = CGEventMask(1) << NSEvent.EventType.systemDefined.rawValue
        let mask = types.reduce(mediaKeys) { $0 | CGEventMask(1) << $1.rawValue }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
            callback: { _, type, event, context in
                if let context {
                    MainActor.assumeIsolated {
                        Unmanaged<GlobeKeyMonitor>.fromOpaque(context).takeUnretainedValue().handle(type, event)
                    }
                }
                return Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        detector.reset()
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            detector.reset()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard let input = input(type, event) else { return }
        if detector.handle(input, at: TimeInterval(event.timestamp) / 1_000_000_000) { onTap() }
    }

    private func input(_ type: CGEventType, _ event: CGEvent) -> GlobeTapDetector.Input? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .flagsChanged, keyCode == Int64(kVK_Function) {
            guard event.flags.contains(.maskSecondaryFn) else { return .globeUp }
            let others: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
            return .globeDown(otherModifiers: !event.flags.isDisjoint(with: others))
        }
        if type == .keyDown, keyCode == Self.globeKeyCode { return nil }
        if type.rawValue == UInt32(NSEvent.EventType.systemDefined.rawValue) {
            return NSEvent(cgEvent: event)?.subtype.rawValue == 8 ? .other : nil
        }
        return .other
    }
}
