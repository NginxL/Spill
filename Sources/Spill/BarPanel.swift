import AppKit
import SpillCore

/// Colours from the user's design zen (Open-Jarvis/design/DESIGN.md): warm paper, ink, hairlines, one accent.
enum Palette {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    static let paper = dynamic(0xF7F5F1, 0x161513)
    static let ink = dynamic(0x1F1D1A, 0xECE8E1)
    static let muted = dynamic(0x77716A, 0x9C958C)
    static let rule = dynamic(0xE2DDD5, 0x2E2C28)
    static let accent = dynamic(0xC2562F, 0xE07A55)
}

/// What the bar shows for one item.
struct BarEntry {
    var item: MenuBarItem
    var image: NSImage
    var isCapture: Bool
}

/// The floating bar under the menu bar: one row of every item, the out-of-reach ones first.
final class BarPanel: NSPanel {
    var onPick: ((MenuBarItem, CGMouseButton) -> Void)?
    var onDismiss: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { onDismiss?() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onDismiss?() } else { super.keyDown(with: event) }
    }

    /// Lays the bar out for `entries` and places it under the menu bar of `screen`.
    func show(entries: [BarEntry], caption: String, note: String?, on screen: NSScreen, darkIcons: Bool?) {
        // Make the icons readable: light icons need the dark paper, dark icons the light one.
        if let darkIcons {
            appearance = NSAppearance(named: darkIcons ? .aqua : .darkAqua)
        } else {
            appearance = nil
        }
        let maxWidth = screen.frame.width - 16
        let root = BarView(entries: entries, caption: caption, note: note, maxWidth: maxWidth) { [weak self] item, button in
            self?.onPick?(item, button)
        }
        let size = root.fittingSize
        let width = min(size.width, maxWidth)
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        let x = max(screen.frame.minX + 8, screen.frame.maxX - 8 - width)
        let y = screen.frame.maxY - max(menuBarHeight, 24) - 6 - size.height
        contentView = root
        setFrame(NSRect(x: x, y: y, width: width, height: size.height), display: true)
        invalidateShadow()
        alphaValue = 0
        orderFrontRegardless()
        makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            animator().alphaValue = 1
        }
    }
}

/// Paper pill: caption, the out-of-reach items, a hairline, then the visible ones. When that does not
/// fit in `maxWidth`, the caption moves to its own line and the items wrap, out-of-reach ones first.
final class BarView: NSView {
    private let stack = NSStackView()

    init(entries: [BarEntry], caption: String, note: String?, maxWidth: CGFloat = .greatestFiniteMagnitude,
         pick: @escaping (MenuBarItem, CGMouseButton) -> Void) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1

        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        func text(_ s: String, _ color: NSColor) -> NSTextField {
            let t = NSTextField(labelWithString: s)
            t.font = .systemFont(ofSize: 11)
            t.textColor = color
            t.setContentCompressionResistancePriority(.required, for: .horizontal)
            return t
        }
        let header = [text(caption, Palette.muted)] + (note.map { [text($0, Palette.accent)] } ?? [])
        let hidden = entries.filter { !$0.item.state.isReachable }
        let visible = entries.filter { $0.item.state.isReachable }
        let cellWidth = { (e: BarEntry) in max(e.image.size.width, 22) }
        let headerWidth = header.reduce(0) { $0 + $1.fittingSize.width + 10 }
        let itemsWidth = entries.reduce(0) { $0 + cellWidth($1) } + 13
        let insets: CGFloat = 18

        if headerWidth + itemsWidth + insets <= maxWidth {
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.edgeInsets = NSEdgeInsets(top: 4, left: 12, bottom: 4, right: 6)
            for h in header {
                stack.addArrangedSubview(h)
                stack.setCustomSpacing(10, after: h)
            }
            for e in hidden { stack.addArrangedSubview(ItemCell(entry: e, pick: pick)) }
            if !hidden.isEmpty, !visible.isEmpty {
                let rule = Hairline(vertical: true)
                stack.addArrangedSubview(rule)
                stack.setCustomSpacing(6, after: stack.arrangedSubviews[stack.arrangedSubviews.count - 2])
                stack.setCustomSpacing(6, after: rule)
            }
            for e in visible { stack.addArrangedSubview(ItemCell(entry: e, pick: pick)) }
            return
        }

        // Wrapped: header line, then rows.
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 6, right: 10)
        let headerRow = NSStackView(views: header)
        headerRow.spacing = 10
        headerRow.edgeInsets = NSEdgeInsets(top: 0, left: 2, bottom: 2, right: 0)
        stack.addArrangedSubview(headerRow)
        let rowWidth = maxWidth - 20
        func addRows(_ group: [BarEntry]) {
            var row: [NSView] = []
            var used: CGFloat = 0
            for e in group {
                let w = cellWidth(e)
                if used + w > rowWidth, !row.isEmpty {
                    stack.addArrangedSubview(NSStackView(views: row))
                    row = []
                    used = 0
                }
                row.append(ItemCell(entry: e, pick: pick))
                used += w
            }
            if !row.isEmpty {
                let r = NSStackView(views: row)
                r.spacing = 0
                stack.addArrangedSubview(r)
            }
            for case let r as NSStackView in stack.arrangedSubviews where r !== headerRow { r.spacing = 0 }
        }
        addRows(hidden)
        if !hidden.isEmpty, !visible.isEmpty {
            let rule = Hairline(vertical: false)
            stack.addArrangedSubview(rule)
            rule.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20).isActive = true
        }
        addRows(visible)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateLayer() {
        layer?.backgroundColor = Palette.paper.cgColor
        layer?.borderColor = Palette.rule.cgColor
    }

    override var wantsUpdateLayer: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class Hairline: NSView {
    init(vertical: Bool) {
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        if vertical {
            widthAnchor.constraint(equalToConstant: 1).isActive = true
            heightAnchor.constraint(equalToConstant: 18).isActive = true
        } else {
            heightAnchor.constraint(equalToConstant: 1).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Palette.rule.cgColor }
}

/// One item: its real picture at menu bar size, a soft highlight on hover, a small accent dot under it.
final class ItemCell: NSView {
    private let entry: BarEntry
    private let pick: (MenuBarItem, CGMouseButton) -> Void
    private let imageView = NSImageView()
    private let dot = NSView()
    private var hovering = false { didSet { needsDisplay = true; dot.isHidden = !hovering } }

    init(entry: BarEntry, pick: @escaping (MenuBarItem, CGMouseButton) -> Void) {
        self.entry = entry
        self.pick = pick
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let size = entry.image.size
        let height: CGFloat = 30
        widthAnchor.constraint(equalToConstant: max(size.width, 22)).isActive = true
        heightAnchor.constraint(equalToConstant: height).isActive = true
        imageView.image = entry.image
        imageView.imageScaling = .scaleProportionallyDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: size.width),
            imageView.heightAnchor.constraint(equalToConstant: min(size.height, height)),
        ])
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 1.5
        dot.isHidden = true
        dot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dot)
        NSLayoutConstraint.activate([
            dot.centerXAnchor.constraint(equalTo: centerXAnchor),
            dot.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            dot.widthAnchor.constraint(equalToConstant: 3),
            dot.heightAnchor.constraint(equalToConstant: 3),
        ])
        toolTip = entry.item.displayName
        setAccessibilityRole(.button)
        setAccessibilityLabel(entry.item.displayName)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) {
        pick(entry.item, event.modifierFlags.contains(.control) ? .right : .left)
    }
    override func rightMouseUp(with event: NSEvent) { pick(entry.item, .right) }
    override func accessibilityPerformPress() -> Bool { pick(entry.item, .left); return true }

    override func draw(_ dirtyRect: NSRect) {
        dot.layer?.backgroundColor = Palette.accent.cgColor
        guard hovering else { return }
        Palette.ink.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 2), xRadius: 6, yRadius: 6).fill()
    }
}
