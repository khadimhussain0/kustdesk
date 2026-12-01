# Kustdesk

A RustDesk 1.5.3 Android client for controlling a Windows PC from your phone, with a real trackpad, mouse buttons and a built-in keyboard. The PC keeps stock RustDesk (same ID and password); only the phone app changes. It installs next to RustDesk as `com.kustdesk.app`.

Download the APK from the [latest release](https://github.com/khadimhussain0/kustdesk/releases/latest) (64-bit ARM Android). How it works, with screenshots: [Control your PC from your phone with a real trackpad](https://khadim.tech/blog/control-pc-from-phone).

## What it adds

- Upright by default (since 1.0.2): the PC screen on top, the trackpad or keyboard underneath. The rotate button switches to landscape, with the PC screen beside the panel, and back. Kustdesk turns only its own screen, never the phone's auto-rotate setting.
- Trackpad: slide to move, tap to click, two fingers to scroll or right-click.
- LEFT / wheel / RIGHT buttons that press and release like a real mouse (hold LEFT and slide to drag), with click and wheel-tick sounds and vibration.
- Screen side only zooms and pans (never clicks), with a Fit screen button.
- In landscape, the divider sizes itself to each PC screen's shape so there are no black bars; drag it to set your own split, double-tap it to return to automatic.
- Built-in keyboard in place of the phone keyboard: Esc, Tab, Ctrl, Alt, Win, Copy, Paste, Undo, arrows and a typed-text line, sent as real key presses, so Ctrl+V and the Windows key work. Since 1.0.1 that includes Ctrl, Alt or Win with a symbol (Ctrl and + zooms in) and Shift with Enter, Tab or the arrows.
- Voice typing with the phone's own speech recognizer, no popup.
- ⋮ → Classic layout switches back to stock RustDesk behaviour.

## Where the code is

- `flutter/lib/mobile/widgets/trackpad_panel.dart`: the panel, trackpad, buttons and screen gestures.
- `flutter/lib/mobile/widgets/kust_keyboard.dart` and `kust_key_map.dart`: the built-in keyboard, voice typing and the key codes it sends.
- `flutter/lib/mobile/pages/remote_page.dart`: hooks that show the panel beside the PC screen (landscape) or under it (upright), and the Classic layout switch.
- `flutter/lib/models/model.dart`: `mobileSidePanelWidth` and `mobileBottomPanelHeight`, so the PC image fits next to or above the panel.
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
- `make_icons.py`: regenerates Kustdesk's own icon at every Android size (launcher, adaptive, themed, notification): `python kustdesk/make_icons.py flutter/android/app/src/main/res --preview <dir>`; `--preview` also writes 512 and 1024 px copies for listings.
- `layout-preview.html`: the interactive mock-up the layout was designed from.
