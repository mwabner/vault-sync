#!/usr/bin/env bash
# End-to-end test of sync.sh with a local "GitHub" (bare repo). Needs only git, python3, flock.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
fail() { echo "FEHLER: $*"; exit 1; }

git init -q --bare -b main "$tmp/github.git"
git clone -q "$tmp/github.git" "$tmp/server" 2>/dev/null
git clone -q "$tmp/github.git" "$tmp/laptop" 2>/dev/null
mkdir "$tmp/server/vault"; echo a > "$tmp/server/vault/a.md"
cp "$here/sync.sh" "$here/nfc_names.py" "$tmp/"
echo "REPO_DIR=$tmp/server
VAULT_SUBDIR=vault" > "$tmp/.env"
run() { bash "$tmp/sync.sh"; }

# 1. local change goes to GitHub
run >/dev/null || fail "erster Lauf"
git -C "$tmp/laptop" pull -q origin main && [ -f "$tmp/laptop/vault/a.md" ] || fail "nicht gepusht"

# 2. change on GitHub + other change on server -> both kept
echo b > "$tmp/laptop/vault/b.md"; git -C "$tmp/laptop" add -A; git -C "$tmp/laptop" commit -qm b; git -C "$tmp/laptop" push -q
echo c > "$tmp/server/vault/c.md"
run >/dev/null || fail "Zusammenführen"
[ -f "$tmp/server/vault/b.md" ] && [ -f "$tmp/server/vault/c.md" ] || fail "Änderung verloren"

# 3. NFD name is stored as NFC
nfd=$(python3 -c 'import unicodedata;print(unicodedata.normalize("NFD","Übersicht.md"))')
nfc=$(python3 -c 'import unicodedata;print(unicodedata.normalize("NFC","Übersicht.md"))')
echo u > "$tmp/server/vault/$nfd"
run >/dev/null || fail "NFC-Lauf"
git -C "$tmp/server" ls-files -z vault | tr '\0' '\n' | grep -qx "vault/$nfc" || fail "nicht als NFC gespeichert"

# 4. same line changed on both sides -> exit 1, nothing lost
git -C "$tmp/laptop" pull -q origin main
echo laptop > "$tmp/laptop/vault/a.md"; git -C "$tmp/laptop" commit -qam x; git -C "$tmp/laptop" push -q
echo server > "$tmp/server/vault/a.md"
if run >/dev/null 2>&1; then fail "Konflikt nicht erkannt"; fi
[ "$(git -C "$tmp/server" show HEAD:vault/a.md)" = server ] || fail "Serverstand verloren"
[ -z "$(ls "$tmp/server/.git" | grep -i rebase || true)" ] || fail "Rebase hängt"

echo "OK: alle 4 Sync-Tests bestanden"
