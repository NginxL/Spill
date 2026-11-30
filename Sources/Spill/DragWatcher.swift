import AppKit
import SpillCore
import SwiftUI

/// Notices when the user Command-drags a menu bar item and lets go of it on Spill's icon:
/// that is "put this one in Spill". While the drag is on, a small hint says where to drop.
@MainActor
final class DragWatcher {
    private let iconFrame: () -> NSRect?
    private let onHint: (Bool) -> Void
    private let onDrop: (CGWindowID) -> Void
    private var monitor: Any?
    private var dragging: CGWindowID?
    private var start = NSPoint.zero
    private var hinted = false

    init(iconFrame: @escaping () -> NSRect?, onHint: @escaping (Bool) -> Void, onDrop: @escaping (CGWindowID) -> Void) {
        self.iconFrame = iconFrame
        self.onHint = onHint
        self.onDrop = onDrop
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let type = event.type, flags = event.modifierFlags
            Task { @MainActor in self?.handle(type, command: flags.contains(.command)) }
        }
    }

    deinit { if let monitor { NSEvent.removeMonitor(monitor) } }

    private func handle(_ type: NSEvent.EventType, command: Bool) {
        let p = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown:
            dragging = nil
            hinted = false
            guard command, let primary = NSScreen.screens.first else { return }
            let cg = CGPoint(x: p.x, y: primary.frame.height - p.y)
            if let item = Enumerator.items(withLabels: false).first(where: { $0.state == .visible && $0.frame.contains(cg) }) {
                dragging = item.windowID
                start = p
            }
        case .leftMouseDragged:
            guard dragging != nil, !hinted, hypot(p.x - start.x, p.y - start.y) > 10 else { return }
            hinted = true
            onHint(true)
        case .leftMouseUp:
            guard let id = dragging else { return }
            dragging = nil
            if hinted { onHint(false) }
            hinted = false
            if let frame = iconFrame(), frame.insetBy(dx: -18, dy: -10).contains(p) { onDrop(id) }
        default: break
        }
    }
}

/// "Drop on Spill to tuck it away": a small pill under the icon while a menu bar item is being dragged.
final class HintWindow: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
    }

    @MainActor
    func show(under icon: NSRect) {
        let width: CGFloat = 236
        let view = NSHostingView(rootView: HintView())
        let size = NSSize(width: width, height: 54 + PopoverShape.arrowHeight - 14)
        view.frame = NSRect(origin: .zero, size: size)
        contentView = view
        setFrame(NSRect(x: icon.midX - width / 2, y: icon.minY - size.height + 2, width: width, height: size.height), display: true)
        invalidateShadow()
        orderFrontRegardless()
    }
}

struct HintView: View {
    var body: some View {
        Text("Drop it on Spill's icon to tuck it away")
            .font(.system(size: 12))
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.top, 10 + PopoverShape.arrowHeight)
            .padding(.bottom, 10)
            .frame(width: 236)
            .background(PopoverShape(arrowX: 118, radius: 12).fill(Color.paper)
                .overlay(PopoverShape(arrowX: 118, radius: 12).stroke(Color.rule, lineWidth: 1)))
    }
}
