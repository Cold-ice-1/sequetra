#!/usr/bin/env bash
# The emulator action runs each script input line in a separate shell.
# Keep this existing multi-line flow in one Bash process.
set -ex
mkdir -p check_out
boot_app () {
  adb shell am start -n com.coldice.xushi/.MainActivity \
    > "check_out/$1.start.log" 2>&1 || true
  sleep 18
  adb exec-out screencap -p > "check_out/$1.png" || true
  adb shell rm -f "/sdcard/startup-$1.ui.xml"
  adb shell uiautomator dump "/sdcard/startup-$1.ui.xml" > /dev/null
  adb pull "/sdcard/startup-$1.ui.xml" "check_out/$1.ui.xml" > /dev/null
  adb shell pidof com.coldice.xushi > "check_out/$1.pid" 2>&1 || true
}
adb logcat -c
adb install -r /tmp/old.apk
boot_app old
adb logcat -d > check_out/old.logcat.txt
adb logcat -c
adb install -r /tmp/new.apk
boot_app new
adb logcat -d > check_out/new.logcat.txt
bash tool/capture_startup_prefs.sh check_out/installed.prefs.xml \
  2> check_out/installed.prefs.stderr
adb logcat -c
adb install -r /tmp/new.apk
boot_app upgraded
adb logcat -d > check_out/upgraded.logcat.txt
bash tool/capture_startup_prefs.sh check_out/upgraded.prefs.xml \
  2> check_out/upgraded.prefs.stderr
adb shell am force-stop com.coldice.xushi
adb logcat -c
boot_app restarted
adb logcat -d > check_out/restarted.logcat.txt
adb shell input keyevent KEYCODE_HOME
sleep 2
adb exec-out screencap -p > check_out/launcher-home.png || true
adb shell input swipe 540 1600 540 600 300
sleep 2
adb exec-out screencap -p > check_out/launcher-drawer.png || true
ls -la check_out/
