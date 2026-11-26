# Kustdesk

A RustDesk 1.5.3 Android client with a landscape trackpad layout. The PC keeps stock RustDesk (same ID and password); only the phone app changes. It installs next to RustDesk as `com.kustdesk.app`.

## What it adds

- Landscape layout: PC screen beside a trackpad panel (swappable left/right). The divider sizes itself to each PC screen's shape so there are no black bars; drag it to set your own split, double-tap it to return to automatic.
- Trackpad: slide to move, tap to click, two fingers to scroll or right-click.
- LEFT / wheel / RIGHT buttons that press and release like a real mouse, with click and wheel-tick sounds.
- Keyboard mode: phone keyboard plus Ctrl, Alt, Shift, Win, Esc, Tab, Del, Enter, arrows, F1–F12 and Ctrl+C/V/Z/A, sent as real key presses.
- Screen side only zooms and pans (never clicks), with a Fit screen button.
- ⋮ → Classic layout switches back to stock RustDesk behaviour.

## Where the code is

- `flutter/lib/mobile/widgets/trackpad_panel.dart`: the panel, trackpad, buttons, shortcut keys and screen gestures.
- `flutter/lib/mobile/pages/remote_page.dart`: hooks that show the panel in landscape.
- `flutter/lib/models/model.dart`: `mobileSidePanelWidth`, so the PC image fits the 70% area.
- `flutter/android/app/src/main/kotlin/.../KustSounds.kt` and `res/raw/*.wav`: click sounds.
- `flutter/android/app/build.gradle`, `AndroidManifest.xml`, `strings.xml`: app ID and name.

## Building (WSL Ubuntu 24.04)

The toolchain mirrors RustDesk's `build-rustdesk-android` CI job (Flutter 3.24.5, Rust 1.75, NDK r28c, vcpkg). The build tree lives in `~/rustdesk-build` inside WSL; `rustdesk-env.sh` belongs at `~/rustdesk-env.sh`.

```
wsl -d Ubuntu-24.04 -e bash -lc '~/rustdesk-build/build_trackpad_apk.sh'
adb install -r dist/RustDesk-Trackpad-arm64.apk
```

Add `--rust` only when Rust code changes. A Dart-only rebuild takes about 80 seconds.

## Other files here

- `make_sounds.py`: regenerates the click and wheel sounds: `python make_sounds.py flutter/android/app/src/main/res/raw`.
- `layout-preview.html`: the interactive mock-up the layout was designed from.
