#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
NODE_BIN="${DEVECO_HOME}/tools/node/bin/node"
HVIGORW="${DEVECO_HOME}/tools/hvigor/bin/hvigorw.js"

cd "${PROJECT_ROOT}"

DEVECO_SDK_HOME="${DEVECO_HOME}/sdk" \
"${NODE_BIN}" "${HVIGORW}" \
  --mode module \
  -p module=entry@default \
  -p product=default \
  assembleHap \
  --analyze=normal \
  --parallel \
  --incremental \
  --no-daemon \
  --stacktrace
