#!/usr/bin/env bash
# 生成一把「长期不变」的本地代码签名证书，一次性跑一遍即可。
#
# 为什么需要它：
#   ad-hoc 签名（codesign --sign -）的指定要求是 `cdhash H"..."`，也就是
#   TCC 直接拿二进制哈希当程序身份。每次重新编译 cdhash 都变，系统就当你
#   换了个新程序，之前勾好的「辅助功能」等于没勾——但系统设置里那个开关
#   还亮着，因为它记的是上一份二进制。
#
#   换成固定证书后，指定要求变成
#       identifier "com.clipline.mac" and certificate leaf = H"..."
#   这串东西跨编译不变，所以「辅助功能」授权一次就够了。
#
# 为什么单独建一个钥匙串：
#   导入登录钥匙串时，macOS 会要求「允许 codesign 使用私钥」，即使用 -A
#   也还要过 partition list 这一关，而设置 partition list 需要登录密码。
#   自建钥匙串的密码我们自己定，于是整件事可以全自动，不用你输任何密码。
#
# 用法：
#   ./scripts/setup-signing-cert.sh            # 创建（幂等，已存在则跳过）
#   ./scripts/setup-signing-cert.sh --status   # 只看当前状态
#   ./scripts/setup-signing-cert.sh --remove   # 卸载，恢复 ad-hoc
set -euo pipefail

IDENTITY="Clipline Dev"
KC="$HOME/Library/Keychains/clipline-signing.keychain-db"
KC_PASS="clipline-local-signing"
LOGIN_KC="$HOME/Library/Keychains/login.keychain-db"

status() {
    echo "==> 签名证书状态"
    if [ -f "$KC" ]; then
        echo "    钥匙串：$KC（存在）"
        security find-identity -p codesigning "$KC" 2>/dev/null | grep "$IDENTITY" || echo "    证书：未找到"
    else
        echo "    钥匙串：不存在"
    fi
    echo "    搜索列表："
    security list-keychains -d user | sed 's/^/      /'
}

case "${1:-}" in
    --status) status; exit 0 ;;
    --remove)
        echo "==> 卸载本地签名证书"
        security delete-keychain "$KC" 2>/dev/null || true
        echo "    已删除钥匙串（搜索列表里的失效条目会在下次登录时自动清掉）"
        exit 0 ;;
esac

if [ -f "$KC" ] && security find-identity -p codesigning "$KC" 2>/dev/null | grep -q "$IDENTITY"; then
    echo "==> 已存在签名身份「$IDENTITY」，无需重复创建"
    security find-identity -p codesigning "$KC" 2>/dev/null | grep "$IDENTITY"
    exit 0
fi

# 之前若误导入到登录钥匙串，先删掉：同名身份会让 codesign 随机挑一个，
# 挑到登录钥匙串那份就会卡在密码框上。
if security find-identity -p codesigning "$LOGIN_KC" 2>/dev/null | grep -q "$IDENTITY"; then
    echo "==> 清理登录钥匙串里的同名旧身份"
    timeout 20 security delete-identity -c "$IDENTITY" "$LOGIN_KC" >/dev/null 2>&1 || \
        echo "    （跳过，稍后如签名卡住再手动删）"
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

echo "==> 生成自签证书（10 年有效，仅本机代码签名用，不能签发给别人）"
cat > "$WORK/openssl.cnf" <<'EOF'
[ req ]
distinguished_name = dn
x509_extensions = v3
prompt = no

[ dn ]
CN = Clipline Dev
O = Clipline
C = CN

[ v3 ]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
EOF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" \
    -config "$WORK/openssl.cnf" 2>/dev/null

openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$IDENTITY" -out "$WORK/id.p12" -passout pass:"$KC_PASS" 2>/dev/null

echo "==> 创建专用钥匙串"
security create-keychain -p "$KC_PASS" "$KC"
security set-keychain-settings -lut 21600 "$KC"   # 6 小时自动锁定，够一次开发会话
security unlock-keychain -p "$KC_PASS" "$KC"

echo "==> 导入密钥并放开 codesign 访问权限（无需交互）"
security import "$WORK/id.p12" -k "$KC" -P "$KC_PASS" -A >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KC_PASS" "$KC" >/dev/null 2>&1

echo "==> 加入钥匙串搜索列表"
EXISTING=$(security list-keychains -d user | sed 's/^[[:space:]]*"//; s/"$//')
if ! echo "$EXISTING" | grep -qxF "$KC"; then
    # shellcheck disable=SC2086
    security list-keychains -d user -s $EXISTING "$KC"
fi

echo
if security find-identity -p codesigning "$KC" 2>/dev/null | grep -q "$IDENTITY"; then
    security find-identity -p codesigning "$KC" 2>/dev/null | grep "$IDENTITY"
    cat <<'TIP'

完成。之后：
  1. ./scripts/build-app.sh --universal     # 自动用这把证书签名
  2. open dist/Clipline.app
  3. 双击卡片 → 系统弹窗 → 打开系统设置 → 勾上 Clipline
  4. 以后随便重新编译，授权都不会再丢

想验证签的是不是证书而不是哈希：
  codesign -d -r- dist/Clipline.app
  看到 certificate leaf = H"..." 就对了（只有 cdhash 说明还是 ad-hoc）。
TIP
else
    echo "失败：导入后仍未列出该身份。" >&2
    exit 1
fi
