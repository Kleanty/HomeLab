# Backup and restore

HomeLab uses [Restic](https://restic.net): encrypted, deduplicated snapshots. Set it up once with
`sudo bash /srv/homelab/tools/setup-restic-backup.sh`.

## Where the backup can go

| Target | What you need |
|---|---|
| External disk on this computer | A disk mounted at a fixed place at boot (UUID entry in `/etc/fstab`). The tool refuses the system disk and `/srv/homelab`. |
| NAS or another computer (SFTP) | An SSH user on it. The tool creates a key (`/etc/restic/sftp-key`), shows you the public key to add to that user's `authorized_keys`, shows the NAS fingerprint for you to compare, and only then connects. |

A backup on the same disk as the system gives no protection against that disk failing.

## What is backed up

`/srv/homelab` (Compose files, app data, shared folders), `/etc/ssh`, Samba, Docker and Fail2ban configuration, `/etc/fstab`,
`/etc/hosts`, `/etc/hostname`, APT sources and the owner's `~/.ssh`. SQLite databases are copied with `sqlite3 .backup` first, so
the copy is consistent even while the app runs. Daily at about 03:15; 14 daily, 8 weekly and 12 monthly snapshots are kept.
Not covered: the Home Assistant OS virtual machine disk (use its own backup, `sudo homelab-haos backup`), and MariaDB/PostgreSQL
databases of optional apps (Nextcloud, Immich) are saved as their raw data folders: stop the app before a restore.

## Updating one app safely

`sudo bash /srv/homelab/tools/app-update.sh <stack>` (list: `--list`) first checks that the backup repository can be reached, then
stops the app, backs up its Compose folder and its data under `/srv/homelab/appdata` (snapshot tags `app-update`, `app:<stack>`),
pulls the new images and starts it again. If the backup or the download fails the app is started again as it was; if the new
version does not run properly the command says so and prints how to restore the old data. Without a configured backup it
refuses (add `--no-backup` only on purpose). A weekly check (`homelab-update-check`) downloads newer images and notifies you
once; it never restarts an app.

## Is the backup restorable? (automatic test)

Every month, and whenever you start it, `homelab-restic-restore-test` restores a real file and up to three SQLite copies from the
latest snapshot into a temporary folder, compares the file with what the snapshot holds and runs `PRAGMA integrity_check` on the
databases. The result is kept in `/var/lib/homelab-restic/restore-test.status` and a failure (or no passing test for 45 days) shows
up as an alert in the phone panel.

```bash
sudo systemctl start homelab-restic-restore-test.service      # run it now
sudo cat /var/lib/homelab-restic/restore-test.status          # epoch|ok or fail|message
```

The weekly `restic check --read-data-subset=5%` also verifies part of the stored data every week.

## Restoring

```bash
sudo bash -c 'set -a; . /etc/restic/homelab.env; set +a; restic snapshots'
# one file or folder, to a safe place first:
sudo bash -c 'set -a; . /etc/restic/homelab.env; set +a; restic restore latest --target /tmp/restore --include /srv/homelab/data/documents'
```

Restore to `/tmp/restore` first, look at it, then copy back what you need. Restoring straight over `/` is possible
(`--target /`) but replaces files: stop the Docker stacks first (`docker compose ... down`).

### New computer

1. Install the OS, run `KUR.sh`, but skip Restic when asked.
2. Put the Restic password and the target back (`/etc/restic/homelab-password`, `/etc/restic/homelab.env`; for SFTP also
   `/etc/restic/sftp-key`, `known_hosts` and `/etc/ssh/ssh_config.d/homelab-restic.conf`, or run the setup tool again and answer
   with the same NAS).
3. `restic restore latest --target /` for `/srv/homelab`, then start the stacks from Dockge.

## The password

The repository password is in `/etc/restic/homelab-password` (root only). **Keep a second copy in a password manager.**
If it is lost the backup cannot be opened and nobody can recover it. The SFTP key is not a secret you need to keep for restores:
a new key can be added to the NAS at any time.
