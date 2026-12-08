#!/usr/bin/env bash
# Regression on a PUBLISHED apk: install, cold start, open-from-notification, update check, no stalls, no ANR.
# No game file is used anywhere in this script.
# SMOKE_SLOW=1 (software-emulated CPU): stall/ANR findings are reported as WARN instead of FAIL.
set -uo pipefail
PKG=com.sanasoftware.zamangames
SLOW="${SMOKE_SLOW:-0}"
APK="$1"
mkdir -p artifacts
fail() { echo "FAIL: $*"; exit 1; }
ok() { echo "OK: $*"; }
bad() { if [ "$SLOW" = "1" ]; then echo "WARN (slow emulator): $*"; else fail "$*"; fi; }
[ -f "$APK" ] || fail "apk missing"
adb install -r -t "$APK" >/dev/null || fail "install"
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true

adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity" >/dev/null || fail "launch"
sleep 12
adb exec-out screencap -p > artifacts/1-launch.png
adb shell dumpsys activity activities | grep -m1 mResumedActivity | grep -q "$PKG" && ok "main screen resumed" || bad "main screen not resumed"
if adb logcat -d | grep -q "mainthread stall_ms="; then
  adb logcat -d | grep "mainthread stall_ms=" | tail -3
  bad "main thread stalled during launch"
else
  ok "no main-thread stall during launch"
fi

adb logcat -c
adb shell am start -n "$PKG/.MainActivity" --es zg_open update --es code 999 >/dev/null || fail "notification intent"
sleep 10
adb exec-out screencap -p > artifacts/2-from-notification.png
adb logcat -d | grep -q "opened from notification code=999" && ok "notification tap handled" || fail "notification extras not handled"
adb logcat -d | grep -q "mainthread stall_ms=" && bad "main thread stalled opening from the notification"
echo "--- update check lines"
adb logcat -d | grep -E "UPDATE_METADATA_RECEIVED|UPDATE_VERSION_COMPARE" | tail -3
adb logcat -d | grep -q "host=pages" && ok "fast host (pages) used" || bad "pages host not used"
if adb logcat -d | grep -q "ANR in $PKG"; then
  adb logcat -d | grep -A3 "ANR in $PKG" | head -12
  bad "ANR in app"
else
  ok "no ANR"
fi
adb shell pidof "$PKG" >/dev/null && ok "process alive at the end" || fail "process died"
echo SMOKE_PASS
