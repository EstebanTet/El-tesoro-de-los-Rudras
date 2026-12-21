#!/bin/sh
# Builds the app-store APK (IzzyOnDroid): arm64 only, without the in-app
# updater or the permission to install APKs. Same version and signature as
# the GitHub APK, so either one updates the other.
#
#   tool/build_store_apk.sh DSnes-vX.Y.Z_arm64-v8a.apk
#
# Attach it to the GitHub release next to DSnes-vX.Y.Z.apk. Keep the "_" in
# the name: GitHub lists assets by name, and versions up to 0.8.0 update to
# the first .apk listed, which must stay the universal one.
set -eu

out=${1:?output apk}
"$(dirname "$0")/build_librashader.sh" arm64-v8a
flutter build apk --release --target-platform android-arm64 \
  --dart-define=DSNES_NO_UPDATER=true --android-project-arg noUpdater=true
"$(dirname "$0")/sign_release.sh" build/app/outputs/flutter-apk/app-release.apk "$out"
"$(dirname "$0")/check_apk_libs.sh" "$out" arm64-v8a
