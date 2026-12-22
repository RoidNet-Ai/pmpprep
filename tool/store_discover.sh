#!/usr/bin/env bash
# Read-only discovery: what does this app actually show on a device?
# Launches the release APK, walks nothing, and dumps the UI hierarchy plus a
# screenshot at each size. No store frame is produced here, so nothing it finds
# can end up in a set without being looked at first.
#
# Three defects this script has already had, each of which produced a green run
# with nothing in it:
#   1. A fixed 12-second sleep instead of waiting for the app to own the window.
#   2. Dismissing an ANR by matching the focused window, when the dialog's text
#      lives in the hierarchy and the focus string never carries it.
#   3. Ending with `echo done`, so a step that never found the app still exited 0
#      and the job went green.
# Now: wait for boot, suppress system error dialogs, poll for the app window,
# clear any dialog by its own text, count failures, and exit non-zero if any.
set -uo pipefail
adbq() { timeout 90 adb "$@" || echo "adb timeout: $*"; }
PKG="${PKG:-com.roidnet.pmpprep}"
OUT=store-discover
mkdir -p "$OUT"
APK="${APK:-build/app/outputs/flutter-apk/app-release.apk}"
LANGS="${1:-en}"
SIZES="${SIZES:-1290x2796:480}"
BAD=0

dump_ui() {
  adbq shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adbq pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
}

focus() { timeout 60 adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus || true; }

wait_boot() {  local i
  adbq wait-for-device
  for i in $(seq 1 90); do
    if [ "$(timeout 30 adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
      echo "boot completed after ${i}s"
      sleep 25
      return 0
    fi
    sleep 2
  done
  echo "::error::emulator never reported boot completed"
  BAD=$((BAD+1)); return 1
}

# Clear a system dialog by tapping the button its own hierarchy names. The
# focus string is not reliable here: the dialog's text is in the node tree.
clear_dialog() {
  local i btn
  for i in 1 2 3; do
    dump_ui
    grep -q "isn't responding\|Not Responding\|has stopped" "$OUT/ui.xml" 2>/dev/null || return 0
    btn=$(grep -o '<node [^>]*>' "$OUT/ui.xml" | grep -F 'text="Wait"' | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1)
    if [ -n "$btn" ]; then
      set -- $(printf '%s' "$btn" | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/')
      echo "tapping Wait at $(( ($1+$3)/2 )),$(( ($2+$4)/2 ))"
      adbq shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )) >/dev/null 2>&1
    else
      adbq shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    fi
    sleep 3
  done
}

wait_for_app() {
  local i f
  for i in $(seq 1 25); do
    f=$(focus)
    case "$f" in
      *"$PKG"*) echo "app focused after ${i}s"; return 0 ;;
    esac
    clear_dialog
    if [ "$i" = "6" ] || [ "$i" = "15" ]; then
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
      | grep -o 'content-desc="[^"]*"' | grep -v 'content-desc=""' | sed 's/content-desc="//; s/"$//'
    grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
      | grep -o 'text="[^"]*"' | grep -v 'text=""' | sed 's/text="//; s/"$//'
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
  [ "$rc" = "0" ] || BAD=$((BAD+1))
}

# Tap a node by its exact text, using the bounds uiautomator reports. The label
# is the only handle a walk has on a Flutter screen, so it is read from the
# dump rather than guessed as a fraction of the screen.
tap_text() {
  local want="$1" b
  dump_ui
  b=$(grep -o '<node [^>]*>' "$OUT/ui.xml" | grep -E "text=\"$want\"|content-desc=\"$want\"" | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1)
  [ -n "$b" ] || { echo "no node with text '$want'"; return 1; }
  set -- $(printf '%s' "$b" | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/')
  adbq shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )) >/dev/null 2>&1
  echo "tapped '$want'"
}

# Past onboarding: press Continue, then walk the bottom bar one position at a
# time so every screen the app offers is on the record before a walk is written.
walk_after_onboarding() {
  local tag="$1" w h i
  # Onboarding is more than one step: the language screen, then "What are you
  # preparing for?", and there may be more. Press Continue until it is gone,
  # dumping each step, instead of assuming one press reaches the app.
  for i in 1 2 3 4 5; do
    # Onboarding asks a test date and a daily goal; a step that needs a choice
    # before Continue does anything gets one here. Both taps are optional.
    tap_text "Within a month" >/dev/null 2>&1 || true
    tap_text "20" >/dev/null 2>&1 || true
    tap_text "Continue" || break
    sleep 4
    shot "${tag}_03_after_continue$i"
    dump_ui
    grep -q 'content-desc="Continue"\|text="Continue"' "$OUT/ui.xml" 2>/dev/null || break
  done
  if tap_text "Build my plan" >/dev/null 2>&1; then
    sleep 6
    # Building the plan lands on the about/disclaimer screen, which has to be
    # acknowledged before the app is usable. It is legal text, never a frame.
    tap_text "I understand" >/dev/null 2>&1 || true
    sleep 5
    # A first run opens the paywall on top of the board. It carries price copy
    # and can never be a frame; Close is the way past it. It can come back.
    for i in 1 2 3; do
      tap_text "Close" >/dev/null 2>&1 || break
      sleep 4
    done
    shot "${tag}_03_board"
  fi
  read -r w h < <(timeout 30 adb shell wm size | tr -d '\r' | sed -E 's/.*: *([0-9]+)x([0-9]+).*/\1 \2/')
  for i in 1 2 3 4 5; do
    adbq shell input tap $(( w * i / 6 )) $(( h - 60 )) >/dev/null 2>&1
    sleep 3
    shot "${tag}_04_tab$i"
  done
}

wait_boot
adbq shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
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
    walk_after_onboarding "${L}_${PX}" || true
    adbq shell input keyevent KEYCODE_BACK >/dev/null 2>&1
    sleep 3
    adbq shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    shot "${L}_${PX}_02_second"
  done
done
echo "done, failures=$BAD"
[ "$BAD" = "0" ] || exit 1
