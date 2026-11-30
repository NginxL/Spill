<p align="center">
  <img src="assets/icon.png" width="80" alt="Spill 图标" />
</p>

<h1 align="center">Spill</h1>

<p align="center">
  带刘海的 MacBook 上，每一个菜单栏图标都点得开。<br/>
  放不下的图标被排到摄像头下面，从来没画出来过。Spill 把它们列进一个小面板，点一下，菜单就在原来的位置打开。
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="https://realallensong.github.io/Spill/?lang=zh">官网</a> · <a href="https://github.com/realAllenSong/Spill/releases/latest">下载</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0 许可证" /></a>
  <img src="https://img.shields.io/badge/platform-macOS-brightgreen" alt="平台：macOS" />
  <a href="https://github.com/realAllenSong/Spill/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/Spill?color=orange" alt="最新版本" /></a>
  <img src="https://img.shields.io/badge/status-pre--release-lightgrey" alt="状态：预发布" />
</p>

<p align="center">
  <img src="assets/hero.png" width="760" alt="Spill 的图标在刘海前的最后一格，从它下面落下的面板列出被收起的图标" />
  <br/><sub>图中是 Spill 自己的界面，由 <code>spill render</code> 渲染而成。</sub>
</p>

---

Spill 是给带刘海的 MacBook 用的菜单栏应用。菜单栏图标太多时，macOS 会把放不下的那部分排到摄像头下面，不再绘制。Spill 的图标放在刘海前的最后一格。点它，一个纸色的小面板落下来，里面只有被收起的图标。再点其中一个，它的菜单就在平时的位置打开，像没有刘海一样。

菜单栏被占满的其他显示器上，它也能用。所有处理都在你的 Mac 上完成：不联网，不统计，不用账号。

目前是预发布版本（0.2.0）。构建和测试环境是 macOS 15.6 加一台 14 英寸 MacBook Pro，详见[系统要求与限制](#系统要求与限制)。

界面刻意保持安静：暖色纸面、近黑的墨色、一种赤陶色强调色。图标是一颗黑色胶囊（长大的刘海），菜单栏图标从里面一个个掉出来。

## 它做什么

每个菜单栏图标有三种状态，在设置的 **Items** 页里逐个选择。

| 状态 | 效果 |
|------|------|
| **Menu bar**（菜单栏） | 图标留在菜单栏里。 |
| **Spill** | 图标被收起。点一下 Spill 的图标，就在面板里看到它。 |
| **Hidden**（隐藏） | 图标被收起，面板里也不列出。 |

面板里只列被收起的图标，已经看得见的不会重复出现。时钟和控制中心由 macOS 固定在菜单栏里，一直留在那儿。

除了点 Spill 的图标，点一下刘海，或按 **Control-Option-Space**（⌃⌥空格），也能打开面板。

<p align="center">
  <img src="assets/settings.png" width="560" alt="Spill 的设置窗口，Items 页：每个菜单栏图标都有 Menu bar、Spill、Hidden 三选一" />
  <br/><sub>设置，Items 页（示例图标）。不常用的放进 Spill，永远不想看的设为 Hidden。选回 Menu bar，图标会回到原来的位置。</sub>
</p>

## 安装

用 Homebrew（第一个版本发布后可用）：

```sh
brew install --cask realallensong/tap/spill
```

也可以到 [Releases](https://github.com/realAllenSong/Spill/releases/latest) 下载 zip，解压后把 **Spill.app** 放进“应用程序”文件夹，再打开。想开启“登录时打开”（Open at login），先把它放进“应用程序”，否则这个开关不起作用。

## 第一次运行

Spill 没有 Dock 图标，只住在菜单栏里。第一次要做三件事：

1. **先退出 Bartender、Ice、Thaw 或 Hidden Bar**，如果它们开着。它们挪的是同一批图标，两边会抢位置。
2. **允许“辅助功能”（Accessibility）。** 必需。Spill 靠它读出每个图标的名字，也靠它打开图标。
3. **允许“屏幕录制”（Screen Recording）**，可选。Spill 用它给每个图标拍一张图。没有它，面板里显示的是应用图标。

两项权限都由你自己在“系统设置 > 隐私与安全性”里授予。缺哪一项，面板和设置的 General 页会提示，旁边有按钮直接打开对应的面板。macOS 提示时，退出再重新打开 Spill。

## 使用

- **打开面板：** 点 Spill 的图标，点刘海，或按 Control-Option-Space。
- **打开一个图标：** 点它。菜单或窗口出现在它平时出现的地方。
- **右键**点一个图标，会给它发一次右键点击，适合在那个位置放着第二个菜单的应用。
- **关闭面板：** 按 Esc，或点别处。
- **设置：** 右键点 Spill 的图标，选 Settings。Items 页给每个图标选 Menu bar、Spill 或 Hidden。General 页有点刘海打开、登录时打开和权限。About 页是版本和项目链接。

## 命令行

应用本身就是命令行工具。想放进 PATH：

```sh
ln -sf /Applications/Spill.app/Contents/MacOS/Spill ~/.local/bin/spill
```

```sh
spill list [--json]                  # 所有菜单栏图标：窗口 id、应用、名字、位置、状态
spill show                           # 打开面板
spill settings                       # 打开设置
spill click <id|name> [--right]      # 像点击一样打开某个图标的菜单
spill place <id|name> menubar|spill|hidden [--before <id|name>]   # 选择图标放在哪里
spill doctor [--json]                # 权限，以及是否有其他菜单栏管理工具在运行
spill render out.png [--panel|--settings] [--page items|general|about] [--light|--dark] [--demo]
```

- 图标的 `state` 是 `visible`、`behindNotch` 或 `hidden`。
- `list`、`doctor`、`render` 在调用它的进程里运行，所以报告的是你终端的权限。`show`、`settings`、`click` 由正在运行的 Spill 用它自己的权限完成。
- `spill render` 把 Spill 自己的界面画成 PNG，屏幕上什么也不会出现。本页顶部的图就是这样画出来的。
- 编程用的 agent 也能用：见 [skill/SKILL.md](skill/SKILL.md)。

## 原理

- **找到图标。** 每个状态栏图标都是状态窗口层级上的一个窗口。Spill 读取窗口列表，把每个窗口的位置和刘海的矩形比对。名字来自各个应用的辅助功能 `AXExtrasMenuBar`。
- **图标的图片。** `CGWindowListCreateImageFromArray` 读取窗口自己的后备存储，所以屏幕外的窗口也能拍。它需要“屏幕录制”权限。没有权限时，Spill 显示应用图标。
- **打开被收起的图标。** Spill 用一次合成的 Command 拖动把它挪进看得见的那一段，这是 Ice、Thaw 和 Bartender 用的同一种机制。接着点击它，菜单就在正常的位置打开，菜单关闭后再把它挪回去。这几毫秒里指针会被隐藏，事后放回原处。
- **Spill 和 Hidden 状态的图标。** 它们被收起在一个看不见的分隔符左边。那是一个 10 000 pt 宽的状态栏图标，把左边的图标推到屏幕之外。收窄分隔符之前，Spill 会先确认它在所有要留下的图标左边；收窄之后再检查一次：如果有你想留在菜单栏里的图标被一起推走了，分隔符会立刻重新展开。退出 Spill 时分隔符消失，所有图标都会回来。

## 系统要求与限制

- macOS 15（Sequoia）或更新。构建和测试环境是 macOS 15.6 加一台 14 英寸 MacBook Pro。macOS 26 没有测试过。
- “辅助功能”必需，“屏幕录制”可选。
- 不要和 Bartender、Ice、Thaw 或 Hidden Bar 同时运行。
- 时钟和控制中心挪不动。
- 如果没有空位把图标挪进视野，Spill 会在原地按它，菜单可能在刘海下面打开。
- 预发布软件，难免有毛边，欢迎反馈：见 [CONTRIBUTING.md](CONTRIBUTING.md)。
- 只在本机运行。Spill 不建立网络连接，也不发送任何统计。

## 从源码构建

需要 macOS 15 和 Swift 6 工具链（Xcode 16 或更新）。

```sh
git clone https://github.com/realAllenSong/Spill.git
cd Spill
swift build              # 调试构建
swift test               # SpillCore 的单元测试
scripts/build-app.sh     # 发布构建并签名：build/Spill.app
```

钥匙串里有 Apple Development 证书时，脚本用它签名，这样权限在重新构建后依然有效。只用临时签名（ad-hoc）的话，每次构建后 macOS 都会忘掉这些权限。

欢迎贡献，见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 致谢

Spill 沿用了 [Ice](https://github.com/jordanbaird/Ice) 和它的分支 [Thaw](https://github.com/thaw-app/Thaw) 挪动图标的做法，两者都是 GPL-3.0：找到状态栏图标的窗口，拍下窗口自己的图像，用 Command 拖动加一次点击把图标带进视野。这些环节是读它们的代码学来的。详见 [NOTICE](NOTICE)。

## 许可证

Spill 以 [GPL-3.0](LICENSE) 开源。联系邮箱：song@entropinia.com。

© realAllenSong
