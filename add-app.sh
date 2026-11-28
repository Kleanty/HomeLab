#!/usr/bin/env bash
# Adds an optional app to Dockge (--list shows the catalog): sudo bash /srv/homelab/tools/add-app.sh <jellyfin|vaultwarden|nextcloud|open-webui|paperless-ngx|immich>
# It creates /srv/homelab/compose/<app> (with its .env) but does NOT start it; open Dockge and press Start when you are ready.
set -Eeuo pipefail
BASE=/srv/homelab
APP="${1:-}"
HL_LANG="$(head -c 2 /etc/homelab-installer/lang 2>/dev/null || true)"; case "$HL_LANG" in tr|en) ;; *) HL_LANG=en ;; esac
T() { if [[ "$HL_LANG" == tr ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
if [[ "$APP" == "" || "$APP" == "--list" ]]; then
  CAT="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
  for F in "$CAT/templates/catalog.txt" "$CAT/../templates/catalog.txt" "$BASE/templates/catalog.txt"; do [[ -f "$F" ]] && break; done
  echo "$(T 'Eklenebilir uygulamalar (id, port, yaklaşık RAM):' 'Apps you can add (id, port, approx. RAM):')"
  grep -v '^#' "$F" | awk -F'|' -v tr="$([[ $HL_LANG == tr ]] && echo 1 || echo 0)" '{printf "  %-14s :%-5s ~%-5s MB  %s\n",$1,$2,$3,(tr==1?$4:$5)}'
  echo "$(T 'Eklemek için: sudo bash /srv/homelab/tools/add-app.sh <id>' 'To add one: sudo bash /srv/homelab/tools/add-app.sh <id>')"
  exit 0
fi
[[ $EUID -eq 0 ]] || { echo "$(T 'root gerekir: sudo bash add-app.sh <uygulama>' 'root is required: sudo bash add-app.sh <app>')" >&2; exit 1; }
case "$APP" in jellyfin|vaultwarden|nextcloud|open-webui|paperless-ngx|immich) ;; *)
  echo "$(T 'Kullanım' 'Usage'): sudo bash add-app.sh <jellyfin|vaultwarden|nextcloud|open-webui|paperless-ngx|immich>" >&2; exit 1 ;; esac
DEST="$BASE/compose/$APP"
[[ ! -e "$DEST" ]] || { echo "$(T "$DEST zaten var; üzerine yazılmadı." "$DEST already exists; nothing was overwritten.")" >&2; exit 1; }
[[ -d "$BASE/compose" ]] || { echo "$(T 'HomeLab kurulu değil (önce KUR.sh).' 'HomeLab is not installed (run KUR.sh first).')" >&2; exit 1; }
HL_TZ="$(timedatectl show -p Timezone --value 2>/dev/null || true)"; [[ "$HL_TZ" =~ ^[A-Za-z0-9_+/-]+$ ]] || HL_TZ=UTC
SERVER_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
secret() { head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24; }
HERE="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
SRC=""
for D in "$HERE/templates/$APP" "$HERE/../templates/$APP" "$BASE/templates/$APP"; do [[ -d "$D" ]] && { SRC="$D"; break; }; done
[[ -n "$SRC" || $APP == immich ]] || { echo "$(T 'Şablon bulunamadı.' 'Template not found.')" >&2; exit 1; }
install -d -m 0750 "$DEST"
trap 'rm -rf "$DEST"' ERR
if [[ $APP == immich ]]; then
  # Immich changes its compose file with every release, so the file of the current release is downloaded as its docs require.
  REL=https://github.com/immich-app/immich/releases/latest/download
  curl -fsSL "$REL/docker-compose.yml" -o "$DEST/compose.yaml"
  curl -fsSL "$REL/example.env" -o "$DEST/.env"
  sed -i -e "s|^UPLOAD_LOCATION=.*|UPLOAD_LOCATION=$BASE/data/immich/library|" \
         -e "s|^DB_DATA_LOCATION=.*|DB_DATA_LOCATION=$BASE/appdata/immich/postgres|" \
         -e "s|^DB_PASSWORD=.*|DB_PASSWORD=$(secret)|" "$DEST/.env"
  grep -q '^TZ=' "$DEST/.env" && sed -i "s|^TZ=.*|TZ=$HL_TZ|" "$DEST/.env" || sed -i "s|^# *TZ=.*|TZ=$HL_TZ|" "$DEST/.env"
  install -d "$BASE/data/immich/library" "$BASE/appdata/immich/postgres"
  PORT=2283
else
  cp "$SRC/compose.yaml" "$DEST/compose.yaml"
  {
    echo "TZ=$HL_TZ"
    echo "APPDATA=$BASE/appdata"
    echo "DATA=$BASE/data"
    echo "MEDIA=$BASE/data/media"
    echo "SERVER_IP=$SERVER_IP"
    if [[ $APP == paperless-ngx ]]; then
      echo "PAPERLESS_SECRET_KEY=$(secret)$(secret)"
      echo "PAPERLESS_ADMIN_USER=admin"; echo "PAPERLESS_ADMIN_PASSWORD=$(secret)"
    fi
    if [[ $APP == nextcloud ]]; then
      echo "DB_PASSWORD=$(secret)"; echo "DB_ROOT_PASSWORD=$(secret)"
      echo "NC_ADMIN_USER=admin"; echo "NC_ADMIN_PASSWORD=$(secret)"
    fi
  } > "$DEST/.env"
  install -d "$BASE/appdata/$APP" "$BASE/data/media"
  [[ $APP != nextcloud ]] || install -d "$BASE/data/nextcloud"
  [[ $APP != paperless-ngx ]] || install -d "$BASE/data/paperless"/{media,consume,export}
  case "$APP" in jellyfin) PORT=8096 ;; vaultwarden) PORT=8222 ;; nextcloud) PORT=8082 ;; open-webui) PORT=3010 ;; paperless-ngx) PORT=8010 ;; esac
fi
chmod 0600 "$DEST/.env"
docker compose -f "$DEST/compose.yaml" --env-file "$DEST/.env" config -q
trap - ERR
echo "$(T "$APP eklendi (başlatılmadı): Dockge > $APP > Start." "$APP was added (not started): Dockge > $APP > Start.")"
[[ $APP == vaultwarden ]] || echo "$(T "Adres: http://${SERVER_IP:-SUNUCU}:$PORT" "Address: http://${SERVER_IP:-SERVER}:$PORT")"
[[ $APP != nextcloud ]] || echo "$(T "Nextcloud yönetici: admin / $(sed -n 's/^NC_ADMIN_PASSWORD=//p' "$DEST/.env")  (aynı bilgi: $DEST/.env)" "Nextcloud admin: admin / $(sed -n 's/^NC_ADMIN_PASSWORD=//p' "$DEST/.env")  (also in $DEST/.env)")"
[[ $APP != paperless-ngx ]] || echo "$(T "Paperless yönetici: admin / $(sed -n 's/^PAPERLESS_ADMIN_PASSWORD=//p' "$DEST/.env")  Taranan dosyaları $BASE/data/paperless/consume klasörüne bırak." "Paperless admin: admin / $(sed -n 's/^PAPERLESS_ADMIN_PASSWORD=//p' "$DEST/.env")  Drop files to import into $BASE/data/paperless/consume.")"
[[ $APP != vaultwarden ]] || echo "$(T 'HTTPS için: sudo bash /srv/homelab/tools/https.sh 8222 ; hesabını açınca compose.yaml içinde SIGNUPS_ALLOWED değerini false yap.' 'For HTTPS: sudo bash /srv/homelab/tools/https.sh 8222 ; once your account exists, set SIGNUPS_ALLOWED to false in compose.yaml.')"
[[ $APP != open-webui ]] || echo "$(T 'Önce "ai" yığınını (Ollama) başlat; açılışta oluşan ai_default ağı gerekir.' 'Start the "ai" stack (Ollama) first; it creates the ai_default network that is needed.')"
