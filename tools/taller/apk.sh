#!/bin/bash
# Compila y firma un APK, y comprueba que es el de esta versión.
#   TALLER=<carpeta> CLAVE=<firma.jks, con su contraseña en firma.pass> tools/taller/apk.sh arm64|x64 <carpeta con «juego»> <salida.apk>
# La carpeta «juego» lleva los parches; con la ROM dentro, el APK es solo para quien la tiene.
set -eu
: "${TALLER:?}" "${CLAVE:?}" "${ANDROID_HOME:?}"
cd "$(dirname "$0")/../../app"
case $1 in arm64) abi=arm64-v8a ;; x64) abi=x86_64 ;; *) exit 1 ;; esac
out=build/app/outputs/flutter-apk/app-release.apk; rm -f "$out"
flutter build apk --release --target-platform "android-$1" --android-project-arg "onlyAbi=$abi" --android-project-arg "ownGame=$2" > "$TALLER/apk-$1.log" 2>&1 ||
  { grep -A8 'went wrong' "$TALLER/apk-$1.log"; exit 1; }
B=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
"$B/apksigner" sign --ks "$CLAVE" --ks-pass "file:${CLAVE%.jks}.pass" --out "$3" "$out"
"$B/apksigner" verify --print-certs "$3" 2>/dev/null | grep -m1 SHA-256
name=$("$B/aapt2" dump badging "$3" 2>/dev/null | sed -n "1s/.*versionCode='\([0-9]*\)' versionName='\([^']*\)'.*/\2+\1/p")
want=$(sed -n 's/^version: *//p' pubspec.yaml)
[ "$name" = "$want" ] || { echo "el APK dice $name y pubspec.yaml $want" >&2; exit 1; }
echo "$3 $name"
