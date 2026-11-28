#!/usr/bin/env bash
# Updates ONE app (a Compose stack in /srv/homelab/compose): backup first, then pull the new images and restart it.
# Usage: sudo bash /srv/homelab/tools/app-update.sh <stack> [--no-backup]     or     ... --list
# The app is stopped for the backup so its files are consistent. If the backup fails nothing is changed.
set -Eeuo pipefail
BASE=/srv/homelab
STATE=/var/lib/homelab-installer/updates-available
HL_LANG="$(head -c 2 /etc/homelab-installer/lang 2>/dev/null || true)"; case "$HL_LANG" in tr|en) ;; *) HL_LANG=en ;; esac
T() { if [[ "$HL_LANG" == tr ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
die() { echo "$*" >&2; exit 1; }
usage() { die "$(T 'Kullanım: sudo bash app-update.sh <yığın> [--no-backup]  |  --list' 'Usage: sudo bash app-update.sh <stack> [--no-backup]  |  --list')"; }
[[ $EUID -eq 0 ]] || die "$(T 'root gerekir: sudo bash app-update.sh ...' 'root is required: sudo bash app-update.sh ...')"

if [[ "${1:-}" == --list ]]; then
  for D in "$BASE"/compose/*/; do
    [[ -f "$D/compose.yaml" ]] || continue
    N="$(basename "$D")"; MARK=""
    grep -qx -- "$N" "$STATE" 2>/dev/null && MARK="   <- $(T 'güncelleme var' 'update available')"
    echo "$N$MARK"
  done
  exit 0
fi

STACK="${1:-}"; OPT="${2:-}"
[[ "$STACK" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || usage
[[ -z "$OPT" || "$OPT" == --no-backup ]] || usage
DIR="$BASE/compose/$STACK"; FILE="$DIR/compose.yaml"
[[ -f "$FILE" ]] || die "$(T "Yığın bulunamadı: $STACK (liste: app-update.sh --list)" "Stack not found: $STACK (list: app-update.sh --list)")"
DC=(docker compose -f "$FILE" --project-directory "$DIR")

# ---- 1. make sure a backup is possible BEFORE touching anything ----
DO_BACKUP=yes
if [[ "$OPT" == --no-backup ]]; then DO_BACKUP=no
elif [[ ! -f /etc/restic/homelab.env ]]; then
  die "$(T 'Yedekleme kurulu değil, güncelleme yapılmadı. Önce setup-restic-backup.sh çalıştır ya da bilerek --no-backup ekle.' 'Backup is not set up, nothing was updated. Run setup-restic-backup.sh first, or add --no-backup on purpose.')"
fi
if [[ $DO_BACKUP == yes ]]; then
  set -a; source /etc/restic/homelab.env; set +a
  restic snapshots --latest 1 --no-lock >/dev/null 2>&1 \
    || die "$(T 'Yedek deposuna ulaşılamadı (disk takılı mı, NAS açık mı?). Güncelleme yapılmadı.' 'The backup repository cannot be reached (is the disk attached, is the NAS on?). Nothing was updated.')"
  # the stack folder plus the app data it mounts from /srv/homelab/appdata (user files are covered by the nightly backup)
  mapfile -t PATHS < <("${DC[@]}" config --format json | python3 -c '
import json, sys
base, stack = sys.argv[1], sys.argv[2]
out = {stack}
for s in json.load(sys.stdin).get("services", {}).values():
    for v in s.get("volumes") or []:
        src = v.get("source", "")
        if v.get("type") == "bind" and src.startswith(base + "/appdata/"): out.add(src)
print("\n".join(sorted(out)))' "$BASE" "$DIR")
  EXISTING=(); for P in "${PATHS[@]}"; do [[ -e "$P" ]] && EXISTING+=("$P"); done
fi

# ---- 2. stop, back up, pull, start ----
STOPPED=0
trap '(( STOPPED )) && { "${DC[@]}" start >/dev/null 2>&1 || true; echo "$(T "Hata: uygulama eski haliyle yeniden başlatıldı." "Error: the app was started again as it was.")" >&2; }' EXIT
echo "$(T "$STACK durduruluyor..." "Stopping $STACK...")"
"${DC[@]}" stop >/dev/null; STOPPED=1
if [[ $DO_BACKUP == yes ]]; then
  echo "$(T 'Yedek alınıyor...' 'Backing up...')"
  restic backup -q --tag app-update --tag "app:$STACK" "${EXISTING[@]}" \
    || die "$(T 'Yedek alınamadı; güncelleme iptal edildi.' 'The backup failed; the update was cancelled.')"
fi
echo "$(T 'Yeni imajlar indiriliyor...' 'Pulling new images...')"
"${DC[@]}" pull -q --ignore-buildable 2>/dev/null || "${DC[@]}" pull -q \
  || die "$(T 'İmajlar indirilemedi; hiçbir şey değişmedi.' 'The images could not be pulled; nothing changed.')"
echo "$(T 'Başlatılıyor...' 'Starting...')"
"${DC[@]}" up -d --remove-orphans >/dev/null || die "$(T 'Başlatılamadı.' 'Could not start.')"
STOPPED=0

# ---- 3. health: no container restarting or failed, at least one running ----
OK=no
for _ in $(seq 1 12); do
  sleep 5
  mapfile -t ST < <("${DC[@]}" ps -aq | xargs -r docker inspect -f '{{.State.Status}}:{{.State.ExitCode}}')
  RUN=0; BAD=0
  for S in "${ST[@]}"; do
    case "$S" in running:*) RUN=$((RUN + 1)) ;; restarting:*|dead:*) BAD=$((BAD + 1)) ;; exited:0|created:*) ;; *) BAD=$((BAD + 1)) ;; esac
  done
  (( RUN > 0 && BAD == 0 )) && { OK=yes; break; }
done
if [[ $OK != yes ]]; then
  echo "$(T "$STACK güncellendi ama düzgün çalışmıyor. Dockge'dan günlüklere bak." "$STACK was updated but is not running properly. Check the logs in Dockge.")" >&2
  if [[ $DO_BACKUP == yes ]]; then
    echo "$(T "Eski veriyi geri getirmek için: restic snapshots --tag app:$STACK  (yığını durdurup restic restore ... --target /)" "To get the old data back: restic snapshots --tag app:$STACK  (stop the stack, then restic restore ... --target /)")" >&2
  fi
  exit 1
fi
[[ ! -f "$STATE" ]] || { grep -vx -- "$STACK" "$STATE" > "$STATE.new" || true; mv -f "$STATE.new" "$STATE"; }
echo "$(T "$STACK güncellendi ve çalışıyor." "$STACK is updated and running.")"
