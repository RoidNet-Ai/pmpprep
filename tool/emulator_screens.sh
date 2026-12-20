#!/usr/bin/env bash
# Drives the installed app on a booted emulator and captures real screenshots.
#
# Why this lane exists: the store set came from test/screenshot_test.dart, which
# is a widget-test renderer. Its pictures were never of the app running, and the
# review refused them for that. Every frame here comes from the installed app on
# a device.
#
# Screens are reached two ways. A pushed route is a launch extra the app itself
# reads (lib/core/debug/shot_mode.dart, MainActivity's roidnet/launch channel):
# /home, /exam, /practice, /stats, /search, /settings, /review. A screen with no
# route - a quiz, the weakest-area drill, the daily plan on the board - is
# reached by tapping a label the app renders in the listing's language, and a
# tap that misses is reported as MISS rather than shipped as the wrong screen.
set -uo pipefail

PKG=com.roidnet.pmpprep
# A phone run and a tablet run write to the same folder, so the width is part of
# the file name: a tablet frame must never be filled by a phone capture.
WIDTH_TAG="${SIZE:-phone}_"
OUT=${OUT:-emulator-shots}
mkdir -p "$OUT"

# A capture that comes back empty is not a frame: retry once, then fail loudly
# so a set with a hole in it never reaches the renderer looking like a set.
shot() {
  local name="$1" try=0
  while [ $try -lt 2 ]; do
    adb exec-out screencap -p > "$OUT/$name.png" 2>/dev/null || true
    if [ -s "$OUT/$name.png" ]; then
      echo "captured $name at $(adb shell wm size | sed 's/.*: //')"
      return 0
    fi
    try=$((try + 1))
    echo "empty capture for $name (try $try); retrying"
    sleep 3
  done
  echo "FAILED to capture $name"
  return 1
}

dismiss_system_dialogs() {
  for _ in 1 2 3; do
    top=$(adb shell dumpsys window 2>/dev/null | sed -n 's/.*mCurrentFocus=Window{[^ ]* [^ ]* \([^}]*\)}.*/\1/p' | head -1)
    case "$top" in
      *"$PKG"*) return 0 ;;
      *"Application Not Responding"*|*"isn't responding"*|*"is not responding"*)
        adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
        sleep 2 ;;
      "") return 0 ;;
      *) adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
         sleep 1 ;;
    esac
  done
}

wait_focus() {
  for _ in $(seq 1 30); do
    if adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus.*$PKG"; then
      return 0
    fi
    adb shell input keyevent KEYCODE_BACK >/dev/null 2>&1 || true
    sleep 1
  done
  echo "focus never reached; continuing"
}

# Seed a returning user in the listing's language.
#
# A store frame drawn from a first-run user says the app has never been used:
# 0 of 2000 answered, 0% readiness, a 0-day streak. This seeds a few weeks of
# work instead - real question ids from the app's own bank (assets/questions),
# a steady mix of right and wrong, a daily count for the last fortnight, a few
# bookmarks and one finished mock - so readiness, the streak, the weakest area
# and the section tallies are states a person can be in.
#
# The ids come from the bank rather than being invented, because the app maps
# question id to category: an invented id counts as answered but belongs to no
# category, and the weakest-area card would then come out empty.
seed_progress() {
  local locale="$1" theme="${2:-light}"
  local json esc xml b64
  json=$(python3 tool/seed_progress.py "$locale" "$theme")
  esc=$(printf '%s' "$json" | sed 's/&/\&amp;/g; s/"/\&quot;/g')
  xml=$(printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map>\n  <string name="flutter.progress_v1">%s</string>\n</map>\n' "$esc")
  b64=$(printf '%s' "$xml" | base64 -w0)
  adb shell "run-as $PKG sh -c 'mkdir -p shared_prefs && echo $b64 | base64 -d > shared_prefs/FlutterSharedPreferences.xml'" || true
  adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
}

launch_with() {
  local locale="$1" theme="$2" route="${3:-}"
  seed_progress "$locale" "$theme"
  adb shell am start -S -W -n "$PKG/.MainActivity" --ez shot true \
    --es shot_locale "$locale" --es shot_theme "$theme" \
    ${route:+--es shot_route "$route"} >/dev/null 2>&1 || true
  sleep 9
  wait_focus
  sleep 3
}

# The centre of the first node whose text or content description contains $1.
tap_text() {
  local needle="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - "$needle" <<'PY' > /tmp/tap.txt
import re, sys
needle = sys.argv[1].lower()
try:
    xml = open('/tmp/ui.xml', encoding='utf-8', errors='ignore').read()
except OSError:
    sys.exit(0)
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    labels = re.findall(r'(?:text|content-desc)="([^"]*)"', tag)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    if any(needle in l.lower() for l in labels if l):
        print((int(b.group(1)) + int(b.group(3))) // 2,
              (int(b.group(2)) + int(b.group(4))) // 2)
        break
PY
  local x y
  read -r x y < /tmp/tap.txt || true
  if [ -z "${x:-}" ]; then echo "not found: $needle"; return 1; fi
  adb shell input tap "$x" "$y"
  sleep 2
}

# The first answer option on a quiz screen: the first clickable node with real
# text below the app bar. The options are question content, so there is no fixed
# label to match, and a fixed coordinate would break the moment the copy wraps.
tap_first_option() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - <<'PY' > /tmp/tap.txt
import re
try:
    xml = open('/tmp/ui.xml', encoding='utf-8', errors='ignore').read()
except OSError:
    raise SystemExit(0)
best = None
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    if 'clickable="true"' not in tag:
        continue
    labels = re.findall(r'text="([^"]*)"', tag)
    text = max(labels, key=len) if labels else ''
    if len(text) < 20:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    y = (int(b.group(2)) + int(b.group(4))) // 2
    if y < 400:
        continue
    if best is None or y < best[0]:
        best = (y, (int(b.group(1)) + int(b.group(3))) // 2)
if best:
    print(best[1], best[0])
PY
  local x y
  read -r x y < /tmp/tap.txt || true
  if [ -z "${x:-}" ]; then echo "not found: first option"; return 1; fi
  adb shell input tap "$x" "$y"
  sleep 2
}

# The home board is a long page: the two quick-action labels sit below the fold,
# and a tap that searches only the visible window finds nothing. Scroll the board
# up before looking, rather than tapping a guessed coordinate.
scroll_down() {
  local i=0
  while [ $i -lt ${1:-2} ]; do
    adb shell input swipe 540 1600 540 800 300 >/dev/null 2>&1 || true
    sleep 1
    i=$((i + 1))
  done
  sleep 1
}

# A label below the fold is not a label that is missing: scroll until it turns up
# or the page runs out. The Arabic phone board is taller than the tablet one, so
# two fixed scrolls found the daily card on a tablet and not on a phone.
tap_scrolling() {
  local label="$1" tries="${2:-4}" i=0
  while [ $i -lt "$tries" ]; do
    if tap_text "$label"; then
      # Needing many scrolls is itself information: the frame is probably not
      # the one worth capturing, and the run should say so rather than scroll to
      # the bottom of the page chasing a label.
      [ "$i" -ge 3 ] && echo "NOTE $label needed $i scrolls"
      return 0
    fi
    scroll_down 1
    i=$((i + 1))
  done
  echo "NOT FOUND $label after $tries scrolls; frame skipped"
  return 1
}

ui_has() {
  local needle="$1"
  adb shell uiautomator dump /sdcard/ui_has.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui_has.xml /tmp/ui_has.xml >/dev/null 2>&1 || true
  grep -q "$needle" /tmp/ui_has.xml
}

# A miss leaves the walk on the wrong screen, so relaunch and try once more, and
# still say so.
tap_retry() {
  local label="$1" route="$2" theme="$3" loc="$4"
  tap_text "$label" && return 0
  echo "MISS $label; relaunching and trying once more"
  launch_with "$loc" "$theme" "$route"
  tap_text "$label"
}

adb shell settings put global window_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1 || true
adb shell settings put global animator_duration_scale 0 >/dev/null 2>&1 || true

labels() { # locale -> L_DAILY L_EXAM L_WEAK L_CHECK
  case "$1" in
    ar) L_DAILY='سؤال اليوم'; L_EXAM='محاكاة كاملة'; L_WEAK='أضعف مجال'; L_CHECK='تحقق' ;;
    es) L_DAILY='Pregunta del día'; L_EXAM='Simulacro completo'; L_WEAK='Área más débil'; L_CHECK='Comprobar' ;;
    *)  L_DAILY='Question of the day'; L_EXAM='Full mock'; L_WEAK='Weakest area'; L_CHECK='Check answer' ;;
  esac
}

# Every screen is launched from the seed, never from the screen before it: a
# walk built on a chain of taps changes when the screens are reordered.
walk() { # locale
  local loc="$1"
  labels "$loc"

  launch_with "$loc" light /home;        shot "${WIDTH_TAG}${loc}_01_board"
  launch_with "$loc" light /home
  tap_scrolling "$L_DAILY" 5 && shot "${WIDTH_TAG}${loc}_02_question"
  tap_first_option && shot "${WIDTH_TAG}${loc}_03_answered"
  tap_text "$L_CHECK" && shot "${WIDTH_TAG}${loc}_04_explanation"

  launch_with "$loc" light /exam
  tap_retry "$L_EXAM" /exam light "$loc" && shot "${WIDTH_TAG}${loc}_05_mock"

  launch_with "$loc" light /practice;    shot "${WIDTH_TAG}${loc}_06_practice"

  launch_with "$loc" light /home
  tap_scrolling "$L_WEAK" 6 && shot "${WIDTH_TAG}${loc}_07_weak"

  launch_with "$loc" light /stats;       shot "${WIDTH_TAG}${loc}_08_stats"

  launch_with "$loc" light /search
  adb shell input text "risk" >/dev/null 2>&1 || true
  sleep 3
  shot "${WIDTH_TAG}${loc}_09_search"

  # The daily plan lives on the board, so this frame is the board scrolled to
  # the plan column rather than a screen of its own; the dark frame is a
  # different screen in dark, so the set does not show the board twice.
  # One scroll, not three: three landed on the work-package list, which is not a
  # daily plan and does not carry the goal or the streak the caption names.
  launch_with "$loc" light /home
  scroll_down 1
  shot "${WIDTH_TAG}${loc}_10_daily"
  launch_with "$loc" dark /practice;     shot "${WIDTH_TAG}${loc}_11_dark"
  launch_with "$loc" light /settings;    shot "${WIDTH_TAG}${loc}_12_settings"
}

# A tablet capture has to be shot on a device that reports a tablet width. The
# app lays out from the width the platform reports, so wm size and wm density set
# the logical width and the pixel size the store wants falls out of it:
#   1600x2200 px at 320 dpi = 800dp wide, the shape an iPad frame wants.
# Phone is the default so nothing about the existing lane changes.
set_width() {
  case "${SIZE:-phone}" in
    tablet) adb shell wm size 1600x2200; adb shell wm density 320 ;;
    *)      adb shell wm size 1080x2400; adb shell wm density 420 ;;
  esac
  sleep 3
  echo "screen: $(adb shell wm size | sed 's/.*: //') at $(adb shell wm density | sed 's/.*: //')"
}

for loc in ${LOCALES:-en}; do
  if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != "1" ]; then
    echo "emulator is gone before the $loc pass"; exit 1
  fi
  set_width
  walk "$loc"
done

echo "--- screens ---"
ls -l "$OUT"
for loc in ${LOCALES:-en}; do
  got=$(ls "$OUT" 2>/dev/null | grep -c "^${WIDTH_TAG}${loc}_")
  distinct=$(ls "$OUT" 2>/dev/null | grep "^${WIDTH_TAG}${loc}_" | sed 's/^[a-z][a-z]_[0-9][0-9]_//; s/\.png$//' | sort -u | wc -l)
  echo "SUMMARY $loc: $got frames, $distinct distinct screens"
  ls "$OUT" 2>/dev/null | grep "^${WIDTH_TAG}${loc}_" | sed 's/^/  landed /'
done
