# RustDesk Android build environment
export PATH="$(echo "$PATH" | tr ':' '\n' | grep -v '^/mnt/' | paste -sd:)"
export ANDROID_HOME="$HOME/android/sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export ANDROID_NDK_HOME="$HOME/android/ndk/android-ndk-r28c"
export ANDROID_NDK_ROOT="$ANDROID_NDK_HOME"
export VCPKG_ROOT="$HOME/vcpkg"
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export FLUTTER_HOME="$HOME/flutter"
export PATH="$JAVA_HOME/bin:$FLUTTER_HOME/bin:$HOME/.cargo/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
export CARGO_BUILD_JOBS=12
