#!/usr/bin/env bash
# Create a new random WebDAV password and write it (plus its bcrypt hash) into .env.
# The plain password is what you type into Obsidian; the server only stores the hash.
# Afterwards: docker compose up -d
set -euo pipefail
cd "$(dirname "$0")"
[ -f .env ] || { echo ".env fehlt: cp .env.example .env" >&2; exit 1; }
password="$(python3 -c 'import secrets; print(secrets.token_hex(16))')"
hash="$(printf '%s\n' "$password" | docker run --rm -i ghcr.io/hacdias/webdav:latest bcrypt | tr -d '\r\n')"
case "$hash" in \$2*) hash="{bcrypt}$hash" ;; \{bcrypt\}*) ;; *) echo "Kein bcrypt-Hash erhalten: $hash" >&2; exit 1 ;; esac
sed -i "/^WEBDAV_PASSWORD=/d; /^WEBDAV_PASSWORD_HASH=/d" .env
# single quotes: neither bash nor docker compose may expand the $ signs in the hash
printf "WEBDAV_PASSWORD='%s'\nWEBDAV_PASSWORD_HASH='%s'\n" "$password" "$hash" >> .env
chmod 600 .env
echo "Neues WebDAV-Passwort (für Obsidian): $password"
