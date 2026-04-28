#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVECO_HOME="${DEVECO_HOME:-/Applications/DevEco-Studio.app/Contents}"
HDC="${DEVECO_HOME}/sdk/default/openharmony/toolchains/hdc"
TARGET="${HDC_TARGET:-127.0.0.1:5555}"
BUNDLE_NAME="${BUNDLE_NAME:-com.sdongmaker.one}"
ABILITY_NAME="${ABILITY_NAME:-EntryAbility}"
COUNT="${COUNT:-10}"
OUTPUT_DIR="${PROJECT_ROOT}/.hvigor/outputs"

if [[ ! -x "${HDC}" ]]; then
  echo "hdc not found or not executable: ${HDC}" >&2
  exit 1
fi

if ! [[ "${COUNT}" =~ ^[1-9][0-9]*$ ]]; then
  echo "COUNT must be a positive integer: ${COUNT}" >&2
  exit 1
fi

mkdir -p "${OUTPUT_DIR}"

for ((i = 1; i <= COUNT; i++)); do
  index="$(printf "%02d" "${i}")"
  remote="/data/local/tmp/cold-start-${index}.png"
  local="${OUTPUT_DIR}/cold-start-${index}.png"

  echo "cold start ${index}/${COUNT}: force-stop ${BUNDLE_NAME}"
  "${HDC}" -t "${TARGET}" shell aa force-stop "${BUNDLE_NAME}" >/dev/null 2>&1 || true

  echo "cold start ${index}/${COUNT}: start ${BUNDLE_NAME}/${ABILITY_NAME}"
  "${HDC}" -t "${TARGET}" shell aa start -a "${ABILITY_NAME}" -b "${BUNDLE_NAME}"

  sleep 1

  echo "cold start ${index}/${COUNT}: capture ${local}"
  "${HDC}" -t "${TARGET}" shell uitest screenCap -p "${remote}"
  "${HDC}" -t "${TARGET}" file recv "${remote}" "${local}"
done

echo "saved ${COUNT} cold-start screenshots to ${OUTPUT_DIR}"
