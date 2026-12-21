#!/bin/sh
# Builds the GitHub APK: the three ABIs Flutter ships, each with the shader library,
# signed with the release key.
#
#   tool/build_github_apk.sh DSnes-vX.Y.Z.apk
set -eu

out=${1:?output apk}
here=$(dirname "$0")
"$here/build_librashader.sh" arm64-v8a armeabi-v7a x86_64
flutter build apk --release
"$here/sign_release.sh" build/app/outputs/flutter-apk/app-release.apk "$out"
"$here/check_apk_libs.sh" "$out" arm64-v8a armeabi-v7a x86_64
