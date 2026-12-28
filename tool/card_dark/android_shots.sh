#!/usr/bin/env bash
# Rider 177 (PRIORITY.md T8): pictures of the card box on an Android
# emulator, light and dark. Used only by .github/workflows/card-dark-shots.yml.
# Usage: android_shots.sh <tag>
set -uo pipefail
TAG="$1"; APP=com.movera.rider
mkdir -p shots
fail=0
for look in light dark; do
  if [ "$look" = dark ]; then adb shell cmd uimode night yes; else adb shell cmd uimode night no; fi
  sleep 3
  adb uninstall $APP >/dev/null 2>&1 || true
  log="shots/$TAG-android-$look-flutter.log"
  ( flutter test integration_test/card_dark/card_dark_shots_test.dart -d emulator-5554 > "$log" 2>&1; echo "EXIT $?" >> "$log" ) &
  fp=$!; seen=""
  while kill -0 $fp 2>/dev/null; do
    for f in $(adb shell run-as $APP find /data/data/$APP -name 'card_shot_*' 2>/dev/null | tr -d '\r'); do
      s="${f##*/card_shot_}"
      case " $seen " in *" $s "*) continue;; esac
      if [ "$s" = typed ]; then
        read -r _ _ px py < <(adb shell run-as $APP cat "$f" | tr -d '\r')
        adb shell input swipe "$px" "$py" "$px" "$py" 150; sleep 2
        adb shell input text 4242424242424242; sleep 1
        adb shell input text 1234; sleep 1
        adb shell input text 123
      fi
      sleep 2
      adb exec-out screencap -p > "shots/$TAG-android-$look-$s.png" && echo "shot $TAG android $look $s"
      adb shell "run-as $APP sh -c 'echo ok > ${f%/*}/card_ack_$s'"; seen="$seen $s"
    done
    sleep 1
  done
  grep -E 'CARD_DARK|EXIT' "$log" || true; grep -v '^\s*$' "$log" | tail -25
  grep -qE 'EXIT 0' "$log" || fail=1
done
adb shell cmd uimode night no || true
exit $fail
