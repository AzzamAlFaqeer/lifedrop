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
# wait for the test to reach the walkthrough, then record
for i in $(seq 1 900); do
  grep -aq 'DEMO_START' logs/drive.log && break
  kill -0 "$drive_pid" 2>/dev/null || break
  sleep 1
done
seg=0
while kill -0 "$drive_pid" 2>/dev/null && ! grep -aq 'DEMO_END' logs/drive.log; do
  adb shell screenrecord --bit-rate 6000000 --time-limit 120 /sdcard/seg$seg.mp4 || true
  adb pull /sdcard/seg$seg.mp4 video/ || true
  seg=$((seg+1))
done
wait "$drive_pid"; code=$?
tail -n 30 logs/drive.log
adb logcat -d > logs/logcat.txt 2>&1 || true
ls -l video
exit $code
