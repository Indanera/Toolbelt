import AppKit
import IOKit.pwr_mgt
import SwiftUI

@MainActor
final class AwakeTool: ObservableObject, Tool {
    private enum Setting {
        static let minutes = "awake.minutes"
        static let unlimited = "awake.unlimited"
        static let eco = "awake.eco"
        static let savedBrightness = "awake.savedBrightness"
    }
    static let minuteRange = 5...(48 * 60)
    private static let ecoBrightness: Float = 0.03

    @Published private(set) var isActive = false
    @Published private(set) var endDate: Date?
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var minutes: Int
    @Published private(set) var isUnlimited: Bool
    @Published private(set) var isEco: Bool
    @Published private(set) var message: String?
    var onActiveChange: (Bool) -> Void = { _ in }

    private let defaults: UserDefaults
    private var assertion: IOPMAssertionID?
    private var ticker: Timer?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Setting.minutes: 60])
        minutes = min(max(defaults.integer(forKey: Setting.minutes), Self.minuteRange.lowerBound), Self.minuteRange.upperBound)
        isUnlimited = defaults.bool(forKey: Setting.unlimited)
        isEco = defaults.bool(forKey: Setting.eco)
    }

    func start() { restoreBrightness() }
    func stop() { deactivate() }

    func menuItems() -> [NSMenuItem] {
        let item = NSMenuItem()
        let view = NSHostingView(rootView: AwakeMenuView(tool: self))
        view.frame.size = view.fittingSize
        view.autoresizingMask = .width
        item.view = view
        return [item]
    }

    func activate() {
        if assertion == nil {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertPreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Toolbelt: Keep Awake" as CFString, &id)
            guard result == kIOReturnSuccess else {
                message = "macOS refused to prevent sleep (code \(result))"
                return
            }
            assertion = id
        }
        message = nil
        endDate = isUnlimited ? nil : Date(timeIntervalSinceNow: TimeInterval(minutes * 60))
        if isEco { dimDisplay() }
        if !isActive {
            isActive = true
            onActiveChange(true)
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
        }
        tick()
    }

    func deactivate() {
        ticker?.invalidate()
        ticker = nil
        if let assertion { IOPMAssertionRelease(assertion) }
        assertion = nil
        restoreBrightness()
        endDate = nil
        remaining = 0
        if isActive {
            isActive = false
            onActiveChange(false)
        }
    }

    func activate(minutes: Int?) {
        isUnlimited = minutes == nil
        if let minutes { self.minutes = minutes }
        saveSettings()
        activate()
    }

    func adjust(by delta: Int) {
        let new = min(max(minutes + delta, Self.minuteRange.lowerBound), Self.minuteRange.upperBound)
        let change = new - minutes
        minutes = new
        let wasUnlimited = isUnlimited
        isUnlimited = false
        saveSettings()
        guard isActive else { return }
        if wasUnlimited {
            activate()
        } else if let end = endDate {
            endDate = max(end.addingTimeInterval(TimeInterval(change * 60)), Date(timeIntervalSinceNow: 60))
            tick()
        }
    }

    func setEco(_ on: Bool) {
        isEco = on
        message = nil
        saveSettings()
        guard isActive else { return }
        if on { dimDisplay() } else { restoreBrightness() }
    }

    private func saveSettings() {
        defaults.set(minutes, forKey: Setting.minutes)
        defaults.set(isUnlimited, forKey: Setting.unlimited)
        defaults.set(isEco, forKey: Setting.eco)
    }

    private func tick() {
        guard let endDate else { return }
        remaining = endDate.timeIntervalSinceNow
        if remaining <= 0 { deactivate() }
    }

    private func dimDisplay() {
        guard defaults.object(forKey: Setting.savedBrightness) == nil else { return }
        guard let current = DisplayBrightness.get(), DisplayBrightness.set(Self.ecoBrightness) else {
            message = "Eco cannot change this display's brightness"
            return
        }
        defaults.set(current, forKey: Setting.savedBrightness)
    }

    private func restoreBrightness() {
        guard defaults.object(forKey: Setting.savedBrightness) != nil else { return }
        guard DisplayBrightness.set(defaults.float(forKey: Setting.savedBrightness)) else { return }
        defaults.removeObject(forKey: Setting.savedBrightness)
    }
}
