---
name: spill
description: See and open any macOS menu bar item, including ones hidden behind the MacBook notch, and choose which items live in the menu bar, in Spill, or hidden, with the `spill` CLI. Use when the user asks what is in their menu bar, says a menu bar icon is missing or hidden by the notch, wants a menu bar icon tucked away or brought back, or wants an agent to open a menu bar app's menu. 菜单栏、刘海、隐藏图标。
---

# Spill

`spill` is the CLI of the Spill app (`/Applications/Spill.app/Contents/MacOS/Spill`).

- `spill list --json`: every status item with `windowID`, `app`, `name` (accessibility label), `frame`,
  `state` (`visible`, `behindNotch`, `hidden`), plus `placements` (windowID -> `menuBar`, `spill` or `hidden`,
  what the user sees). Read-only, needs no permission.
- `spill doctor --json`: whether Accessibility / Screen Recording are granted (for the calling process) and
  which other bar managers are running.
- `spill show`, `spill settings`: open the Spill panel or the Settings window on the user's screen. Only when
  the user asks.
- `spill click <windowID|name> [--right]`: opens that item's menu as if clicked. This moves the item into view
  for a moment and sends synthetic mouse events, so only do it when the user asked for that item.
- `spill place <windowID|name> menubar|spill|hidden`: choose where an item lives. `spill` and `hidden` tuck it
  away (out of the menu bar; `hidden` also leaves it out of the panel), `menubar` puts it back where it was.
  This moves menu bar items on the user's screen: only on the user's request, and say which item you moved.
- `spill render out.png [--panel|--settings] [--light|--dark] [--demo]`: draws Spill's own interface into an
  image without showing anything (`--demo` uses generic sample items, no personal data).

Spill needs Accessibility (and optionally Screen Recording) granted to Spill.app by the user. Never approve
those prompts yourself. If Bartender, Ice or Thaw is running, tell the user to quit it first. Clock and
Control Center cannot be moved by macOS.
