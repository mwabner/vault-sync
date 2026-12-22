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
: "${REPO_DIR:?REPO_DIR missing in .env}"
branch="${BRANCH:-main}"
vault="$REPO_DIR/${VAULT_SUBDIR:-}"

# only one run at a time
exec 9>"$REPO_DIR/.git/vault-sync.lock"
flock -n 9 || { echo "Already running, skipping this run."; exit 0; }

cd "$REPO_DIR"
python3 "$here/nfc_names.py" "$vault"

git add -A
if ! git diff --cached --quiet; then
    git commit -q -m "Sync vom Server $(date '+%Y-%m-%d %H:%M')"
    echo "Committed local changes."
fi

if ! git fetch -q origin; then
    echo "GitHub not reachable. Local changes are committed and will be pushed on the next run." >&2
    exit 1
fi
if git rev-parse -q --verify "origin/$branch" >/dev/null && ! git rebase -q "origin/$branch"; then
    git rebase --abort 2>/dev/null || true
    echo "CONFLICT: the same lines were changed on the server and on GitHub." >&2
    echo "Nothing was overwritten. See affected files with: git -C $REPO_DIR status" >&2
    exit 1
fi

git push -q origin "HEAD:$branch"
echo "In sync with GitHub: $(git rev-parse --short HEAD)"
