# Changelog

## Unreleased
- `add-app.sh --list` prints the app catalog (`templates/catalog.txt`); adding an app = one line + `templates/<id>/compose.yaml`.
- Installer now points users to the Releases page for the signed APK.

## 0.9.28

- Added: support for Ubuntu 24.04 and Debian 12/13 next to Linux Mint 22.x (the installer checks the system; only Mint 22.x has been tested on hardware).
- Added: **light profile** (default on computers with 8 GB RAM or less, or 2 cores): Ollama and n8n are not started.
- Added: optional app templates for Dockge (Jellyfin, Vaultwarden, Nextcloud, Open WebUI, Immich) with `add-app.sh`; nothing starts until you press Start.
- Added: Restic target on a NAS or another computer (SFTP with a key and a checked fingerprint).
- Added: monthly **restore test** (real restore, file compare, SQLite integrity check), reported in the panel's alerts.
- Added: agent updates keep the previous version and **roll back automatically** if the new agent crashes 3 times in a row.
- Added: `app-update.sh`: update one app with an automatic backup of it first (and a safe restart if anything fails).
- Added: weekly check for newer app images with one notification per new update (`homelab-update-check`).
- Added: weekly image security scan with Trivy; only findings that have a fix are reported (`homelab-image-scan`).
- Added: Paperless-ngx template for `add-app.sh`.
- Added: `https.sh`: HTTPS for an app inside your Tailscale network (no domain, nothing opened to the internet).
- Added: narrow sudoers rule to start a backup or a restore test.
- Added: automatic sign-in at boot (LightDM) for monitor-less RustDesk.
- Changed: the container time zone is the computer's own instead of a fixed one.
- Removed: the 11 "Control Deck" widgets and their agent code, the trackpad endpoint, dead widgets and unused page templates.
- Removed: all languages except English and Turkish.

Earlier versions: see the GitHub releases.
