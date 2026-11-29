# Clipline · 剪贴板晾衣绳（macOS）

> 这一页是 macOS 上的安装与使用说明。项目总览和 Windows 版见[根目录 README](../README.md)。

将复制过的文字和图片固定在屏幕顶边（菜单栏下沿），不会被下一次复制冲掉，随时取用。鼠标移到菜单栏中间或按快捷键展开：单击复制回剪贴板，双击直接粘贴到当前输入框，图片可以拖进聊天窗口或文件夹。移开鼠标后自动收起。

用法与 Windows 版一致。技术实现和开发说明见 [PORTING.md](PORTING.md)。

![Clipline macOS 界面预览：上方是收起时的绳头，下方是展开后的剪贴板卡片](docs/preview.png)

*上方是收起时留在菜单栏下沿的绳头；下方是展开后的卡片。实际使用时，卡片会显示你复制过的文字和图片。*

## 它能干什么

- **复制即上绳** —— 任何应用里 `⌘C`，内容自动挂上绳，最新的一张在最右边
- **打开就在绳上** —— 启动时剪贴板里有什么，就先挂什么
- **滚动看更早的** —— 绳上放不下的便签挂在绳外，滚轮 / 双指一拉就回来
- **单击卡片** —— 复制回剪贴板，焦点还留在你原来的应用里，光标不会跳走
- **双击卡片** —— 直接粘贴到光标处，省掉那一下 `⌘V`（需辅助功能权限）
- **拖动图片** —— 把图片卡拖进聊天窗、文件夹或桌面，松手就发
- **拉绳头** —— 菜单栏下方 2/3 处挂着一根小绳头，鼠标放上去或点一下都行
- **菜单栏与热键** —— 免安装，也能随时收起、随时退出；忘了怎么用，菜单里有"使用小 tips"
- **中文 / English** —— 菜单栏一键切换，而且记得你的选择

## 下载与安装

[下载 macOS 版](https://github.com/JieJingKe/clipline/releases/download/v0.1.0/Clipline-0.1.0-macos-universal.zip)（macOS 13+，Apple Silicon 和 Intel 通用）。

1. 解压下载的 zip，把 `Clipline.app` 拖进「应用程序」。
2. 首次打开如果提示无法验证开发者：右键 `Clipline.app` →「打开」→ 再点「打开」。如果仍被拦截，到「系统设置 → 隐私与安全性」底部点「仍要打开」。
3. 启动后没有 Dock 图标，看屏幕右上角的菜单栏图标。把鼠标移到**菜单栏中间**，或者按 `⌃⌥T` 展开。

只有「双击卡片直接粘贴」需要辅助功能权限，按弹窗提示授权一次即可；单击复制、拖出和快捷键都不需要。

## 从源码构建

需要 macOS 13+ 和 Xcode Command Line Tools（`xcode-select --install`）。

```bash
./scripts/setup-signing-cert.sh   # 可选但强烈建议：一次性生成本地签名证书
./scripts/build-app.sh            # 产出 dist/Clipline.app（默认当前架构）
open dist/Clipline.app
```

要 Intel + Apple Silicon 通用包：

```bash
./scripts/build-app.sh --universal
```

签名证书只影响「双击直贴」的授权能不能留住：不装也能跑，只是每次重新编译都要重新勾一次辅助功能（原因见下一节）。

跑起来后：把鼠标顶到**菜单栏中间 1/3**，或者点**菜单栏下方 2/3 处的小绳头**。

## 权限

| 权限 | 什么时候需要 | 不给会怎样 |
|---|---|---|
| **辅助功能**（Accessibility） | 双击卡片直贴：合成一次 `⌘V` | 双击退化为"只复制"，并弹一次轻提示；单击复制、拖出、热键全部不受影响 |
| 屏幕录制 | **不需要** | 本工具不截图、不录屏 |
| 网络 | **不需要** | 代码里没有联网路径（零网络） |

授权路径：**系统设置 → 隐私与安全性 → 辅助功能 → 勾选 Clipline**。
菜单栏右键菜单里也有「授予辅助功能权限…」，会直接跳到这个页面。

### 留在磁盘上的东西

| 位置 | 内容 | 什么时候清掉 |
|---|---|---|
| `clipline.log` | 只记条数、类型和长度（例如 `text len=20`），**不记剪贴板正文** | 下次启动时覆盖 |
| 系统临时目录 `clipline-images/` | 只有复制过**图片**时才会写 PNG，文字永远不会落盘 | 退出即删；异常退出的残留下次启动时清掉 |
| `language.txt`、`onboarded.flag` | 语言选择和"引导气泡看过没有"，几十字节，不含剪贴板内容 | 不含敏感信息 |

日志文件和它所在的目录权限分别是 `600` 和 `700`，同机的其他账号读不到。
排障时用 `tail -f ~/Library/Application Support/Clipline/clipline.log`。

三个 macOS 特有的坑：

1. **签名身份决定授权能不能留住**。TCC 认程序靠的是「指定要求」：ad-hoc 签名（`codesign -s -`）时它只有 `cdhash H"…"`，等于把二进制哈希当身份证，重新编译一次就换了个"人"，旧授权失效——但系统设置里那个开关还亮着，表现为"我明明勾了却不管用"。
   所以先跑一次 `./scripts/setup-signing-cert.sh`，之后 `build-app.sh` 会自动用本地证书签名，指定要求变成 `identifier "com.clipline.mac" and certificate root = H"…"`，跨编译不变，授权一次管到底。
   用 `codesign -d -r- dist/Clipline.app` 可以验证：只看到 `cdhash` 说明还是 ad-hoc。
2. **授权不回溯到已经在跑的进程**。TCC 查的是进程启动时那份签名；产物被替换过时，重新勾也救不了当前进程。菜单栏会出现「重新启动 Clipline（程序已更新）」，点它换新进程。程序自己也会在双击失败时提示这一点。
3. **密码框里不直贴**。目标应用开启"安全键盘输入"（密码框）时，系统会吞掉合成按键；这里检测到 `IsSecureEventInputEnabled()` 就只复制，不假装贴上了。

### 已经勾了却还是贴不上？

九成是坑 1 的历史遗留：TCC 里存着上一次编译的旧记录，开关亮着但匹配不上当前二进制。

- 菜单栏右键 →「**清除失效的辅助功能授权…**」，它会跑 `tccutil reset Accessibility com.clipline.mac` 扫掉旧账，再自动弹一次系统授权框，勾上即可。
- 等价的手工操作：系统设置里把 Clipline **关掉再打开**（或点 `−` 删掉，下次双击时重新 `+` 添加）。
- 命令行等价：`dist/Clipline.app/Contents/MacOS/Clipline --reset-access`（必须从终端而不是沙箱里跑，`tccutil` 在沙箱里会被拒）。

## 启动与退出

它没有 Dock 图标（`LSUIElement = true`）——这是菜单栏常驻工具的常规形态，不是没装好。控制面全在菜单栏那枚小图标上：

| 想做什么 | 怎么做 |
|---|---|
| 启动 | `⌘Space` 搜 "Clipline"；或在「启动台 / 访达 → 应用程序」里点；也可以把 `/Applications/Clipline.app` 拖到 Dock 常驻（运行中 Dock 里不显示，点击即可启动） |
| 展开 / 收起绳子 | 菜单栏图标**左键**，或 `⌃⌥T`，或把鼠标顶到菜单栏中间 |
| 退出 | 菜单栏图标**右键** → 退出 Clipline，或 `⌃⌥⇧Q` |
| 开机自动启动 | 菜单栏图标**右键** → 开机时自动启动（写进「系统设置 → 通用 → 登录项」，那边也能关） |

想把 app 放到 Spotlight 能搜到的标准位置：

```bash
./scripts/install.sh     # 拷到 /Applications（不可写则退到 ~/Applications）并启动
```

装到 `/Applications` 不影响授权：证书签名的指定要求只认 bundle id + 证书，换目录照样有效。改完代码重新编译后，再跑一次 `install.sh` 覆盖即可。

## 快捷键

| 快捷键 | 作用 |
|---|---|
| `⌃⌥T` | 展开 / 收起绳子 |
| `⌃⌥L` | 显示 / 隐藏下拉绳（顶边绳头） |
| `⌃⌥⇧Q` | 退出 |
| 菜单栏图标左键 | 展开 / 收起 |
| 菜单栏图标右键 | 菜单（开关 / 下拉绳 / 使用小 tips / 中英 / 开机自动启动 / 辅助功能 / 退出）；未授权时多出「清除失效的辅助功能授权…」，程序被重新编译过时多出「重新启动 Clipline」 |

## 数据放在哪

```
~/Library/Application Support/Clipline/
├─ language.txt       # 语言选择（zh / en）
├─ onboarded.flag     # 引导气泡是否已看过
├─ clipline.log       # 主日志（常驻实例）
└─ clipline-cli.log   # 命令行子模式（--selftest 等）的日志，和主日志分开避免写冲突
```

复制的图片落在系统临时目录 `.../T/clipline-images/`，**退出即删**；文字历史只在内存里，退出即清（和原版 M0 一致）。
卸载：退出后删掉 `Clipline.app` 和上面这个目录即可 —— 没有服务、没有开机项、没有后台守护进程。

## 开发

```bash
swift build                                   # 编译
CLIPLINE_VERBOSE=1 swift run Clipline         # 前台跑，日志同时写 stderr
./.build/debug/Clipline --selftest            # 无头自检（跑完把剪贴板还原）
./.build/debug/Clipline --render-preview /tmp/p.png          # 离屏出图，看视觉
./.build/debug/Clipline --demo --quit-after 3000 --dump-panel /tmp/panel.png
```

- `--selftest`：不开窗口，验证「外部复制入绳 / 隐私闸门 / 自写抑制 / 去重 / LRU 淘汰」五条断言。
- `--render-preview`：把收起态与展开态画进一张 PNG，背景由白到深灰，一次看清亮暗两种桌面。
- `--demo`：挂 4 张样例卡并自动展开；`--dump-panel` 把**真实视图层级**（含卡片子视图）渲染成 PNG —— 没有屏幕录制权限也能核对观感。
- `--no-cord`：不显示顶边绳头。
- `--lang Zh|En`：只改这一次运行的语言，不落盘（出图用）。

### 代码结构

```
Sources/Clipline/
├─ main.swift                 单实例守卫、CLI 分支、NSApplication 启动
├─ AppDelegate.swift          装配与事件接线
├─ LinePanel.swift            顶边绳子：非激活面板、布局、弹性下落、滚轮
├─ CardView.swift             卡片：点击 / 双击 / 拖出 / 右键
├─ CardPainter.swift          牛皮纸 + 银夹 + 绳线 + 拉绳的绘制
├─ SVGPath.swift              原版 SVG 素材 → CGPath
├─ LineModel.swift            有序集合 + 12 项 LRU
├─ CordPanel.swift            绳头锚点、引导气泡
├─ TipsPanel.swift            使用小 tips、toast
├─ HotZone.swift              32ms 轮询的顶边触发状态机
├─ HotKeyCenter.swift         Carbon 全局热键（免辅助功能授权）
├─ StatusItemController.swift 菜单栏图标与菜单
├─ ClipboardWatcher.swift     changeCount 轮询、隐私闸门、去重
├─ ClipboardWriter.swift      复制 / ⌘V 注入 / 拖出数据
├─ AccessPermissions.swift    辅助功能授权：查询、轮询、清除失效记录
├─ LaunchAtLogin.swift        开机自启（SMAppService）
├─ PrivacyGate.swift          nspasteboard 标记 + 密码管理器
├─ Zone.swift                 顶边几何的单一来源
├─ ClipItem.swift             条目模型
├─ Strings.swift              中英文案表
├─ PreviewRenderer.swift      离屏预览
├─ SelfTest.swift             无头自检
├─ Log.swift / AppPaths.swift 本地日志与落盘位置
```

## 与原版的行为差异

| 事项 | Windows 版 | macOS 版 | 原因 |
|---|---|---|---|
| 顶边触发 | 屏幕上边缘中间 1/3 | **菜单栏那条带子的中间 1/3** | macOS 的屏幕顶边属于菜单栏，抢不得 |
| 菜单栏隐藏 / 全屏 | — | 退化为屏幕顶边，且多等 **350ms** | 区分"我只想把菜单栏叫出来"和"我要拉绳子" |
| 常驻入口 | 系统托盘 | 菜单栏图标（`LSUIElement`，无 Dock 图标） | macOS 惯例 |
| 直贴 | `SendInput(Ctrl+V)` | `CGEvent(⌘V)` + 辅助功能授权 | macOS 的 TCC 门槛，无法绕过 |
| 拖出图片 | `CF_DIB` + `FileDrop` | PNG + TIFF + `fileURL` | 兼容聊天窗口收图与 Finder 落文件 |
| 隐私标记 | `Clipboard Viewer Ignore` 等 | `org.nspasteboard.ConcealedType` 等 | nspasteboard.org 的事实标准 |
| 单实例 | 命名 Mutex | `flock` 文件锁 | 不依赖 bundle id |
| 历史 | 12 项 LRU，退出即清 | 同 | 保持 M0 行为 |

## 当前没做的（与原版 M0 对齐）

设置窗口、历史持久化、固定（Pin）与撤销、多屏绳头、Developer ID 签名与公证。原版也在 M0，这些属于 M1/M2。

## 许可

MIT。交互灵感来自 [Tendedero](https://github.com/alejandrobujan/tendedero)（MIT）；Windows 原版是 [Clipline](https://github.com/JieJingKe/clipline)，本仓库是它的 macOS 重写。
