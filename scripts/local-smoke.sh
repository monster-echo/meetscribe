#!/bin/bash
# MeetScribe 本地冒烟：构建/安装/启动/布局 dump/截图/拉取。
# 用法：
#   ./scripts/local-smoke.sh [signed-hap]
#   HAP=/path/to/signed.hap ./scripts/local-smoke.sh
#   ./scripts/local-smoke.sh --no-build /path/to/signed.hap
#
# 前置：DevEco Studio / SDK / hdc 可用；设备已连接并解锁；HAP 已签名。
set -euo pipefail

PROJ="$(cd "$(dirname "$0")/.." && pwd)"
export DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_HOME/sdk}"
export PATH="$DEVECO_HOME/tools/node/bin:$DEVECO_HOME/tools/hvigor/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

NO_BUILD=0
HAP="${HAP:-}"
for arg in "$@"; do
  case "$arg" in
    --no-build) NO_BUILD=1 ;;
    *) HAP="$arg" ;;
  esac
done

if ! command -v hdc >/dev/null 2>&1; then
  echo "❌ 未找到 hdc。请把 DevEco SDK 的 toolchains 加入 PATH。"
  exit 1
fi

if [ -z "$HAP" ] || [ ! -f "$HAP" ]; then
  if [ "$NO_BUILD" = "1" ]; then
    echo "❌ --no-build 但没有提供有效的 HAP 路径"
    exit 1
  fi
  echo "▶ 构建 debug HAP…"
  "$PROJ/scripts/build-debug.sh" debug
  HAP="$(find "$PROJ/entry/build" -name '*signed*.hap' | head -1 || true)"
  if [ -z "$HAP" ]; then
    UNSIGNED="$(find "$PROJ/entry/build" -name '*-unsigned.hap' | head -1 || true)"
    if [ -n "$UNSIGNED" ]; then
      echo "⚠️ 只找到未签名包：$UNSIGNED"
      echo "   请先用 DevEco 签名，或把已签名 HAP 作为参数传入："
      echo "   ./scripts/local-smoke.sh /path/to/signed.hap"
      exit 1
    fi
    echo "❌ 未找到 HAP"
    exit 1
  fi
fi

TARGET="${HDC_TARGET:-}"
if [ -z "$TARGET" ]; then
  TARGET="$(hdc list targets 2>/dev/null | head -1 | awk '{print $1}')"
fi
if [ -z "$TARGET" ] || [ "$TARGET" = "[Empty]" ]; then
  echo "❌ 没有可用设备。hdc list targets 输出为空。"
  exit 1
fi
echo "▶ 设备：$TARGET"
echo "▶ HAP：$HAP"

ART="$PROJ/artifacts/smoke-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$ART"

echo "▶ 安装…"
hdc -t "$TARGET" install -r "$HAP"

echo "▶ 启动…"
hdc -t "$TARGET" shell aa force-stop tech.zhongbei.meetscribe >/dev/null 2>&1 || true
hdc -t "$TARGET" shell aa start -a EntryAbility -b tech.zhongbei.meetscribe
sleep 3

echo "▶ dumpLayout…"
hdc -t "$TARGET" shell "uitest dumpLayout -p /data/local/tmp/meetscribe-layout.json" || true
hdc -t "$TARGET" file recv /data/local/tmp/meetscribe-layout.json "$ART/" || true

echo "▶ 截图…"
hdc -t "$TARGET" shell "snapshot_display -f /data/local/tmp/meetscribe.jpeg" || true
hdc -t "$TARGET" file recv /data/local/tmp/meetscribe.jpeg "$ART/" || true

# 日志按需手动抓：hdc -t "$TARGET" shell hilog
echo "✅ 冒烟完成：$ART"
ls -lh "$ART"
echo
echo "下一步：用 Hypium/UiTest 做断言；或人工查看截图与 layout。"
