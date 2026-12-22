#!/usr/bin/env bash
# Nightly backup of the vault clone (including Git history) as a dated .tar.gz.
# Old backups older than BACKUP_KEEP_DAYS are removed. Settings in .env.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
[ -f "$here/.env" ] && . "$here/.env"
: "${REPO_DIR:?REPO_DIR fehlt in .env}" "${BACKUP_DIR:?BACKUP_DIR fehlt in .env}"
[ -d "$BACKUP_DIR" ] || { echo "Sicherungsziel fehlt oder nicht eingebunden: $BACKUP_DIR" >&2; exit 1; }
file="$BACKUP_DIR/vault-$(date +%F).tar.gz"
tar -czf "$file.part" -C "$(dirname "$REPO_DIR")" "$(basename "$REPO_DIR")"
mv "$file.part" "$file"
find "$BACKUP_DIR" -name 'vault-*.tar.gz' -mtime +"${BACKUP_KEEP_DAYS:-30}" -delete
echo "Sicherung: $file ($(du -h "$file" | cut -f1))"
