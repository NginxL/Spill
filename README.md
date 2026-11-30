<p align="center">
  <img src="assets/icon.png" width="80" alt="Spill logo" />
</p>

<h1 align="center">Spill</h1>

<p align="center">
  Every menu bar item on a notched MacBook, one click away.<br/>
  Items that do not fit are laid out under the camera and never drawn. Spill lists them in a small panel and opens each one as if there were no notch.
</p>

<p align="center">
  <a href="README.zh.md">中文文档</a> · <a href="https://realallensong.github.io/Spill/">Website</a> · <a href="https://github.com/realAllenSong/Spill/releases/latest">Download</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0 License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS-brightgreen" alt="Platform: macOS" />
  <a href="https://github.com/realAllenSong/Spill/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/Spill?color=orange" alt="Latest release" /></a>
  <img src="https://img.shields.io/badge/status-pre--release-lightgrey" alt="Status: pre-release" />
</p>

<p align="center">
  <img src="assets/hero.png" width="760" alt="Spill's icon in the last slot before the notch, and the panel that drops down from it listing the items that are tucked away" />
  <br/><sub>This is Spill's own interface, rendered by <code>spill render</code>.</sub>
</p>

---

Spill is a menu bar app for MacBooks with a notch. When the menu bar has more items than fit, macOS lays the extra ones out under the camera housing and never draws them. Spill puts its icon in the last slot before the notch. Click it and a small paper-coloured panel drops down with the items that are tucked away. Click one and its menu opens where it normally would.

It also works on any display where the menu bar is full. Everything stays on your Mac: no network access, no telemetry, no account.

Spill is pre-release (version 0.2.0). It was built and tested on macOS 15.6 with a 14-inch MacBook Pro; see [Requirements and limits](#requirements-and-limits).

The interface is quiet on purpose: warm paper, near-black ink and one terracotta accent. The mark is a black pill, the notch grown, with menu bar items tumbling out of it.

## What it does

Each menu bar item is in one of three states. You set them on the **Items** page of Settings.

| State | What happens |
|-------|--------------|
| **Menu bar** | The item stays in the menu bar. |
| **Spill** | The item is tucked away. One click on Spill's icon lists it in the panel. |
| **Hidden** | The item is tucked away and not listed in the panel either. |

The panel lists only the items that are tucked away. It never repeats the ones you can already see. Clock and Control Center are locked in the menu bar by macOS, so they always stay there.

Besides Spill's icon, you can open the panel by clicking the notch or by pressing **Control-Option-Space**.

<p align="center">
  <img src="assets/settings.png" width="560" alt="Spill's Settings window, Items page: every menu bar item with a Menu bar, Spill or Hidden switch" />
  <br/><sub>Settings, Items page (sample items). Put the ones you use rarely in Spill, hide the ones you never want to see. "Menu bar" puts an item back where it was.</sub>
</p>

## Install

With Homebrew (once the first release is out):

```sh
brew install --cask realallensong/tap/spill
```

Or download the zip from [Releases](https://github.com/realAllenSong/Spill/releases/latest), unzip it, move **Spill.app** to your Applications folder and open it. Move it before you turn on Open at login, which works only from Applications.

## First run

Spill has no Dock icon. It lives in the menu bar. Three things to do the first time:

1. **Quit Bartender, Ice, Thaw or Hidden Bar** if one is running. They move the same items, and two apps moving the same items will fight over positions.
2. **Allow Accessibility.** This is required. Spill reads each item's name through it and uses it to open items.
3. **Allow Screen Recording** (optional). Spill uses it to take each item's picture. Without it the panel shows the app's icon instead.

You grant both permissions yourself, in System Settings, Privacy & Security. When one is missing, the panel and Settings, General say so, with a button that opens the right pane. If macOS asks, quit and reopen Spill after you turn one on.

## Use

- **Open the panel:** click Spill's icon, click the notch, or press Control-Option-Space.
- **Open an item:** click it. Its menu or window appears where it normally would.
- **Right-click** an item to send it a right click, for apps that keep a second menu there.
- **Close the panel:** press Esc, or click anywhere else.
- **Settings:** right-click Spill's icon and choose Settings. The Items page sets each item to Menu bar, Spill or Hidden. General has click the notch to open, open at login and the permissions. About shows the version and the project links.

## Command line

The app binary is also the command line tool. To put it on your PATH:

```sh
ln -sf /Applications/Spill.app/Contents/MacOS/Spill ~/.local/bin/spill
```

```sh
spill list [--json]                  # every menu bar item: window id, app, name, frame, state
spill show                           # open the panel
spill settings                       # open Settings
spill login on|off|status            # open Spill at login
spill click <id|name> [--right]      # open an item's menu as if you had clicked it
spill place <id|name> menubar|spill|hidden [--before <id|name>]   # choose where an item lives
spill doctor [--json]                # permissions and other bar managers
spill render out.png [--panel|--settings] [--page items|general|about] [--light|--dark] [--demo]
```

- An item's `state` is `visible`, `behindNotch` or `hidden`.
- `list`, `doctor` and `render` run in the calling process, so they report your terminal's permissions. `show`, `settings` and `click` are carried out by the running app with its own.
- `spill render` draws Spill's own interface to a PNG without putting anything on screen. The picture at the top of this page was made that way.
- Coding agents can use it too: see [skill/SKILL.md](skill/SKILL.md).

## How it works

- **Finding items.** Every status item is a window at the status window level. Spill reads the window list and compares each window's frame with the notch rectangle. Names come from each app's Accessibility `AXExtrasMenuBar`.
- **Pictures.** `CGWindowListCreateImageFromArray` reads a window's own backing store, so it works for windows that are off screen. It needs Screen Recording. Without it, Spill shows app icons.
- **Opening a tucked-away item.** Spill moves it into the visible stretch with a synthetic Command-drag, the same mechanism Ice, Thaw and Bartender use. It clicks the item so its menu opens in the normal place, then moves it back once the menu closes. The pointer is hidden for the few milliseconds this takes and put back where it was.
- **Spill and Hidden items.** They are tucked to the left of an invisible divider, a status item 10 000 pt wide, which pushes them off screen. Before it closes the divider Spill checks that the divider sits left of every item you want to keep, and after closing it checks again: if an item you wanted visible went with it, the divider opens at once. Quitting Spill removes the divider, and everything comes back.

## Requirements and limits

- macOS 15 (Sequoia) or later. Built and tested on macOS 15.6 with a 14-inch MacBook Pro. macOS 26 is untested.
- Accessibility is required. Screen Recording is optional.
- Do not run Spill together with Bartender, Ice, Thaw or Hidden Bar.
- Clock and Control Center cannot be moved.
- If there is no room to bring an item into view, Spill presses it where it is, and its menu may open under the notch.
- Pre-release software. Expect rough edges, and please report them: see [CONTRIBUTING.md](CONTRIBUTING.md).
- Local only. Spill makes no network connections and sends no telemetry.

## Build from source

You need macOS 15 and a Swift 6 toolchain (Xcode 16 or later).

```sh
git clone https://github.com/realAllenSong/Spill.git
cd Spill
swift build              # debug build
swift test               # unit tests for SpillCore
scripts/build-app.sh     # release build, signed: build/Spill.app
```

The script signs with an Apple Development certificate when your keychain has one, so the permissions survive rebuilds. With ad-hoc signing, macOS forgets them after each build.

Contributions are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

Spill follows the item-moving approach of [Ice](https://github.com/jordanbaird/Ice) and its maintained fork [Thaw](https://github.com/thaw-app/Thaw), both GPL-3.0: finding status item windows, capturing a window's own image, and bringing an item into view with a Command-drag and a click. Reading their code is how those parts were learned. See [NOTICE](NOTICE).

## License

Spill is open source under the [GPL-3.0](LICENSE). Contact: song@entropinia.com.

© realAllenSong
