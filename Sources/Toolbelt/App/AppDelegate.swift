import AppKit
import ServiceManagement

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let shelf = ShelfTool()
    private let awake = AwakeTool()
    private let globe = GlobeTool()
    private lazy var tools: [any Tool] = [shelf, awake, globe]
    private var statusItem: NSStatusItem?
    private var filesAtLaunch: [URL] = []

    static func main() {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        NSApplication.shared.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        if let button = item.button {
            let dropView = StatusDropView(frame: button.bounds)
            dropView.autoresizingMask = [.width, .height]
            dropView.onDrop = { [weak self] in self?.shelf.newShelf(from: $0) ?? false }
            button.addSubview(dropView)
        }
        statusItem = item
        showIcon(isAwake: false)
        awake.onActiveChange = { [weak self] in self?.showIcon(isAwake: $0) }
        tools.forEach { $0.start() }
        shelf.newShelf(files: filesAtLaunch)
        filesAtLaunch = []
    }

    private func showIcon(isAwake: Bool) {
        statusItem?.button?.image = NSImage(
            systemSymbolName: isAwake ? "tray.full.fill" : "tray.full",
            accessibilityDescription: isAwake ? "Toolbelt, Keep Awake is on" : "Toolbelt")
    }

    func applicationWillTerminate(_ notification: Notification) {
        tools.forEach { $0.stop() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        if statusItem == nil { filesAtLaunch += files } else { shelf.newShelf(files: files) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for tool in tools {
            tool.menuItems().forEach(menu.addItem)
            menu.addItem(.separator())
        }
        let isLoginItem = SMAppService.mainApp.status == .enabled
        menu.addItem(ActionMenuItem("Launch at Login", isOn: isLoginItem) {
            do {
                if isLoginItem { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
            } catch {
                showError("Could not change the login item", error)
            }
        })
        let quit = ActionMenuItem("Quit Toolbelt") { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }
}

@MainActor
func showError(_ title: String, _ error: Error) {
    NSApp.activate()
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = title
    alert.informativeText = error.localizedDescription
    alert.runModal()
}
