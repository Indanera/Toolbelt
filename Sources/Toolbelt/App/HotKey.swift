import Carbon.HIToolbox

@MainActor
final class HotKey {
    private var hotKey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private let action: () -> Void
    private let id: UInt32
    private static var lastID: UInt32 = 0

    init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
        self.action = action
        Self.lastID += 1
        id = Self.lastID

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            return MainActor.assumeIsolated {
                let hotKey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                guard pressed.id == hotKey.id else { return OSStatus(eventNotHandledErr) }
                hotKey.action()
                return noErr
            }
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)

        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                                         EventHotKeyID(signature: 0x544C_4254, id: id),
                                         GetApplicationEventTarget(), 0, &hotKey)
        guard status == noErr else {
            invalidate()
            return nil
        }
    }

    func invalidate() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
        hotKey = nil
        eventHandler = nil
    }
}
