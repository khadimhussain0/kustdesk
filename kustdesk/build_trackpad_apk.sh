#!/usr/bin/env bash
# Rebuild the RustDesk Trackpad Android APK (arm64) from the Windows source tree.
# Usage: ~/rustdesk-build/build_trackpad_apk.sh [--rust] [--no-sync]
#   --rust     also rebuild librustdesk.so (only needed if Rust code under src/ or libs/ changed)
#   --no-sync  build the WSL tree as-is (skip copying from the Windows checkout)
set -eo pipefail

SYNC=1
RUST=0
for a in "$@"; do
  case "$a" in
    --rust) RUST=1 ;;
    --no-sync) SYNC=0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

source ~/rustdesk-env.sh
SRC=/mnt/c/Users/Khadim/Desktop/rustdesk-trackpad
B="$HOME/rustdesk-build"
LOG="$HOME/rustdesk-logs/apk_build.log"
JNI="$B/flutter/android/app/src/main/jniLibs/arm64-v8a"
START=$(date +%s)

fail() {
  echo "BUILD FAILED: $1" >&2
  if [ -f "$LOG" ]; then
    grep -nE "error|Error:|FAILURE|What went wrong|Exception" "$LOG" | tail -40 >&2 || true
  fi
  exit 1
}

cd "$B"

if [ "$SYNC" = 1 ]; then
  [ -d "$SRC/flutter/lib" ] || fail "source tree not found at $SRC"
  rsync -rt --delete --exclude 'generated_bridge*.dart' "$SRC/flutter/lib/" "$B/flutter/lib/" || fail "rsync flutter/lib"
  rsync -t "$SRC/flutter/android/app/build.gradle" "$B/flutter/android/app/build.gradle" || fail "rsync build.gradle"
  rsync -t "$SRC/flutter/android/app/src/main/AndroidManifest.xml" "$B/flutter/android/app/src/main/AndroidManifest.xml" || fail "rsync AndroidManifest.xml"
  if [ -f "$SRC/flutter/android/app/src/main/res/values/strings.xml" ]; then
    rsync -t "$SRC/flutter/android/app/src/main/res/values/strings.xml" "$B/flutter/android/app/src/main/res/values/strings.xml" || fail "rsync strings.xml"
  fi
  rsync -rt --delete "$SRC/flutter/android/app/src/main/kotlin/" "$B/flutter/android/app/src/main/kotlin/" || fail "rsync kotlin/"
  if [ -d "$SRC/flutter/android/app/src/main/res/raw" ]; then
    mkdir -p "$B/flutter/android/app/src/main/res/raw"
    rsync -rt --delete "$SRC/flutter/android/app/src/main/res/raw/" "$B/flutter/android/app/src/main/res/raw/" || fail "rsync res/raw/"
  fi
  # App icons (kustdesk/make_icons.py writes them) and the adaptive icon's background colour
  for d in "$SRC"/flutter/android/app/src/main/res/mipmap-*/; do
    rsync -rt "$d" "$B/flutter/android/app/src/main/res/$(basename "$d")/" || fail "rsync $(basename "$d")"
  done
  rsync -t "$SRC/flutter/android/app/src/main/res/values/ic_launcher_background.xml" \
        "$B/flutter/android/app/src/main/res/values/" || fail "rsync ic_launcher_background.xml"
  # Strip CRs that a Windows checkout may add (text sources only; never binaries such as .wav)
  find flutter/lib flutter/android/app/src/main/kotlin flutter/android/app/build.gradle \
       flutter/android/app/src/main/AndroidManifest.xml flutter/android/app/src/main/res/values \
       flutter/android/app/src/main/res/mipmap-anydpi-v26 \
       -type f \( -name '*.dart' -o -name '*.kt' -o -name '*.gradle' -o -name '*.xml' \) -print0 2>/dev/null \
    | xargs -0 -r grep -lI $'\r' 2>/dev/null \
    | xargs -r sed -i 's/\r$//' || true
fi

# CI seds (flutter-build.yml, build-rustdesk-android)
sed -i "s/org.gradle.jvmargs=-Xmx1024M/org.gradle.jvmargs=-Xmx2g/g" flutter/android/gradle.properties
sed -i "s/signingConfigs.release/signingConfigs.debug/g" flutter/android/app/build.gradle

if [ "$RUST" = 1 ]; then
  ./flutter/ndk_arm64.sh > "$HOME/rustdesk-logs/rust_build.log" 2>&1 || { LOG="$HOME/rustdesk-logs/rust_build.log"; fail "rust lib build"; }
  mkdir -p "$JNI"
  cp target/aarch64-linux-android/release/liblibrustdesk.so "$JNI/librustdesk.so"
fi

mkdir -p "$JNI"
[ -f "$JNI/libc++_shared.so" ] || cp "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$JNI/"
if [ ! -f "$JNI/librustdesk.so" ]; then
  [ -f target/aarch64-linux-android/release/liblibrustdesk.so ] || fail "librustdesk.so missing; rerun with --rust"
  cp target/aarch64-linux-android/release/liblibrustdesk.so "$JNI/librustdesk.so"
fi

cd "$B/flutter"
flutter build apk --release --target-platform android-arm64 --split-per-abi 2>&1 | tee "$LOG" || fail "flutter build apk"

APK="$B/flutter/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
[ -f "$APK" ] || fail "APK not found at $APK"
mkdir -p "$SRC/dist"
cp "$APK" "$SRC/dist/RustDesk-Trackpad-arm64.apk" || fail "copy APK to $SRC/dist"
echo "APK: C:\\Users\\Khadim\\Desktop\\rustdesk-trackpad\\dist\\RustDesk-Trackpad-arm64.apk ($(du -h "$APK" | cut -f1))"
echo "Elapsed: $(( $(date +%s) - START ))s"
