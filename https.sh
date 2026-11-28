#!/usr/bin/env bash
# HTTPS for an app, inside your Tailscale network only (nothing is opened to the internet, no domain needed).
# Usage: sudo bash /srv/homelab/tools/https.sh <app port>        e.g. 8222 -> https://<computer>.<tailnet>.ts.net:18222
#        sudo bash /srv/homelab/tools/https.sh off <app port>    |    sudo bash /srv/homelab/tools/https.sh list
# Needs: Tailscale logged in, and "HTTPS Certificates" enabled in the Tailscale admin console (DNS page).
set -Eeuo pipefail
HL_LANG="$(head -c 2 /etc/homelab-installer/lang 2>/dev/null || true)"; case "$HL_LANG" in tr|en) ;; *) HL_LANG=en ;; esac
T() { if [[ "$HL_LANG" == tr ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
die() { echo "$*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "$(T 'root gerekir: sudo bash https.sh ...' 'root is required: sudo bash https.sh ...')"
command -v tailscale >/dev/null || die "$(T 'Tailscale kurulu değil.' 'Tailscale is not installed.')"
ACTION=on; PORT="${1:-}"
case "$PORT" in
  list) tailscale serve status; exit 0 ;;
  off) ACTION=off; PORT="${2:-}" ;;
esac
[[ "$PORT" =~ ^[0-9]{2,5}$ ]] && (( PORT >= 1024 && PORT <= 55535 )) \
  || die "$(T 'Kullanım: https.sh <uygulama portu 1024-55535> | off <port> | list' 'Usage: https.sh <app port 1024-55535> | off <port> | list')"
HTTPS_PORT=$((PORT + 10000))
if [[ $ACTION == off ]]; then
  tailscale serve --https="$HTTPS_PORT" off
  echo "$(T "HTTPS kapatıldı (port $HTTPS_PORT)." "HTTPS turned off (port $HTTPS_PORT).")"; exit 0
fi
tailscale status >/dev/null 2>&1 || die "$(T 'Tailscale bağlı değil (sudo tailscale up).' 'Tailscale is not connected (sudo tailscale up).')"
(exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null \
  || die "$(T "127.0.0.1:$PORT üzerinde bir uygulama dinlemiyor; önce uygulamayı başlat." "Nothing is listening on 127.0.0.1:$PORT; start the app first.")"
# only the tailnet is served (tailscale serve); funnel, which would open it to the whole internet, is never used
tailscale serve --bg --https="$HTTPS_PORT" "http://127.0.0.1:$PORT" >/dev/null
NAME="$(tailscale status --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))')"
echo "$(T 'Hazır (yalnızca Tailscale ağında):' 'Ready (Tailscale network only):') https://$NAME:$HTTPS_PORT"
