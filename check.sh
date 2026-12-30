#!/usr/bin/env bash
# Alarm per ntfy, wenn der letzte erfolgreiche Sync zu lange her ist. Per cron alle 15 Minuten.
# Alert via ntfy when the last successful sync is too old. Run from cron every 15 minutes.
#
#   NTFY_TOPIC        secret topic name (required), subscribe to it in the ntfy app
#   NTFY_URL          default https://ntfy.sh (or your own ntfy server)
#   ALERT_AFTER_MIN   default 15
#   TZ                time zone for the alert, e.g. Europe/Berlin (default: server time)
# At most one alert per hour; one "back to normal" message when sync works again.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
[ -f "$here/.env" ] && . "$here/.env"
: "${NTFY_TOPIC:?NTFY_TOPIC missing in .env}"
url="${NTFY_URL:-https://ntfy.sh}/$NTFY_TOPIC"
max="${ALERT_AFTER_MIN:-15}"
[ -n "${TZ:-}" ] && export TZ   # from .env: time zone for the time in the alert
stamp="$here/.last-ok"     # touched by sync.sh after every successful push
sent="$here/.last-alert"

notify() { curl -fsS -H "Title: $1" -H "Priority: $2" -H "Tags: $3" -d "$4" "$url" >/dev/null; }

if [ -f "$stamp" ] && [ -z "$(find "$stamp" -mmin +"$max")" ]; then
    if [ -f "$sent" ]; then
        notify "vault-sync: OK again" default white_check_mark "$(hostname): sync works again." && rm -f "$sent"
    fi
    exit 0
fi

[ -f "$sent" ] && [ -z "$(find "$sent" -mmin +60)" ] && exit 0
last="never"; [ -f "$stamp" ] && last="$(date -r "$stamp" '+%Y-%m-%d %H:%M %Z')"
reason="$(tail -3 "$here/logs/sync.log" 2>/dev/null | tr '\n' ' ' | cut -c1-300)"
notify "vault-sync: no sync since $last" high warning "$(hostname): ${reason:-see logs/sync.log}" && touch "$sent"
