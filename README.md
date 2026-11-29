# Clipline · 剪贴板晾衣绳

**将复制过的文字和图片固定在屏幕顶边，随时取用。Windows 和 macOS 都能用。**

剪贴板一次只存一条内容，复制新的就会把旧的冲掉。Clipline 把复制过的文字和图片固定在屏幕顶边：鼠标移到顶边或按快捷键展开，单击复制回剪贴板，双击直接粘贴到当前输入框，图片可以拖进聊天窗口或文件夹。不用时自动收起。

*The clipboard holds one item at a time, and the next copy overwrites it. Clipline pins copied text and images to the top edge of the screen: move the cursor there or press a hotkey to open, click to copy back, double-click to paste at the cursor, and drag images into a chat window or a folder. It folds away when you're not using it. Runs on both Windows and macOS.*

![Clipline macOS 界面预览：上方是收起时的绳头，下方是展开后的剪贴板卡片](./macos/docs/preview.png)

*macOS 界面预览：复制的内容以卡片形式排列在屏幕顶边，单击复制、双击直贴，图片可以直接拖出。*

---

## 下载 · Download

**Windows**：[下载 Windows 版](https://github.com/JieJingKe/clipline/releases/download/v0.1.0/Clipline-0.1.0-win-x64.zip)，解压，双击 `CliplineSpike.exe`，完事。免安装，也不改系统设置；哪天不想用了，把文件夹一删就干净了。它是未签名的早期版本，Windows 可能会提示"未知发布者"，属正常现象。

**macOS**：[下载 macOS 版](https://github.com/JieJingKe/clipline/releases/download/v0.1.0/Clipline-0.1.0-macos-universal.zip)（macOS 13+，Apple Silicon 和 Intel 通用），解压后把 `Clipline.app` 拖进「应用程序」。

首次打开如果提示无法验证开发者，右键 `Clipline.app` →「打开」→ 再点「打开」；如果仍被拦截，到「系统设置 → 隐私与安全性」底部点「仍要打开」。启动后没有 Dock 图标，控制入口在屏幕右上角的菜单栏。

第一次双击直贴时，macOS 会要求「辅助功能」授权，按提示打开即可。macOS 上的权限说明和常见问题见 [macos/README.md](./macos/README.md)。

*Windows: [download the Windows build](https://github.com/JieJingKe/clipline/releases/download/v0.1.0/Clipline-0.1.0-win-x64.zip), unzip it, double-click `CliplineSpike.exe`, done. Nothing is installed and no system settings are touched — deleting the folder is a perfectly good uninstall. It's an unsigned early build, so Windows may warn about an "unknown publisher"; that's expected.*

*macOS: [download the macOS build](https://github.com/JieJingKe/clipline/releases/download/v0.1.0/Clipline-0.1.0-macos-universal.zip) (macOS 13+, Apple Silicon and Intel), unzip it and move `Clipline.app` to Applications. On first launch, right-click the app and choose **Open**; if macOS still blocks it, use **System Settings → Privacy & Security → Open Anyway**. There is no Dock icon — find Clipline in the menu bar. Only double-click-to-paste needs Accessibility access. Details in [macos/README.md](./macos/README.md).*

想自己编译 Windows 版的话，见 [spike/README.md](./spike/README.md)。

## 怎么用 · How to use

两个平台的操作和快捷键完全一致（`Ctrl+Alt` 在 Mac 上就是 `⌃⌥`）：

- **复制自动留底** —— 任何应用里 `Ctrl+C` / `⌘C`，内容自动出现在顶边，最新的在最右边
- **启动就有** —— 打开 Clipline 时剪贴板里有什么，就先留什么，不用再复制一遍
- **展开 / 收起** —— 鼠标移到屏幕顶边（Windows：顶边中间；macOS：菜单栏中间），或按 `Ctrl+Alt+T`；顶边还挂着一根小绳头，鼠标放上去或点一下也行
- **单击** —— 复制回剪贴板，焦点还留在你原来的应用里，光标不会跳走
- **双击** —— 直接粘贴到光标处，省掉那一下 `Ctrl+V`（macOS 需先授予辅助功能权限）
- **拖出来** —— 图片卡拖进聊天窗、文件夹或桌面，松手就发
- **滚轮** —— 顶边放不下的内容在两侧，滚轮一拉就回来
- **语言、收起与退出** —— Windows 在右下角托盘，macOS 在菜单栏，右键菜单里都有；`Ctrl+Alt+L` 显示 / 隐藏绳头，`Ctrl+Alt+Shift+Q` 退出。忘了怎么用，菜单里有"使用小 tips"

*Same gestures and hotkeys on both platforms (`Ctrl+Alt` is `⌃⌥` on a Mac):*

- **Copies keep themselves** — hit `Ctrl+C` / `⌘C` in any app and the content appears at the top edge, newest on the right
- **Already there at launch** — whatever is on the clipboard when Clipline starts is kept as the first item
- **Open / hide** — move the cursor to the top edge (Windows: middle of the top edge; macOS: middle of the menu bar) or press `Ctrl+Alt+T`; a little cord also hangs there — hover or click it, no precision aiming required
- **Click** — copies back to the clipboard, and focus stays exactly where you left it
- **Double-click** — pastes straight at the cursor, saving you that second keystroke (macOS asks for Accessibility access first)
- **Drag out** — drop image cards into a chat window, a folder or the desktop
- **Scroll** — what doesn't fit sits off the sides; the wheel pulls it back
- **Language, hide and quit** — tray on Windows, menu bar on macOS, both in the right-click menu; `Ctrl+Alt+L` toggles the cord, `Ctrl+Alt+Shift+Q` quits. If you forget the gestures, open **Tips** from the menu

## 四条不妥协的原则 · Four rules we don't break

1. **零网络** —— 没有账号、没有遥测、没有云同步，代码里根本不存在联网这回事。
   **No network.** No account, no telemetry, no cloud sync — there is no networking code to run.
2. **绝不抢焦点** —— 无论怎么点、怎么拖，都不会改变你当前的前台应用，正在打字的地方不会被打断。
   **Never steals focus.** Whatever you're typing into keeps typing into it.
3. **尊重系统的隐私开关** —— 标记为"不进剪贴板历史"的内容一律不入绳；密码管理器的复制按前台进程拦截，拿不准就不收。
   **Honours the system's privacy flags.** Anything marked as not-for-history never reaches the line, and password managers are excluded by default. When in doubt, we don't take it.
4. **用完即清** —— 文字历史默认随进程退出清空；若开启持久化则本地加密，卸载时一并抹掉。
   **Gone when you quit.** Text history is cleared on exit by default; if you opt into persistence it's encrypted locally and wiped on uninstall.

## 现在做到哪了 · Where it stands

**目前还在 M0 验证阶段。** 整套交互已经能跑通：顶边呼出、复制自动留底、隐私闸门、拖出到第三方应用、托盘退出——能用的部分是真能用。接下来是 M1，也就是把验证代码变成正经产品：设置窗口、历史持久化、正式代码签名、多显示器支持。路还长，请多包涵。

**Still at M0, the spike stage.** The whole interaction works end to end — call the line out from the edge, copies keep themselves, privacy gates hold, drag-out works in real apps, and you can quit from the tray. What works, genuinely works. M1 is next: turning the spike into an actual product, with a settings window, history persistence, distribution signing, and multi-monitor support. Early days — thanks for your patience.

它还有几处小脾气 · A few quirks it still has:

- 从托盘图标展开时，鼠标不在绳上，绳子会在短暂停留后自己收起 —— 从托盘打开的话，记得把鼠标挪上去
  Opening from the tray: the cursor isn't on the line, so it tucks itself away after a moment — move the cursor up quickly
- 文字卡拖出，只对接收纯文本的目标有效；图片卡几乎拖到哪都行
  Dragging text only works in targets that accept plain text; images work almost anywhere
- **Win+V 里的旧内容搬不上来**（Windows）—— Windows 自带的剪贴板历史里，点一条旧内容虽然能粘贴出来，但它不会留在 Clipline 里：系统在还原这类条目时会明确标记"不要给剪贴板监视工具看"，我们尊重这个标记。想把旧内容搬上来，可以先粘到输入框，再在那里 `Ctrl+A`、`Ctrl+C` 复制一次。
  **Old items from Win+V won't land on the line** (Windows) — selecting an item in Windows' own clipboard history does paste it, but it won't stay in Clipline: Windows explicitly marks restored items as "don't show this to clipboard monitors", and we honour that mark. To bring an old item across, paste it first, then select and copy it again.

## 文档 · Documentation

- [DESIGN.md](./DESIGN.md) —— 设计文档：交互决策、技术选型、架构、风险登记表 / the design document: interaction decisions, tech choices, architecture, risk register
- [spike/README.md](./spike/README.md) —— Windows 版：源码说明、验证记录 / the Windows build: source notes and spike results
- [macos/README.md](./macos/README.md) —— macOS 版：安装、权限、快捷键、常见问题 / the macOS build: install, permissions, shortcuts, FAQ
- [macos/PORTING.md](./macos/PORTING.md) —— macOS 版开发记录：技术选型、逐文件说明、实测结论 / macOS for developers: technical decisions, file-by-file notes, measured results

## 参与 · Contributing

Issues 和 PR 都欢迎。改功能之前，建议先开个 issue 聊聊方向——上面那四条原则是这个小项目的底线，也是我们唯一比较固执的地方。

Issues and pull requests are welcome. For anything bigger than a small fix, please open an issue first so we can agree on the direction — the four rules above are the one thing this little project is stubborn about.

## 缘起 · Credit

交互灵感来自 macOS 上的 [Tendedero](https://github.com/alejandrobujan/tendedero)（MIT），一个很有意思的小工具；也谢谢科技博主'玄离199'，让我们知道了这个项目，顺便谢谢所有愿意把好东西开源出来的博主和开发者。Clipline 是 Tendedero 面向 Windows 的一次重写与扩展：文字剪贴板、双击直贴、拖出为文件、系统隐私闸门、托盘分发——说到底，它只是站在巨人肩膀上做出来的一个小玩具，路还不太会走。名字嘛，`Clipline = clipboard × clothesline`。

*The interaction is borrowed from [Tendedero](https://github.com/alejandrobujan/tendedero), a delightful little macOS app (MIT). Thanks also to the tech creator 玄离199, who put it on our radar, and to everyone who shares good work openly. Clipline rethinks Tendedero for Windows and then takes it a few steps further: text clipboard, double-click paste, drag-out as files, system privacy gates, and a tray-first way to ship it. All the same, it's a small toy standing on the shoulders of giants, and still learning to walk. The name: `Clipline = clipboard × clothesline`.*

## 许可证 · License

[MIT](./LICENSE) —— 拿去做点好玩的东西吧。

*MIT — go make something fun with it.*
