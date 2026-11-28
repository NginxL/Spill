---
name: spill
description: See and open any macOS menu bar item, including ones hidden behind the MacBook notch, with the `spill` CLI. Use when the user asks what is in their menu bar, says a menu bar icon is missing or hidden by the notch, or wants an agent to open a menu bar app's menu. 菜单栏、刘海、隐藏图标。
---

# Spill

`spill` is the CLI of the Spill app (`/Applications/Spill.app/Contents/MacOS/Spill`).

- `spill list --json`: every status item with `windowID`, `app`, `name` (accessibility label), `frame`,
  `state` (`visible`, `behindNotch`, `hidden`). Read-only, needs no permission.
- `spill doctor --json`: whether Accessibility / Screen Recording are granted (for the calling process) and
  which other bar managers are running.
- `spill show`: opens the Spill bar on the user's screen. Only when the user asks.
- `spill click <windowID|name> [--right]`: opens that item's menu as if clicked. This moves the item into view
  for a moment and sends synthetic mouse events, so only do it when the user asked for that item.
- `spill render out.png [--light|--dark]`: draws the bar into an image without showing anything.

Spill needs Accessibility (and optionally Screen Recording) granted to Spill.app by the user. Never approve
those prompts yourself. If Bartender, Ice or Thaw is running, tell the user to quit it first.
