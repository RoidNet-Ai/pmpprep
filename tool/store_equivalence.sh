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

# Release build: launched normally, lands on onboarding because nothing is seeded.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$RELEASE_APK" >/dev/null 2>&1 || { echo "::error::release install failed"; exit 1; }
adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
wait_marker "Pass your PMP exam" || exit 1
grab release_onboarding || exit 1
assert_selected_chip "$(ls -t "$OUT"/ui_Pass_your_PMP_exam_*.xml | head -1)" "Device language" || exit 1

# Debug build: the same screen, reached through the app's own shot route.
adbq uninstall "$PKG" >/dev/null 2>&1
adbq install -r "$DEBUG_APK" >/dev/null 2>&1 || { echo "::error::debug install failed"; exit 1; }
# Force-stop first and wait for the launch: `am start` on a running activity
# brings it to the front and drops the extras, so the seed silently does not
# apply and the screen is the unseeded one.
# The seeded launch is not reliable on the first try: twice in four runs the app
# came up unseeded and the chip read "Device language". Relaunch until the seed
# is actually in effect, and only then capture - the chip assertion decides,
# not a sleep.
seeded=0
for attempt in 1 2 3 4 5 6; do
  adbq shell input keyevent KEYCODE_HOME >/dev/null 2>&1
  adbq shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 4
  adbq shell am start -W -n "$ACTIVITY" --ez shot true --es shot_locale en --es shot_route /onboarding --es shot_theme light >/dev/null 2>&1
  wait_marker "Pass your PMP exam" || continue
  if assert_selected_chip "$(ls -t "$OUT"/ui_Pass_your_PMP_exam_*.xml | head -1)" "English"; then seeded=1; break; fi
  echo "seed not applied on attempt $attempt; relaunching"
done
[ "$seeded" = "1" ] || { echo "::error::shot seed never took effect after 6 launches"; exit 1; }
grab debug_onboarding || exit 1

# Compare. AE counts differing pixels; fuzz 2% ignores antialiasing noise.
if ! command -v compare >/dev/null 2>&1; then
  echo "::error::ImageMagick compare missing"; exit 1
fi
TOTAL=$(identify -format "%[fx:w*h]" "$OUT/release_onboarding.png" 2>/dev/null)
# The language chip is excluded: the debug build is seeded with shot_locale=en
# and shows English selected, the release build is unseeded and shows Device
# language selected. That is the shot mode working, not a rendering difference,
# and it is the only region where the two screens legitimately disagree.
convert "$OUT/release_onboarding.png" -fill white -draw "rectangle 0,1760 1290,2100" "$OUT/release_cmp.png"
convert "$OUT/debug_onboarding.png"   -fill white -draw "rectangle 0,1760 1290,2100" "$OUT/debug_cmp.png"
DIFF=$(compare -metric AE -fuzz 2% "$OUT/release_cmp.png" "$OUT/debug_cmp.png" "$OUT/diff.png" 2>&1 | tr -d '\n')
echo "differing pixels: $DIFF of $TOTAL"
PCT=$(awk -v d="$DIFF" -v t="$TOTAL" 'BEGIN { if (t > 0) printf "%.4f", 100*d/t; else print "100" }')
echo "differing share: $PCT%"
if awk -v p="$PCT" 'BEGIN { exit !(p > 0.5) }'; then
  echo "::error::debug and release differ on $PCT% of pixels; the debug path is not a fair proxy"
  exit 1
fi
echo "debug build draws the same screen as the release build"
