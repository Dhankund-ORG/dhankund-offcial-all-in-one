#!/usr/bin/env bash
# Pre-install the Android NDK that Flutter's Gradle build needs, with retries.
#
# GitHub-hosted runners download the NDK on demand during the first Gradle
# build. That download occasionally lands corrupted ("Error reading Zip content
# from a SeekableByteChannel"), which fails the whole build with no code change
# behind it. Installing it up front, with retries and a cleaned temp directory,
# keeps the Android builds deterministic.
#
# Usage: install-android-ndk.sh [version]
# Without an argument the version is read from the installed Flutter SDK
# (`flutter.ndkVersion`), falling back to the Flutter 3.50 default.
set -euo pipefail

version="${1:-${ANDROID_NDK_VERSION:-}}"
sdk_root="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"

if [ -z "$sdk_root" ]; then
  echo "ANDROID_SDK_ROOT/ANDROID_HOME is not set" >&2
  exit 1
fi

if [ -z "$version" ] && [ -n "${FLUTTER_ROOT:-}" ]; then
  # `android.ndkVersion = flutter.ndkVersion` resolves to the constant that
  # Flutter keeps in sync in two places (see the comment in gradle_utils.dart):
  #   - gradle/src/main/kotlin/FlutterExtension.kt
  #   - lib/src/android/gradle_utils.dart
  # Read those first. The SDK also ships other NDK constants (tests, newer
  # fixtures), so falling back to "highest declared anywhere" can overshoot.
  extension="$FLUTTER_ROOT/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt"
  gradle_utils="$FLUTTER_ROOT/packages/flutter_tools/lib/src/android/gradle_utils.dart"

  if [ -f "$extension" ]; then
    version="$(grep -oE 'ndkVersion[^0-9]*[0-9]+\.[0-9]+\.[0-9]+' "$extension" \
      | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true)"
  fi
  if [ -z "$version" ] && [ -f "$gradle_utils" ]; then
    version="$(grep -oE "ndkVersion[^0-9]*[0-9]+\.[0-9]+\.[0-9]+" "$gradle_utils" \
      | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n1 || true)"
  fi
  if [ -z "$version" ]; then
    # Last resort for a future Flutter layout: take the highest declared value.
    version="$(grep -rhoE 'ndkVersion[^0-9]*[0-9]+\.[0-9]+\.[0-9]+' \
      "$FLUTTER_ROOT/packages/flutter_tools/gradle" 2>/dev/null \
      | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | sort -V | tail -n1 || true)"
  fi
fi
version="${version:-28.2.13676358}"

sdkmanager="$sdk_root/cmdline-tools/latest/bin/sdkmanager"
if [ ! -x "$sdkmanager" ]; then
  sdkmanager="$(command -v sdkmanager || true)"
fi
if [ -z "$sdkmanager" ]; then
  echo "sdkmanager not found under $sdk_root" >&2
  exit 1
fi

installed() {
  [ -f "$sdk_root/ndk/$version/source.properties" ]
}

attempt=1
while [ "$attempt" -le 5 ]; do
  if installed; then
    echo "Android NDK $version is already installed"
    exit 0
  fi

  echo "Installing Android NDK $version (attempt $attempt/5)"
  # A failed attempt leaves a partial archive behind; clear it so the retry
  # downloads a fresh copy instead of reusing the corrupt one.
  rm -rf "$sdk_root/ndk/$version" "$sdk_root/.temp" "$sdk_root/.downloadIntermediates"

  # `yes` exits with SIGPIPE once sdkmanager closes stdin, so ignore pipefail
  # for this one pipeline. `|| status=$?` keeps `set -e` from aborting the
  # retry loop on a failed attempt.
  set +o pipefail
  status=0
  yes | "$sdkmanager" --sdk_root="$sdk_root" --install "ndk;$version" || status=$?
  set -o pipefail

  if [ "$status" -eq 0 ] && installed; then
    echo "Android NDK $version installed"
    exit 0
  fi

  attempt=$((attempt + 1))
  if [ "$attempt" -le 5 ]; then
    sleep $((attempt * 10))
  fi
done

echo "Failed to install Android NDK $version after 5 attempts" >&2
exit 1
