#!/usr/bin/env bash
# Runs a build command. When it fails because a download was refused or broken (Maven's 429 "too many requests", a 5xx, no
# connection), it waits 2 minutes and runs it once more. Every other fault is red at once. (L-GRADLE-429, 2026-12-22)
# Use: bash tool/download_retry.sh flutter build apk --release ...
set -uo pipefail
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
"$@" 2>&1 | tee "$log"
code=${PIPESTATUS[0]}
if [ "$code" -ne 0 ] && grep -Eq "Could not (GET|HEAD) '|Received status code (429|5[0-9][0-9]) from server|Server returned HTTP response code: (429|5[0-9][0-9]) |Downloading from https://services\.gradle\.org.* failed" "$log"; then
  echo "::warning::A download was refused or broken. One more try in 2 minutes."
  sleep 120
  "$@"
  code=$?
fi
exit "$code"
