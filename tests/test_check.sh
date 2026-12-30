#!/usr/bin/env bash
# check.sh with a fake curl: alert when old, once per hour, "OK again" after recovery.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
cp "$here/check.sh" "$tmp/"; echo "NTFY_TOPIC=test-topic" > "$tmp/.env"
mkdir "$tmp/bin"; printf '#!/bin/sh\necho "$@" >> %s/sent.log\n' "$tmp" > "$tmp/bin/curl"; chmod +x "$tmp/bin/curl"
run() { PATH="$tmp/bin:$PATH" bash "$tmp/check.sh"; }
count() { [ -f "$tmp/sent.log" ] && wc -l < "$tmp/sent.log" || echo 0; }

touch "$tmp/.last-ok"; run; [ "$(count)" -eq 0 ] || fail "alert although fresh"
touch -d '-30 minutes' "$tmp/.last-ok"; run; [ "$(count)" -eq 1 ] || fail "no alert when old"
grep -q "no sync since" "$tmp/sent.log" || fail "wrong alert text"
run; [ "$(count)" -eq 1 ] || fail "alert repeated within the hour"
touch -d '-61 minutes' "$tmp/.last-alert"; run; [ "$(count)" -eq 2 ] || fail "no repeat after an hour"
touch "$tmp/.last-ok"; run; [ "$(count)" -eq 3 ] || fail "no recovery message"
grep -q "OK again" "$tmp/sent.log" && [ ! -f "$tmp/.last-alert" ] || fail "recovery not recorded"
run; [ "$(count)" -eq 3 ] || fail "recovery sent twice"
# TZ from .env decides the time shown in the alert, with the zone name
echo "TZ=Europe/Berlin" >> "$tmp/.env"
rm -f "$tmp/.last-alert"; touch -d '2026-01-15 12:00 UTC' "$tmp/.last-ok"; : > "$tmp/sent.log"; run
grep -q "since 2026-01-15 13:00 CET" "$tmp/sent.log" || fail "alert not in the configured time zone"
echo "OK: all check tests passed"
