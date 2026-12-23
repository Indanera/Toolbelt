import QuickLookThumbnailing
import SwiftUI
import ToolbeltCore

struct ShelfActions {
    let close: () -> Void
    let open: ([ShelfItem]) -> Void
    let share: ([ShelfItem]) -> Void
    let menu: ([ShelfItem]) -> NSMenu?
    let movedOut: (Set<UUID>) -> Void
    let finishMove: () -> Void
}

struct ShelfView: View {
    @ObservedObject var shelf: Shelf
    let actions: ShelfActions

    var body: some View {
        ZStack {
            if shelf.isTucked { tab.transition(.opacity) } else { content.transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: shelf.isTucked)
        .animation(.spring(duration: 0.35, bounce: 0.25), value: shelf.items.map(\.id))
        .animation(.easeOut(duration: 0.2), value: shelf.isExpanded)
        .animation(.easeOut(duration: 0.15), value: shelf.isDropTarget)
    }

    private var tab: some View {
        Image(systemName: "chevron.compact.left").font(.system(size: 34, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { WindowDragArea(verticalOnly: true, onClick: { shelf.isTucked = false }) }
            .help("Show shelf")
            .accessibilityAddTraits(.isButton).accessibilityLabel("Show shelf")
            .accessibilityAction { shelf.isTucked = false }
    }

    private var content: some View {
        VStack(spacing: 6) {
            header
            if shelf.items.isEmpty { placeholder } else if shelf.isExpanded { grid } else { pile }
            if let message = shelf.message {
                Text(message).font(.caption).foregroundStyle(.orange).lineLimit(2)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(shelf.isDropTarget ? Color.accentColor : Color.primary.opacity(0.12),
                              lineWidth: shelf.isDropTarget ? 3 : 1)
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack {
            roundButton("xmark", "Close") { actions.close() }
            WindowDragArea(onMoved: { actions.finishMove() }).frame(maxWidth: .infinity).overlay {
                Capsule().fill(.tertiary).frame(width: 36, height: 4).allowsHitTesting(false)
            }
            roundButton("chevron.right.2", "Hide at the right edge") { shelf.isTucked = true }
            roundButton("square.and.arrow.up", "Share") { actions.share(shelf.items) }
                .disabled(shelf.items.isEmpty)
        }
        .frame(height: 22)
    }

    private func roundButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 22).background(.quaternary, in: Circle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }

    private var placeholder: some View {
        VStack(spacing: 8) {
            if shelf.isReceiving {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "tray.and.arrow.down").font(.system(size: 34))
                    .scaleEffect(shelf.isDropTarget ? 1.2 : 1)
                Text("Drop here").font(.callout)
            }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pile: some View {
        VStack(spacing: 6) {
            ZStack {
                let top = Array(shelf.items.suffix(4))
                ForEach(Array(top.enumerated()), id: \.element.id) { index, item in
                    ThumbnailView(item: item)
                        .frame(width: 96, height: 96)
                        .rotationEffect(.degrees(Double(top.count - 1 - index) * (index.isMultiple(of: 2) ? 6 : -6)))
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scaleEffect(shelf.isDropTarget ? 1.06 : 1)
            .overlay {
                DragArea(items: { shelf.items }, menu: actions.menu, onClick: { _ in },
                         onDoubleClick: { actions.open(shelf.items) }, onMovedOut: actions.movedOut)
            }
            Button { shelf.isExpanded = true } label: {
                HStack(spacing: 4) {
                    if shelf.isReceiving { ProgressView().controlSize(.mini) }
                    Text(shelf.items.count == 1 ? shelf.items[0].title : "\(shelf.items.count) items")
                        .lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
                .font(.callout).padding(.horizontal, 10).padding(.vertical, 4)
                .background(.quaternary, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var grid: some View {
        VStack(spacing: 6) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(shelf.items) { ItemCell(item: $0, shelf: shelf, actions: actions).transition(.scale(scale: 0.7).combined(with: .opacity)) }
                }
            }
            Button { shelf.isExpanded = false } label: {
                Label("Collapse", systemImage: "chevron.up").font(.callout)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.quaternary, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ItemCell: View {
    let item: ShelfItem
    @ObservedObject var shelf: Shelf
    let actions: ShelfActions
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 4) {
            ThumbnailView(item: item).frame(width: 64, height: 64)
            Text(item.title).font(.caption).lineLimit(2).truncationMode(.middle)
                .multilineTextAlignment(.center).frame(height: 28, alignment: .top)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(shelf.selection.contains(item.id) ? Color.accentColor.opacity(0.25) : .clear,
                    in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            DragArea(items: { shelf.group(for: item) }, menu: actions.menu, onClick: select,
                     onDoubleClick: { actions.open([item]) }, onMovedOut: actions.movedOut)
        }
        .overlay(alignment: .topTrailing) {
            if isHovered {
                Button { shelf.remove([item.id]) } label: {
                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).font(.title3)
                }
                .buttonStyle(.plain).accessibilityLabel("Remove \(item.title)")
            }
        }
        .onHover { isHovered = $0 }
        .help(item.title)
    }

    private func select(_ modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.command) || modifiers.contains(.shift) {
            shelf.selection.formSymmetricDifference([item.id])
        } else {
            shelf.selection = [item.id]
        }
    }
}

private struct ThumbnailView: View {
    let item: ShelfItem
    @State private var thumbnail: NSImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        Group {
            if case let .text(text) = item.content {
                Text(text.prefix(200)).font(.system(size: 9)).padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            } else if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6))
            } else if item.isFile {
                Image(nsImage: item.icon).resizable().scaledToFit()
            } else {
                Image(nsImage: item.icon).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        .task(id: item.id) {
            guard let url = item.fileURL else { return }
            let request = QLThumbnailGenerator.Request(
                fileAt: url, size: CGSize(width: 96, height: 96), scale: scale, representationTypes: .thumbnail)
            thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
    }
}

private struct WindowDragArea: NSViewRepresentable {
    var verticalOnly = false
    var onClick: () -> Void = {}
    var onMoved: () -> Void = {}

    final class DragView: NSView {
        var area: WindowDragArea
        private var start: (mouse: NSPoint, origin: NSPoint)?
        private var moved = false

        init(area: WindowDragArea) {
            self.area = area
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            start = window.map { (NSEvent.mouseLocation, $0.frame.origin) }
            moved = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            let mouse = NSEvent.mouseLocation
            let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
            if !moved, hypot(dx, dy) < 3 { return }
            moved = true
            window?.setFrameOrigin(NSPoint(x: start.origin.x + (area.verticalOnly ? 0 : dx), y: start.origin.y + dy))
        }

        override func mouseUp(with event: NSEvent) {
            guard start != nil else { return }
            start = nil
            if moved { area.onMoved() } else { area.onClick() }
        }
    }

    func makeNSView(context: Context) -> DragView { DragView(area: self) }
    func updateNSView(_ view: DragView, context: Context) { view.area = self }
}
