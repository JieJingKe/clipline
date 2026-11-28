#!/usr/bin/env bash
# 构建 Clipline.app（免安装：整个 app 拖走即可，删除即卸载）。
#
# 用法：
#   ./scripts/build-app.sh              # 当前架构（Apple Silicon 上是 arm64）
#   ./scripts/build-app.sh --universal  # arm64 + x86_64 通用二进制
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="release"
UNIVERSAL=0
for arg in "$@"; do
    case "$arg" in
        --universal) UNIVERSAL=1 ;;
        --debug) CONFIG="debug" ;;
        *) echo "未知参数：$arg" >&2; exit 2 ;;
    esac
done

echo "==> swift build ($CONFIG)"
# 某些受限环境（例如在沙箱终端里）无法执行 SwiftPM 自带的 manifest 沙箱，
# 表现为 sandbox-exec: Operation not permitted。先正常构建，失败再退回关闭沙箱。
# 第一次的报错先收进临时文件，避免几十行 "Invalid manifest" 噪声盖住真正的结果。
FIRST_LOG=$(mktemp)
trap 'rm -f "$FIRST_LOG"' EXIT
if ! swift build -c "$CONFIG" >"$FIRST_LOG" 2>&1; then
    echo "    常规构建失败（多半是沙箱不允许 SwiftPM 的 manifest 沙箱），改用 --disable-sandbox"
    if ! swift build -c "$CONFIG" --disable-sandbox; then
        echo "--- 首次尝试的完整输出 ---" >&2
        cat "$FIRST_LOG" >&2
        exit 1
    fi
fi

if [ "$UNIVERSAL" -eq 1 ]; then
    echo "==> 构建通用二进制 (arm64 + x86_64)"
    swift build -c "$CONFIG" --arch arm64 --arch x86_64 --disable-sandbox
fi

# 用 SwiftPM 自己报的产物目录，别猜 .build/release 或 .build/apple/...
BIN_DIR=$(swift build -c "$CONFIG" --show-bin-path)
if [ "$UNIVERSAL" -eq 1 ]; then
    BIN_DIR=$(swift build -c "$CONFIG" --arch arm64 --arch x86_64 --show-bin-path)
fi
BIN="$BIN_DIR/Clipline"

if [ ! -f "$BIN" ]; then
    echo "找不到产物：$BIN" >&2
    exit 1
fi

APP="dist/Clipline.app"
echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Clipline"
cp Packaging/Info.plist "$APP/Contents/Info.plist"
chmod +x "$APP/Contents/MacOS/Clipline"

# 图标：Spotlight / 启动台 / 访达里认得出是谁，右键菜单也有东西可看。
# 图标不是每次都要重画，缺了才现场生成（需要 Swift）。
if [ ! -f Packaging/AppIcon.icns ] && [ -f scripts/make-icon.swift ]; then
    echo "==> 生成 App 图标"
    swift scripts/make-icon.swift Packaging/AppIcon.icns >/dev/null 2>&1 || true
fi
if [ -f Packaging/AppIcon.icns ]; then
    cp Packaging/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
else
    echo "    警告：没有 AppIcon.icns，图标会是系统默认样式" >&2
fi

# 签名决定 TCC 怎么认这个程序：
#   证书签名 → 指定要求是 `identifier "com.clipline.mac" and certificate …`，跨编译不变，
#              「辅助功能」授权一次管到底。
#   ad-hoc   → 指定要求只有 `cdhash H"…"`，每次编译都变，系统当成新程序，
#              旧授权失效但开关还亮着，表现为"我明明勾了却不管用"。
# 优先用 scripts/setup-signing-cert.sh 造的本地证书，没有再退回 ad-hoc。
SIGN_IDENTITY="${CLIPLINE_SIGN_IDENTITY:-}"
SIGNING_KEYCHAIN="$HOME/Library/Keychains/clipline-signing.keychain-db"

if [ -z "$SIGN_IDENTITY" ] && [ -f "$SIGNING_KEYCHAIN" ]; then
    if security find-identity -p codesigning "$SIGNING_KEYCHAIN" 2>/dev/null | grep -q "Clipline Dev"; then
        SIGN_IDENTITY="Clipline Dev"
        # 钥匙串 6 小时自动锁，锁了 codesign 就会去弹密码框，先解锁。
        security unlock-keychain -p "clipline-local-signing" "$SIGNING_KEYCHAIN" 2>/dev/null || true
    fi
fi

if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> 签名（证书：${SIGN_IDENTITY}）"
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP"
else
    echo "==> ad-hoc 签名（没有本地证书；每次重新构建「辅助功能」都要重新勾一次）"
    echo "    想一劳永逸：./scripts/setup-signing-cert.sh"
    codesign --force --deep --sign - "$APP"
fi

# 自签证书没有信任链，--verify 会报 "unable to build chain"，
# 但只要 DR 能被满足就说明签名本身是好的，用 --verify 的 DR 检查即可。
codesign --verify --verbose=1 "$APP" 2>&1 | grep -v "unable to build chain" | tail -2 || true

echo "==> 当前指定要求（TCC 认身份的依据）"
codesign -d -r- "$APP" 2>&1 | tail -1

echo
echo "构建完成：$(pwd)/$APP"
echo "运行：open \"$APP\""
echo "日志：~/Library/Application Support/Clipline/clipline.log"
