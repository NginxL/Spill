import AppKit
import SpillCore

/// `spill list|show|click|doctor`. The same binary is the app; with no command it runs the menu bar app.
enum CLI {
    static let bundleID = "com.entropinia.spill"
    static let showNote = Notification.Name("com.entropinia.spill.show")
    static let clickNote = Notification.Name("com.entropinia.spill.click")

    static let usage = """
    spill: every menu bar item, even the ones behind the notch.

      spill list [--json]          list all menu bar items and where they are
      spill show                   open the Spill bar (starts the app if needed)
      spill click <id|name> [--right]
                                   open an item's menu as if clicked in the menu bar
      spill doctor [--json]        permissions and conflicts
      spill render <out.png> [--light|--dark]
                                   draw the bar into an image (nothing appears on screen)
      spill                        run the menu bar app

    Hotkey: Control-Option-Space. Or click Spill's icon, or click the notch.
    """

    /// Returns an exit code, or nil to run the app.
    static func run(_ args: [String]) -> Int32? {
        guard let cmd = args.first else { return nil }
        let json = args.contains("--json")
        switch cmd {
        case "list":
            let snap = Enumerator.snapshot()
            if json { printJSON(snap) } else { printTable(snap) }
            return 0
        case "doctor":
            let snap = Enumerator.snapshot()
            if json {
                struct Doctor: Encodable { var accessibility: Bool; var screenRecording: Bool; var otherBarManagers: [String] }
                printJSON(Doctor(accessibility: snap.permissions.accessibility, screenRecording: snap.permissions.screenRecording,
                                 otherBarManagers: snap.otherBarManagers))
            } else {
                print("Accessibility:    \(snap.permissions.accessibility ? "granted" : "missing (needed to open hidden items)")")
                print("Screen Recording: \(snap.permissions.screenRecording ? "granted" : "missing (icons fall back to app icons)")")
                print("Other bar managers running: \(snap.otherBarManagers.isEmpty ? "none" : snap.otherBarManagers.joined(separator: ", "))")
                print("Note: permissions are per app; the CLI reports the terminal's, the app reports its own.")
            }
            return 0
        case "show":
            post(showNote, [:])
            return 0
        case "click":
            guard args.count >= 2 else { fputs("usage: spill click <id|name> [--right]\n", stderr); return 2 }
            let query = args[1]
            let items = Enumerator.items()
            let match = items.first { String($0.windowID) == query }
                ?? items.first { $0.displayName.localizedCaseInsensitiveContains(query) }
            guard let match else { fputs("no menu bar item matches \"\(query)\"\n", stderr); return 1 }
            post(clickNote, ["windowID": String(match.windowID), "button": args.contains("--right") ? "right" : "left"])
            print("asked Spill to open \(match.displayName) (\(match.windowID))")
            return 0
        case "render":
            guard args.count >= 2 else { fputs("usage: spill render <out.png> [--light|--dark] [--width N]\n", stderr); return 2 }
            let dark: Bool? = args.contains("--dark") ? true : (args.contains("--light") ? false : nil)
            let width = args.firstIndex(of: "--width").flatMap { args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil }
            do {
                try MainActor.assumeIsolated {
                    let model = BarModel.make()
                    if let width { try model.renderPNG(to: URL(fileURLWithPath: args[1]), dark: dark, maxWidth: width) }
                    else { try model.renderPNG(to: URL(fileURLWithPath: args[1]), dark: dark) }
                }
                print(args[1])
                return 0
            } catch {
                fputs("render failed: \(error)\n", stderr)
                return 1
            }
        case "-h", "--help", "help":
            print(usage)
            return 0
        default:
            if cmd.hasPrefix("-") { return nil } // launch arguments from LaunchServices (-NSDocumentRevisions... etc.)
            fputs("unknown command \(cmd)\n\n\(usage)\n", stderr)
            return 2
        }
    }

    /// Sends a request to the running app, starting it in the background if it is not running.
    static func post(_ name: Notification.Name, _ info: [String: String]) {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        if !running {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                fputs("Spill.app is not installed (build it with scripts/build-app.sh and open it once)\n", stderr)
                exit(1)
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            let done = DispatchSemaphore(value: 0)
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in done.signal() }
            _ = done.wait(timeout: .now() + 5)
            Thread.sleep(forTimeInterval: 1.0)
        }
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: info, deliverImmediately: true)
    }

    static func printJSON<T: Encodable>(_ value: T) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(value), let s = String(data: data, encoding: .utf8) { print(s) }
    }

    static func printTable(_ snap: Snapshot) {
        let hidden = snap.hiddenCount
        print("\(snap.items.count) menu bar items, \(hidden) out of reach.")
        for item in snap.items {
            let state = item.state.rawValue.padding(toLength: 11, withPad: " ", startingAt: 0)
            let id = String(item.windowID).padding(toLength: 6, withPad: " ", startingAt: 0)
            print("  \(id) \(state) x=\(Int(item.frame.minX))\tw=\(Int(item.frame.width))\t\(item.displayName)")
        }
        if !snap.otherBarManagers.isEmpty {
            print("Also running: \(snap.otherBarManagers.joined(separator: ", ")). Quit it before using Spill; both move items.")
        }
    }
}
