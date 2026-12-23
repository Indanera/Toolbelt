import AppKit
import Carbon.HIToolbox
import ToolbeltCore

@MainActor
final class ShelfTool: Tool {
    private enum Setting {
        static let shake = "shelf.openOnShake"
        static let removeAfterDrag = "shelf.removeAfterDrag"
    }
    private static let recentLimit = 15

    private let defaults = UserDefaults.standard
    private let monitor = ShakeMonitor()
    private var storage: ShelfStorage?
    private var hotKey: HotKey?
    private var panels: [UUID: ShelfPanel] = [:]
    private var recent: [ShelfRecord] = []
    private var emptyShelfTimer: Timer?
    private var shakenShelfID: UUID?

    func start() {
        defaults.register(defaults: [Setting.shake: true, Setting.removeAfterDrag: true])
        do {
            let storage = try ShelfStorage(directory: URL.applicationSupportDirectory.appending(path: "Toolbelt/Shelf"))
            self.storage = storage
            restore(from: storage)
        } catch {
            showError("Shelf storage is not available", error)
        }
        monitor.onShake = { [weak self] in self?.shaken() }
        if defaults.bool(forKey: Setting.shake) { monitor.start() }
        hotKey = HotKey(keyCode: kVK_ANSI_D, modifiers: controlKey | optionKey) { [weak self] in self?.newShelf() }
        if hotKey == nil { NSLog("Toolbelt: could not register Control-Option-D") }
    }

    func stop() {
        monitor.stop()
        hotKey?.invalidate()
        save()
    }

    private func restore(from storage: ShelfStorage) {
        do {
            let records = try storage.load()
            storage.removeOrphans(keeping: records)
            recent = records.filter { !$0.isOpen }
            for record in records where record.isOpen { open(Shelf(storage: storage, record: record)) }
        } catch {
            do { try storage.setAsideIndex() } catch {
                self.storage = nil
                return showError("Saved shelves could not be read or set aside", error)
            }
            showError("Saved shelves could not be read; starting with none", error)
        }
    }

    private func save() {
        let open = panels.values.map(\.shelf).filter { !$0.items.isEmpty }.map { $0.record(isOpen: true) }
        do { try storage?.save(open + recent) } catch { NSLog("Toolbelt: saving shelves failed: \(error)") }
    }

    @discardableResult
    func newShelf() -> Shelf? {
        guard let storage else { return nil }
        let shelf = Shelf(storage: storage)
        open(shelf)
        return shelf
    }

    func newShelf(files: [URL]) {
        guard !files.isEmpty else { return }
        newShelf()?.add(files: files)
    }

    func newShelf(from pasteboard: NSPasteboard, isDrop: Bool = true) -> Bool {
        guard let shelf = newShelf() else { return false }
        let added = shelf.add(from: pasteboard, isDrop: isDrop)
        if !added, shelf.message == nil { close(shelf) }
        return added
    }

    private func open(_ shelf: Shelf) {
        let panel = ShelfPanel(shelf: shelf)
        panel.onClose = { [weak self, weak shelf] in shelf.map { self?.close($0) } }
        panel.onMovedOut = { [weak self, weak shelf] ids in shelf.map { self?.movedOut(ids, from: $0) } }
        shelf.onChange = { [weak self, weak shelf] in shelf.map { self?.changed($0) } }
        panels[shelf.id] = panel
        panel.show()
    }

    private func changed(_ shelf: Shelf) {
        if panels[shelf.id] == nil {
            recent.removeAll { $0.id == shelf.id }
            addToRecent(shelf)
        }
        save()
    }

    private func addToRecent(_ shelf: Shelf) {
        guard !shelf.items.isEmpty else { return }
        recent.insert(shelf.record(isOpen: false), at: 0)
        recent = Array(recent.prefix(Self.recentLimit))
    }

    private func close(_ shelf: Shelf) {
        guard let panel = panels.removeValue(forKey: shelf.id) else { return }
        panel.dismiss()
        addToRecent(shelf)
        save()
    }

    private func reopen(_ record: ShelfRecord) {
        guard let storage else { return }
        recent.removeAll { $0.id == record.id }
        var record = record
        record.topLeft = nil
        record.isTucked = nil
        open(Shelf(storage: storage, record: record))
        save()
    }

    private func movedOut(_ ids: Set<UUID>, from shelf: Shelf) {
        guard defaults.bool(forKey: Setting.removeAfterDrag) else { return }
        if !shelf.isReceiving, shelf.items.allSatisfy({ ids.contains($0.id) }) { close(shelf) } else { shelf.remove(ids) }
    }

    private func shaken() {
        if let empty = panels.values.first(where: { $0.shelf.items.isEmpty && !$0.shelf.isReceiving }) {
            empty.shelf.isTucked = false
            empty.moveToPointer()
            if empty.shelf.id == shakenShelfID { closeIfLeftEmpty(empty.shelf) }
        } else if let shelf = newShelf() {
            shakenShelfID = shelf.id
            closeIfLeftEmpty(shelf)
        }
    }

    private func closeIfLeftEmpty(_ shelf: Shelf) {
        emptyShelfTimer?.invalidate()
        var releasedAt: Date?
        emptyShelfTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self, weak shelf] timer in
            MainActor.assumeIsolated {
                guard let self, let shelf, shelf.items.isEmpty, !shelf.isReceiving, shelf.message == nil else {
                    timer.invalidate()
                    return
                }
                guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
                let released = releasedAt ?? .now
                releasedAt = released
                if Date.now.timeIntervalSince(released) > 0.8 {
                    timer.invalidate()
                    self.close(shelf)
                }
            }
        }
    }

    func menuItems() -> [NSMenuItem] {
        let new = ActionMenuItem("New Shelf", symbol: "plus.rectangle.on.rectangle") { [weak self] in self?.newShelf() }
        if hotKey != nil {
            new.keyEquivalent = "d"
            new.keyEquivalentModifierMask = [.control, .option]
        }
        let clipboard = ActionMenuItem("New Shelf from Clipboard", symbol: "doc.on.clipboard") { [weak self] in
            if self?.newShelf(from: .general, isDrop: false) != true { NSSound.beep() }
        }
        let recentItem = NSMenuItem(title: "Recent Shelves", action: nil, keyEquivalent: "")
        recentItem.image = NSImage(systemSymbolName: "clock", accessibilityDescription: nil)
        recentItem.isEnabled = !recent.isEmpty
        if !recent.isEmpty {
            let submenu = NSMenu()
            for record in recent {
                let more = record.items.count > 1 ? " + \(record.items.count - 1) more" : ""
                let title = String((record.items.first?.title ?? "").prefix(40)) + more
                submenu.addItem(ActionMenuItem(title) { [weak self] in self?.reopen(record) })
            }
            submenu.addItem(.separator())
            submenu.addItem(ActionMenuItem("Clear Recent") { [weak self] in
                self?.recent = []
                self?.save()
            })
            recentItem.submenu = submenu
        }
        return [
            new, clipboard, recentItem, .separator(),
            toggle("Shake to Open Shelf", Setting.shake) { [weak self] on in
                if on { self?.monitor.start() } else { self?.monitor.stop() }
            },
            toggle("Remove Moved Items", Setting.removeAfterDrag),
        ]
    }

    private func toggle(_ title: String, _ key: String, changed: @escaping (Bool) -> Void = { _ in }) -> NSMenuItem {
        let isOn = defaults.bool(forKey: key)
        return ActionMenuItem(title, isOn: isOn) { [defaults] in
            defaults.set(!isOn, forKey: key)
            changed(!isOn)
        }
    }
}
