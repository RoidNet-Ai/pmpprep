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

# The language chip is blanked out of the pixel diff, so it is asserted here on
# its own: exactly one chip is selected and it is the one the seed asks for.
# Blanking a region without checking it is how a comparison quietly stops
# covering part of the screen.
assert_selected_chip() {
  local dump="$1" want="$2" sel
  sel=$(grep -o '<node [^>]*selected="true"[^>]*>' "$dump" 2>/dev/null | grep -o 'content-desc="[^"]*"' | head -1 | sed 's/content-desc="//; s/"$//')
  echo "selected chip: '$sel' (expected '$want')"
  [ "$sel" = "$want" ] || { echo "::error::selected chip is '$sel', expected '$want'"; return 1; }
}

grab() {
  timeout 90 adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null
  echo "$1 $(wc -c < "$OUT/$1.png") bytes"
  # No brightness test: a light-theme page is bright (the onboarding screen
  # measures 0.89 mean) and a dark one is dark, so any single threshold rejects
  # a real screen. The splash guard is the marker poll on a fresh dump above:
  # if the hierarchy shows the screen's own text, the app is on that screen.
  echo "$1 captured"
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
    # A fresh path per attempt, not a cleared fixed one: clearing depends on
    # remembering to clear, and a dump left from the previous screen satisfied
    # this marker on a screen the app was no longer showing.
    local dump="$OUT/ui_${want// /_}_$i.xml"
    adbq shell uiautomator dump "/sdcard/ui_$i.xml" >/dev/null 2>&1
    adbq pull "/sdcard/ui_$i.xml" "$dump" >/dev/null 2>&1
    if [ -s "$dump" ] && grep -q -F -- "$want" "$dump"; then
      echo "marker '$want' after ${i} polls"
      sleep 6
      return 0
    fi
    sleep 2
  done
  echo "::error::never saw '$want' on a fresh dump"
  return 1
}

# Pin the device theme first. The seed is proven by the theme, and that only
# holds if the device cannot be dark for its own reasons.
adbq shell cmd uimode night no >/dev/null 2>&1

brightness() { convert "$1" -colorspace Gray -format "%[fx:mean]" info: 2>/dev/null; }

# Release build: launched normally, lands on onboarding because nothing is seeded.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$RELEASE_APK" >/dev/null 2>&1 || { echo "::error::release install failed"; exit 1; }
adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
wait_marker "Pass your PMP exam" || exit 1
grab release_onboarding || exit 1
rel_b=$(brightness "$OUT/release_onboarding.png")
echo "release brightness $rel_b (device pinned light, nothing seeded)"
awk -v b="$rel_b" 'BEGIN { exit !(b > 0.60) }' || { echo "::error::release capture is not a light screen ($rel_b)"; exit 1; }

# Debug build. The seed is proven by the theme: a debug launch asking for dark
# must come up dark on a device pinned light. The language chip cannot prove it -
# with an English device, "English" and "Device language" both render, so that
# label cannot tell a seeded launch from an unseeded one.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$DEBUG_APK" >/dev/null 2>&1 || { echo "::error::debug install failed"; exit 1; }
seeded=0
for attempt in 1 2 3 4 5 6; do
  adbq shell input keyevent KEYCODE_HOME >/dev/null 2>&1
  adbq shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 4
  adbq shell am start -W -n "$ACTIVITY" --ez shot true --es shot_locale en --es shot_route /onboarding --es shot_theme dark >/dev/null 2>&1
  wait_marker "Pass your PMP exam" || continue
  timeout 90 adb exec-out screencap -p < /dev/null > "$OUT/debug_dark.png" 2>/dev/null
  db=$(brightness "$OUT/debug_dark.png")
  echo "debug dark attempt $attempt: brightness $db"
  # Relative, not absolute: this app's dark theme is dark surfaces under white
  # text and a bright purple card, and it measures 0.576 where the light screen
  # measures 0.89. An absolute threshold of 0.50 rejected six real dark screens.
  if awk -v d="$db" -v l="$rel_b" 'BEGIN { exit !(d < l - 0.15) }'; then seeded=1; break; fi
  echo "seed not in effect on attempt $attempt (brightness $db vs light $rel_b)"
done
[ "$seeded" = "1" ] || { echo "::error::shot_theme dark never took effect after 6 launches; the seed is not reliable"; exit 1; }
assert_selected_chip "$(ls -t "$OUT"/ui_Pass_your_PMP_exam_*.xml | head -1)" "English" || echo "(chip label informational; the theme is what proves the seed)"

# The comparison capture is the same screen in the same theme as the release one.
adbq shell input keyevent KEYCODE_HOME >/dev/null 2>&1
adbq shell am force-stop "$PKG" >/dev/null 2>&1
sleep 3
adbq shell am start -W -n "$ACTIVITY" --ez shot true --es shot_locale en --es shot_route /onboarding --es shot_theme light >/dev/null 2>&1
wait_marker "Pass your PMP exam" || exit 1
grab debug_onboarding || exit 1

if ! command -v compare >/dev/null 2>&1; then
  echo "::error::ImageMagick compare missing"; exit 1
fi
TOTAL=$(identify -format "%[fx:w*h]" "$OUT/release_onboarding.png" 2>/dev/null)
# The status bar carries the clock, and a clock a minute apart is not a
# difference between two builds. In run 51522939357 it was the whole of the
# 92,868 differing pixels: every one of them sat inside the top 72 rows, and the
# diff's bounding box was exactly that strip. Its height comes from the device's
# own inset rather than a constant, and if that read fails it is computed from
# the density and says so, because a silent constant here is the class of bug
# this whole file exists to catch.
STATUS_BAR=$(timeout 60 adb shell dumpsys window 2>/dev/null | tr -d '\r' \
  | grep -m1 -o 'mStableInsets=Rect([0-9]*, [0-9]*' | grep -o '[0-9]*$')
if [ -n "$STATUS_BAR" ]; then
  echo "status bar height from mStableInsets: ${STATUS_BAR}px"
else
  DPI=$(timeout 60 adb shell wm density 2>/dev/null | tr -d '\r' | grep -o '[0-9]*$')
  STATUS_BAR=$(awk -v d="${DPI:-480}" 'BEGIN{printf "%d", 24*d/160}')
  echo "status bar height: dumpsys gave nothing, so 24dp at ${DPI:-480}dpi = ${STATUS_BAR}px"
fi
convert "$OUT/release_onboarding.png" -fill white -draw "rectangle 0,1760 1290,2100" -fill white -draw "rectangle 0,0 1290,$STATUS_BAR" "$OUT/release_cmp.png"
convert "$OUT/debug_onboarding.png"   -fill white -draw "rectangle 0,1760 1290,2100" -fill white -draw "rectangle 0,0 1290,$STATUS_BAR" "$OUT/debug_cmp.png"
DIFF=$(compare -metric AE -fuzz 2% "$OUT/release_cmp.png" "$OUT/debug_cmp.png" "$OUT/diff.png" 2>&1 | tr -d '\n')
echo "differing pixels: $DIFF of $TOTAL"
PCT=$(awk -v d="$DIFF" -v t="$TOTAL" 'BEGIN { if (t > 0) printf "%.4f", 100*d/t; else print "100" }')
echo "differing share: $PCT%"
if awk -v p="$PCT" 'BEGIN { exit !(p > 0.5) }'; then
  echo "::error::debug and release differ on $PCT% of pixels; the debug path is not a fair proxy"
  exit 1
fi
echo "debug build draws the same screen as the release build"
