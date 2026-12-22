#!/usr/bin/env bash
# Read-only discovery: what does this app actually show on a device?
# Launches the release APK, walks nothing, and dumps the UI hierarchy plus a
# screenshot at each size. No store frame is produced here, so nothing it finds
# can end up in a set without being looked at first.
#
# The first version of this reported success with a launcher ANR on screen: it
# slept a fixed 12 seconds and never checked that the app was the focused
# window, so "the screenshot exists" was the only thing that had been proven.
# Now the launch is polled until the app owns the window, an ANR dialog is
# dismissed if one appears, and a screen that never comes up fails the step.
set -uo pipefail
adbq() { timeout 90 adb "$@" || echo "adb timeout: $*"; }
PKG="${PKG:-com.roidnet.pmpprep}"
OUT=store-discover
mkdir -p "$OUT"
APK="${APK:-build/app/outputs/flutter-apk/app-release.apk}"
LANGS="${1:-en}"
SIZES="${SIZES:-1290x2796:480}"

dump_ui() {
  adbq shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adbq pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
}

focus() { timeout 60 adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true; }

dismiss_dialog() {
  local f
  f=$(focus)
  case "$f" in
    *"isn't responding"*|*"Not Responding"*|*"System UI"*)
      echo "dismissing system dialog: $f"
      adbq shell input keyevent KEYCODE_BACK >/dev/null 2>&1
      sleep 2
      ;;
  esac
}

wait_for_app() {
  local i f
  for i in $(seq 1 20); do
    f=$(focus)
    case "$f" in
      *"$PKG"*) echo "app focused after ${i}s"; return 0 ;;
    esac
    dismiss_dialog
    if [ "$i" = "6" ] || [ "$i" = "14" ]; then
      echo "relaunching (focus: $f)"
      adbq shell am force-stop "$PKG" >/dev/null 2>&1
      adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    fi
    sleep 2
  done
  echo "::error::app never took focus (last: $(focus))"
  return 1
}

labels() {
  dump_ui
  { grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
      | grep -o 'content-desc="[^"]*"' \
      | grep -v 'content-desc=""' \
      | sed 's/content-desc="//; s/"$//'
    grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
      | grep -o 'text="[^"]*"' \
      | grep -v 'text=""' \
      | sed 's/text="//; s/"$//'
  } | sort -u
}

shot() {
  local rc=0
  wait_for_app || rc=1
  dump_ui
  timeout 90 adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null
  labels > "$OUT/$1.txt"
  echo "--- $1 rc=$rc ($(wc -c < "$OUT/$1.png") bytes, $(wc -l < "$OUT/$1.txt") labels)"
  head -30 "$OUT/$1.txt"
}

adbq shell settings put global airplane_mode_on 1 >/dev/null 2>&1
adbq install -r "$APK" || { echo "::error::install failed"; exit 1; }
adbq shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1
adbq shell wm dismiss-keyguard >/dev/null 2>&1

for L in ${LANGS//,/ }; do
  for S in $SIZES; do
    PX="${S%%:*}"; DPI="${S##*:}"
    adbq shell wm size "$PX" >/dev/null 2>&1
    adbq shell wm density "$DPI" >/dev/null 2>&1
    sleep 5
    adbq shell am force-stop "$PKG" >/dev/null 2>&1
    sleep 2
    adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    shot "${L}_${PX}_01_launch"
    adbq shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 3
    adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    shot "${L}_${PX}_02_second"
  done
done
echo "done"
