import AppKit
import SpillCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let panel = BarPanel()
    private var hotkey: Hotkey?
    private var monitors: [Any] = []
    private let autosaveName = "SpillItem"

    func applicationDidFinishLaunching(_ note: Notification) {
        // Ask macOS to place Spill's own icon at the right end, next to Control Center, so the notch
        // cannot swallow it. Only the first time: a later ⌘-drag by the user wins.
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: key) == nil { UserDefaults.standard.set(0, forKey: key) }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = autosaveName
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "menubar.arrow.down.rectangle", accessibilityDescription: "Spill")
            button.image?.isTemplate = true
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        let defaults = UserDefaults.standard
        let code = (defaults.object(forKey: "hotkeyKeyCode") as? Int).map(UInt32.init) ?? Hotkey.defaultKeyCode
        let mods = (defaults.object(forKey: "hotkeyModifiers") as? Int).map(UInt32.init) ?? Hotkey.defaultModifiers
        hotkey = Hotkey(keyCode: code, modifiers: mods) { [weak self] in self?.toggle() }

        panel.onPick = { [weak self] item, button in self?.pick(item, button: button) }
        panel.onDismiss = { [weak self] in self?.dismiss() }

        // Clicking the notch opens the bar; clicking anywhere else closes it.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] event in
            Task { @MainActor in self?.globalClick(event) }
        }) { monitors.append(m) }

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: CLI.showNote, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.show() }
        }
        dnc.addObserver(forName: CLI.clickNote, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?["windowID"] as? String).flatMap(UInt32.init)
            let right = (note.userInfo?["button"] as? String) == "right"
            Task { @MainActor in
                guard let self, let id, let item = Enumerator.item(windowID: id) else { return }
                self.pick(item, button: right ? .right : .left)
            }
        }

        if CommandLine.arguments.contains("--show") { show() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard ItemDriver.shared.hasTemporarilyShownItem else { return .terminateNow }
        Task { @MainActor in
            await ItemDriver.shared.rehide()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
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
        let screen = preferred ?? NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let screen else { return }
        let model = BarModel.make()
        panel.show(entries: model.entries, caption: model.caption, note: model.note, on: screen, darkIcons: model.darkIcons)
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

    // MARK: - Menu

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Show All Items", action: #selector(menuShow), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let ax = AXIsProcessTrusted(), sr = CGPreflightScreenCaptureAccess()
        let a = menu.addItem(withTitle: ax ? "Accessibility: allowed" : "Allow Accessibility…", action: ax ? nil : #selector(openAccessibilitySettings), keyEquivalent: "")
        a.target = self
        let s = menu.addItem(withTitle: sr ? "Screen Recording: allowed" : "Allow Screen Recording…", action: sr ? nil : #selector(openScreenRecordingSettings), keyEquivalent: "")
        s.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Spill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuShow() { show() }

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
