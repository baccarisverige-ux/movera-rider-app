#!/usr/bin/env sh
# v0.18.201 (contract.json#sentryTest.dsnCheck; owner 2026-12-04, Rules plan/sentry-check-2026-12-04.md):
# trims SENTRY_DSN (spaces, tabs, line breaks) and fails unless it is a Sentry ingest DSN. Usage:
#   sh tool/check_sentry_dsn.sh release   # an empty DSN fails (except on a pull request: no secrets there)
#   sh tool/check_sentry_dsn.sh test      # an empty DSN is allowed; a non-empty one must still match
# The DSN is never printed.
set -eu
mode="${1:-test}"
dsn="$(printf '%s' "${SENTRY_DSN:-}" | tr -d '[:space:]')"
if [ -z "$dsn" ]; then
  if [ "$mode" = release ] && [ "${GITHUB_EVENT_NAME:-}" != pull_request ]; then
    echo "SENTRY_DSN is empty: a release build needs the Sentry DSN (contract.json#sentryTest.dsnCheck)." >&2
    exit 1
  fi
  echo "SENTRY_DSN is empty: no Sentry in this build."
  exit 0
fi
if ! printf '%s\n' "$dsn" | grep -Eq '^https://[0-9a-f]{32}@o[0-9]+\.ingest\.(de\.)?sentry\.io/[0-9]+$'; then
  echo "SENTRY_DSN is not a Sentry ingest DSN (https://<32 hex key>@o<org>.ingest[.de].sentry.io/<project>); the value is not printed." >&2
  exit 1
fi
echo "SENTRY_DSN ok (trimmed; not printed)."
