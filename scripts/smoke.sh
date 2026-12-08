#!/usr/bin/env bash
# Regression on a PUBLISHED apk: install, cold start, open-from-notification, update check, no stalls, no ANR.
# No game file is used anywhere in this script.
set -uo pipefail
PKG=com.sanasoftware.zamangames
APK="$1"
mkdir -p artifacts
fail() { echo "FAIL: $*"; exit 1; }
ok() { echo "OK: $*"; }
[ -f "$APK" ] || fail "apk missing"
adb install -r -t "$APK" >/dev/null || fail "install"
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS 2>/dev/null || true

adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity" >/dev/null || fail "launch"
sleep 12
adb exec-out screencap -p > artifacts/1-launch.png
adb shell dumpsys activity activities | grep -m1 mResumedActivity | grep -q "$PKG" && ok "main screen resumed" || fail "main screen not resumed"
adb logcat -d | grep -q "mainthread stall_ms=" && fail "main thread stalled during launch"

adb logcat -c
adb shell am start -n "$PKG/.MainActivity" --es zg_open update --es code 999 >/dev/null || fail "notification intent"
sleep 10
adb exec-out screencap -p > artifacts/2-from-notification.png
adb logcat -d | grep -q "opened from notification code=999" && ok "notification tap handled" || fail "notification extras not handled"
adb logcat -d | grep -q "mainthread stall_ms=" && fail "main thread stalled opening from the notification"
adb logcat -d | grep -E "UPDATE_METADATA_RECEIVED|UPDATE_VERSION_COMPARE" | tail -3
adb logcat -d | grep -q "host=pages" && ok "fast host (pages) used"
adb logcat -d | grep -q "ANR in $PKG" && fail "ANR in app"
adb shell pidof "$PKG" >/dev/null && ok "process alive at the end" || fail "process died"
echo SMOKE_PASS
