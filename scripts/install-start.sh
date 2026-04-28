#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="${DEVECO_HOME}/sdk/default/openharmony/toolchains/hdc"
TARGET="${HDC_TARGET:-127.0.0.1:5555}"
HAP_PATH="${PROJECT_ROOT}/entry/build/default/outputs/default/entry-default-unsigned.hap"
BUNDLE_NAME="${BUNDLE_NAME:-com.sdongmaker.one}"
ABILITY_NAME="${ABILITY_NAME:-EntryAbility}"

if [[ ! -f "${HAP_PATH}" ]]; then
  echo "HAP not found: ${HAP_PATH}" >&2
  echo "Run scripts/verify-build.sh first." >&2
  exit 1
fi

"${HDC}" -t "${TARGET}" install -r "${HAP_PATH}"
"${HDC}" -t "${TARGET}" shell aa force-stop "${BUNDLE_NAME}" >/dev/null 2>&1 || true
"${HDC}" -t "${TARGET}" shell aa start -a "${ABILITY_NAME}" -b "${BUNDLE_NAME}"
