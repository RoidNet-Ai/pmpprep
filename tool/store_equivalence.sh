#!/usr/bin/env bash
# Is the debug build a fair proxy for the release build?
#
# The capture path needs a debug build, because the app's shot mode is
# debug-only. That is only honest if the debug build draws the same pixels as
# the release build. This proves it on the one screen both can reach: the
# onboarding screen, which the release build reaches by launching normally and
# the debug build reaches by route.
set -uo pipefail
adbq() { timeout 90 adb "$@" || echo "adb timeout: $*"; }
PKG="${PKG:-com.roidnet.pmpprep}"
ACTIVITY="${ACTIVITY:-com.roidnet.pmpprep/.MainActivity}"
OUT=store-equiv
mkdir -p "$OUT"
DEBUG_APK="${DEBUG_APK:-build/app/outputs/flutter-apk/app-debug.apk}"
RELEASE_APK="${RELEASE_APK:-build/app/outputs/flutter-apk/app-release.apk}"
SIZE="${SIZE:-1290x2796:480}"

PX="${SIZE%%:*}"; DPI="${SIZE##*:}"
adbq shell wm size "$PX" >/dev/null 2>&1
adbq shell wm density "$DPI" >/dev/null 2>&1
adbq shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

grab() {
  timeout 90 adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null
  echo "$1 $(wc -c < "$OUT/$1.png") bytes"
  # A splash screen is a small icon on white. Refuse to hand one over as a
  # capture: the screen being compared has to carry real content.
  # A splash is a small icon on a near-white page, so the test is mean
  # brightness: a dark theme has a low contrast and was rejected by a contrast
  # test that had nothing to do with being a splash.
  local mean
  mean=$(convert "$OUT/$1.png" -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null)
  echo "$1 mean brightness $mean"
  awk -v m="$mean" 'BEGIN { exit !(m < 0.85) }' || { echo "::error::$1 looks like a splash or a blank screen"; return 1; }
}

# A debug build is slower to start, and a splash screen is not the screen being
# compared: the first attempt captured the splash and reported a 33% difference
# that was only the app still starting. Wait for a label the screen itself
# carries, and fail loudly if it never appears.
wait_marker() {
  local want="$1" i
  for i in $(seq 1 40); do
    # Delete the previous dump on BOTH sides first. A failed `uiautomator dump`
    # leaves the old /sdcard/ui.xml, the pull then succeeds on that stale file,
    # and the marker is found on a screen the device is no longer showing. That
    # is how this check passed twice while the capture was still the splash.
    rm -f "$OUT/ui.xml"
    adbq shell rm -f /sdcard/ui.xml >/dev/null 2>&1
    adbq shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
    adbq pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
    if [ -s "$OUT/ui.xml" ] && grep -q -F -- "$want" "$OUT/ui.xml"; then
      echo "marker '$want' after ${i} polls"
      sleep 6
      return 0
    fi
    sleep 2
  done
  echo "::error::never saw '$want' on a fresh dump"
  return 1
}

# Release build: launched normally, lands on onboarding because nothing is seeded.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$RELEASE_APK" >/dev/null 2>&1 || { echo "::error::release install failed"; exit 1; }
adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
wait_marker "Pass your PMP exam" || exit 1
grab release_onboarding || exit 1

# Debug build: the same screen, reached through the app's own shot route.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$DEBUG_APK" >/dev/null 2>&1 || { echo "::error::debug install failed"; exit 1; }
adbq shell am start -n "$ACTIVITY" --ez shot true --es shot_locale en --es shot_route /onboarding --es shot_theme light >/dev/null 2>&1
wait_marker "Pass your PMP exam" || exit 1
grab debug_onboarding || exit 1

# Compare. AE counts differing pixels; fuzz 2% ignores antialiasing noise.
if ! command -v compare >/dev/null 2>&1; then
  echo "::error::ImageMagick compare missing"; exit 1
fi
TOTAL=$(identify -format "%[fx:w*h]" "$OUT/release_onboarding.png" 2>/dev/null)
DIFF=$(compare -metric AE -fuzz 2% "$OUT/release_onboarding.png" "$OUT/debug_onboarding.png" "$OUT/diff.png" 2>&1 | tr -d '\n')
echo "differing pixels: $DIFF of $TOTAL"
PCT=$(awk -v d="$DIFF" -v t="$TOTAL" 'BEGIN { if (t > 0) printf "%.4f", 100*d/t; else print "100" }')
echo "differing share: $PCT%"
if awk -v p="$PCT" 'BEGIN { exit !(p > 0.5) }'; then
  echo "::error::debug and release differ on $PCT% of pixels; the debug path is not a fair proxy"
  exit 1
fi
echo "debug build draws the same screen as the release build"
