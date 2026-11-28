#!/usr/bin/env bash
# 构建并前台启动，方便看日志、随时 Ctrl+C。
set -euo pipefail

cd "$(dirname "$0")/.."
./scripts/build-app.sh
echo
echo "==> 启动（日志同时输出到终端）"
CLIPLINE_VERBOSE=1 ./dist/Clipline.app/Contents/MacOS/Clipline
