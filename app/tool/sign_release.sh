#!/bin/sh
# Signs a release APK with the DSnes release key, rotated from the original
# signing key, so installs of earlier versions update in place.
#
#   flutter build apk --release
#   tool/sign_release.sh build/app/outputs/flutter-apk/app-release.apk DSnes-vX.Y.Z.apk
#
# Keys live outside the repo, in $DSNES_KEYS (default ~/.android-keys):
#   dsnes-old-debug.keystore + .pass   original key (v1/v2 signatures, Android 8)
#   dsnes-release.jks + .pass          release key (alias dsnes)
#   dsnes-lineage.bin                  rotation proof, old key -> release key
# Back up that folder: without it no update can be published.
set -eu

in=${1:?input apk}
out=${2:?output apk}
keys=${DSNES_KEYS:-$HOME/.android-keys}
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
apksigner=$(ls -d "$sdk"/build-tools/*/apksigner | sort -V | tail -1)

"$apksigner" sign \
  --ks "$keys/dsnes-old-debug.keystore" --ks-pass "file:$keys/dsnes-old-debug.pass" \
  --next-signer \
  --ks "$keys/dsnes-release.jks" --ks-pass "file:$keys/dsnes-release.pass" \
  --lineage "$keys/dsnes-lineage.bin" \
  --rotation-min-sdk-version 28 \
  --out "$out" "$in"

"$apksigner" verify --print-certs "$out" | grep -E "^Signer|SHA-256" | head -4
