import AppKit
import SpillCore

/// What the bar shows right now: pictures of every item, the one-line caption, and at most one note.
struct BarModel {
    var entries: [BarEntry]
    var caption: String
    var note: String?
    /// True when the captured icons are dark (drawn for a light menu bar); nil when nothing was captured.
    var darkIcons: Bool?

    static func make(snapshot snap: Snapshot = Enumerator.snapshot()) -> BarModel {
        var captures: [CGImage] = []
        let entries: [BarEntry] = snap.items.map { item in
            if snap.permissions.screenRecording, let cg = Capture.image(windowID: item.windowID) {
                captures.append(cg)
                return BarEntry(item: item, image: NSImage(cgImage: cg, size: item.frame.size), isCapture: true)
            }
            return BarEntry(item: item, image: fallbackImage(for: item), isCapture: false)
        }
        let hidden = snap.hiddenCount
        let hasNotch = snap.displays.contains { $0.notch != nil }
        let onlyNotch = snap.items.allSatisfy { $0.state != .hidden }
        let caption: String = if hidden == 0 {
            "All \(snap.items.count) in view"
        } else if hasNotch, onlyNotch {
            "\(hidden) behind the notch"
        } else {
            "\(hidden) out of sight"
        }
        var note: String?
        if !snap.permissions.accessibility {
            note = "Allow Accessibility to open them"
        } else if let other = snap.otherBarManagers.first {
            note = "Quit \(other) first"
        } else if !snap.permissions.screenRecording {
            note = "Allow Screen Recording for real icons"
        }
        return BarModel(entries: entries, caption: caption, note: note,
                        darkIcons: Capture.iconsAreLight(captures).map { !$0 })
    }

    static func fallbackImage(for item: MenuBarItem) -> NSImage {
        let icon = NSRunningApplication(processIdentifier: item.pid)?.icon
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        let size = NSSize(width: 26, height: 22)
        return NSImage(size: size, flipped: false) { rect in
            icon.draw(in: NSRect(x: (rect.width - 18) / 2, y: (rect.height - 18) / 2, width: 18, height: 18))
            return true
        }
    }

    /// Draws the bar into a PNG without showing anything on screen.
    @MainActor
    func renderPNG(to url: URL, dark: Bool?, maxWidth: CGFloat = (NSScreen.main?.frame.width ?? 1496) - 16) throws {
        let view = BarView(entries: entries, caption: caption, note: note, maxWidth: maxWidth) { _, _ in }
        let appearanceName: NSAppearance.Name? = dark.map { $0 ? .darkAqua : .aqua } ?? darkIcons.map { $0 ? .aqua : .darkAqua }
        if let appearanceName { view.appearance = NSAppearance(named: appearanceName) }
        let size = view.fittingSize
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        var result: Data?
        (view.appearance ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance {
            view.updateLayer()
            for sub in view.subviews { sub.needsDisplay = true }
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            result = rep.representation(using: .png, properties: [:])
        }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        try result.write(to: url)
    }
}
