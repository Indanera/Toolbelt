import AppKit

@MainActor
final class GlobeTool: Tool {
    private enum Setting {
        static let enabled = "globe.enabled"
        static let savedAction = "globe.savedAction"
    }

    private let defaults: UserDefaults
    private let monitor = GlobeKeyMonitor()
    private var permissionTimer: Timer?
    private var isRunning = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        monitor.onTap = { InputSources.selectNext() }
    }

    private var isEnabled: Bool { defaults.bool(forKey: Setting.enabled) }

    func start() {
        if isEnabled { activate() } else { restoreSystemAction() }
    }

    func stop() { deactivate() }

    func menuItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = [
            ActionMenuItem("Fast 🌐 Language Switch", symbol: "globe", isOn: isEnabled) { [weak self] in
                self?.toggle()
            },
        ]
        if isEnabled, !isRunning {
            items.append(ActionMenuItem("Allow Input Monitoring…", symbol: "exclamationmark.triangle") {
                let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
                if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
            })
        }
        return items
    }

    private func toggle() {
        let enable = !isEnabled
        defaults.set(enable, forKey: Setting.enabled)
        if enable { activate() } else { deactivate() }
    }

    private func activate() {
        guard !isRunning else { return }
        guard CGPreflightListenEventAccess(), monitor.start() else {
            restoreSystemAction()
            waitForPermission()
            return
        }
        guard turnOffSystemAction() else {
            monitor.stop()
            restoreSystemAction()
            NSLog("Toolbelt: could not turn off the macOS action of the Globe key")
            return
        }
        permissionTimer?.invalidate()
        permissionTimer = nil
        isRunning = true
    }

    private func deactivate() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        monitor.stop()
        isRunning = false
        restoreSystemAction()
    }

    private func waitForPermission() {
        guard permissionTimer == nil else { return }
        CGRequestListenEventAccess()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if CGPreflightListenEventAccess() { self?.activate() }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func turnOffSystemAction() -> Bool {
        guard let current = GlobeKeyAction.get() else { return false }
        guard current != GlobeKeyAction.doNothing else { return true }
        defaults.set(current, forKey: Setting.savedAction)
        return GlobeKeyAction.set(GlobeKeyAction.doNothing)
    }

    private func restoreSystemAction() {
        guard defaults.object(forKey: Setting.savedAction) != nil else { return }
        guard GlobeKeyAction.set(defaults.integer(forKey: Setting.savedAction)) else { return }
        defaults.removeObject(forKey: Setting.savedAction)
    }
}
