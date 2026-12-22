#!/usr/bin/env bash
# Read-only discovery: what does this app actually show on a device?
# Launches the release APK, walks nothing, and dumps the UI hierarchy plus a
# screenshot at each size. No store frame is produced here, so nothing it finds
# can end up in a set without being looked at first.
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

ensure_app() {
  local f
  f=$(timeout 60 adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true)
  case "$f" in *"$PKG"*) return 0 ;; esac
  echo "not foreground ($f); starting app"
  adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 6
}

labels() {
  dump_ui
  grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
    | grep -o 'content-desc="[^"]*"' \
    | grep -v 'content-desc=""' \
    | sed 's/content-desc="//; s/"$//' | sort -u
}

shot() {
  ensure_app
  dump_ui
  timeout 90 adb exec-out screencap -p > "$OUT/$1.png" 2>/dev/null
  labels > "$OUT/$1.txt"
  echo "--- $1 ($(wc -c < "$OUT/$1.png") bytes, $(wc -l < "$OUT/$1.txt") labels)"
  head -30 "$OUT/$1.txt"
}

adbq shell settings put global airplane_mode_on 1 >/dev/null 2>&1
adbq install -r "$APK" || { echo "::error::install failed"; exit 1; }

for L in ${LANGS//,/ }; do
  for S in $SIZES; do
    PX="${S%%:*}"; DPI="${S##*:}"
    adbq shell wm size "$PX" >/dev/null 2>&1
    adbq shell wm density "$DPI" >/dev/null 2>&1
    adbq shell am force-stop "$PKG" >/dev/null 2>&1
    adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    sleep 12
    shot "${L}_${PX}_01_launch"
    adbq shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 2
    adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    sleep 8
    shot "${L}_${PX}_02_second"
  done
done
echo "done"
