#!/usr/bin/env bash
# Builds tools/Bond.java into bond.dex (needs JDK 8+ and an Android SDK with a platform and build-tools).
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"   # Linux default: ~/Android/Sdk
[ -d "$SDK" ] || SDK="$HOME/Android/Sdk"
[ -d "$SDK" ] || { echo "Android SDK not found. Set ANDROID_HOME."; exit 1; }
ANDROID_JAR=$(ls -d "$SDK"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -1)
D8=$(ls -d "$SDK"/build-tools/*/d8 2>/dev/null | sort -V | tail -1)
[ -n "$ANDROID_JAR" ] && [ -n "$D8" ] || { echo "Install an Android platform and build-tools via sdkmanager."; exit 1; }
rm -rf build && mkdir build
javac --release 8 -cp "$ANDROID_JAR" -d build Bond.java 2>&1 | grep -v -i "^Note\|warning" || true
"$D8" --min-api 30 --lib "$ANDROID_JAR" --output build build/Bond.class
cp build/classes.dex bond.dex && rm -rf build
echo "Built tools/bond.dex"
