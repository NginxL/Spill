import AppKit
import Combine
import SpillCore

/// One menu bar item with its picture.
struct Entry: Identifiable {
    var item: MenuBarItem
    var image: NSImage
    var isCapture: Bool
    var id: CGWindowID { item.windowID }
}

/// What the panel and the settings window show: every item, what the user chose, what needs attention.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var stored: [String: Placement] = [:]
    @Published private(set) var permissions = Snapshot.Permissions(accessibility: true, screenRecording: true)
    @Published private(set) var otherManagers: [String] = []
    @Published private(set) var hasNotch = false
    /// Items being moved right now.
    @Published var moving: Set<CGWindowID> = []
    let store: PlacementStore

    init(store: PlacementStore = PlacementStore()) { self.store = store }

    func refresh(snapshot snap: Snapshot = Enumerator.snapshot()) {
        apply(snap, Self.pictures(for: snap))
    }

    private var refreshing = false

    /// Reads the menu bar off the main thread (accessibility labels and pictures take about half a second) and
    /// updates when done, so the panel can open at once with what was read last time.
    func refreshInBackground() {
        guard !refreshing else { return }
        refreshing = true
        let displays = Enumerator.displays()
        Task.detached(priority: .userInitiated) {
            let snap = Enumerator.snapshot(displays: displays)
            let pictures = Self.pictures(for: snap)
            await MainActor.run {
                self.apply(snap, pictures)
                self.refreshing = false
            }
        }
    }

    nonisolated private static func pictures(for snap: Snapshot) -> [Entry] {
        snap.items.map { item in
            if snap.permissions.screenRecording, let cg = Capture.image(windowID: item.windowID) {
                let image = NSImage(cgImage: cg, size: item.frame.size)
                // A silhouette is redrawn in ink, so it reads on light and dark paper; coloured icons stay as they are.
                image.isTemplate = Capture.isMonochrome(cg)
                return Entry(item: item, image: image, isCapture: true)
            }
            return Entry(item: item, image: fallbackImage(for: item), isCapture: false)
        }
    }

    private func apply(_ snap: Snapshot, _ pictures: [Entry]) {
        entries = pictures
        stored = store.all
        permissions = snap.permissions
        otherManagers = snap.otherBarManagers
        hasNotch = snap.displays.contains { $0.notch != nil }
    }

    /// A fixed set of generic items, for README pictures and design checks (`spill render --demo`).
    static func demo() -> Library {
        let library = Library(store: PlacementStore(defaults: UserDefaults(suiteName: "spill-demo-\(UUID().uuidString)")!))
        func make(_ id: CGWindowID, _ name: String, _ symbol: String, _ app: String, x: CGFloat, state: ItemState,
                  identifier: String? = nil) -> Entry {
            let item = MenuBarItem(windowID: id, pid: 1, app: app, bundleID: "demo.\(id)", name: name == app ? nil : name,
                                   identifier: identifier, frame: CGRect(x: x, y: 0, width: 36, height: 24),
                                   isOnScreen: state == .visible, state: state)
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
            image.isTemplate = true
            return Entry(item: item, image: image, isCapture: true)
        }
        library.entries = [
            make(1, "Timer", "stopwatch", "Timer", x: -50, state: .hidden),
            make(2, "Mouse Utility", "computermouse", "Mouse Utility", x: 0, state: .behindNotch),
            make(3, "VPN", "shield", "VPN", x: 40, state: .behindNotch),
            make(4, "Cloud Sync", "cloud", "Cloud Sync", x: 80, state: .behindNotch),
            make(5, "Chat", "bubble.left", "Chat", x: 120, state: .behindNotch),
            make(6, "Clipboard", "list.clipboard", "Clipboard", x: 160, state: .behindNotch),
            make(7, "Fan Control", "fan", "Fan Control", x: 900, state: .visible),
            make(8, "Calendar", "calendar", "Calendar", x: 940, state: .visible),
            make(9, "Wi‑Fi", "wifi", "Control Center", x: 980, state: .visible, identifier: "demo.wifi"),
            make(10, "Battery", "battery.100", "Control Center", x: 1020, state: .visible, identifier: "demo.battery"),
            make(11, "Sound", "speaker.wave.2", "Control Center", x: 1060, state: .visible, identifier: "demo.sound"),
            make(12, "Bluetooth", "antenna.radiowaves.left.and.right", "Control Center", x: 1100, state: .visible, identifier: "demo.bluetooth"),
            make(13, "Clock", "clock", "Control Center", x: 1140, state: .visible, identifier: "com.apple.menuextra.clock"),
        ]
        library.stored = [library.entries[0].item.key: .hidden]
        library.hasNotch = true
        return library
    }

    func effective(_ entry: Entry) -> Placement { Arrangement.effective(entry.item, stored: stored) }

    /// What the panel lists.
    var tucked: [Entry] {
        let ids = Arrangement.panelItems(entries.map(\.item), stored: stored).map(\.windowID)
        return ids.compactMap { id in entries.first { $0.id == id } }
    }

    var counts: Arrangement.Counts { Arrangement.counts(entries.map(\.item), stored: stored) }

    /// Entries in menu bar order, grouped by what the user sees.
    func group(_ placement: Placement) -> [Entry] {
        Arrangement.ordered(entries.map(\.item)).compactMap { item in
            entries.first { $0.id == item.windowID }
        }.filter { effective($0) == placement }
    }

    /// At most one line that needs the user, in the order of importance.
    var note: (text: String, action: Note.Action)? {
        if !permissions.accessibility { return ("Spill needs Accessibility to open these.", .accessibility) }
        if let other = otherManagers.first { return ("Quit \(other) first: both move items.", .none) }
        if !permissions.screenRecording { return ("Allow Screen Recording to show the real icons.", .screenRecording) }
        return nil
    }

    enum Note { enum Action { case accessibility, screenRecording, none } }

    func setStored(_ placement: Placement, for item: MenuBarItem) {
        store.set(placement, for: item)
        stored = store.all
    }

    nonisolated static func fallbackImage(for item: MenuBarItem) -> NSImage {
        let icon = NSRunningApplication(processIdentifier: item.pid)?.icon
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        let size = NSSize(width: 26, height: 22)
        return NSImage(size: size, flipped: false) { rect in
            icon.draw(in: NSRect(x: (rect.width - 18) / 2, y: (rect.height - 18) / 2, width: 18, height: 18))
            return true
        }
    }
}
