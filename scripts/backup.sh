#!/usr/bin/env bash
set -euo pipefail

# Backup SQL-Ledger app config, users, templates, spool, and PostgreSQL DB.
# Run as root or a user with postgres/read access.
#
# Env opsional:
#   NAS_DIR=/mnt/nas-db-sql/full    salin backup ke mount NAS/share ini
#   NAS_REQUIRED=0                  1 = gagal jika NAS tidak aktif/gagal salin
#   NAS_KEEP_DAYS=30                retensi folder backup di NAS
#   NAS_KEEP_COUNT=1                simpan N backup terbaru di NAS (override days)

APP_DIR="${APP_DIR:-/sql-ledger}"
DB_NAME="${DB_NAME:-ledger}"
DB_USER="${DB_USER:-sql-ledger}"
OUT_DIR="${OUT_DIR:-/var/backups/sql-ledger}"
KEEP_DAYS="${KEEP_DAYS:-14}"
KEEP_COUNT="${KEEP_COUNT:-}"
TS="$(date +%Y%m%d-%H%M%S)"
DEST="$OUT_DIR/$TS"
NAS_DIR="${NAS_DIR:-/mnt/nas-db-sql/full}"
NAS_REQUIRED="${NAS_REQUIRED:-0}"
NAS_KEEP_DAYS="${NAS_KEEP_DAYS:-30}"
NAS_KEEP_COUNT="${NAS_KEEP_COUNT:-1}"

mkdir -p "$DEST"
cd "$APP_DIR"

# DB dump (custom format). Jalankan dari / agar user postgres tidak
# mencoba mengakses direktori kerja pemanggil (mis. /home/ubuntu).
( cd / && sudo -u postgres pg_dump -Fc "$DB_NAME" ) > "$DEST/${DB_NAME}.dump"

# App/config backup. users/ contains credentials - keep backup private.
# Termasuk kode (bin, SL), tampilan (css, js, locale, images), dan skrip
# root *.pl agar restore mengembalikan perubahan tampilan juga.
tar -czf "$DEST/sql-ledger-app.tar.gz" \
  --exclude='.git' \
  --exclude='*.log' \
  --exclude='*.bak' \
  --exclude='*.bak[0-9]*' \
  --exclude='users/*.active' \
  sql-ledger.conf users templates spool menu.ini config scripts sql \
  bin SL css js locale images \
  *.pl index.html favicon.ico

# Cron backup: file sistem /etc/cron.d dan crontab root (format lama).
mkdir -p "$DEST/cron"
if crontab -u root -l > "$DEST/cron/root.crontab" 2>/dev/null; then
  :
else
  rm -f "$DEST/cron/root.crontab"
fi
for cron_file in /etc/cron.d/sql-ledger-*; do
  [[ -f "$cron_file" ]] || continue
  cp -a "$cron_file" "$DEST/cron/"
done

# Salin opsional ke NAS/share yang sudah di-mount.
# NAS_DIR bisa mount point atau subfolder di dalam mount point aktif.
if [[ -n "$NAS_DIR" ]]; then
  nas_mount=""
  if command -v findmnt >/dev/null 2>&1; then
    nas_mount="$(findmnt -T "$NAS_DIR" -n -o TARGET 2>/dev/null || true)"
  fi
  if [[ -z "$nas_mount" ]] && mountpoint -q "$NAS_DIR"; then
    nas_mount="$NAS_DIR"
  fi
  if [[ -z "$nas_mount" ]]; then
    echo "PERINGATAN: NAS_DIR tidak berada di mount point aktif: $NAS_DIR" >&2
    [[ "$NAS_REQUIRED" == "1" ]] && exit 1
  else
    mkdir -p "$NAS_DIR"
    nas_dest="$NAS_DIR/$(basename "$DEST")"
    if mkdir -p "$nas_dest" && cp -a "$DEST"/. "$nas_dest"/; then
      echo "OK NAS -> $nas_dest"
      if [[ -n "$NAS_KEEP_COUNT" && "$NAS_KEEP_COUNT" =~ ^[0-9]+$ && "$NAS_KEEP_COUNT" -gt 0 ]]; then
        mapfile -t nas_old < <(ls -1dt "$NAS_DIR"/*/ 2>/dev/null | tail -n +"$((NAS_KEEP_COUNT + 1))")
        for d in "${nas_old[@]}"; do
          [[ "${d%/}" == "$nas_dest" ]] && continue
          rm -rf "$d"
        done
      else
        find "$NAS_DIR" -mindepth 1 -maxdepth 1 -type d -mtime +"$NAS_KEEP_DAYS" \
          -exec rm -rf {} + 2>/dev/null || true
      fi
    else
      echo "PERINGATAN: gagal menyalin backup ke NAS: $NAS_DIR" >&2
      [[ "$NAS_REQUIRED" == "1" ]] && exit 1
    fi
  fi
fi

# Retensi lokal.
if [[ -n "$KEEP_COUNT" && "$KEEP_COUNT" =~ ^[0-9]+$ && "$KEEP_COUNT" -gt 0 ]]; then
  mapfile -t old_local < <(ls -1dt "$OUT_DIR"/*/ 2>/dev/null | tail -n +"$((KEEP_COUNT + 1))")
  for d in "${old_local[@]}"; do
    [[ "${d%/}" == "$DEST" ]] && continue
    # hanya hapus folder backup timestamp, jangan hapus db/ dll.
    [[ "$(basename "${d%/}")" =~ ^[0-9]{8}-[0-9]{6}$ ]] || continue
    rm -rf "$d"
  done
else
  find "$OUT_DIR" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" \
    -exec rm -rf {} +
fi

chmod -R go-rwx "$DEST"
[[ -n "$NAS_DIR" && -d "${nas_dest:-}" ]] && chmod -R go-rwx "$nas_dest" 2>/dev/null || true
echo "Backup created: $DEST"
