# Security

## Model

- Nothing is forwarded on the router. Remote access is **Tailscale**; RustDesk is for the screen. Do not open ports to the internet.
- The firewall (UFW) is on and allows only the local network, Tailscale and the virtual bridge of the Home Assistant VM. Docker
  publishes ports around UFW, so the `homelab-docker-lan-only` service filters the `DOCKER-USER` chain as well.
- HTTPS inside Tailscale: `sudo bash /srv/homelab/tools/https.sh <app port>` publishes an app with a valid certificate to your
  Tailscale network only (`tailscale serve`, never `funnel`), on port app port + 10000. Needs "HTTPS Certificates" enabled in the
  Tailscale admin console. No domain, no open router port.
- SSH: key-only login can be enabled with `harden-ssh.sh`; Fail2ban watches SSH. Samba allows the local network only.
- Security updates install automatically (`unattended-upgrades`, security origin only; Docker packages are held back).
- Phone panel: pairing with a QR code, TLS between phone and agent (port 8766, Wi-Fi/USB), settings page only on `127.0.0.1:8765`
  behind a login. No password or key is built into the APK or the repository.

## Privileges

- The agent runs as your user, never as root. It is a systemd *user* service.
- Narrow sudoers rules, nothing else: start/stop/restart/status of the Home Assistant VM (`/etc/sudoers.d/homelab-haos`) and starting
  the backup and the restore test (`/etc/sudoers.d/homelab-restic`). No general root shell, no arbitrary commands.
- Docker group = root on this computer. Anyone who can use `docker` can read every file. The installer adds your user to it so the
  panel can start/stop containers; know what that means.
- Automatic sign-in at boot (LightDM) is turned on so RustDesk shows the desktop without a monitor. Whoever stands at the machine
  gets the desktop. `KALDIR.sh` removes it. The RustDesk password is the same as the account password you chose; that is a convenience
  you accepted; change it in RustDesk > Settings > Security if you want them separate.

## Updates

The agent only installs releases from the repository's GitHub releases and checks the SHA-256 of the download first. The previous
version is kept until the new one has run healthily for a minute; if it crashes 3 times in a row the old files are put back
automatically (`app/rollback.log`) and that release is not installed again.

## Not covered (be aware)

- Single user, no roles and no two-factor login on the panel or on Dockge-level apps: protect them with Tailscale.
- Images use `latest`/`stable` tags (except pinned ones such as Scrutiny and MariaDB). A weekly scan (`homelab-image-scan`, Trivy run as a container from Docker Hub, off in the light profile) reports only HIGH/CRITICAL findings that have a fix. Trivy reads the images through the Docker socket (read-only mount; the Docker socket is root-equivalent, so you trust that image) and downloads its vulnerability database each week.
- The firewall hardening (UFW together with the Home Assistant VM and Docker) has not yet been verified on real hardware; check `sudo ufw status verbose` after the first install.

## Report a problem

Open a GitHub issue, or for a vulnerability use "Report a vulnerability" in the repository's Security tab.
