import SpillCore

/// The English text as written in the code, in the user's language (see `Lang`).
func tr(_ english: String) -> String {
    Lang.chinese ? (chinese[english] ?? english) : english
}

private let chinese: [String: String] = [
    // Settings
    "Items": "图标",
    "General": "通用",
    "About": "关于",
    "Put the ones you rarely use in Spill. Hide the ones you never want to see. On an external display Spill stands aside and its items stay in the menu bar.":
        "不常用的放进 Spill，永远不想看到的设为隐藏。接外接显示器时 Spill 退到一边，放进它的图标会留在菜单栏里。",
    "Allow…": "允许…",
    "In the menu bar": "在菜单栏",
    "In Spill": "在 Spill 里",
    "Hidden": "隐藏",
    "Nothing yet. Choose Spill on an item above to tuck it away.": "还没有。在上面的图标上选 Spill，就能把它收起来。",
    "Behind the notch": "在刘海后面",
    "Out of sight": "看不见",
    "macOS keeps this one in the menu bar": "macOS 把它固定在菜单栏",
    "Menu bar": "菜单栏",
    "Spill opens from its icon, from the notch, or with ⌃⌥ Space.": "点 Spill 的图标、点刘海，或按 ⌃⌥ 空格，都能打开 Spill。",
    "Click the notch": "点刘海打开",
    "Clicking the camera housing opens Spill.": "点一下摄像头所在的刘海，就会打开 Spill。",
    "Open at login": "登录时打开",
    "Start Spill when you log in.": "登录 Mac 时自动启动 Spill。",
    "Accessibility": "辅助功能",
    "Allowed. Spill can move items and open their menus.": "已允许。Spill 可以移动图标、打开它们的菜单。",
    "Needed to move items and open their menus.": "移动图标、打开它们的菜单需要这项权限。",
    "Open System Settings…": "打开系统设置…",
    "Screen Recording": "录屏与系统录音",
    "Allowed. Spill shows the real icons.": "已允许。Spill 会显示图标本来的样子。",
    "Optional. Without it Spill shows app icons instead of the real ones.": "可选。没有它，Spill 用应用图标代替菜单栏图标本来的样子。",
    "Quit it before using Spill. Both move menu bar items, and they fight over positions.":
        "用 Spill 之前请先退出它。两者都会移动菜单栏图标，会互相抢位置。",
    "Could not change this. Move Spill to Applications first.": "改不了。请先把 Spill 移到“应用程序”文件夹。",
    "Every menu bar item on a notched Mac, one click away.": "带刘海的 Mac 上，每个菜单栏图标都只差一次点击。",
    "Spill follows the item-moving approach of Ice and Thaw, both GPL-3.0, and is GPL-3.0 too.":
        "Spill 沿用了 Ice 和 Thaw 移动图标的做法。它们都采用 GPL-3.0，Spill 也是。",
    "Report an issue": "反馈问题",
    // Panel and drop target
    "Settings…": "设置…",
    "⌃⌥ Space": "⌃⌥ 空格",
    "Drop it here": "放这里",
    "Spill needs Accessibility to open these.": "Spill 需要辅助功能权限才能打开它们。",
    "Allow Screen Recording to show the real icons.": "允许录屏，才能显示图标本来的样子。",
    // Menu
    "Show Tucked Items": "显示收起的图标",
    "Quit Spill": "退出 Spill",
]

/// "\(app) is running"
func trRunning(_ app: String) -> String { Lang.chinese ? "\(app) 正在运行" : "\(app) is running" }
/// "Quit \(app) first: both move items."
func trQuitFirst(_ app: String) -> String { Lang.chinese ? "请先退出 \(app)：两者都会移动图标。" : "Quit \(app) first: both move items." }
/// "Version \(v)"
func trVersion(_ v: String) -> String { Lang.chinese ? "版本 \(v)" : "Version \(v)" }
