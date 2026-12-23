#!/usr/bin/env bash
# pmpprep store captures, from the real app on a real emulator.
#
# This app ships its own screenshot path: MainActivity exposes the launch
# intent's extras over a "roidnet/launch" channel and lib/core/debug/shot_mode.dart
# seeds the app past onboarding, the disclaimer and the first paywall, then
# routes to the screen asked for. So a capture is one launch per screen, not a
# tap-through: there is no onboarding to navigate, no paywall to close and no
# state to carry between screens. Language comes from the same extras.
#
# The build is debug because the shot mode is debug-only. The app sets
# debugShowCheckedModeBanner false, so a debug build carries no banner, and the
# screens are the app's own widgets either way: this is not a mock, a staged
# screen or an assembled frame.
#
# Gates kept from the nclexrn harness: the app must own the window, the screen
# must contain a string only that screen carries, no capture may be flat, and no
# capture may contain a banned token (price, free tier, or a success promise).
set -uo pipefail
# </dev/null on every adb call: inside the `while read route` loop an adb
# command that inherits the loop's stdin swallows the remaining routes, so the
# loop ran once per size and only the first route was ever attempted.
adbq() { timeout 90 adb "$@" < /dev/null || echo "adb timeout: $*"; }
PKG="${PKG:-com.roidnet.pmpprep}"
ACTIVITY="${ACTIVITY:-com.roidnet.pmpprep/.MainActivity}"
OUT=store-shots
mkdir -p "$OUT" "$OUT/rejected" "$OUT/dumps"
APK="${APK:-build/app/outputs/flutter-apk/app-debug.apk}"
LANGS="${1:-en,ar,es}"
SIZES="${SIZES:-1290x2796:480,1179x2556:480,2048x2732:320}"
# route|en|ar|es, where each marker is a string that screen renders and no
# other does. Every one was read from a dump the app itself produced, not from
# the string table's key names: practice's title is "Study tasks", not
# "Practice", and stats' is "Your stats", not "Stats". A marker guessed from a
# route name rejected a correct screen 34 times.
#
# /home is deliberately absent: its board carries "400 free questions open" and
# a to-do card offering "100 free", and no image may contain "free". It stays
# out until a state is found where that wording is honestly absent.
# /search is absent too: its dump exposes no text at all beyond "Back", so
# nothing on it can prove which screen came up.
ROUTES="${ROUTES:-/exam|Exam simulator|محاكي الاختبار|Simulador de examen
/practice|Study tasks|مهام الدراسة|Tareas de estudio
/review|No missed questions. Nice work.|لا توجد أسئلة خاطئة. عمل ممتاز.|No hay preguntas falladas. Buen trabajo.
/stats|Your stats|إحصاءاتك|Tus datos
/settings|Settings|الإعدادات|Ajustes}"
BAD=0

# The old dump is deleted first, and the pull is checked. When the dump failed
# and the previous file survived, the marker check read the screen before it and
# reported "screen does not contain", which is a wrong answer to a question the
# harness could not actually ask. A check that cannot see must say so.
dump_ui() {
  local attempt
  for attempt in 1 2 3; do
    rm -f "$OUT/ui.xml"
    adbq shell rm -f /sdcard/ui.xml >/dev/null 2>&1
    adbq shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
    adbq pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1
    if [ -s "$OUT/ui.xml" ] && grep -q '<hierarchy' "$OUT/ui.xml"; then return 0; fi
    sleep 2
  done
  return 1
}
# </dev/null here too: this adb inherits the route loop's stdin and eats the
# remaining routes. A stub adb in a local test does not read stdin, which is
# exactly why the loop looked fine locally and ran once per size on the runner.
focus() { timeout 60 adb shell dumpsys window < /dev/null 2>/dev/null | grep -m1 mCurrentFocus || true; }
labels() {
  grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
    | grep -oE '(content-desc|text)="[^"]*"' | sed -E 's/^(content-desc|text)="//; s/"$//' | grep -v '^$' | sort -u
}
banned() {
  local bad
  for bad in "free" "Free" "FREE" "مجان" "price" "Price" "precio" "gratis" "discount" "offer" "Pro removes" "pass your PMP"; do
    if grep -q -F -- "$bad" "$OUT/ui.xml" 2>/dev/null; then echo "$bad"; return 1; fi
  done
  return 0
}
flat() {
  # A uniform frame is a launcher, a blank screen or a frozen app.
  convert "$1" -colorspace Gray -format "%[fx:standard_deviation]" info: 2>/dev/null | awk '{exit !($1 < 0.03)}'
}

shot_route() {
  local lang="$1" px="$2" route="$3" marker="$4" name tag hit
  tag="${lang}_${px}_$(echo "$route" | tr '/' '_' | sed 's/^_//')"
  adbq shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 2
  # Keep am start's own output: a launch that never happened says why, and the
  # focused window alone cannot tell "the app crashed" from "the intent failed".
  local started
  started=$(timeout 60 adb shell am start -W -n "$ACTIVITY" --ez shot true \
    --es shot_locale "$lang" --es shot_route "$route" --es shot_theme light < /dev/null 2>&1)
  echo "$started" | tr -d '\r' | grep -E "Status|Error|Warning|Activity" | head -3
  # Poll for the app window instead of checking once: a debug build takes longer
  # to come up than a fixed six seconds allows, and every route failed on that.
  local i f
  for i in $(seq 1 15); do
    f=$(focus)
    case "$f" in *"$PKG"*) break ;; esac
    sleep 2
  done
  if ! echo "$(focus)" | grep -q "$PKG"; then
    echo "::error::$tag: app not foreground ($(focus))"
    # A launch that did not reach the front has to say why. A process that is
    # gone, a crash in the app's own log, and an activity that is resumed but
    # not focused are three different faults, and a screenshot of the launcher
    # tells none of them apart. The tablet pass failed fifteen times on this and
    # the log could only report the launcher.
    echo "  pid: $(adbq shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
    echo "  resumed: $(timeout 30 adb shell dumpsys activity activities 2>/dev/null \
      | grep -m1 -E 'mResumedActivity|topResumedActivity' | tr -d '\r')"
    timeout 30 adb logcat -d -t 400 2>/dev/null \
      | grep -iE "roidnet\.pmpprep|flutter|AndroidRuntime|FATAL" | tail -25 | sed 's/^/  log: /'
    BAD=$((BAD+1)); return 1
  fi
  if ! dump_ui; then
    echo "::error::$tag: could not read the screen (uiautomator dump failed 3 times)"
    BAD=$((BAD+1)); return 1
  fi
  # Keep the dump that passed, not only the ones that failed: the marker
  # coverage check at the end reads these, and a run that keeps only rejected
  # dumps cannot show that its own markers matched anything.
  cp "$OUT/ui.xml" "$OUT/dumps/$tag.xml" 2>/dev/null
  if ! grep -q -F -- "$marker" "$OUT/ui.xml"; then
    echo "::error::$tag: screen does not contain '$marker'"
    cp "$OUT/ui.xml" "$OUT/rejected/NOT_$tag.xml" 2>/dev/null
    timeout 90 adb exec-out screencap -p > "$OUT/rejected/$tag.png" 2>/dev/null
    BAD=$((BAD+1)); return 1
  fi
  if ! hit=$(banned); then
    echo "::error::$tag: banned token '$hit' on screen"
    cp "$OUT/ui.xml" "$OUT/rejected/BANNED_$tag.xml" 2>/dev/null
    BAD=$((BAD+1)); return 1
  fi
  timeout 90 adb exec-out screencap -p < /dev/null > "$OUT/$tag.png" 2>/dev/null
  if flat "$OUT/$tag.png"; then
    echo "::error::$tag: flat frame"; BAD=$((BAD+1)); rm -f "$OUT/$tag.png"; return 1
  fi
  echo "ok $tag ($(wc -c < "$OUT/$tag.png") bytes)"
}

adbq install -r "$APK" || { echo "::error::install failed"; exit 1; }
adbq shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

for L in ${LANGS//,/ }; do
  for S in ${SIZES//,/ }; do
    PX="${S%%:*}"; DPI="${S##*:}"
    adbq shell wm size "$PX" >/dev/null 2>&1
    adbq shell wm density "$DPI" >/dev/null 2>&1
    sleep 3
    while IFS='|' read -r route m_en m_ar m_es; do
      [ -z "${route:-}" ] && continue
      case "$L" in
        en) marker="$m_en" ;;
        ar) marker="$m_ar" ;;
        es) marker="$m_es" ;;
        *)  marker="$m_en" ;;
      esac
      echo "$marker" >> "$OUT/markers.used"
      shot_route "$L" "$PX" "$route" "$marker" || true
    done <<< "$ROUTES"
  done
done
# A marker nobody can match and a screen that never came up must not look the
# same, so every marker used has to appear in at least one dump this run. A typo
# in a marker fails here instead of passing quietly as a screen that did not
# open.
if [ -s "$OUT/markers.used" ]; then
  while IFS= read -r m; do
    [ -z "$m" ] && continue
    if ! grep -rqF -- "$m" "$OUT"/dumps/*.xml "$OUT"/rejected/*.xml 2>/dev/null; then
      echo "::error::marker '$m' appears in no dump this run"
      BAD=$((BAD+1))
    fi
  done < <(sort -u "$OUT/markers.used")
fi
echo "done, failures=$BAD"
[ "$BAD" = "0" ] || exit 1
