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

# Run only as the owner of the repository. A run as root (e.g. via sudo) leaves root-owned
# files in .git, and every later run as the normal user fails with "Permission denied".
owner="$(stat -c %u "$REPO_DIR/.git")"
if [ "$(id -u)" != "$owner" ]; then
    echo "Refusing to run as uid $(id -u): $REPO_DIR belongs to uid $owner. Run as that user, not with sudo." >&2
    exit 1
fi
foreign="$(find "$REPO_DIR/.git" ! -user "$owner" 2>/dev/null | head -5)"
if [ -n "$foreign" ]; then
    echo "Files in .git not owned by uid $owner (fix with: sudo chown -R $owner $REPO_DIR/.git):" >&2
    echo "$foreign" >&2
    exit 1
fi

# only one run at a time
exec 9>"$REPO_DIR/.git/vault-sync.lock"
flock -n 9 || { echo "Already running, skipping this run."; exit 0; }

cd "$REPO_DIR"

# A dead connection must not hang the run: cron would not start the next one.
# SSH keepalive drops it after about a minute, "timeout" is the hard limit for everything else.
ssh_cmd="$(git config core.sshCommand || echo ssh)"
export GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-$ssh_cmd -o ConnectTimeout=20 -o ServerAliveInterval=15 -o ServerAliveCountMax=4}"
# 9>&- : a child that survives must not keep the lock
net() { timeout "${GIT_TIMEOUT:-120}" git "$@" 9>&-; }

python3 "$here/nfc_names.py" "$vault"

git add -A
if ! git diff --cached --quiet; then
    git commit -q -m "Sync vom Server $(date '+%Y-%m-%d %H:%M')"
    echo "Committed local changes."
fi

if ! net fetch -q origin; then
    echo "GitHub not reachable. Local changes are committed and will be pushed on the next run." >&2
    exit 1
fi
if git rev-parse -q --verify "origin/$branch" >/dev/null && ! git rebase -q "origin/$branch"; then
    git rebase --abort 2>/dev/null || true
    echo "CONFLICT: the same lines were changed on the server and on GitHub." >&2
    echo "Nothing was overwritten. See affected files with: git -C $REPO_DIR status" >&2
    exit 1
fi

if ! net push -q origin "HEAD:$branch"; then
    echo "Push failed or took too long. Local changes are committed and will be pushed on the next run." >&2
    exit 1
fi
echo "In sync with GitHub: $(git rev-parse --short HEAD)"
touch "$here/.last-ok"   # read by check.sh
