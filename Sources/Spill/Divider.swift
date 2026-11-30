import AppKit
import SpillCore

/// Spill's invisible divider: a status item with no picture. Closed it is 10 000 points wide, which pushes
/// every item left of it out of sight (the way Ice and Bartender hide items); open it is a few points wide.
@MainActor
final class Divider: DividerControl {
    static let autosaveName = "SpillDivider"
    static let openLength: CGFloat = 8
    static let closedLength: CGFloat = 10_000

    private let item: NSStatusItem
    private(set) var isOpen = true

    init() {
        item = NSStatusBar.system.statusItem(withLength: Self.openLength)
        item.autosaveName = Self.autosaveName
        item.button?.image = nil
        item.button?.isEnabled = false
    }

    var windowID: CGWindowID? { item.button?.window.map { CGWindowID($0.windowNumber) } }

    func setOpen(_ open: Bool) {
        isOpen = open
        item.length = open ? Self.openLength : Self.closedLength
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }
}
