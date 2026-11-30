# Spill

Every menu bar item on a notched MacBook, one click away.

On the built-in display of a MacBook with a notch, menu bar items that do not fit are laid out under the
camera housing and never drawn. Spill shows all of them in a slim bar just below the menu bar. Click one
and its menu opens where it normally would, as if there were no notch.

Prototype, macOS 15 (Sequoia). Built and tested against macOS 15.6 on a 14" MacBook Pro.

![bar, light](design/bar-light.png)

## Use

- **Open the bar:** click Spill's icon in the menu bar, click the notch itself, or press **Control-Option-Space**.
- **Open an item:** click it. Right-click (or Control-click) sends a right click, for apps that put a second menu there.
- **Close the bar:** Esc, click anywhere else, or the same hotkey.

The bar lists every item in menu bar order: the ones out of reach first, a hairline, then the ones already
visible. The caption says how many are out of reach; at most one note in the accent colour says what needs you
(a missing permission, or another bar manager to quit).

## Build and install

```sh
~/.rosetta/bin/rosetta guard run --max-gb 6 --timeout 1800 -- scripts/build-app.sh   # -> build/Spill.app
cp -R build/Spill.app /Applications/
open /Applications/Spill.app
ln -sf /Applications/Spill.app/Contents/MacOS/Spill ~/.local/bin/spill   # optional CLI on PATH
```

The script signs with your Apple Development certificate when there is one, so the permissions below survive
rebuilds. With ad-hoc signing macOS forgets them after each build.

## Permissions (grant them yourself)

Spill asks for nothing it does not use. Both are in **System Settings > Privacy & Security**.

1. **Accessibility** (required to open items). Spill's menu > *Allow Accessibility…* opens the pane. Turn on
   **Spill**. If Spill is not in the list, click **+**, choose `/Applications/Spill.app`. Quit and reopen Spill.
2. **Screen Recording** (optional, for the real icons; without it the bar shows app icons). Spill's menu >
   *Allow Screen Recording…*. Turn on **Spill**, then quit and reopen Spill when macOS asks.

Quit **Bartender** (or Ice, Thaw, Hidden Bar) before using Spill. They also move items, and their dividers
park items thousands of points off-screen. Spill still lists and opens those, but the two will fight over
positions.

## For agents: the CLI

The app binary is also the CLI.

```sh
spill list [--json]            # every item: window id, app, accessibility name, frame, state
spill show                     # open the bar (starts the app in the background if needed)
spill click <id|name> [--right]   # open an item's menu, e.g. spill click "Macs Fan"
spill doctor [--json]          # permissions and conflicting bar managers
spill render out.png [--light|--dark] [--width N]   # draw the bar to a PNG, nothing on screen
```

`state` is `visible`, `behindNotch` (laid out under the camera housing) or `hidden` (pushed off-screen or
behind the app menus). `list`, `doctor` and `render` run in the calling process, so they report the terminal's
permissions; `show` and `click` are carried out by the app with its own.

## How it works

- **Finding items.** Every status item is a window at `kCGStatusWindowLevel` (25). Spill reads the full
  window list, keeps menu-bar-sized windows (dropping bar managers' 5000 pt dividers and 1 pt markers), and
  compares each frame with the notch rectangle from `NSScreen.auxiliaryTopLeftArea/RightArea`. Names come from
  each app's `AXExtrasMenuBar` (Accessibility), matched by frame centre.
- **Pictures.** `CGWindowListCreateImageFromArray` captures a window's own backing store, so it works for
  windows nobody can see. It is obsoleted in the macOS 15 SDK but still exported, so it is resolved at run
  time, with SkyLight's `SLWindowListCreateImageFromArray` as a fallback. ScreenCaptureKit returns transparent
  images for these windows on macOS 15 (thaw-app/Thaw#1704), so it is not used.
- **Clicking.** A visible item gets a synthetic click addressed to its window. An out-of-reach item is first
  moved into the visible stretch right of the notch with a synthetic Command-drag (what you do when you
  ⌘-drag an icon; Ice, Thaw and Bartender rely on the same mechanism), clicked there so its menu or popover
  opens in its normal place, and moved back to its old neighbour once its menu has closed. The pointer is
  hidden for the few milliseconds the events take and returned to where it was.
- **Fallback.** If there is no room right of the notch, Spill sends Accessibility `AXPress` to the item where
  it is.

## Test checklist (by hand)

Quit Bartender first, grant both permissions, then:

1. `spill list` shows items in state `behindNotch`. Click Spill's icon: the bar appears under the right side
   of the menu bar, caption "N behind the notch", hidden items left of the hairline.
2. Click a notch-hidden item that opens a **menu** (e.g. Macs Fan Control, One Switch). The menu opens under
   an icon right of the notch; the pointer stays where it was. Close the menu (Esc or click away): within about
   a second the icon goes back under the notch and the icons right of the notch are as before.
3. Same with an item that opens a **popover/window** (e.g. Keel, GlobalProtect). It should stay in view while the
   popover is open and go back after you close it.
4. Right-click an item in the bar: the app's right-click menu opens (where the app has one).
5. Click a **visible** item in the bar: its menu opens in place; nothing moves.
6. Click a system item that is hidden (e.g. Battery or Bluetooth, after ⌘-dragging it left until the notch
   covers it).
7. Click the notch itself: the bar opens. Press Control-Option-Space twice: it opens and closes. Esc closes it.
8. Switch to dark mode: the bar turns dark, icons stay readable.
9. Connect the external monitor: items are all visible there; the bar says "All N in view".
10. Quit Spill while an item is temporarily shown: it is moved back before Spill exits.

Report anything odd with the output of `spill list --json` and the Console lines that start with `Spill:`.

## Known limits

- Prototype: tested on macOS 15. On macOS 26 every item's window is owned by Control Center; Spill maps
  items back to their apps through Accessibility, but this path is untested.
- An item macOS refuses to move (Clock, Control Center) is always visible anyway. Items that ignore synthetic
  drags fall back to `AXPress` in place, which opens their menu under the notch.
- The bar shows the pictures as of when it opened; it does not live-update.
- Captured icons are drawn for the menu bar's own appearance; Spill picks the light or dark paper by the
  icons' brightness so they stay readable.
- Running alongside Bartender or another bar manager is not supported.

## Credits

The mechanisms (status item window enumeration, window capture, Command-drag and click delivery with event
taps) were learned by reading Ice (jordanbaird/Ice) and Thaw (thaw-app/Thaw), both GPL-3.0.

© 2026 Zhiyuan Song. Contact: song@entropinia.com.

## License

GPL-3.0 (see [LICENSE](LICENSE)). The way Spill moves a menu bar item into view and back follows [Ice](https://github.com/jordanbaird/Ice) and its fork [Thaw](https://github.com/thaw-app/Thaw), both GPL-3.0; see [NOTICE](NOTICE).
