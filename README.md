# vault-sync

[![tests](https://github.com/mwabner/vault-sync/actions/workflows/tests.yml/badge.svg)](https://github.com/mwabner/vault-sync/actions/workflows/tests.yml)

Sync an Obsidian vault between iPhone, Mac and your own server – with a full Git history on GitHub.
No iCloud, no paid sync, no complicated plugin setup.

```
  iPhone ─┐                                   ┌─ GitHub (history, backup, AI agents)
          ├── WebDAV ── your server ── Git ───┤
  Mac ────┘                                   └─ NAS (nightly .tar.gz backup)
```

**Why this exists.** Obsidian sync plugins are powerful, but setting them up on a phone is painful:
long forms, tokens, cryptic errors. Here the phone needs exactly one plugin and you fill in four fields once
on the Mac – the phone just scans a QR code. Everything clever happens on the server, where you can see it,
test it and fix it.

> 🇩🇪 **Kurz auf Deutsch:** Ein kleiner WebDAV-Server auf deinem Heimserver ist die einzige Sync-Stelle für
> iPhone und Mac. Ein Skript sichert alle paar Minuten jede Änderung in Git und gleicht mit GitHub ab.
> Am Handy wird nur ein QR-Code gescannt. Anleitung unten, Schritt für Schritt.

---

## What you need

| Where | What |
|---|---|
| Server (Linux, e.g. ZimaOS, Debian, Unraid) | Docker, `git`, `python3`, `flock` (no openssl needed) |
| GitHub | a **private** repository for your notes, and a deploy key with write access |
| Phone and Mac | Obsidian + the community plugin **Remotely Save** |
| Away from home | a VPN into your home network (WireGuard, Tailscale, your NAS's VPN app). The WebDAV server is never exposed to the internet. |

## How it works (in one minute)

1. **WebDAV container** (`compose.yml`) – serves only the notes folder of a Git clone. Phone and Mac read and write here.
2. **`sync.sh`** – runs every minute on the server:
   1. renames Apple-style file names to the standard form (see *Umlauts* below),
   2. commits every change,
   3. fetches GitHub and puts the server's commit on top,
   4. pushes.

   If the same line was changed in two places, it **stops and changes nothing**. You fix it once, by hand.
3. **`backup.sh`** – once a night, a dated `.tar.gz` of the whole clone (including history) to your NAS.

Nothing is ever force-pushed or deleted to "make it work".

---

## Setup

### 1. Server: clone your notes

```bash
git clone git@github.com:YOU/your-notes.git /srv/vault-repo
```

Use a deploy key with write access for this one repository (GitHub → repository → Settings → Deploy keys).

### 2. Server: get vault-sync and fill in `.env`

```bash
git clone https://github.com/YOU/vault-sync.git /srv/vault-sync
cd /srv/vault-sync
cp .env.example .env
chmod 600 .env
nano .env
```

Then create the WebDAV password. It prints the password once; the server only keeps a bcrypt hash:

```bash
./set-password.sh
```

Every line in `.env.example` is explained there. The important ones:

- `REPO_DIR` – the clone from step 1
- `VAULT_SUBDIR` – folder inside the clone that holds the notes (empty if the notes are at the top)
- `VAULT_NAME` – **exactly** the name of the vault in Obsidian, on every device. Remotely Save stores a vault in a folder with its name; the server offers the notes under that name, so the plugin needs no extra settings.
- `BIND_IP` – your server's **LAN** address. Never `0.0.0.0` on a machine reachable from the internet.
- `WEBDAV_USER` – any name, e.g. `obsidian`
- `FILE_UID`, `FILE_GID` – owner of the note files (`stat -c '%u %g' /srv/vault-repo`)

### 3. Server: start WebDAV and test it

```bash
docker compose up -d
. ./.env && curl -s -o /dev/null -w "%{http_code}\n" -u "$WEBDAV_USER:$WEBDAV_PASSWORD" -X PROPFIND -H "Depth: 1" "http://$BIND_IP:$WEBDAV_PORT/"
```

It must print `207`. `000` means the container is not running: `docker compose logs webdav`.

### 4. Server: run the sync every minute

Run it once by hand first:

```bash
/srv/vault-sync/sync.sh
```

Then schedule it – pick **one**:

- **cron:** `* * * * * /srv/vault-sync/sync.sh >> /srv/vault-sync/logs/sync.log 2>&1` (every minute; a run without changes takes under a second)
- **Cronicle / any job runner:** a shell job with `/srv/vault-sync/sync.sh`, every 5 minutes. A red job means: read the last lines of its log.
- **Backup:** `30 3 * * * /srv/vault-sync/backup.sh`

### Optional: get a push message when the sync stops

`check.sh` sends a message to your phone via [ntfy](https://ntfy.sh) when the last successful sync is older than 15 minutes – at most once an hour, and once more when it works again.

1. Install the **ntfy** app (iOS/Android) and subscribe to a topic with a secret name, e.g. the output of `python3 -c "import secrets;print('vault-sync-'+secrets.token_hex(8))"`. Anyone who knows the name can read the messages, so keep it secret.
2. Put the same name into `.env` as `NTFY_TOPIC=`.
3. cron, every 15 minutes: `*/15 * * * * /srv/vault-sync/check.sh`
4. Test it once: `touch -d '-1 hour' /srv/vault-sync/.last-ok && /srv/vault-sync/check.sh` – the phone should ring; the next sync clears it again.

### 5. Mac: connect Obsidian (once)

0. Create a new, **empty** vault named exactly like `VAULT_NAME`, stored locally (not in iCloud).
1. Obsidian → Settings → Community plugins → Browse → **Remotely Save** → Install → Enable.
2. Remotely Save settings:
   - **Remote service:** WebDAV
   - **Server address:** `http://BIND_IP:8090/`
   - **Username / Password:** from `.env`
   - **Auth type:** basic
3. Click **Check connectivity** → must say *Great! The webdav server can be accessed.*
4. **Schedule for auto run:** every minute. **Run once on start-up:** on. **Sync on save:** on.
5. Click the sync icon (circle with arrows, in the narrow bar on the far left) once and wait until it is done.
   Don't see it? Press **Cmd+P**, type `remotely`, choose *Remotely Save: start sync*. To show the icon:
   Settings → Appearance → *Ribbon menu configuration* → **Manage** → tick Remotely Save.

> Turn **off** any other sync for this vault (iCloud folder, Obsidian Sync, Obsidian Git).
> Two syncs at the same time is the most common cause of lost or doubled notes.

### 6. iPhone: scan, done

1. Create an **empty** vault in Obsidian named exactly like `VAULT_NAME`. Store it *on this iPhone*, not in iCloud.
2. Install and enable **Remotely Save** (same as on the Mac).
3. On the **Mac**: Remotely Save settings → *Import and Export Settings* → export the **WebDAV part** (not *basic*) → a QR code appears.
   Exporting the general part only gives "URL not supported" on the phone.
4. On the **iPhone**: scan it with the normal camera app, tap the link, confirm in Obsidian.
5. Tap the sync icon. Done.

The QR code contains the password. Don't photograph it or share it.

No luck with the QR code? Type the five fields on the phone instead (Remote service WebDAV, server address, username, password, auth type *basic*) – copy the password on the Mac, Universal Clipboard pastes it on the iPhone.

---

## Umlauts and other accents

macOS and iOS often store `Übersicht.md` as `U` + `¨` (called NFD); Linux and Git store `Ü` (called NFC).
For Git these are two different files, and you end up with twins.
`nfc_names.py` renames every NFD name to NFC before each commit. If both forms already exist, it renames
nothing, prints the path, and the sync stops so you can merge the two files by hand.
Twin *folders* are merged automatically, as long as no file exists in both.

## When something goes wrong

| Message | Meaning | What to do |
|---|---|---|
| `CONFLICT: the same lines …` | The same lines were changed on the server and on GitHub. Nothing was overwritten. | `cd $REPO_DIR && git status`, merge the file, `git add`, `git commit`, run `sync.sh` again. |
| `Both spellings exist …` | A note exists as NFC *and* NFD. | Compare the two files, keep one, delete the other, run `sync.sh` again. |
| `GitHub not reachable` | Network or key problem. Your changes are safe on the server. | Check `ssh -T git@github.com`. The next run catches up. |
| `Push failed or took too long` | The connection to GitHub stalled, or GitHub rejected the push. Your commits are safe on the server. | Usually nothing: the next run pushes again. If it keeps coming, check `ssh -T git@github.com`; for a very slow line raise `GIT_TIMEOUT`. |
| Obsidian syncs, but nothing arrives on the server | See what the plugin really sends. | `WEBDAV_DEBUG=true docker compose up -d`, sync once, `docker compose logs webdav \| grep -E 'PUT\|MKCOL\|DELETE'`. Switch back with `docker compose up -d`. |
| Phone: *Network error*, Mac works | CORS or VPN. | Are you on the VPN? Is `webdav.yml` unchanged? |
| `Refusing to run as uid …` | `sync.sh` was started as another user than the repository owner (typically `sudo`). | Run it from the owner's crontab, never with `sudo`. |
| `Files in .git not owned by uid …` | An earlier run as root left root-owned files behind. | Run the `chown` command shown in the message, once. |
| `Permission denied` on `$REPO_DIR` | A parent folder is not accessible (e.g. another app resets its folder to `700`). | Keep the repository outside other apps' data folders and mount it into them instead. |
| Files on the server belong to the wrong user | `FILE_UID`/`FILE_GID` don't match. | `chown -R UID:GID $REPO_DIR` and fix `.env`. |

## Limits

- **Same note, two devices, both offline:** Remotely Save (free version) keeps the version that syncs last; the other is lost on the devices. Anything that reached the server before is still in the Git history. Keep the window small: *Sync on save* on, *auto run* every minute, *sync on start-up* on, and run `sync.sh` every minute.
- Away from home the phone syncs only with the VPN on. Notes stay editable offline and sync later.

## Tests

```bash
python3 -m unittest discover -s tests   # file-name normalisation
bash tests/test_sync.sh                 # full sync against a local fake GitHub
```

The sync test covers: first push, changes on both sides, NFD names, and a real conflict (must stop and keep both versions).

## Security

- WebDAV listens on your LAN address only. Use a VPN from outside.
- `.env` holds the WebDAV password: `chmod 600`, never committed (`.gitignore`).
- The notes repository on GitHub should be private.
- The WebDAV container runs as the file owner, not as root.

## Status

In daily use since December 2026: one vault, a Mac, an iPhone, a home server running ZimaOS and an AI agent that writes into its own folder.
Built AI-assisted with Claude Code; design, review and testing by the author.

## License

MIT, see `LICENSE`.
