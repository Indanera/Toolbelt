# Toolbelt

A macOS menu bar app that collects small tools. It has a drag-and-drop shelf,
Keep Awake and a fast language switch on the 🌐 key.

## Install

Download the zip from [Releases](https://github.com/Indanera/Toolbelt/releases), unzip it and move
`Toolbelt.app` to Applications. Needs macOS 14 or later on Apple silicon. The app is not notarized, so macOS
blocks the first launch: allow it in System Settings > Privacy & Security > Open Anyway.

## Shelf

- Drag something and shake the pointer: a shelf opens beside it. Drop files, folders, images, links or text.
- Or drop on the menu bar icon, press ⌃⌥D, or use "Open With > Toolbelt" in Finder.
- Drag the pile out to take everything; expand it to take, select or remove single items.
- Space: Quick Look. ⌘A, ⌘C, ⌘V, ⌘W, Delete and Esc work when the shelf has focus.
- Hide a shelf at the right screen edge with », or by pushing it over the edge. Click the tab to bring it
  back; a drag over the tab opens the shelf and hides it again after the drop.
- Files are referenced, not copied. As in Finder, dragging out moves within a disk; hold ⌥ to copy.
  Moved items leave the shelf, copied ones stay.
- Closed shelves stay in the menu under Recent Shelves (the last 15).

Data: `~/Library/Application Support/Toolbelt/`.

## Keep Awake

All controls are in the menu. A preset starts at once; the switch starts with the last set time. Changing
the time while it runs moves the end. Eco lowers the display to minimum brightness and restores it
afterwards. The menu bar icon is filled while Keep Awake is on.

## Fast 🌐 Language Switch

Switches to the next input source as soon as 🌐 (Fn) is released, without the pause macOS adds. Shortcuts
such as 🌐E and holding the key for longer than 0.8 s do not switch.

Turn it on in the menu and allow Toolbelt in System Settings > Privacy & Security > Input Monitoring. The
app only watches for 🌐 being pressed alone; it stores and sends nothing. While it runs, the macOS action
of the key is set to "Do Nothing"; turning it off or quitting brings the old action back.

The app is signed ad hoc, so macOS forgets the permission after every new build. If the switch in System
Settings is on but the menu still asks, remove Toolbelt from the list with − and add it again.

## Build

Needs only the Xcode Command Line Tools.

    swift test
    ./scripts/build-app.sh            # build/Toolbelt.app
    ./scripts/build-app.sh --install  # also install to ~/Applications and start

## Adding a tool

Implement `Tool` (`Sources/Toolbelt/App/Tool.swift`): `start`, `stop` and its menu items. Then add it to
`tools` in `AppDelegate`. Logic that can be tested without UI goes to `ToolbeltCore`.

## License

MIT, see [LICENSE](LICENSE).
