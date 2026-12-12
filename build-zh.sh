#!/usr/bin/env bash
# Build the Simplified Chinese (zh-CN) ATS-Mini firmware from the latest
# upstream source plus the patches/ directory in this repo.
#
#   ./build-zh.sh                  # latest upstream main
#   REF=v2.51 ./build-zh.sh        # a specific tag/branch
#   PROFILE=esp32s3-qspi ./build-zh.sh
#   DEPS=1 ./build-zh.sh           # also install the arduino core + libs
#
# Requirements: git, arduino-cli (>= 1.x). The esp32 core and the libraries
# from ats-mini/sketch.yaml must be installed (DEPS=1 does it for you; it
# downloads ~1.5 GB of toolchains on the first run).
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
REF=${REF:-main}
WORK=${WORK:-$here/work}
SRC=$WORK/ats-mini
DIST=${DIST:-$here/dist}
PROFILE=${PROFILE:-esp32s3-ospi}
UPSTREAM=${UPSTREAM:-https://github.com/esp32-si4732/ats-mini.git}
DEPS=${DEPS:-0}

# FQBNs from ats-mini/sketch.yaml (keep in sync if upstream changes them).
case "$PROFILE" in
  esp32s3-ospi)
    FQBN="esp32:esp32:esp32s3:CDCOnBoot=cdc,FlashSize=8M,PSRAM=opi,CPUFreq=80,USBMode=hwcdc,FlashMode=qio,PartitionScheme=custom,DebugLevel=none" ;;
  esp32s3-qspi)
    FQBN="esp32:esp32:esp32s3:CDCOnBoot=cdc,FlashSize=8M,PSRAM=enabled,CPUFreq=80,USBMode=hwcdc,FlashMode=qio,PartitionScheme=custom,DebugLevel=none" ;;
  *)
    echo "unknown PROFILE $PROFILE" >&2; exit 1 ;;
esac

command -v arduino-cli >/dev/null || { echo "arduino-cli not found" >&2; exit 1; }

if [ "$DEPS" = 1 ]; then
  echo "==> installing esp32 core and libraries"
  arduino-cli core install esp32:esp32@3.3.13 \
    --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
  arduino-cli lib install "LovyanGFX@1.3.0" "PU2CLR SI4735@2.1.8" \
    "Async TCP@3.6.1" "ESP Async WebServer@3.12.1"
fi

# 1. Fetch upstream (shallow), so every build starts from a clean tree.
if [ -d "$SRC/.git" ]; then
  echo "==> updating upstream ($REF)"
  git -C "$SRC" fetch --depth 1 origin "$REF"
  git -C "$SRC" reset --hard FETCH_HEAD
  git -C "$SRC" clean -fdx
else
  echo "==> cloning upstream ($REF)"
  mkdir -p "$WORK"
  git clone --depth 1 --branch "$REF" "$UPSTREAM" "$SRC"
fi

version=$(git -C "$SRC" describe --tags --always 2>/dev/null || echo unknown)

# 2. Apply our localization patch(es).
shopt -s nullglob
patches=("$here"/patches/*.patch)
[ ${#patches[@]} -gt 0 ] || { echo "no patches found in $here/patches" >&2; exit 1; }
for p in "${patches[@]}"; do
  echo "==> applying $(basename "$p")"
  if ! git -C "$SRC" apply --whitespace=nowarn "$p"; then
    echo "patch did not apply cleanly; upstream UI text probably changed." >&2
    echo "Fix ats-mini/i18n/zh_CN.tsv or the patch, then retry." >&2
    exit 1
  fi
done
shopt -u nullglob

# 3. Keep the generated translation table in sync when python3 is available.
if command -v python3 >/dev/null && [ -f "$SRC/ats-mini/i18n/gen_table.py" ]; then
  python3 "$SRC/ats-mini/i18n/gen_table.py" --check
fi

# 4. Compile. --fqbn (instead of --profile) avoids arduino-cli re-resolving
#    the profile's platform index and installing toolchains we do not use.
echo "==> compiling $PROFILE"
rm -rf "$WORK/out"
mkdir -p "$WORK/out" "$DIST"
arduino-cli compile --jobs 8 --fqbn "$FQBN" \
  --build-path "$WORK/build" --output-dir "$WORK/out" "$SRC/ats-mini"

bin=$WORK/out/ats-mini.ino.bin
[ -f "$bin" ] || { echo "build produced no ats-mini.ino.bin" >&2; exit 1; }

suffix=""
[ "$PROFILE" != "esp32s3-ospi" ] && suffix="-$PROFILE"
out=$DIST/ats-mini-zh-cn-${version}${suffix}.bin
cp "$bin" "$out"
printf '==> %s (%s bytes)\n' "$out" "$(stat -c%s "$out" 2>/dev/null || stat -f%z "$out")"
