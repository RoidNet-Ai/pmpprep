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
# A workflow that dies before it creates a job looks exactly like a workflow that
# was never triggered: no jobs, no logs, one red line in the runs list. On
# 2026-12-26 this file's workflow did that because an artifact name used
# replace(), which GitHub does not accept there; the dispatch API named the line
# and the push run said nothing. When a capture run shows no jobs, ask the
# dispatch endpoint for the parse error before you read the script.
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
# /settings is out of the set by the owner's own ruling of 2026-12-23: the frame
# carries the app's "Developed by RoidNet" row, and no store image may advertise
# the company behind the app. /home stays out for its free-tier wording, and
# /search because its dump carries no text that proves which screen came up.
# /stats and /review are shot from the session walk below, never by launch.
ROUTES="${ROUTES:-/onboarding|Pass your PMP exam|اجتز اختبار PMP|Aprueba tu examen PMP
/exam|Exam simulator|محاكي الاختبار|Simulador de examen
/practice|Study tasks|مهام الدراسة|Tareas de estudio
/guides|Study guides|ادلة الدراسة|Guias de estudio}"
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
# Two fields, because one of them lies by being empty. On the API 34 image this
# run uses, `mCurrentFocus` reads null while the app is fully drawn and resumed
# (18:30-18:32 on 2026-12-26, every route: "mCurrentFocus=null" next to
# "topResumedActivity=...pmpprep/.MainActivity" and "Fully drawn ... +5s859ms").
# A gate that only reads the first field calls a running app "not foreground"
# and throws away every frame of a good run. Either field naming the app is the
# app owning the screen; the launcher naming it is not.
focus() {
  {
    timeout 60 adb shell dumpsys window < /dev/null 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedWindow'
    timeout 60 adb shell dumpsys activity activities < /dev/null 2>/dev/null | grep -m1 -E 'topResumedActivity|mResumedActivity'
  } | tr '\n' ' '
}
labels() {
  grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
    | grep -oE '(content-desc|text)="[^"]*"' | sed -E 's/^(content-desc|text)="//; s/"$//' | grep -v '^$' | sort -u
}
banned() {
  # Two lists, because the rule is about claims and not vocabulary: money inside
  # a question or an explanation is the subject matter of an exam, while the
  # app's own pricing copy must never be in a frame. Bare price/discount/free
  # were refusing real questions in the other two harnesses (eight answered
  # frames in asvabprep), so they are gone; the shapes the app's own money copy
  # takes remain, in each language the app ships.
  local bad
  for bad in \
    "Test Ad" "Ad Choices" "Sponsored" \
    "Free trial" "free trial" "Go Pro" "Upgrade to" "Subscribe" "subscription" \
    "per week" "per month" "per year" "% off" "Save 50" "Save 40" "limited offer" \
    "مجان" "gratis" "Gratis" "GRATIS" "precio" "سعر" "اشترك" \
    "Pro removes" "pass your PMP"; do
    if label_has "$bad" 2>/dev/null; then echo "$bad"; return 1; fi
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
  wait_foreground "$tag" || { BAD=$((BAD+1)); return 1; }
  if ! dump_ui; then
    echo "::error::$tag: could not read the screen (uiautomator dump failed 3 times)"
    BAD=$((BAD+1)); return 1
  fi
  # Keep the dump that passed, not only the ones that failed: the marker
  # coverage check at the end reads these, and a run that keeps only rejected
  # dumps cannot show that its own markers matched anything.
  cp "$OUT/ui.xml" "$OUT/dumps/$tag.xml" 2>/dev/null
  if ! label_has "$marker"; then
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
  if [ "$route" = "/practice" ]; then
    read -r _sw _sh < <(screen_size)
    timeout 60 adb shell input swipe $((_sw/2)) $((_sh*7/10)) $((_sw/2)) $((_sh*3/10)) 300 < /dev/null; sleep 2
    timeout 60 adb shell input swipe $((_sw/2)) $((_sh*7/10)) $((_sw/2)) $((_sh*3/10)) 300 < /dev/null; sleep 2
    dump_ui || true
  fi
  sleep 2; settle
  timeout 90 adb exec-out screencap -p < /dev/null > "$OUT/$tag.png" 2>/dev/null
  if flat "$OUT/$tag.png"; then
    echo "::error::$tag: flat frame"; BAD=$((BAD+1)); rm -f "$OUT/$tag.png"; return 1
  fi
  echo "ok $tag ($(wc -c < "$OUT/$tag.png") bytes)"
  # The guide detail page: a distinct, text-rich screen one tap in.
  if [ "$route" = "/guides" ]; then
    local gtitle
    case "$lang" in
      ar) gtitle="الاشخاص" ;;
      es) gtitle="Personas" ;;
      *) gtitle="People" ;;
    esac
    if tap_label "$gtitle"; then
      sleep 2; settle
      capture_now "${tag}_detail" "$gtitle" || true
    else
      echo "::error::$tag: no guide row '$gtitle'"; BAD=$((BAD+1))
    fi
  fi
}

# ---- taps: this app is captured one launch per screen, so until the session
# frames there was nothing to tap. These exist only for the session walk.
screen_size() {
  timeout 60 adb shell wm size < /dev/null | tr -d '\r' | awk '
    /Override size/ { split($3,b,"x"); ow=b[1]; oh=b[2] }
    /Physical size/ { split($3,a,"x"); pw=a[1]; ph=a[2] }
    END { if (ow != "") print ow, oh; else print pw, ph }'
}
# A launch that never reaches the front says why: pid, resumed activity, and the
# app's own log. A screenshot of the launcher tells none of that.
# Android's ad SDK fetches a creative the moment it has a network, and the
# app-open ad it then shows owns the screen when the capture lands: run
# 51549321483 lost every frame in all three languages to an AdActivity in front
# of the app, and the launcher took focus back when the ad closed. No frame in
# this set needs the network, so the radio goes off before the walk. This is the
# fleet's own handover rule 5, and it was the one gate this copy was missing.
quiet_network() {
  adbq shell svc wifi disable >/dev/null 2>&1
  adbq shell svc data disable >/dev/null 2>&1
  adbq shell cmd connectivity airplane-mode enable >/dev/null 2>&1
  adbq shell settings put global airplane_mode_on 1 >/dev/null 2>&1
  adbq shell am broadcast -a android.intent.action.AIRPLANE_MODE --ez state true >/dev/null 2>&1
  sleep 3
  echo "network: airplane_mode_on=$(adbq shell settings get global airplane_mode_on 2>/dev/null | tr -d '\r')"
}
# The launcher's own "Pixel Launcher isn't responding" dialog sits on top of the
# app without taking the resumed activity, so a gate that asks "is the app
# resumed" says yes while the frame is a dialog about another application. Run
# 51991753263 shot that dialog as all 33 frames of the Play canvas, in all three
# languages, and every one of them was refused for the right reason.
dialog_up() {
  labels 2>/dev/null | grep -qiE "isn't responding|is not responding|لا يستجيب|no responde"
}
# No find_node in this copy of the lane: the taps here go through label_has and
# tap_label, which read the dump the same way. The first version of this called
# find_node, which only exists in the other harness, and every route died on
# "find_node: command not found" while a dialog was up.
dismiss_dialog() {
  local lbl
  for lbl in "Wait" "انتظر" "Esperar" "Close app" "إغلاق التطبيق" "Cerrar"; do
    if label_has "$lbl"; then
      echo "  a system dialog is in front: tapping '$lbl'"
      tap_label "$lbl" >/dev/null 2>&1 && { sleep 3; return 0; }
    fi
  done
  echo "  a system dialog is in front and carries no button this walk can name; pressing back"
  timeout 30 adb shell input keyevent 4 < /dev/null 2>/dev/null; sleep 2
  return 0
}

wait_foreground() {
  local tag="$1" i
  for i in $(seq 1 20); do
    case "$(focus)" in
      *"$PKG"*)
        # Owning the window is not the same as having drawn: the splash screen
        # belongs to the app too. A dump with words on it is the screen, so the
        # frame is only taken from a screen that has something to read.
        if dump_ui && [ -n "$(labels)" ]; then
          if dialog_up; then
            dismiss_dialog || { BAD=$((BAD+1)); return 1; }
            sleep 2
            continue
          fi
          echo "app in front with text after ~$((i * 2))s"
          return 0
        fi ;;
    esac
    sleep 2
  done
  echo "::error::$tag: app not foreground ($(focus))"
  # An ad activity in front is not the app failing to start: it is the app
  # showing an interstitial over its own screen. Back out of it once and look
  # again before the frame is called lost.
  case "$(focus)" in
    *AdActivity*)
      echo "  an ad activity is in front: pressing back once"
      timeout 30 adb shell input keyevent 4 < /dev/null; sleep 3
      case "$(focus)" in *"$PKG"*) echo "  app in front after the ad closed"; return 0 ;; esac ;;
  esac
  echo "  pid: $(adbq shell pidof "$PKG" 2>/dev/null | tr -d '\r')"
  echo "  resumed: $(timeout 30 adb shell dumpsys activity activities </dev/null 2>/dev/null | grep -m1 -E 'mResumedActivity|topResumedActivity' | tr -d '\r')"
  timeout 30 adb logcat -d -t 400 </dev/null 2>/dev/null | grep -iE "roidnet\.pmpprep|flutter|AndroidRuntime|FATAL" | tail -20 | sed 's/^/  log: /'
  return 1
}
# Tap a point given in the override space, and if nothing on screen changed,
# try the same point scaled into the physical display. Which space `input tap`
# reads differs by device image, and the tablet pass sets a wm size override, so
# on that profile every tap landed nowhere: the run log showed the same row
# coordinate twice with the screen unchanged.
phys_scale() {
  local pw ph ow oh
  read -r ow oh < <(screen_size)
  read -r pw ph < <(timeout 60 adb shell wm size < /dev/null | tr -d '\r' | awk '/Physical size/ { split($3,a,"x"); print a[1], a[2] }')
  awk -v pw="${pw:-0}" -v ph="${ph:-0}" -v ow="${ow:-0}" -v oh="${oh:-0}" 'BEGIN { if (ow > 0 && pw > 0) printf "%.4f %.4f", pw/ow, ph/oh; else print "1 1" }'
}
# What is on screen, from BOTH attributes. Hashing content-desc alone made a
# tap that answered a question look like a tap that did nothing: the feedback
# card is drawn with text= and carries no content-desc, so the signature did not
# move, the picker reported "neither coordinate space changed the screen", and
# run 51467583954 gave up on question 1 of a session it had already answered.
ui_sig() {
  grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
    | grep -oE '(content-desc|text)="[^"]*"' | grep -vE '="[[:space:]]*"' \
    | md5sum | cut -d' ' -f1
}
tap_point() {
  local ox="$1" oy="$2" label="${3:-point}" sx sy px py before after
  read -r sx sy < <(phys_scale)
  px=$(awk -v x="$ox" -v s="$sx" 'BEGIN{printf "%d", x*s}')
  py=$(awk -v y="$oy" -v s="$sy" 'BEGIN{printf "%d", y*s}')
  dump_ui || return 1
  before=$(ui_sig)
  timeout 60 adb shell input tap "$ox" "$oy" < /dev/null; sleep 2; dump_ui
  after=$(ui_sig)
  if [ "$before" != "$after" ]; then echo "$label: override coords worked"; return 0; fi
  echo "$label: override unchanged, trying physical ($px $py)"
  timeout 60 adb shell input tap "$px" "$py" < /dev/null; sleep 2; dump_ui
  after=$(ui_sig)
  if [ "$before" != "$after" ]; then echo "$label: physical coords worked"; return 0; fi
  echo "$label: neither coordinate space changed the screen"
  return 1
}
# After a tap the app can be mid-transition: a dump taken then has no text at
# all, and every later tap in the walk reports "no row" against a screen nobody
# could see. This waits for the screen to have something to read, bounded, and
# says so when it never does.
settle() {
  local i prev="" cur
  for i in $(seq 1 8); do
    dump_ui || { sleep 1; continue; }
    [ -n "$(labels)" ] || { sleep 1; continue; }
    cur=$(ui_sig)
    # A screen that is still moving is not a screen that can be tapped: the
    # bounds in this dump are where the widgets were a moment ago. Run
    # 51488469419 read the option row at y 921 on one size and y 773 on another
    # in the same session, tapped those coordinates, and nothing happened -
    # the quiz route was still animating in. Two identical signatures in a row
    # means the layout has stopped moving.
    if [ -n "$prev" ] && [ "$cur" = "$prev" ]; then return 0; fi
    prev="$cur"
    sleep 1
  done
  echo "::warning::screen never stopped changing after a tap"
  return 1
}
# A label match has to be inside an attribute VALUE. grep -F over the raw dump
# matches attribute names as well, and every node carries checkable="false": so
# "Check" matched the root node, tap_label tapped the middle of the question
# instead of the button, and every "is the answer marked yet" test was true on
# every screen. That is what made four sessions in a row look like an app that
# would not mark an answer.
label_nodes() {
  grep -o '<node [^>]*>' "$OUT/ui.xml" 2>/dev/null \
    | grep -E "(text|content-desc)=\"[^\"]*$(printf '%s' "$1" | sed 's/[][\\.*^$(){}?+|/]/\\&/g')"
}
label_has() {
  [ -n "$(label_nodes "$1")" ]
}
tap_label() {
  local label="$1" xy
  dump_ui || return 1
  xy=$(label_nodes "$label" \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1 \
    | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/' \
    | awk '{printf "%d %d", int(($1+$3)/2), int(($2+$4)/2)}')
  [ -n "$xy" ] || { echo "MISS label '$label'"; return 1; }
  echo "tap '$label' -> $xy"
  tap_point "${xy%% *}" "${xy##* }" "$label" || return 1
}
# The first row that behaves like a card or an answer option: most of the width,
# shorter than a fifth of the screen, inside the content area. A fraction would
# be a guess about layout, and this app lays out right to left in Arabic.
tap_row() {
  local w h xy
  read -r w h < <(screen_size)
  dump_ui || return 1
  xy=$(grep -o '<node [^>]*>' "$OUT/ui.xml" | grep 'clickable="true"' \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' \
    | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/' \
    | awk -v w="$w" -v h="$h" '{ ww=$3-$1; hh=$4-$2;
        if (ww > w*0.55 && hh > 0 && hh < h*0.22 && $2 > h*0.12 && $4 < h*0.88)
          printf "%d %d %d\n", $2, int(($1+$3)/2), int(($2+$4)/2) }' \
    | sort -n | head -1 | awk '{print $2, $3}')
  [ -n "$xy" ] || { echo "MISS: no row in the dump"; return 1; }
  echo "row -> $xy"
  tap_point "${xy%% *}" "${xy##* }" "row" || return 1
}
# An answer row carries its own letter: "A", "B", "C", "D" followed by the
# option text, in the dump as text="A&#10;...". It stops being clickable the
# moment the app marks it, so a picker that requires clickable="true" finds
# nothing on the pass after the first - which is exactly how the walk stalled on
# question 1 while the screen was showing four options.
# Tap the first clickable node whose text or content-desc contains one of the
# words. A dialog title is not a button: the ladder below has to press the
# control, not the heading that names it.
tap_clickable_label() {
  local xy
  dump_ui || return 1
  xy=$(grep -o '<node [^>]*>' "$OUT/ui.xml" | grep 'clickable="true"' \
    | grep -F -e "$1" -e "${2:-}" -e "${3:-}" -e "${4:-}" -e "${5:-}" -e "${6:-}" \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1 \
    | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/' \
    | awk '{printf "%d %d", int(($1+$3)/2), int(($2+$4)/2)}')
  [ -n "$xy" ] || return 1
  echo "tap clickable -> $xy"
  tap_point "${xy%% *}" "${xy##* }" "clickable" || return 1
}
# A session is a pushed route with no bottom navigation: the walk has to come
# back out before it reaches for a tab, and a plain BACK can land on a dialog
# with no tabs behind it. Confirm anything that asks, then check the tab is
# really on screen.
back_to_shell() {
  local i
  for i in 1 2 3 4; do
    dump_ui || return 1
    if label_has "Board" || label_has "Tablero" || label_has "اللوحة"; then return 0; fi
    if tap_clickable_label "End session" "Terminar sesión" "إنهاء الجلسة" "Quit" "Salir" "خروج"; then
      sleep 2; continue
    fi
    timeout 30 adb shell input keyevent 4 < /dev/null; sleep 2
  done
  dump_ui && { label_has "Board" || label_has "Tablero" || label_has "اللوحة"; }
}

tap_option() {
  local w h xy kp
  read -r w h < <(screen_size)
  dump_ui || return 1
  # The bank's own answer first. Tapping the topmost row is tapping option A,
  # which makes "did this question get answered correctly" a property of the
  # bank rather than of the answers: the accuracy in the stats frame would be
  # whatever A happens to score, and a frame that advertises a low score is a
  # frame that should not ship. answer_point.py reads the question off the dump,
  # finds it in the bank, and returns the row carrying the correct choice.
  if kp=$(python3 tool/answer_point.py "$OUT/ui.xml" assets/questions 2>/dev/null); then
    echo "option -> $kp (the bank's answer)"
    timeout 60 adb shell input tap "${kp%% *}" "${kp##* }" < /dev/null
    sleep 2
    return 0
  fi
  echo "  no bank match for this question: falling back to the topmost row"

  # The letter lives in content-desc on this app's quiz screen, not in text: the
  # dump reads content-desc="A&#10;The motivation levels..." and a picker that
  # only looked at text= found nothing while four options were on screen.
  xy=$(grep -o '<node [^>]*>' "$OUT/ui.xml" \
    | grep -E '(text|content-desc)="[A-D](&#10;| )' \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' \
    | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/' \
    | awk -v w="$w" -v h="$h" '{ ww=$3-$1; hh=$4-$2;
        if (ww > w*0.55 && hh > 0 && hh < h*0.22 && $2 > h*0.12 && $4 < h*0.88)
          printf "%d %d %d\n", $2, int(($1+$3)/2), int(($2+$4)/2) }' \
    | sort -n | head -1 | awk '{print $2, $3}')
  [ -n "$xy" ] || { echo "MISS: no answer option in the dump"; return 1; }
  echo "option -> $xy"
  # Answering in this app is two taps: the option is selected, then Check
  # reveals the result. A selection changes no text on the screen, so
  # tap_point's "did the screen change" test can only fail here - and in run
  # 51481151663 it did, three times, on questions that had been answered
  # correctly. The option tap is taken as done; whether the answer registered is
  # checked by the Check step that follows it.
  timeout 60 adb shell input tap "${xy%% *}" "${xy##* }" < /dev/null
  sleep 2
  return 0
}

# The topmost option row, used to miss on purpose every fourth question so
# the review queue and stats carry real missed questions.
tap_option_wrong() {
  local w h xy
  read -r w h < <(screen_size)
  dump_ui || return 1
  xy=$(grep -o '<node [^>]*>' "$OUT/ui.xml" \
    | grep -E '(text|content-desc)="[A-D](&#10;| )' \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' \
    | sed -E 's/bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]"/\1 \2 \3 \4/' \
    | awk -v w="$w" -v h="$h" '{ ww=$3-$1; hh=$4-$2;
        if (ww > w*0.55 && hh > 0 && hh < h*0.22 && $2 > h*0.12 && $4 < h*0.88)
          printf "%d %d %d\n", $2, int(($1+$3)/2), int(($2+$4)/2) }' \
    | sort -n | head -1 | awk '{print $2, $3}')
  [ -n "$xy" ] || return 1
  echo "wrong option -> $xy"
  timeout 60 adb shell input tap "${xy%% *}" "${xy##* }" < /dev/null
  sleep 2
}

# Capture the screen that is already up, with the same gates as shot_route.
# The tablet image runs a launcher taskbar, and the app's window sat above it:
# the captured practice frame carried the Gmail, Chrome and YouTube icons across
# the bottom, over the app's own navigation labels. A frame like that shows the
# device's launcher and covers text, which is two of the rules at once.
#
# Immersive mode asks the system to hide its bars; assert_fullscreen then checks
# the app's root node against the display and refuses the frame if the app still
# does not own it, so a taskbar that ignores immersive mode fails loudly instead
# of shipping inside a screenshot.
hide_system_bars() {
  adbq shell settings put global policy_control immersive.full=* >/dev/null 2>&1
  sleep 2
}
restore_system_bars() {
  adbq shell settings put global policy_control null >/dev/null 2>&1
}
# Android 12L and later put the launcher's own taskbar along the bottom of a
# large display. It is the launcher's window, not a system bar, so immersive mode
# leaves it up and the app's window simply ends above it. On 2026-12-23 three
# frames were accepted with the app drawer, Gmail, Chrome, YouTube, Photos and
# Messages inside them: the old gate measured the dump's root node, which spans
# the whole display whether or not the taskbar is there.
#
# A store screenshot showing other companies' apps reads as a phone someone was
# using, so the taskbar is turned off and the frame is refused while any of it is
# still on screen.
taskbar_visible() {
  adbq shell dumpsys window windows 2>/dev/null | grep -qiE 'Window\{[^}]*(Taskbar|taskbar)' && return 0
  return 1
}
kill_taskbar() {
  adbq shell settings put global enable_taskbar 0 >/dev/null 2>&1
  adbq shell settings put secure taskbar_enabled 0 >/dev/null 2>&1
  adbq shell cmd overlay list 2>/dev/null | grep -i taskbar | sed 's/^/  taskbar overlay: /'
  for o in com.android.internal.systemui.navbar.taskbar \
           com.google.android.apps.nexuslauncher.taskbar; do
    adbq shell cmd overlay disable "$o" >/dev/null 2>&1
  done
  sleep 2
  # The taskbar window belongs to the launcher, so when the settings and the
  # overlays leave it up, the launcher itself is the only thing left to stop.
  # Nothing here goes home: every screen is opened with am start.
  if taskbar_visible; then
    # The taskbar belongs to the launcher process, so stopping that process takes
    # the taskbar with it. Disabling the package does too, and it was the first
    # attempt, but the system then falls back to "Pixel is starting..." and the
    # app came up behind it: a capture run failed that way on 2026-12-23. A
    # force-stop leaves the launcher installed and restartable.
    echo "  taskbar still up after settings and overlays: stopping its window owner"
    adbq shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
    sleep 3
  fi
  if taskbar_visible; then echo "::warning::launcher taskbar is still on screen"; else echo "  taskbar: off"; fi
}
# The dump's first node is the display, so it proves nothing about the app. The
# second is the app's own content: if it stops short of the display by more than
# a navigation bar, something else owns the bottom of the frame.
BOTTOM_GATE_PX="${BOTTOM_GATE_PX:-60}"
assert_app_owns_bottom() {
  local tag="$1" w="${2:-}" h="${3:-}" bottom gap uix="${UIX:-$OUT/ui.xml}"
  if [ -z "$w" ] || [ -z "$h" ]; then read -r w h < <(screen_size); fi
  bottom=$(grep -o '<node [^>]*>' "$uix" | sed -n '2p' \
    | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' \
    | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\4/')
  [ -n "$bottom" ] || { echo "::error::$tag: could not measure the app's content"; [ -n "${GATE_SELFTEST:-}" ] || BAD=$((BAD+1)); return 1; }
  gap=$((h - bottom))
  _gate=$((h / 25)); [ "$_gate" -lt "$BOTTOM_GATE_PX" ] && _gate="$BOTTOM_GATE_PX"
  if [ "$gap" -gt "$_gate" ]; then
    echo "::error::$tag: app content ends ${gap}px above the display (${bottom} of ${h}) - a taskbar or bar is over the bottom of the frame"
    [ -n "${GATE_SELFTEST:-}" ] || cp "$OUT/ui.xml" "$OUT/rejected/BOTTOM_$tag.xml" 2>/dev/null
    [ -n "${GATE_SELFTEST:-}" ] || BAD=$((BAD+1)); return 1
  fi
  return 0
}
# A gate that has never been seen refusing is a line in a log, not a gate. This
# runs the bottom gate against two fixtures at the start of every job: a frame
# that reaches the display bottom, which it must accept, and one that stops 120px
# short, which it must refuse. The refusal is in the log every run.
gate_selftest() {
  local dir="$OUT/selftest" rc=0
  mkdir -p "$dir"
  printf '%s' '<hierarchy rotation="0"><node bounds="[0,0][1000,2000]" class="android.widget.FrameLayout" package="x"/><node bounds="[0,0][1000,2000]" class="android.widget.LinearLayout" package="x"/></hierarchy>' > "$dir/full.xml"
  printf '%s' '<hierarchy rotation="0"><node bounds="[0,0][1000,2000]" class="android.widget.FrameLayout" package="x"/><node bounds="[0,0][1000,1880]" class="android.widget.LinearLayout" package="x"/></hierarchy>' > "$dir/taskbar.xml"
  GATE_SELFTEST=1
  if UIX="$dir/full.xml" assert_app_owns_bottom selftest_full 1000 2000; then
    echo "  gate control: a full-height frame is accepted"
  else
    echo "::error::gate control: the bottom gate refused a full-height frame"; rc=1
  fi
  if UIX="$dir/taskbar.xml" assert_app_owns_bottom selftest_taskbar 1000 2000; then
    echo "::error::gate control: the bottom gate ACCEPTED a 120px taskbar gap, so it is not measuring the frame"; rc=1
  else
    echo "  gate control: a 120px gap is refused, as it must be"
  fi
  unset GATE_SELFTEST
  return "$rc"
}
assert_fullscreen() {
  local tag="$1" w h root bx by pid
  read -r w h < <(screen_size)
  if ! dump_ui; then
    echo "::error::$tag: never launched - no screen to measure (uiautomator dump failed 3 times)"
    BAD=$((BAD+1)); return 1
  fi
  pid=$(adbq shell pidof "$PKG" 2>/dev/null | tr -d '\r')
  if [ -z "$pid" ]; then
    echo "::error::$tag: never launched - the app has no process; focus says $(focus)"
    BAD=$((BAD+1)); return 1
  fi
  root=$(grep -o '<node [^>]*>' "$OUT/ui.xml" | head -1 | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"')
  bx=$(printf '%s' "$root" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\3/')
  by=$(printf '%s' "$root" | sed -E 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\4/')
  if [ "${bx:-0}" = "$w" ] && [ $((h - ${by:-0})) -le $((h / 16)) ]; then echo "fullscreen ok ${w}x${h} root ${bx}x${by}"; return 0; fi
  echo "::error::$tag: app does not own the display: root ${bx:-?}x${by:-?} vs display ${w}x${h}"
  cp "$OUT/ui.xml" "$OUT/rejected/NOTFULL_$tag.xml" 2>/dev/null
  BAD=$((BAD+1)); return 1
}
capture_now() {
  local tag="$1" marker="$2" hit
  assert_fullscreen "$tag" || return 1
  dump_ui || { echo "::error::$tag: could not read the screen"; BAD=$((BAD+1)); return 1; }
  assert_app_owns_bottom "$tag" || return 1
  cp "$OUT/ui.xml" "$OUT/dumps/$tag.xml" 2>/dev/null
  if ! label_has "$marker"; then
    echo "::error::$tag: screen does not contain '$marker'"
    cp "$OUT/ui.xml" "$OUT/rejected/NOT_$tag.xml" 2>/dev/null; BAD=$((BAD+1)); return 1
  fi
  if ! hit=$(banned); then
    echo "::error::$tag: banned token '$hit' on screen"
    cp "$OUT/ui.xml" "$OUT/rejected/BANNED_$tag.xml" 2>/dev/null; BAD=$((BAD+1)); return 1
  fi
  timeout 90 adb exec-out screencap -p < /dev/null > "$OUT/$tag.png" 2>/dev/null
  if flat "$OUT/$tag.png"; then echo "::error::$tag: flat frame"; BAD=$((BAD+1)); rm -f "$OUT/$tag.png"; return 1; fi
  echo "ok $tag ($(wc -c < "$OUT/$tag.png") bytes)"
}

# ---- paywall render proof -----------------------------------------------------
# Not a store frame, and it must never become one: the paywall's own body carries
# the word Free, so capture_now's banned-token gate refuses it. That is why this
# has its own capture. It exists to see a new paywall source render before the
# same change is repeated in every app that shares the template.
proof_paywall() {
  local lang="$1" px="$2" tag="proof_paywall_$1" pro_card mark
  case "$lang" in
    ar) pro_card="الأسئلة الصعبة"; mark="جزء من" ;;
    es) pro_card="Preguntas difíciles"; mark="parte de Pro" ;;
    *)  pro_card="Hard questions"; mark="part of Pro" ;;
  esac
  echo "----- paywall proof $tag at $(date -u +%H:%M:%S) -----"
  adbq shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
  timeout 60 adb shell am start -W -n "$ACTIVITY" --ez shot true \
    --es shot_locale "$lang" --es shot_route "/practice" --es shot_theme light < /dev/null 2>&1 \
    | tr -d '\r' | grep -E "Status|Error" | head -2
  wait_foreground "$tag" || { BAD=$((BAD+1)); return 1; }
  settle
  tap_label "$pro_card" || { echo "::error::$tag: no '$pro_card' card (screen: $(labels | tr '\n' '|' | cut -c1-200))"; BAD=$((BAD+1)); return 1; }
  sleep 4
  settle
  dump_ui || { BAD=$((BAD+1)); return 1; }
  if ! label_has "$mark"; then
    cp "$OUT/ui.xml" "$OUT/rejected/PROOF_$tag.xml" 2>/dev/null
    echo "::error::$tag: no Pro headline on screen (screen: $(labels | tr '\n' '|' | cut -c1-240))"
    BAD=$((BAD+1)); return 1
  fi
  cp "$OUT/ui.xml" "$OUT/dumps/$tag.xml" 2>/dev/null
  assert_app_owns_bottom "$tag" || return 1
  timeout 90 adb exec-out screencap -p < /dev/null > "$OUT/$tag.png" 2>/dev/null
  echo "ok $tag ($(wc -c < "$OUT/$tag.png") bytes) headline: $(labels | tr '\n' '|' | cut -c1-160)"
}

# ---- the session frames -------------------------------------------------------
# /stats and /review cannot be shot the way every other screen is. applyShotExtras
# rewrites progress_v1 on every launch that carries --ez shot true, so a harness
# that relaunches per route erases the history it just answered and those two
# screens would always show a fresh install. They are shot from one launch that
# stays up: open study tasks, answer a real session, then tap through to Stats
# and Review. Nothing is seeded and no app code changes.
QUESTIONS="${QUESTIONS:-20}"
session_frames() {
  local lang="$1" px="$2" tag="$1_$2_session" check next finish practice_mark practice_card stats_nav stats_mark review_nav review_mark qmark expmark resmark i
  case "$lang" in
    ar) check="تحقق"; next="التالي"; finish="إنهاء"; practice_mark="مهام الدراسة"; practice_card="عشوائي 20"
        stats_nav="الإحصاءات"; stats_mark="إحصاءاتك"; review_nav="المراجعة"; review_mark="المراجعة"
        qmark="السؤال 1 من"; expmark="الشرح"; resmark="مراجعة الإجابات" ;;
    es) check="Comprobar"; next="Siguiente"; finish="Terminar"; practice_mark="Tareas de estudio"; practice_card="Aleatorio 20"
        stats_nav="Datos"; stats_mark="Tus datos"; review_nav="Repaso"; review_mark="Repaso"
        qmark="Pregunta 1 de"; expmark="Explicación"; resmark="Revisar respuestas" ;;
    *)  check="Check"; next="Next"; finish="Finish"; practice_mark="Study tasks"; practice_card="Random 20"
        stats_nav="Stats"; stats_mark="Your stats"; review_nav="Review"; review_mark="Review"
        qmark="Question 1 of"; expmark="Explanation"; resmark="Review answers" ;;
  esac
  echo "----- session $tag at $(date -u +%H:%M:%S) -----"
  adbq shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
  timeout 60 adb shell am start -W -n "$ACTIVITY" --ez shot true \
    --es shot_locale "$lang" --es shot_route "/practice" --es shot_theme light < /dev/null 2>&1 \
    | tr -d '\r' | grep -E "Status|Error" | head -2
  wait_foreground "$tag" || { BAD=$((BAD+1)); return 1; }
  dump_ui && label_has "$practice_mark" \
    || { echo "::error::$tag: study tasks did not open"; BAD=$((BAD+1)); return 1; }
  # Open the mode by its own label. tap_row picked the first card-shaped node
  # below 12% of the height, a band meant to skip the app bar; on a tall tablet
  # the first card starts above that band, so the walk opened "Hard questions",
  # which is a Pro mode, and a paywall stood in front of the whole session.
  tap_label "$practice_card" || { echo "::error::$tag: no '$practice_card' card to open (screen: $(labels | tr '\n' '|' | cut -c1-200))"; BAD=$((BAD+1)); return 1; }
  sleep 3
  settle
  if ! label_has "$check"; then
    cp "$OUT/ui.xml" "$OUT/rejected/NOSESSION_$tag.xml" 2>/dev/null
    echo "::error::$tag: no question screen after opening '$practice_card' (screen: $(labels | tr '\n' '|' | cut -c1-240))"
    BAD=$((BAD+1)); return 1
  fi
  # The question screen itself, before anything is marked: the screen a shopper
  # buys, and one no launch route can reach because /quiz needs a QuizConfig.
  echo "$qmark" >> "$OUT/markers.used"
  capture_now "${tag}_question" "$qmark"
  for i in $(seq 1 "$QUESTIONS"); do
    settle
    # Check on screen means the question is unmarked: tap an option. Without it
    # the answer is already marked and tapping would only re-select.
    if label_has "$check"; then
      if [ $((i % 4)) = "0" ]; then
        echo "  question $i: answering wrong on purpose (review queue)"
        tap_option_wrong || tap_option || true
      else
        tap_option
      fi || { cp "$OUT/ui.xml" "$OUT/rejected/SESSION_Q${i}_$tag.xml" 2>/dev/null; echo "::error::$tag: no answer option on question $i (screen: $(labels | tr '\n' '|' | cut -c1-200))"; BAD=$((BAD+1)); break; }
      settle
    fi
    tap_label "$check" >/dev/null || true; sleep 2
    if [ "$i" = "1" ] && label_has "$expmark"; then
      # The marked answer with its explanation: a different screen from the
      # unmarked question, and the one that shows the app teaching rather than
      # asking.
      echo "$expmark" >> "$OUT/markers.used"
      capture_now "${tag}_answered" "$expmark"
    fi
    # After a marked answer the button says Next; while it still says Check,
    # nothing was marked, so the option tap did not land and it is tried again
    # rather than walking on to a Next that does not exist.
    for _round in 1 2 3; do
      dump_ui
      label_has "$check" || break
      echo "  question $i: still unmarked after Check (round $_round); tapping the option again"
      tap_option >/dev/null 2>&1 || true
      sleep 1
      tap_label "$check" >/dev/null || true; sleep 2
    done
    # After Check the explanation panel pushes Next below the fold, so a tap
    # that cannot see it never finds it: the same fault the nclexrn harness
    # fixed with a scroll before the Next tap.
    _found=0
    for _try in 1 2 3 4 5 6; do
      read -r _sw _sh < <(screen_size); timeout 60 adb shell input swipe $((_sw/2)) $((_sh*4/5)) $((_sw/2)) $((_sh*9/20)) 300 < /dev/null; sleep 2
      if tap_label "$next" >/dev/null; then _found=1; break; fi
      dump_ui
      if label_has "$finish"; then break; fi
    done
    if [ "$_found" = "0" ]; then
      tap_label "$finish" >/dev/null || {
        timeout 60 adb exec-out screencap -p > "$OUT/rejected/SESSION_AFTER_Q${i}_$tag.png" 2>/dev/null
        cp "$OUT/ui.xml" "$OUT/rejected/SESSION_AFTER_Q${i}_$tag.xml" 2>/dev/null
        echo "::error::$tag: no next control after question $i (screen: $(labels | tr '\n' '|' | cut -c1-200)); the screen is kept as rejected/SESSION_AFTER_Q${i}_$tag.png"
        BAD=$((BAD+1)); break; }
    fi
    sleep 2
  done
  # The score screen. It exists only if the walk answered the whole session and
  # tapped Finish, which is why QUESTIONS defaults to the room's own size: a
  # session ended early has no result screen to shoot.
  dump_ui && if label_has "$resmark"; then
    echo "$resmark" >> "$OUT/markers.used"
    capture_now "${tag}_results" "$resmark"
  fi
  # The session's own numbers, logged before any frame: this is what makes the
  # stats frame checkable against what the run actually did.
  # Out of the session first: run 51462140650 tapped the option correctly and
  # then looked for the stats tab from inside the session, where no tab exists.
  back_to_shell || echo "  session: could not get back to a tabbed screen"
  case "$lang" in
    ar) board_nav="اللوحة" ;;
    es) board_nav="Tablero" ;;
    *) board_nav="Board" ;;
  esac
  tap_label "$board_nav" || { echo "::error::$tag: no board tab"; BAD=$((BAD+1)); return 1; }
  sleep 2; settle
  tap_label "$stats_nav" || { echo "::error::$tag: no stats icon"; BAD=$((BAD+1)); return 1; }
  sleep 3; settle
  sleep 2
  dump_ui && echo "  stats screen: $(labels | tr '\n' '|' | cut -c1-240)"
  echo "$stats_mark" >> "$OUT/markers.used"
  capture_now "${tag}_stats" "$stats_mark"
  tap_label "$review_nav" || { echo "::error::$tag: no review tab"; BAD=$((BAD+1)); return 1; }
  sleep 2
  dump_ui && echo "  review screen: $(labels | tr '\n' '|' | cut -c1-240)"
  echo "$review_mark" >> "$OUT/markers.used"
  capture_now "${tag}_review" "$review_mark"
}

# An install that fails must stop the run. `adbq` ends in `|| echo`, so its exit
# status is always 0: on 2026-12-26 the tablet job installed nothing ("failed to
# stat ... app-debug.apk: No such file or directory") and every frame after it
# failed with "Activity class does not exist", which reads like an app that will
# not launch rather than an APK that was never there.
if [ ! -s "$APK" ]; then
  echo "::error::no APK at $APK - the build step and this script disagree about which file to install"
  exit 1
fi
if ! timeout 180 adb install -r "$APK" < /dev/null 2>&1 | tee /tmp/install.log | grep -q '^Success'; then
  echo "::error::install failed: $(tail -3 /tmp/install.log | tr '\n' ' ')"
  exit 1
fi
echo "installed $APK"
quiet_network
# The launcher is the process that ANRs on this image and its dialog is what the
# last run photographed. Nothing here presses HOME - every screen is opened with
# am start - so the launcher is stopped once and not needed again.
adbq shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
gate_selftest || BAD=$((BAD+1))

# A paywall proof is a different job from a capture: it renders the screen and
# stops, and none of its output may enter a set.
if [ "${PROOF:-}" = "paywall" ]; then
  for L in ${LANGS//,/ }; do
    for S in ${SIZES//,/ }; do
      PX="${S%%:*}"; DPI="${S##*:}"
      adbq shell wm size "$PX" >/dev/null 2>&1
      adbq shell wm density "$DPI" >/dev/null 2>&1
      sleep 3
      hide_system_bars
      kill_taskbar
      proof_paywall "$L" "$PX"
    done
  done
  restore_system_bars
  echo "done, failures=$BAD"
  [ "$BAD" = "0" ] || exit 1
  exit 0
fi
adbq shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adbq shell settings put secure anr_show_background 0 >/dev/null 2>&1

for L in ${LANGS//,/ }; do
  for S in ${SIZES//,/ }; do
    PX="${S%%:*}"; DPI="${S##*:}"
    adbq shell wm size "$PX" >/dev/null 2>&1
    adbq shell wm density "$DPI" >/dev/null 2>&1
    sleep 3
    hide_system_bars
    kill_taskbar
    while IFS='|' read -r route m_en m_ar m_es; do
      [ -z "${route:-}" ] && continue
      case "$L" in
        en) marker="$m_en" ;;
        ar) marker="$m_ar" ;;
        es) marker="$m_es" ;;
        *)  marker="$m_en" ;;
      esac
      case "$route" in
        /stats|/review) continue ;;   # shot from the session walk below
      esac
      echo "$marker" >> "$OUT/markers.used"
      shot_route "$L" "$PX" "$route" "$marker" || true
    done <<< "$ROUTES"
    session_frames "$L" "$PX"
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
restore_system_bars
echo "done, failures=$BAD"
[ "$BAD" = "0" ] || exit 1
