import AppKit
import CoreGraphics

/// Opens a status item's menu as if the user clicked it in the menu bar.
///
/// A visible item gets a synthetic click on its own window. An item behind the notch or off-screen is
/// first moved into the visible stretch with a synthetic Command-drag (the same mechanism a user's
/// ⌘-drag uses, and the one Ice, Thaw and Bartender rely on), clicked there so its menu opens in the
/// normal place, and moved back once its menu or popover has closed.
///
/// All synthetic events carry the target window's ID, so they reach the item wherever the pointer is;
/// the pointer is hidden during the few milliseconds the events take and put back where it was.
/// Requires Accessibility.
@MainActor
public final class ItemDriver {
    public static let shared = ItemDriver()

    public enum Outcome: String, Codable, Sendable {
        case clicked            // was visible, clicked in place
        case shownAndClicked    // moved into view, clicked, will be moved back
        case pressedInPlace     // no room to bring it into view; AXPress where it is
        case needsAccessibility
        case notFound
        case failed
    }

    public var log: (String) -> Void = { print("[spill]", $0) }

    private struct TempShown {
        var windowID: CGWindowID
        var pid: pid_t
        var returnTo: Geometry.ReturnDestination
        var shownAt = Date()
        var baseline: Set<CGWindowID>
        var sawInterface = false
        var closedSince: Date?
    }

    private var tempShown: TempShown?
    private var watchTimer: Timer?
    private var liveTaps: [EventTap] = []
    private var busy = false

    // MARK: - Public

    public func activate(windowID: CGWindowID, button: CGMouseButton = .left) async -> Outcome {
        guard AXIsProcessTrusted() else { return .needsAccessibility }
        guard !busy else { return .failed }
        busy = true
        defer { busy = false }

        if let t = tempShown, t.windowID != windowID { await rehide() }

        let items = Enumerator.items()
        guard let item = items.first(where: { $0.windowID == windowID }) else { return .notFound }

        if item.state == .visible {
            await click(item, button: button)
            return .clicked
        }

        let displays = Enumerator.displays()
        guard let display = menuBarDisplay(items: items, displays: displays) else {
            return AXExtras.press(item) ? .pressedInPlace : .failed
        }
        let limit = Geometry.leftLimit(on: display, appMenuMaxX: Enumerator.appMenuMaxX())
        guard
            let target = Geometry.insertionTarget(forWidth: item.frame.width, items: items, on: display,
                                                  limit: limit, excluding: item.windowID),
            let returnTo = Geometry.returnDestination(for: item, in: items)
        else {
            log("no room to show \(item.displayName); pressing in place")
            return AXExtras.press(item) ? .pressedInPlace : .failed
        }

        log("showing \(item.displayName) left of \(target.displayName)")
        guard await move(item, to: .leftOf(target.windowID)) else {
            log("move failed; pressing in place")
            return AXExtras.press(item) ? .pressedInPlace : .failed
        }
        // Wait for the window to settle on screen.
        var shown = item
        for _ in 0..<30 {
            if let now = Enumerator.item(windowID: item.windowID) {
                shown = now
                if now.state == .visible { break }
            }
            try? await Task.sleep(for: .milliseconds(10))
        }

        tempShown = TempShown(windowID: item.windowID, pid: item.pid, returnTo: returnTo,
                              baseline: Set(Self.onScreenWindows().map(\.windowID)))
        await click(shown, button: button)
        startWatching()
        return .shownAndClicked
    }

    /// Puts a temporarily shown item back where it was.
    public func rehide() async {
        watchTimer?.invalidate()
        watchTimer = nil
        guard let t = tempShown else { return }
        tempShown = nil
        guard let item = Enumerator.item(windowID: t.windowID) else { return }
        log("putting \(item.displayName) back")
        _ = await move(item, to: t.returnTo)
    }

    public var hasTemporarilyShownItem: Bool { tempShown != nil }

    // MARK: - Rehide watch

    private func startWatching() {
        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkInterface() }
        }
    }

    private func checkInterface() async {
        guard var t = tempShown, !busy else { return }
        if NSEvent.pressedMouseButtons != 0 { return }
        let open = Self.onScreenWindows().contains { w in
            !t.baseline.contains(w.windowID) && w.layer != Geometry.statusLayer &&
                (w.pid == t.pid || w.layer == Int(CGWindowLevelForKey(.popUpMenuWindow)))
        }
        let now = Date()
        if open {
            t.sawInterface = true
            t.closedSince = nil
        } else if t.sawInterface {
            t.closedSince = t.closedSince ?? now
        }
        tempShown = t
        let closedLongEnough = t.closedSince.map { now.timeIntervalSince($0) > 0.5 } ?? false
        let neverOpened = !t.sawInterface && now.timeIntervalSince(t.shownAt) > 6
        let tooLong = now.timeIntervalSince(t.shownAt) > 600
        if closedLongEnough || neverOpened || tooLong {
            busy = true
            await rehide()
            busy = false
        }
    }

    // MARK: - Geometry helpers

    private func menuBarDisplay(items: [MenuBarItem], displays: [DisplayGeometry]) -> DisplayGeometry? {
        let visible = items.filter { $0.state == .visible }
        return displays.max { a, b in
            visible.filter { Geometry.display(for: $0.frame, in: [a]) != nil }.count <
                visible.filter { Geometry.display(for: $0.frame, in: [b]) != nil }.count
        }
    }

    static func frame(of windowID: CGWindowID) -> CGRect? {
        guard
            let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]],
            let dict = list.first?[kCGWindowBounds as String] as? NSDictionary
        else { return nil }
        return CGRect(dictionaryRepresentation: dict)
    }

    static func onScreenWindows() -> [WindowRecord] {
        Enumerator.windows().filter(\.isOnScreen)
    }

    // MARK: - Moving

    /// Command-drags `item` next to another item. Returns true once its frame changed (or it was already there).
    func move(_ item: MenuBarItem, to destination: Geometry.ReturnDestination) async -> Bool {
        let targetID: CGWindowID
        switch destination {
        case .leftOf(let id), .rightOf(let id): targetID = id
        }
        guard let start = Self.frame(of: item.windowID), let targetFrame = Self.frame(of: targetID) else { return false }
        switch destination {
        case .leftOf: if abs(start.maxX - targetFrame.minX) < 0.5 { return true }
        case .rightOf: if abs(start.minX - targetFrame.maxX) < 0.5 { return true }
        }
        let end: CGPoint = switch destination {
        case .leftOf: CGPoint(x: targetFrame.minX, y: targetFrame.midY)
        case .rightOf: CGPoint(x: targetFrame.maxX, y: targetFrame.midY)
        }
        guard let source = CGEventSource(stateID: .hidSystemState) else { return false }
        Self.permitAllEvents()

        let cursor = CGEvent(source: nil)?.location
        CGDisplayHideCursor(CGMainDisplayID())
        defer {
            if let cursor { CGWarpMouseCursorPosition(cursor) }
            CGDisplayShowCursor(CGMainDisplayID())
        }

        for attempt in 1...4 {
            guard
                let down = Self.event(.leftMouseDown, at: CGPoint(x: 20_000, y: 20_000), windowID: item.windowID,
                                      pid: item.pid, flags: .maskCommand, clickState: 0, source: source),
                let up = Self.event(.leftMouseUp, at: end, windowID: targetID, pid: item.pid, flags: [],
                                    clickState: 0, source: source)
            else { return false }
            await scramble(down, pid: item.pid)
            await waitForFrameChange(item.windowID, from: start)
            await scramble(up, pid: item.pid)
            await waitForFrameChange(item.windowID, from: start)
            if let now = Self.frame(of: item.windowID), now != start { return true }
            log("move attempt \(attempt) of \(item.displayName) did not take; retrying")
            await wakeUp(item, source: source)
        }
        return false
    }

    private func waitForFrameChange(_ windowID: CGWindowID, from start: CGRect, timeout: Duration = .milliseconds(120)) async {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if let f = Self.frame(of: windowID), f != start { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// An app that has been idle sometimes ignores the first drag; a plain press and release wakes it.
    private func wakeUp(_ item: MenuBarItem, source: CGEventSource) async {
        guard let f = Self.frame(of: item.windowID) else { return }
        let p = CGPoint(x: f.midX, y: f.midY)
        if let d = Self.event(.leftMouseDown, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 0, source: source),
           let u = Self.event(.leftMouseUp, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 0, source: source) {
            await scramble(d, pid: item.pid)
            await scramble(u, pid: item.pid)
        }
    }

    // MARK: - Clicking

    func click(_ item: MenuBarItem, button: CGMouseButton) async {
        guard let source = CGEventSource(stateID: .hidSystemState), let f = Self.frame(of: item.windowID) else { return }
        Self.permitAllEvents()
        let p = CGPoint(x: f.midX, y: f.midY)
        let (downType, upType): (CGEventType, CGEventType) = switch button {
        case .left: (.leftMouseDown, .leftMouseUp)
        case .right: (.rightMouseDown, .rightMouseUp)
        default: (.otherMouseDown, .otherMouseUp)
        }
        guard
            let down = Self.event(downType, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 1, source: source, button: button),
            let up = Self.event(upType, at: p, windowID: item.windowID, pid: item.pid, flags: [], clickState: 1, source: source, button: button)
        else { return }

        let cursor = CGEvent(source: nil)?.location
        CGDisplayHideCursor(CGMainDisplayID())
        await postAndWait(down)
        await postAndWait(up)
        if let cursor { CGWarpMouseCursorPosition(cursor) }
        CGDisplayShowCursor(CGMainDisplayID())
    }

    // MARK: - Events

    private static let windowIDField = CGEventField(rawValue: 0x33)!

    static func event(_ type: CGEventType, at location: CGPoint, windowID: CGWindowID, pid: pid_t, flags: CGEventFlags,
                      clickState: Int64, source: CGEventSource, button: CGMouseButton = .left) -> CGEvent? {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: location, mouseButton: button) else { return nil }
        e.flags = flags
        e.setIntegerValueField(.eventTargetUnixProcessID, value: Int64(pid))
        e.setIntegerValueField(.eventSourceUserData, value: Int64.random(in: 1...Int64.max))
        e.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(windowID))
        e.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(windowID))
        e.setIntegerValueField(windowIDField, value: Int64(windowID))
        if clickState > 0 { e.setIntegerValueField(.mouseEventClickState, value: clickState) }
        return e
    }

    static func same(_ a: CGEvent, _ b: CGEvent) -> Bool {
        a.getIntegerValueField(.eventSourceUserData) == b.getIntegerValueField(.eventSourceUserData) &&
            a.getIntegerValueField(windowIDField) == b.getIntegerValueField(windowIDField)
    }

    static func permitAllEvents() {
        guard let src = CGEventSource(stateID: .combinedSessionState) else { return }
        let all: CGEventFilterMask = [.permitLocalMouseEvents, .permitLocalKeyboardEvents, .permitSystemDefinedEvents]
        src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateRemoteMouseDrag)
        src.setLocalEventsFilterDuringSuppressionState(all, state: .eventSuppressionStateSuppressionInterval)
        src.localEventsSuppressionInterval = 0
    }

    /// Posts to the session tap and waits (briefly) until the event has gone through it.
    private func postAndWait(_ event: CGEvent, timeout: TimeInterval = 0.2) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            var tap: EventTap?
            let finish = { [weak self] in
                guard !finished else { return }
                finished = true
                tap?.invalidate()
                self?.liveTaps.removeAll { $0 === tap }
                tap = nil // break the tap -> handler -> finish -> tap cycle
                cont.resume()
            }
            tap = EventTap(options: .listenOnly, location: .session, types: [event.type]) { _, _, e in
                if Self.same(e, event) { DispatchQueue.main.async { finish() } }
                return Unmanaged.passUnretained(e)
            }
            if let tap { liveTaps.append(tap); tap.enable() }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish() }
            event.post(tap: .cgSessionEventTap)
        }
    }

    /// Ice's delivery trick for drags: a marker event sent to the owning process releases the real
    /// event into the session tap; once the session has seen it, it is also delivered to the process.
    /// Status item drags are only honoured when they arrive both ways.
    private func scramble(_ event: CGEvent, pid: pid_t, timeout: TimeInterval = 0.2) async {
        guard let marker = CGEvent(source: nil) else { return }
        let markerID = Int64.random(in: 1...Int64.max)
        marker.setIntegerValueField(.eventSourceUserData, value: markerID)

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            var finished = false
            var tap1: EventTap?
            var tap2: EventTap?
            let finish = { [weak self] in
                guard !finished else { return }
                finished = true
                tap1?.invalidate()
                tap2?.invalidate()
                self?.liveTaps.removeAll { $0 === tap1 || $0 === tap2 }
                tap1 = nil
                tap2 = nil
                cont.resume()
            }
            tap1 = EventTap(options: .defaultTap, location: .pid(pid), types: [marker.type]) { tap, _, e in
                guard e.getIntegerValueField(.eventSourceUserData) == markerID else { return Unmanaged.passUnretained(e) }
                tap.disable()
                event.post(tap: .cgSessionEventTap)
                return nil
            }
            tap2 = EventTap(options: .listenOnly, location: .session, types: [event.type]) { tap, _, e in
                guard Self.same(e, event) else { return Unmanaged.passUnretained(e) }
                tap.disable()
                event.postToPid(pid)
                DispatchQueue.main.async { finish() }
                return Unmanaged.passUnretained(e)
            }
            guard let t1 = tap1, let t2 = tap2 else {
                // Taps unavailable (no Accessibility): fall back to a plain post.
                event.post(tap: .cgSessionEventTap)
                finished = true
                cont.resume()
                return
            }
            liveTaps.append(contentsOf: [t1, t2])
            t1.enable()
            t2.enable()
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish() }
            marker.postToPid(pid)
        }
    }
}
