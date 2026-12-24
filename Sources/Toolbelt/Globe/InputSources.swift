import Carbon.HIToolbox

@MainActor
enum InputSources {
    static func selectNext() {
        let filter = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true,
        ] as CFDictionary
        guard let sources = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource],
              sources.count > 1, let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return }
        let index = sources.firstIndex { id(of: $0) == id(of: current) } ?? -1
        let status = TISSelectInputSource(sources[(index + 1) % sources.count])
        if status != noErr { NSLog("Toolbelt: could not select the input source (%d)", status) }
    }

    private static func id(of source: TISInputSource) -> String? {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }
}
