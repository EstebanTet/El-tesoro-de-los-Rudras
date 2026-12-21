#!/usr/bin/env bash
# Builds librashader (the C API, OpenGL runtime only) for Android and copies it
# into android/app/src/main/jniLibs/<abi>/ as librashader.so, together with the
# libc++_shared.so it needs. The shader module (android/app/src/main/cpp/shaders)
# loads it at run time; without these files the app still builds and runs, with
# shaders unavailable.
#
# Needs: Rust (rustup), cargo-ndk (`cargo install cargo-ndk`), the Android NDK
# (ANDROID_NDK_HOME, or the newest one in ~/Library/Android/sdk/ndk), and the
# Android targets (`rustup target add aarch64-linux-android armv7-linux-androideabi
# x86_64-linux-android`).
#
# An ABI already built for this version is skipped (FORCE=1 builds it again).
# usage: tool/build_librashader.sh [abi ...]   (default: arm64-v8a armeabi-v7a x86_64)
set -euo pipefail

VERSION="librashader-v0.12.1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/android/app/src/main/jniLibs"
WORK="${LIBRASHADER_WORK:-$ROOT/build/librashader}"
ABIS=("$@")
[ ${#ABIS[@]} -eq 0 ] && ABIS=(arm64-v8a armeabi-v7a x86_64)

if [ -z "${ANDROID_NDK_HOME:-}" ]; then
  ANDROID_NDK_HOME="$( (ls -d "$HOME"/Library/Android/sdk/ndk/* "$HOME"/Android/Sdk/ndk/* 2>/dev/null || true) | sort -V | tail -1)"
  export ANDROID_NDK_HOME
fi
echo "NDK: $ANDROID_NDK_HOME"

if [ ! -d "$WORK/.git" ]; then
  mkdir -p "$WORK"
  git clone --depth 1 --branch "$VERSION" https://github.com/SnowflakePowered/librashader.git "$WORK"
fi

for abi in "${ABIS[@]}"; do
  if [ -z "${FORCE:-}" ] && [ "$(cat "$OUT/$abi/.version" 2>/dev/null)" = "$VERSION" ]; then
    echo "$abi: already built ($VERSION)"
    continue
  fi
  case "$abi" in
    arm64-v8a) triple=aarch64-linux-android; libdir=aarch64-linux-android ;;
    armeabi-v7a) triple=armv7-linux-androideabi; libdir=arm-linux-androideabi ;;
    x86_64) triple=x86_64-linux-android; libdir=x86_64-linux-android ;;
    *) echo "unknown abi $abi" >&2; exit 1 ;;
  esac
  (cd "$WORK" && cargo ndk -t "$abi" --platform 26 build --release -p librashader-capi \
    --no-default-features --features runtime-opengl)
  mkdir -p "$OUT/$abi"
  cp "$WORK/target/$triple/release/liblibrashader_capi.so" "$OUT/$abi/librashader.so"
  cp "$(ls "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/sysroot/usr/lib/$libdir/libc++_shared.so)" "$OUT/$abi/"
  echo "$VERSION" > "$OUT/$abi/.version"
  echo "$abi: $(du -h "$OUT/$abi/librashader.so" | cut -f1)"
done
