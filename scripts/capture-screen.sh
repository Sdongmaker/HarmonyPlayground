#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="${DEVECO_HOME}/sdk/default/openharmony/toolchains/hdc"
TARGET="${HDC_TARGET:-127.0.0.1:5555}"
NAME="${1:-harmony-screen}"
REMOTE="/data/local/tmp/${NAME}.png"
LOCAL="${PROJECT_ROOT}/.hvigor/outputs/${NAME}.png"

mkdir -p "$(dirname "${LOCAL}")"
"${HDC}" -t "${TARGET}" shell uitest screenCap -p "${REMOTE}"
"${HDC}" -t "${TARGET}" file recv "${REMOTE}" "${LOCAL}"
echo "${LOCAL}"
