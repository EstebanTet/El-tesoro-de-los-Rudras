#!/usr/bin/env bash
# The app for SteamOS and other Linux PCs (x86-64), in one file: an AppImage.
#
#   tool/build_steamos.sh OUT.AppImage
#
# Needs Flutter, clang, cmake, ninja, libgtk-3-dev, libegl-dev, libgles-dev, patchelf and
# squashfs-tools, and by environment:
#   SDL2_DIR   folder of SDL2Config.cmake; built static, SDL goes inside librudras.so
#   LIBRASHADER  librashader.so for this computer (cargo build -p librashader-capi, as in build_librashader.sh)
#   RUNTIME    runtime-x86_64 of github.com/AppImage/type2-runtime
#   PATCHES    folder with the translations (.ips), which are not in the repository
#   GAME       optional: folder with one's own ROM. Such a build is not to be shared
set -euo pipefail
out=$(realpath -m "$1")
cd "$(dirname "$0")/.."
: "${SDL2_DIR:?}" "${LIBRASHADER:?}" "${RUNTIME:?}" "${PATCHES:?}"

flutter build linux --release -t lib/main_linux.dart
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
app=$dir/app
cp -r build/linux/x64/release/bundle "$app"
rm -rf "$app/data/patches" "$app/data/game"
mkdir -p "$app/data/patches" "$app/gtk"
cp "$PATCHES"/*.ips "$app/data/patches/"
cp "$LIBRASHADER" "$app/lib/librashader.so"
[ -z "${GAME:-}" ] || cp -r "$GAME" "$app/data/game"
rm -f "$app/lib/libdartjni.so"  # Android's, by a plugin; it asks for Java
patchelf --set-rpath '$ORIGIN' "$app/lib/liburl_launcher_linux_plugin.so"
strip --strip-unneeded "$app/lib/librudras.so" "$app/lib/librashader.so"

# GTK and what it brings, only for a system without it: the system's own goes better with its themes and screen.
# What belongs to the system or its graphics card never goes.
LD_LIBRARY_PATH="$app/lib" ldd "$app/rudras" "$app"/lib/*.so | awk '$2 == "=>" && $3 ~ /^\// {print $3}' | sort -u |
  grep -vE "^$app|/(ld-linux|libc|libm|libdl|libpthread|librt|libresolv|libstdc\+\+|libgcc_s|libGL|libEGL|libGLESv2|libGLX|libGLdispatch|libX11|libxcb|libdrm|libgbm|libwayland-client|libz|libexpat|libfontconfig|libfreetype)[.-]" |
  xargs -I{} cp -L {} "$app/gtk/"

cp assets/branding/icon.png "$app/rudras.png"
ln -s rudras.png "$app/.DirIcon"
cat > "$app/rudras.desktop" <<'D'
[Desktop Entry]
Type=Application
Name=El Tesoro de los Rudras
Exec=rudras
Icon=rudras
Categories=Game;
Terminal=false
D
cat > "$app/AppRun" <<'D'
#!/bin/sh
here=$(dirname "$(readlink -f "$0")")
if ldd "$here/rudras" "$here"/lib/*.so 2>/dev/null | grep -q 'not found'; then
  export LD_LIBRARY_PATH="$here/gtk${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
exec "$here/rudras" "$@"
D
chmod +x "$app/AppRun"
mksquashfs "$app" "$dir/fs" -root-owned -noappend -comp zstd -Xcompression-level 19 -b 1M -quiet -no-progress
cat "$RUNTIME" "$dir/fs" > "$out"
chmod +x "$out"
ls -lh "$out"
