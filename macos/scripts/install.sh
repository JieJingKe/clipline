#!/usr/bin/env bash
# 把 dist/Clipline.app 装到 /Applications（或 ~/Applications），并直接启动。
#
# 为什么建议装过去：
#   1. Spotlight（⌘Space）只索引几个标准位置，放在 dist/ 里搜不到；
#   2. 「开机时自动启动」注册的是当前 bundle 的路径，路径一挪就得重勾；
#   3. /Applications 下的 app 在启动台、访达侧栏、Dock 里都能直接点。
#
# 不影响签名：证书签名时 TCC 认的是「bundle id + 证书」，换目录不会丢授权。
set -euo pipefail

cd "$(dirname "$0")/.."

SRC="dist/Clipline.app"
if [ ! -d "$SRC" ]; then
    echo "找不到 $SRC，先跑 ./scripts/build-app.sh" >&2
    exit 1
fi

# 从 Info.plist 取 bundle id，别把别的 app 覆盖掉。
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$SRC/Contents/Info.plist")
if [ "$BUNDLE_ID" != "com.clipline.mac" ]; then
    echo "意外的 bundle id：$BUNDLE_ID，中止" >&2
    exit 1
fi

TARGET_DIR="/Applications"
if [ ! -w "$TARGET_DIR" ]; then
    TARGET_DIR="$HOME/Applications"
    mkdir -p "$TARGET_DIR"
    echo "==> /Applications 不可写，改装到 $TARGET_DIR"
fi
TARGET="$TARGET_DIR/Clipline.app"

echo "==> 退出正在运行的实例"
osascript -e 'tell application "Clipline" to quit' >/dev/null 2>&1 || true
pkill -x Clipline >/dev/null 2>&1 || true
sleep 1

# 只删除目标路径上确实属于本 app 的那份，避免误伤同名目录。
if [ -d "$TARGET" ]; then
    EXISTING_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$TARGET/Contents/Info.plist" 2>/dev/null || echo "")
    if [ "$EXISTING_ID" = "com.clipline.mac" ]; then
        echo "==> 覆盖已安装的 $TARGET"
        rm -rf "$TARGET"
    else
        echo "$TARGET 已存在且不是 Clipline（id=$EXISTING_ID），中止" >&2
        exit 1
    fi
fi

echo "==> 安装到 $TARGET"
ditto "$SRC" "$TARGET"
xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null || true

echo "==> 启动"
open "$TARGET"

cat <<TIP

装好了。之后：
  · 启动：⌘Space 搜 "Clipline"，或从启动台 / 访达「应用程序」里点
  · 关闭：菜单栏图标右键 → 退出 Clipline，或 ⌃⌥⇧Q
  · 开机自启：菜单栏图标右键 → 开机时自动启动
TIP
