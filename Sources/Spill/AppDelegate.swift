import AppKit
import SpillCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var divider: Divider?
    private let panel = PanelWindow()
    private let library = Library()
    private var settingsWindow: SettingsWindow?
    private var hotkey: Hotkey?
    private var monitors: [Any] = []
    private var dragWatcher: DragWatcher?
    private let hint = HintWindow()
    private let autosaveName = "SpillItem"

    func applicationDidFinishLaunching(_ note: Notification) {
        // Earlier builds pinned the icon at the far right; now it is put in the last slot before the notch at every launch.
        UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position \(autosaveName)")
        UserDefaults.standard.removeObject(forKey: "boundaryPlaced")

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = autosaveName
        if let button = statusItem.button {
            button.image = Art.glyph()
            button.image?.accessibilityDescription = "Spill"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let defaults = UserDefaults.standard
        let code = (defaults.object(forKey: "hotkeyKeyCode") as? Int).map(UInt32.init) ?? Hotkey.defaultKeyCode
        let mods = (defaults.object(forKey: "hotkeyModifiers") as? Int).map(UInt32.init) ?? Hotkey.defaultModifiers
        hotkey = Hotkey(keyCode: code, modifiers: mods) { [weak self] in self?.toggle() }

        panel.onDismiss = { [weak self] in self?.dismiss() }
        ItemDriver.shared.log = { NSLog("Spill: %@", $0) }

        // Clicking the notch opens the panel; clicking anywhere else closes it.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            Task { @MainActor in self?.globalClick(event) }
        }) { monitors.append(m) }

        // Command-drag a menu bar item onto Spill's icon to put it in Spill.
        dragWatcher = DragWatcher(
            dropZones: { [weak self] in
                guard let self, let f = self.statusItem.button?.window?.frame else { return [] }
                // The icon with room either side (the neighbours slide aside while an item is dragged), the hint
                // under it, and the panel if it is open.
                var zones = [NSRect(x: f.minX - 70, y: f.minY - 12, width: f.width + 100, height: f.height + 24)]
                if self.hint.isVisible { zones.append(self.hint.frame) }
                if self.panel.isVisible { zones.append(self.panel.frame) }
                return zones
            },
            onHint: { [weak self] on in
                guard let self else { return }
                if on, let frame = self.statusItem.button?.window?.frame {
                    let screen = NSScreen.screens.first { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }
                    var notch: CGRect?
                    if let screen, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
                        notch = Geometry.notchRect(screenFrame: screen.frame, topLeft: l, topRight: r, safeTop: screen.safeAreaInsets.top)
                    }
                    self.hint.open(under: frame, notch: notch)
                } else {
                    self.hint.close(swallowed: false)
                }
            },
            onDrop: { [weak self] id in
                self?.hint.close(swallowed: true)
                self?.dropped(id)
            })

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: CLI.showNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.show() }
        }
        dnc.addObserver(forName: CLI.settingsNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.openSettings() }
        }
        dnc.addObserver(forName: CLI.placeNote, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["windowID"] as? String).flatMap(UInt32.init)
            let placement = (note.userInfo?["placement"] as? String).flatMap(Placement.init(rawValue:))
            Task { @MainActor in
                guard let self, let id, let placement else { return }
                self.library.refresh()
                guard let entry = self.library.entries.first(where: { $0.id == id }) else { return }
                self.change(entry, to: placement)
            }
        }
        dnc.addObserver(forName: CLI.clickNote, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["windowID"] as? String).flatMap(UInt32.init)
            let right = (note.userInfo?["button"] as? String) == "right"
            Task { @MainActor in
                guard let self, let id, let item = Enumerator.item(windowID: id) else { return }
                self.pick(item, button: right ? .right : .left)
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            await self.placeIconIfNeeded()
            await self.restoreTucked()
        }

        if CommandLine.arguments.contains("--show") { show() }
        if CommandLine.arguments.contains("--settings") { openSettings() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard ItemDriver.shared.hasTemporarilyShownItem else { return .terminateNow }
        Task { @MainActor in
            await ItemDriver.shared.rehide()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    // MARK: - Where the icon lives

    private var iconWindowID: CGWindowID? { statusItem.button?.window.map { CGWindowID($0.windowNumber) } }

    /// The icon goes in the last slot before the notch (macOS does not remember a position set by a synthetic
    /// drag, so this runs at every launch, and again whenever the notch swallows the icon).
    private func placeIconIfNeeded() async {
        guard AXIsProcessTrusted(), let id = iconWindowID else { return }
        _ = await ItemDriver.shared.placeIcon(iconWindowID: id)
    }

    private func ensureDivider() {
        if divider == nil {
            divider = Divider()
            ItemDriver.shared.divider = divider
        }
    }

    /// Opens the divider and puts it at the left edge of the visible items. Only then is closing it safe.
    private func prepareDivider() async -> Bool {
        ensureDivider()
        divider?.setOpen(true)
        try? await Task.sleep(for: .milliseconds(150))
        return await ItemDriver.shared.placeDivider(iconWindowID: iconWindowID, tucked: tuckedWindowIDs())
    }

    /// Visible items the user chose to tuck (they belong left of the divider).
    private func tuckedWindowIDs() -> Set<CGWindowID> {
        let stored = library.store.all
        return Set(Enumerator.items().filter { (stored[$0.key] ?? .menuBar) != .menuBar }.map(\.windowID))
    }

    /// Closes the divider (10 000 points wide) and checks that no item the user wants in the menu bar went
    /// with it. If one did, the divider opens again at once and false is returned.
    private func closeDividerSafely() async -> Bool {
        guard let divider else { return true }
        guard ItemDriver.shared.dividerIsSafe(iconWindowID: iconWindowID, tucked: tuckedWindowIDs()) else {
            NSLog("Spill: divider is not at the left edge; leaving it open")
            divider.setOpen(true)
            return false
        }
        let stored = library.store.all
        let before = Enumerator.items().filter { $0.state == .visible && !$0.isImmovable }
        let expected = before.filter { (stored[$0.key] ?? .menuBar) == .menuBar }.map(\.windowID)
        divider.setOpen(false)
        try? await Task.sleep(for: .milliseconds(600))
        let now = Set(Enumerator.items(withLabels: false).filter { $0.state == .visible }.map(\.windowID))
        if expected.contains(where: { !now.contains($0) }) || !iconIsVisible() {
            NSLog("Spill: closing the divider hid items that should stay; opening it again")
            divider.setOpen(true)
            return false
        }
        return true
    }

    /// Brings back what the user tucked in an earlier session (the divider is gone when Spill is not running).
    private func restoreTucked() async {
        let stored = library.store.all
        guard stored.values.contains(where: { $0 != .menuBar }), AXIsProcessTrusted() else { return }
        library.refresh()
        let toTuck = library.entries.filter { $0.item.state == .visible && !$0.item.isImmovable && (stored[$0.item.key] ?? .menuBar) != .menuBar }
        guard await prepareDivider() else {
            NSLog("Spill: could not place the divider; items stay where they are")
            return
        }
        for entry in toTuck { _ = await ItemDriver.shared.tuck(windowID: entry.id) }
        _ = await closeDividerSafely()
        library.refresh()
    }

    /// Whether the icon is drawn (not under the notch, not off the screen).
    private func iconIsVisible() -> Bool {
        iconAnchor().anchorX != nil
    }

    /// The icon's centre x in screen coordinates and its screen, if the icon is in view.
    private func iconAnchor() -> (anchorX: CGFloat?, screen: NSScreen?) {
        guard let window = statusItem.button?.window, window.isVisible else { return (nil, nil) }
        let frame = window.frame
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }) else {
            return (nil, nil)
        }
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea,
           let notch = Geometry.notchRect(screenFrame: screen.frame, topLeft: l, topRight: r, safeTop: screen.safeAreaInsets.top),
           notch.insetBy(dx: -2, dy: 0).intersects(CGRect(x: frame.minX, y: notch.minY, width: frame.width, height: notch.height)) {
            return (nil, screen)
        }
        return (frame.midX, screen)
    }

    // MARK: - Triggers

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    private func globalClick(_ event: NSEvent) {
        let p = NSEvent.mouseLocation
        if panel.isVisible {
            if !panel.frame.contains(p) { dismiss() }
            return
        }
        guard UserDefaults.standard.object(forKey: "clickNotch") as? Bool ?? true, event.type == .leftMouseDown else { return }
        for screen in NSScreen.screens {
            guard
                let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea,
                let notch = Geometry.notchRect(screenFrame: screen.frame, topLeft: l, topRight: r, safeTop: screen.safeAreaInsets.top)
            else { continue }
            if notch.insetBy(dx: -2, dy: -2).contains(p) { show(on: screen); return }
        }
    }

    func toggle() { panel.isVisible ? dismiss() : show() }

    func dismiss() { panel.orderOut(nil) }

    func show(on preferred: NSScreen? = nil) {
        library.refresh()
        let anchor = iconAnchor()
        let screen = preferred ?? anchor.screen
            ?? NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let screen else { return }
        // A notched display gets the island that grows out of the notch; any other display gets the popover
        // under Spill's icon (an external monitor whose menu bar overflowed).
        var notch: CGRect?
        if let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            notch = Geometry.notchRect(screenFrame: screen.frame, topLeft: l, topRight: r, safeTop: screen.safeAreaInsets.top)
        }
        let anchorX = anchor.screen == screen ? anchor.anchorX : nil
        panel.show(library: library, anchorX: anchorX, notch: notch, on: screen,
                   pick: { [weak self] item, button in self?.pick(item, button: button) },
                   dragOut: { [weak self] item in
                       guard let self else { return }
                       self.dismiss()
                       guard let entry = self.library.entries.first(where: { $0.id == item.windowID }) else { return }
                       self.change(entry, to: .menuBar)
                   },
                   openSettings: { [weak self] in self?.dismiss(); self?.openSettings() },
                   fix: { [weak self] action in self?.fix(action) })
    }

    // MARK: - Acting on an item

    private func pick(_ item: MenuBarItem, button: CGMouseButton) {
        dismiss()
        Task { @MainActor in
            // Let the panel leave the screen before events are sent.
            try? await Task.sleep(for: .milliseconds(60))
            let outcome = await ItemDriver.shared.activate(windowID: item.windowID, button: button)
            NSLog("Spill: %@ -> %@", item.displayName, outcome.rawValue)
            if outcome == .needsAccessibility { self.openAccessibilitySettings() }
        }
    }

    private func fix(_ action: Library.Note.Action) {
        switch action {
        case .accessibility: openAccessibilitySettings()
        case .screenRecording: openScreenRecordingSettings()
        case .none: break
        }
    }

    /// An item was dropped on Spill's icon.
    private func dropped(_ windowID: CGWindowID) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450)) // let macOS finish its own move
            library.refresh()
            guard let entry = library.entries.first(where: { $0.id == windowID }), !entry.item.isImmovable else { return }
            change(entry, to: .spill)
        }
    }

    // MARK: - Settings

    func openSettings() {
        library.refresh()
        if settingsWindow == nil {
            settingsWindow = SettingsWindow(library: library, actions: SettingsActions(
                change: { [weak self] entry, placement in self?.change(entry, to: placement) },
                allowAccessibility: { [weak self] in self?.openAccessibilitySettings() },
                allowScreenRecording: { [weak self] in self?.openScreenRecordingSettings() }))
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// The user picked where an item should live.
    private func change(_ entry: Entry, to placement: Placement) {
        let item = entry.item
        guard !library.moving.contains(item.windowID), library.effective(entry) != placement else { return }
        library.moving.insert(item.windowID)
        Task { @MainActor in
            defer {
                library.moving.remove(item.windowID)
                library.refresh()
            }
            switch placement {
            case .menuBar:
                library.setStored(.menuBar, for: item)
                if !item.state.isReachable {
                    let neighbour = library.store.anchor(for: item).flatMap { key in
                        Enumerator.items().first { $0.key == key && $0.state == .visible }
                    }
                    _ = await ItemDriver.shared.untuck(windowID: item.windowID, before: neighbour?.windowID)
                }
            case .spill, .hidden:
                library.setStored(placement, for: item)
                // Already out of sight: nothing to move, only the list changes.
                guard item.state == .visible else { return }
                // Remember who was on its right, so that "Menu bar" puts it back there.
                let right = Arrangement.ordered(Enumerator.items()).first { $0.state == .visible && $0.frame.minX > item.frame.minX }
                library.store.setAnchor(right, for: item)
                guard await prepareDivider() else {
                    NSLog("Spill: could not place the divider; %@ stays in the menu bar", item.displayName)
                    library.setStored(.menuBar, for: item)
                    return
                }
                let ok = await ItemDriver.shared.tuck(windowID: item.windowID)
                let closed = await closeDividerSafely()
                if !ok || !closed {
                    NSLog("Spill: could not tuck %@", item.displayName)
                    library.setStored(.menuBar, for: item)
                    if !closed { _ = await ItemDriver.shared.untuck(windowID: item.windowID) }
                }
            }
        }
    }

    // MARK: - Menu

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Show Tucked Items", action: #selector(menuShow), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(menuSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Spill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuShow() { show() }
    @objc private func menuSettings() { openSettings() }

    @objc func openAccessibilitySettings() {
        // Shows the system prompt and the list; the user flips the switch themselves.
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc func openScreenRecordingSettings() {
        CGRequestScreenCaptureAccess()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
}
