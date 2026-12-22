#!/bin/sh
# Fails when an APK lacks the shader library (and the C++ runtime it needs) for an ABI it
# ships, so a release never goes out with shaders silently missing.
#
#   tool/check_apk_libs.sh El-Tesoro-de-los-Rudras-X.Y.Z.apk arm64-v8a [abi ...]
set -eu

apk=${1:?apk}
shift
listing=$(unzip -l "$apk")
for abi in "$@"; do
  for lib in librashader.so libc++_shared.so; do
    echo "$listing" | grep -q "lib/$abi/$lib" || { echo "$apk: lib/$abi/$lib is missing" >&2; exit 1; }
  done
done
echo "$apk: shader libraries present for $*"
