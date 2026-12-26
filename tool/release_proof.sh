#!/usr/bin/env bash
# Release-build proof on an emulator, driving the real first-run path:
# clean install, onboarding, disclaimer, first paywall (+discount close),
# home banner above the slim bottom bar, native ad in Practice, rewarded
# entry on Home, app-open on resume, interstitial after a finished quiz,
# settings, launcher icon, then a 2nd and 3rd launch on the same install
# (force-stop only, storage never cleared) proving the app reopens with
# its saved state and no crash. The emulator is a Google test device, so
# the app's real ad units serve labelled test creatives; the shipped APK
# carries no test unit ids. Real prices must be visible on the paywall
# and on the discount offer; a missing price is a proof failure, never
# replaced by a fake offer.
set -uo pipefail
PKG=com.roidnet.pmpprep
OUT=release-shots
mkdir -p "$OUT"
FAIL=0
APK="${APK:-build/app/outputs/flutter-apk/app-release.apk}"

shot() { local f="$OUT/$1.png"; for i in 1 2; do timeout 20 adb exec-out screencap -p > "$f" 2>/dev/null; [ -s "$f" ] && break; sleep 2; done; [ -s "$f" ] || { echo "::error::screencap wrote nothing for $1 after two attempts; this lane's evidence would be missing that frame"; exit 1; }; echo "captured $1"; }
log_has() { timeout 20 adb logcat -d 2>/dev/null | grep -q "$1"; }
wait_log() {
  local pat="$1" secs="$2" label="$3" i
  for i in $(seq 1 "$secs"); do
    if log_has "$pat"; then echo "OK: $label"; return 0; fi
    sleep 1
  done
  echo "::error::missing log '$pat' ($label)"; FAIL=1; return 1
}
dump_ui() {
  local i
  rm -f "$OUT/ui.xml"
  for i in 1; do
    # uiautomator dump can hang forever with ad WebViews on screen;
    # bound every dump so the proof can never stall on it.
    timeout 20 adb shell rm -f /sdcard/ui.xml >/dev/null 2>&1 || true
    timeout 25 adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    timeout 20 adb pull /sdcard/ui.xml "$OUT/ui.xml" >/dev/null 2>&1 || true
    if [ -s "$OUT/ui.xml" ] && grep -q "$PKG" "$OUT/ui.xml"; then return 0; fi
    sleep 2
  done
  return 1
}
tap_xy() { echo "tap xy $1 $2"; timeout 20 adb shell input tap "$1" "$2" || true; sleep 3; }
# Tap centre of first node whose text/content-desc contains $1 (exact-ish).
tap_text() {
  local needle="$1" xy
  dump_ui
  xy=$(python3 - "$needle" <<'PY'
import re,sys
needle=sys.argv[1]
try:
    xml=open('release-shots/ui.xml',encoding='utf8',errors='replace').read()
except OSError:
    xml=''
for node in re.findall(r'<node [^>]*>', xml):
    label = ''
    for attr in ('text', 'content-desc'):
        m = re.search(attr + r'="([^"]*)"', node)
        if m:
            label += m.group(1) + ' '
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if b and needle.lower() in label.lower():
        x=(int(b.group(1))+int(b.group(3)))//2; y=(int(b.group(2))+int(b.group(4)))//2
        print(x,y); break
PY
)
  if [ -z "$xy" ]; then echo "tap_text MISS: $needle"; return 1; fi
  echo "tap '$needle' at $xy"; timeout 20 adb shell input tap $xy; sleep 3; return 0
}
# Tap an answer choice: the second long text block (the first is the
# question itself), so layout changes cannot break the tap.
tap_choice() {
  dump_ui
  local xy
  xy=$(python3 - <<'PYEOF'
import re
xml = open('release-shots/ui.xml', encoding='utf8', errors='replace').read()
cands = []
for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
    t = m.group(1)
    x1, y1, x2, y2 = map(int, m.groups()[1:])
    if len(t) >= 12 and y1 > 650 and y2 < 2050 and (x2 - x1) > 400:
        cands.append((y1, (x1 + x2) // 2, (y1 + y2) // 2))
cands.sort()
if len(cands) >= 2:
    print(cands[1][1], cands[1][2])
elif cands:
    print(cands[0][1], cands[0][2])
PYEOF
)
  if [ -z "$xy" ]; then echo "tap_choice MISS"; return 1; fi
  echo "tap choice at $xy"; timeout 20 adb shell input tap $xy; sleep 2; return 0
}
close_ad() {
  for xy in "1010 90" "1030 70" "60 90" "1010 160"; do timeout 20 adb shell input tap $xy || true; sleep 2; done
  timeout 20 adb shell input keyevent KEYCODE_BACK || true; sleep 2
}

# Real store prices visible on the current screen (UI dump text), e.g. $9.99.
check_prices() {
  local label="$1"
  dump_ui; cp "$OUT/ui.xml" "$OUT/ui_prices_$label.xml" || true
  if grep -qE '\$[0-9]+\.[0-9]{2}' "$OUT/ui_prices_$label.xml"; then
    echo "OK: real prices shown ($label): $(grep -oE '\$[0-9]+\.[0-9]{2}' "$OUT/ui_prices_$label.xml" | sort -u | tr '\n' ' ')"
    return 0
  fi
  echo "::error::no real prices shown ($label)"
  timeout 20 adb logcat -d 2>/dev/null | grep -E 'Billing:' | tail -5 || true
  FAIL=1; return 1
}
# Relaunch the same install without clearing storage and prove it opens
# on the saved home state. A cold app-open ad or the 2nd-open review
# prompt may appear; dismiss whatever is in front, then require the
# main tabs.
relaunch() {
  local n="$1"
  echo "relaunch $n: force-stop only, storage kept"
  timeout 20 adb shell am force-stop "$PKG" || true
  sleep 2
  timeout 30 adb shell am start -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
  wait_log "Launch: open=$n" 30 "launch $n reached Dart" || true
  sleep 12
  shot "16_launch$n"
  dump_ui; cp "$OUT/ui.xml" "$OUT/ui_launch$n.xml" || true
  if ! grep -qE '(text|content-desc)="(Board|Tasks|Exam|Review|Settings)' "$OUT/ui_launch$n.xml"; then
    echo "launch $n: main tabs not in front (app-open ad or review prompt?); dismissing"
    close_ad
    sleep 3
    shot "16_launch${n}_after_dismiss"
    dump_ui; cp "$OUT/ui.xml" "$OUT/ui_launch$n.xml" || true
  fi
  if grep -qE '(text|content-desc)="(Board|Tasks|Exam|Review|Settings)' "$OUT/ui_launch$n.xml"; then
    echo "OK: launch $n opened on saved home state, no onboarding, no crash"
  else
    echo "::error::launch $n did not open on the home tabs"
    FAIL=1
  fi
  if timeout 20 adb shell pidof "$PKG" >/dev/null 2>&1; then
    echo "OK: launch $n process alive"
  else
    echo "::error::launch $n process not alive"
    FAIL=1
  fi
}

timeout 20 adb shell settings put global hide_error_dialogs 1 || true
timeout 20 adb shell settings put global window_animation_scale 0 || true
timeout 20 adb shell settings put global transition_animation_scale 0 || true
timeout 20 adb shell settings put global animator_duration_scale 0 || true
timeout 60 adb uninstall "$PKG" >/dev/null 2>&1 || true
timeout 180 adb install "$APK" || { echo "::error::install failed"; exit 1; }
echo "installed; devices:"; timeout 20 adb devices || true
(timeout 240 adb logcat > "$OUT/logcat_live.txt" 2>&1 &)
timeout 20 adb logcat -c || true
timeout 30 adb shell am start -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
sleep 10
echo "after launch wait; devices:"; timeout 20 adb devices || true
tail -n 60 "$OUT/logcat_live.txt" 2>/dev/null || true
alive=0; for i in 1 2 3; do if timeout 20 adb shell getprop sys.boot_completed >/dev/null 2>&1; then alive=1; break; fi; echo "device check $i failed"; sleep 5; done
if [ "$alive" -ne 1 ]; then
  echo "device check failed; restarting adb server and retrying"
  adb kill-server >/dev/null 2>&1 || true
  timeout 60 adb wait-for-device || true
  timeout 20 adb devices || true
  if ! timeout 20 adb shell getprop sys.boot_completed >/dev/null 2>&1; then echo "::error::emulator device disappeared after launch"; exit 1; fi
  timeout 30 adb shell am start -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
  sleep 8
fi
shot 01_onboarding
# Onboarding: Continue x3 then Build my plan (tolerate fewer pages).
for i in 1 2 3 4; do tap_xy 885 2250; done
sleep 3
shot 02_disclaimer
tap_text "I understand" || tap_xy 540 1885
sleep 6
shot 03_first_paywall
timeout 20 adb logcat -d 2>/dev/null | grep -E 'Billing:|AdsInit:' | tail -20 || true
check_prices paywall || true
# Close first paywall (X top-left) -> discount offer with real prices.
tap_xy 70 190
shot 04_after_close_discount_or_home
dump_ui; cp "$OUT/ui.xml" "$OUT/ui_after_close.xml" || true
if grep -qi 'discount' "$OUT/ui_after_close.xml"; then
  echo "OK: discount offer shown"
  check_prices discount || true
  tap_xy 70 190
else
  echo "::error::discount offer not shown after closing first paywall"
  FAIL=1
fi
shot 05_home
wait_log "AdsInit: ready" 60 "ads SDK ready" || true
wait_log "AdsInit: banner loaded" 90 "banner loaded" || true
sleep 3
shot 06_home_banner_above_nav
dump_ui; cp "$OUT/ui.xml" "$OUT/ui_home.xml" || true
grep -oE 'text="(Board|Tasks|Exam|Review|Settings)"[^>]*bounds="\[[0-9,]+\]\[[0-9,]+\]"' "$OUT/ui_home.xml" || true
# Rewarded entry on the board (visible before free quota ends): scroll
# to the rewarded task card, open the locked sheet, tap watch-ad.
timeout 20 adb shell input swipe 540 1700 540 700 400; sleep 2
shot 06b_board_scrolled
# Tap the rewarded card itself (opens the locked sheet), then tap the
# sheet's watch-ad button. Two taps: card first, button second.
tap_text "Watch an ad" || tap_xy 540 1095
sleep 2
shot 06c_locked_sheet
tap_text "Watch an ad" || tap_xy 540 1930
if true; then
  wait_log "AdsInit: rewarded shown" 60 "rewarded shown" || true
  sleep 3; shot 07_rewarded_shown
  wait_log "AdsInit: rewarded earned" 60 "rewarded earned (+10)" || true
  shot 08_rewarded_after
  close_ad
  wait_log "AdsInit: rewarded dismissed" 30 "rewarded dismissed" || true
else
  echo "::error::rewarded entry not found in Practice"; FAIL=1
fi
shot 09_home_after_rewarded
# Native ad in Practice list.
tap_xy 113 2280
tap_xy 324 2280
sleep 2
for i in 1 2 3 4; do timeout 20 adb shell input swipe 540 1800 540 500 400; sleep 2; done
wait_log "AdsInit: native loaded" 90 "native loaded" || true
sleep 3
shot 10_practice_native
wait_log "AdsInit: native shown" 30 "native impression (labelled ad on screen)" || true
# Settings (WhatsApp button, no number as text).
tap_xy 961 2280
sleep 3
timeout 20 adb shell input swipe 540 1800 540 600 400; sleep 2
shot 11_settings
dump_ui; cp "$OUT/ui.xml" "$OUT/ui_settings.xml" || true
if grep -qE '905510185488|963933025098' "$OUT/ui_settings.xml"; then echo "::error::phone number shown as text"; FAIL=1; else echo "OK: no phone number as text"; fi
# App-open on resume after a real background stay.
tap_xy 113 2280
timeout 20 adb shell input keyevent KEYCODE_HOME; sleep 20
timeout 30 adb shell am start -W -n "$PKG/.MainActivity" >/dev/null 2>&1 || true
wait_log "AdsInit: appopen shown" 60 "app-open shown on resume" || true
sleep 3; shot 12_appopen_resume
close_ad
# Interstitial at a natural break: finish a Random 20 quiz, leave results.
tap_xy 70 190
tap_xy 113 2280
tap_xy 324 2280
sleep 2
for i in 1 2 3; do timeout 20 adb shell input swipe 540 700 540 1800 400; sleep 1; done
shot 12a_tasks_top
tap_xy 540 420
if true; then
  shot 12b_quiz_start
  dump_ui; cp "$OUT/ui.xml" "$OUT/ui_quiz.xml" || true
  if grep -q 'Question 1' "$OUT/ui_quiz.xml"; then echo "OK: free question opened"; else echo "::error::quiz did not open a question"; FAIL=1; fi
  # Coordinate taps only: first choice card, then the full-width
  # Check/Next/Finish bottom button twice. UI dumps in this loop
  # stalled earlier runs for tens of minutes.
  for q in $(seq 1 45); do
    timeout 20 adb shell input tap 540 930; sleep 1; timeout 20 adb shell input tap 540 1120; sleep 2
    timeout 20 adb shell input tap 540 2230; sleep 2
    if [ "$q" -eq 1 ]; then shot 12c_answer_explanation; timeout 20 adb shell input swipe 540 1800 540 700 400; sleep 2; shot 12d_why_each_option; fi
    timeout 20 adb shell input tap 540 2230; sleep 2
  done
  shot 13_results
  wait_log "AdsInit: interstitial shown" 45 "interstitial shown" || true
  sleep 3; shot 14_interstitial_shown
  close_ad
else
  echo "::error::Random 20 entry not found"; FAIL=1
fi
# 2nd and 3rd launch on the same install, storage never cleared.
# The 2nd open is where the review prompt and a cold app-open ad live.
relaunch 2
relaunch 3
# Launcher icon: app drawer, then the system app-info page which shows
# the real launcher icon and name together.
timeout 20 adb shell input keyevent KEYCODE_HOME; sleep 3
timeout 20 adb shell monkey -p com.google.android.apps.nexuslauncher -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || true
sleep 2
timeout 20 adb shell input swipe 540 2000 540 800 400; sleep 3
shot 15_launcher
timeout 20 adb shell am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d "package:$PKG" >/dev/null 2>&1 || true
sleep 4
shot 15b_app_info_icon
dump_ui; cp "$OUT/ui.xml" "$OUT/ui_app_info.xml" || true
if grep -q 'PMP Prep' "$OUT/ui_app_info.xml"; then echo "OK: app-info shows PMP Prep with its icon"; else echo "::error::app-info does not show PMP Prep"; FAIL=1; fi
timeout 30 adb logcat -d > "$OUT/logcat.txt" 2>&1 || true
grep -E 'AdsInit:|Billing:|Launch:' "$OUT/logcat.txt" | tail -40 || true
if grep -q 'FATAL EXCEPTION' "$OUT/logcat.txt"; then echo "::error::FATAL EXCEPTION"; FAIL=1; fi
ls -la "$OUT"
if [ "$FAIL" -ne 0 ]; then echo "RESULT RELEASE-PROOF FAILED"; exit 1; fi
echo "RESULT RELEASE-PROOF PASS"
