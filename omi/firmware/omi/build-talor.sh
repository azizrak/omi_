#!/bin/bash
# Run from a configured NCS 2.9.0 shell. Give the build an absolute, space-free scratch path.
set -euo pipefail
app=$(cd "$(dirname "$0")" && pwd)
sdk=${TALOR_NCS_DIR:?Set TALOR_NCS_DIR to the NCS 2.9.0 west workspace}
build=${1:?Specify the build directory}
out=${2:?Specify the OTA output directory}
case "$build" in /*) ;; *) echo "Use an absolute build directory" >&2; exit 1;; esac
mkdir -p "$build" "$out"
out=$(cd "$out" && pwd)
[[ "$(git -C "$sdk/nrf" rev-parse HEAD)" == 7787b264984022cda64d9629278942053e6462a5 ]] || { echo "Unexpected NCS revision" >&2; exit 1; }
# Some Zephyr/Ninja rules tokenize source paths on spaces. Always stage this small tree.
mkdir -p "$build/source"
rsync -a --exclude '/v2.9.0' --exclude '/build' "$app/../" "$build/source/"
fw="$build/source"
cd "$sdk"
west build -b omi/nrf5340/cpuapp "$fw/omi" --sysbuild -d "$build/sysbuild" -- \
  -DBOARD_ROOT="$fw" -Domi_CONF_FILE="$fw/omi/omi.conf" -Domi_EXTRA_CONF_FILE="$fw/omi/talor.conf"
python3 "$fw/tests/check_ota_slot_geometry.py" --generated "$build/sysbuild/partitions.yml"
python3 "$fw/scripts/dev_ota.py" --tag talor.1 --out "$build/package" --package-only "$build/sysbuild/dfu_application.zip"
cp "$build/package/Omi_CV1_OTA_v3.0.26+talor.1.zip" "$out/Talor-CV1-3.0.26+talor.1-OTA.zip"
