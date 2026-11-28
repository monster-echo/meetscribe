#!/bin/bash
# 构建 MeetScribe 未签名 HAP（签名请在 DevEco Studio 中配置，或复用你已有的签名脚本）。
# 用法：./scripts/build-debug.sh [debug|release]
set -euo pipefail

MODE="${1:-debug}"
PROJ="$(cd "$(dirname "$0")/.." && pwd)"

# DevEco Studio 默认安装位置；如不同，请先 export DEVECO_HOME / DEVECO_SDK_HOME
export DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_HOME/sdk}"
export NODE_HOME="${NODE_HOME:-$DEVECO_HOME/tools/node}"
export PATH="$DEVECO_HOME/tools/node/bin:$DEVECO_HOME/tools/hvigor/bin:$DEVECO_SDK_HOME/default/openharmony/toolchains:$PATH"

if ! command -v hvigorw >/dev/null 2>&1; then
  echo "❌ 未找到 hvigorw。请确认已安装 DevEco Studio，或把其 tools/hvigor/bin 加入 PATH。"
  exit 1
fi

cd "$PROJ"
hvigorw --mode module -p module=entry@default -p product=default -p buildMode="$MODE" assembleHap --no-daemon

HAP="$(find entry/build -name '*-unsigned.hap' | head -1)"
if [ -n "$HAP" ]; then
  echo "✅ 构建完成：$HAP"
  echo "   下一步：在 DevEco 中签名安装，或使用 hap-sign-tool 手动签名。"
else
  echo "⚠️ 构建结束但未找到未签名 HAP，请检查 hvigor 输出。"
fi
