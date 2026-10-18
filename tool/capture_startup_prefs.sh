#!/usr/bin/env bash
# Read a Release app's test data on the disposable CI emulator. Debug signing
# does not make run-as available; never enable debuggable on the Release APK.
set -euo pipefail

output=${1:?Usage: capture_startup_prefs.sh OUTPUT_XML}
if [[ "$(adb shell getprop ro.kernel.qemu | tr -d '\r')" != "1" ]]; then
  echo 'prefs capture: refusing access outside an Android emulator' >&2
  exit 1
fi

adb root > /dev/null
timeout 30s adb wait-for-device
# adb root can return success even when adbd cannot run as root.
if [[ "$(adb shell id -u | tr -d '\r')" != "0" ]]; then
  echo 'prefs capture: emulator adbd is not root; data was not inspected' >&2
  exit 1
fi

temporary=$(mktemp "${output}.XXXXXX")
trap 'rm -f "$temporary"' EXIT
# shell v2 preserves the remote exit status and separates stderr; exec-out
# does not provide those guarantees. -T disables PTY newline conversion.
if ! adb shell -T cat \
  /data/user/0/com.coldice.xushi/shared_prefs/FlutterSharedPreferences.xml \
  > "$temporary"; then
  echo 'prefs capture: read failed; no preferences snapshot published' >&2
  exit 1
fi
mv -- "$temporary" "$output"
