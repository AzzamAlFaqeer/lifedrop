# Runs inside the emulator job. Records the paced demo walkthrough with
# adb screenrecord (segments, since the tool caps each file at 3 minutes).
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p video logs
adb logcat -c || true
adb shell settings put system pointer_location 0 || true
adb shell settings put system show_touches 1 || true
flutter drive \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/demo_test.dart \
  --dart-define=SCREENCAP=none \
  --dart-define=API_BASE=http://10.0.2.2:3111 \
  -d emulator-5554 > logs/drive.log 2>&1 &
drive_pid=$!
# Record only while the app is on screen (not the launcher/boot), in 2-minute
# segments. Starts at the first app focus, stops when focus is gone for 5 s.
PKG="dev.lifedrop.lifedrop"
focused() { adb shell dumpsys window 2>/dev/null | grep -a 'mCurrentFocus' | grep -q "$PKG"; }
rm -f logs/rec.stop
(
  until focused || [ -f logs/rec.stop ]; do sleep 1; done
  seg=0
  while [ ! -f logs/rec.stop ]; do
    adb shell screenrecord --bit-rate 6000000 --time-limit 120 /sdcard/seg$seg.mp4 &
    sr=$!
    miss=0
    while kill -0 $sr 2>/dev/null; do
      if focused; then miss=0; else miss=$((miss+1)); fi
      if [ $miss -ge 5 ] && [ $seg -ge 0 ] && [ -f logs/seen.focus ]; then touch logs/rec.stop; adb shell pkill -2 screenrecord || true; fi
      focused && touch logs/seen.focus
      sleep 1
    done
    wait $sr || true
    sleep 1
    adb pull /sdcard/seg$seg.mp4 video/ || true
    seg=$((seg+1))
  done
) > logs/rec.log 2>&1 &
rec_pid=$!
while kill -0 "$drive_pid" 2>/dev/null; do sleep 2; done
touch logs/rec.stop; adb shell pkill -2 screenrecord || true; sleep 3; wait "$rec_pid" || true
wait "$drive_pid"; code=$?
tail -n 30 logs/drive.log
adb logcat -d > logs/logcat.txt 2>&1 || true
ls -l video
exit $code
