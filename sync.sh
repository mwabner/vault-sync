#!/usr/bin/env bash
# Sync the vault folder with GitHub. Run it every few minutes (cron, Cronicle, systemd timer).
#
# What it does, in this order:
#   1. Rename Apple-style (NFD) file names to NFC, so Git never sees twins.
#   2. Commit everything that changed on the server (from phone, Mac, Hermes ...).
#   3. Fetch GitHub and replay the local commit on top (git pull --rebase).
#   4. Push.
# If a step fails, nothing is forced: the script stops, prints why, and exits with 1.
#
# Settings come from .env next to this script (see .env.example).
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
[ -f "$here/.env" ] && . "$here/.env"
: "${REPO_DIR:?REPO_DIR fehlt in .env}"
branch="${BRANCH:-main}"
vault="$REPO_DIR/${VAULT_SUBDIR:-}"

# only one run at a time
exec 9>"$REPO_DIR/.git/vault-sync.lock"
flock -n 9 || { echo "Läuft bereits, dieser Lauf wird übersprungen."; exit 0; }

cd "$REPO_DIR"
python3 "$here/nfc_names.py" "$vault"

git add -A
if ! git diff --cached --quiet; then
    git commit -q -m "Sync vom Server $(date '+%Y-%m-%d %H:%M')"
    echo "Lokale Änderungen übernommen."
fi

if ! git fetch -q origin; then
    echo "GitHub nicht erreichbar. Lokale Änderungen sind committet und gehen beim nächsten Lauf mit." >&2
    exit 1
fi
if git rev-parse -q --verify "origin/$branch" >/dev/null && ! git rebase -q "origin/$branch"; then
    git rebase --abort 2>/dev/null || true
    echo "KONFLIKT: Dieselbe Stelle wurde auf dem Server und auf GitHub geändert." >&2
    echo "Nichts wurde überschrieben. Betroffene Dateien: git -C $REPO_DIR status" >&2
    exit 1
fi

git push -q origin "HEAD:$branch"
echo "Synchron mit GitHub: $(git rev-parse --short HEAD)"
