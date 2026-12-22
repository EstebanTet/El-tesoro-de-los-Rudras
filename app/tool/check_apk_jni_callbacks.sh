#!/bin/sh
# Fails when R8 has stripped or renamed what only native code reaches through JNI, which no
# debug build shows: the achievements module would then fail on a release.
#
#   tool/check_apk_jni_callbacks.sh El-Tesoro-de-los-Rudras-X.Y.Z.apk
set -eu

apk=${1:?apk}
dexdump=$(command -v dexdump || true)
if [ -z "$dexdump" ]; then
  sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
  dexdump=$(ls "$sdk"/build-tools/*/dexdump 2>/dev/null | sort -V | tail -1 || true)
fi
[ -n "$dexdump" ] || { echo "dexdump not found (install the Android build-tools)" >&2; exit 1; }

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
unzip -qo "$apk" 'classes*.dex' -d "$dir"
class=$("$dexdump" "$dir"/classes*.dex | awk "
  /^Class #/ { inside = 0 }
  /Class descriptor  : 'Lcom\/sebappz\/dsnes\/RaNative;'/ { inside = 1 }
  inside && /name +:/ { print }")

[ -n "$class" ] || { echo "$apk: com.sebappz.dsnes.RaNative is missing or renamed" >&2; exit 1; }
for method in httpRequest onLoginResult onEvent; do
  echo "$class" | grep -q "'$method'" || { echo "$apk: RaNative.$method is missing from the dex" >&2; exit 1; }
done
echo "$apk: JNI callbacks present"
