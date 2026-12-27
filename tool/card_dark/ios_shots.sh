#!/usr/bin/env bash
# Rider 177 (PRIORITY.md T8): pictures of the card box on an iOS simulator,
# light and dark. Used only by .github/workflows/card-dark-shots.yml.
# Usage: ios_shots.sh <runtime id> <tag>
set -uo pipefail
RT="$1"; TAG="$2"; APP=com.movera.rider
mkdir -p shots
type_id="$(xcrun simctl list devicetypes -j | python3 -c '
import json,sys
want=["iPhone 17 Pro","iPhone 16 Pro","iPhone 17","iPhone 16"]
ds={d["name"]:d["identifier"] for d in json.load(sys.stdin)["devicetypes"]}
print(next((ds[w] for w in want if w in ds),""))')"
[ -n "$type_id" ] || { echo "::error::No iPhone device type"; exit 1; }
fail=0
for look in light dark; do
  udid="$(xcrun simctl create "card-$look" "$type_id" "$RT")"
  xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b
  xcrun simctl ui "$udid" appearance "$look"
  xcrun simctl status_bar "$udid" override --time 9:41 || true
  log="shots/$TAG-ios-$look-flutter.log"
  ( flutter test integration_test/card_dark/card_dark_shots_test.dart -d "$udid" > "$log" 2>&1; echo "EXIT $?" >> "$log" ) &
  fp=$!; seen=""
  while kill -0 $fp 2>/dev/null; do
    dir="$(xcrun simctl get_app_container "$udid" $APP data 2>/dev/null || true)"
    for f in "$dir"/tmp/card_shot_*; do
      [ -n "$dir" ] && [ -e "$f" ] || continue
      s="${f##*/card_shot_}"
      case " $seen " in *" $s "*) continue;; esac
      if [ "$s" = typed ]; then
        read -r x y _ _ < "$f"
        idb ui tap --udid "$udid" --duration 0.3 "$x" "$y" && sleep 2 \
          && idb ui text --udid "$udid" "4242424242424242" && sleep 1 \
          && idb ui text --udid "$udid" "1234" && sleep 1 \
          && idb ui text --udid "$udid" "123" || echo "::warning::idb could not type ($look)"
      fi
      sleep 2
      xcrun simctl io "$udid" screenshot "shots/$TAG-ios-$look-$s.png" && echo "shot $TAG ios $look $s"
      echo ok > "$dir/tmp/card_ack_$s"; seen="$seen $s"
    done
    sleep 1
  done
  grep -E 'CARD_DARK|EXIT' "$log" || true; grep -v '^\s*$' "$log" | tail -25
  grep -qE 'EXIT 0' "$log" || fail=1
  xcrun simctl shutdown "$udid" || true
done
exit $fail
