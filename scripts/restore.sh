#!/usr/bin/env bash
set -euo pipefail

# Restore SQL-Ledger backup created by scripts/backup.sh
# Usage:
#   sudo bash scripts/restore.sh /var/backups/sql-ledger/YYYYMMDD-HHMMSS
#   sudo bash scripts/restore.sh /mnt/nas-db-sql/full/YYYYMMDD-HHMMSS
#   sudo bash scripts/restore.sh latest
#   sudo bash scripts/restore.sh latest-db    # database saja (backup-db.sh)
#   DB_ONLY=1 sudo -E bash scripts/restore.sh /path/berisi/ledger.dump

APP_DIR="${APP_DIR:-/sql-ledger}"
DB_NAME="${DB_NAME:-ledger}"
DB_ROLE="${DB_ROLE:-sql-ledger}"
DB_ONLY="${DB_ONLY:-0}"
BACKUP_DIR="${1:-}"

if [[ "$BACKUP_DIR" == "latest-db" ]]; then
  DB_ONLY=1
  BACKUP_DIR="latest"
fi

resolve_latest() {
  local base d
  for base in /mnt/nas-db-sql/full /var/backups/sql-ledger; do
    [[ -d "$base" ]] || continue
    while IFS= read -r d; do
      [[ -n "$d" ]] || continue
      d="${d%/}"
      if [[ -f "$d/${DB_NAME}.dump" && -f "$d/sql-ledger-app.tar.gz" ]]; then
        echo "$d"
        return 0
      fi
    done < <(ls -1dt "$base"/*/ 2>/dev/null)
  done
  return 1
}

resolve_latest_db() {
  local base d
  for base in /mnt/nas-db-sql/db /var/backups/sql-ledger/db; do
    [[ -d "$base" ]] || continue
    while IFS= read -r d; do
      [[ -n "$d" ]] || continue
      d="${d%/}"
      if [[ -f "$d/${DB_NAME}.dump" ]]; then
        echo "$d"
        return 0
      fi
    done < <(ls -1dt "$base"/*/ 2>/dev/null)
  done
  return 1
}

if [[ "$BACKUP_DIR" == "latest" || "$BACKUP_DIR" == "latest-full" ]]; then
  if [[ "$DB_ONLY" == "1" ]]; then
    BACKUP_DIR="$(resolve_latest_db || true)"
    if [[ -z "$BACKUP_DIR" ]]; then
      echo "Backup database terbaru tidak ditemukan di /mnt/nas-db-sql/db atau /var/backups/sql-ledger/db" >&2
      exit 1
    fi
  else
    BACKUP_DIR="$(resolve_latest || true)"
    if [[ -z "$BACKUP_DIR" ]]; then
      echo "Backup full terbaru tidak ditemukan di /mnt/nas-db-sql/full atau /var/backups/sql-ledger" >&2
      exit 1
    fi
  fi
  echo "Menggunakan backup terbaru: $BACKUP_DIR"
fi

# Jika diberi folder induk, pilih backup full terbaru di dalamnya.
if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" && ! -f "$BACKUP_DIR/${DB_NAME}.dump" ]]; then
  picked=""
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    d="${d%/}"
    if [[ -f "$d/${DB_NAME}.dump" && -f "$d/sql-ledger-app.tar.gz" ]]; then
      picked="$d"
      break
    fi
  done < <(ls -1dt "$BACKUP_DIR"/*/ 2>/dev/null)
  if [[ -n "$picked" ]]; then
    BACKUP_DIR="$picked"
    echo "Menggunakan backup terbaru: $BACKUP_DIR"
  fi
fi

if [[ -z "$BACKUP_DIR" || ! -d "$BACKUP_DIR" ]]; then
  echo "Usage: sudo bash scripts/restore.sh /path/to/backup-dir|latest" >&2
  exit 1
fi

if [[ $EUID -ne 0 ]]; then
  echo "Run as root" >&2
  exit 1
fi

if [[ ! -f "$BACKUP_DIR/${DB_NAME}.dump" ]]; then
  echo "Backup tidak valid: $BACKUP_DIR" >&2
  echo "Butuh ${DB_NAME}.dump" >&2
  exit 1
fi

if [[ "$DB_ONLY" != "1" && ! -f "$BACKUP_DIR/sql-ledger-app.tar.gz" ]]; then
  echo "Backup aplikasi (sql-ledger-app.tar.gz) tidak ada di: $BACKUP_DIR" >&2
  echo "Untuk restore DATABASE SAJA gunakan: sudo bash scripts/restore.sh latest-db" >&2
  echo "(atau DB_ONLY=1 dengan path folder dump)." >&2
  exit 1
fi

systemctl stop apache2 || true

sudo -u postgres dropdb --if-exists "$DB_NAME"
sudo -u postgres createdb -O "$DB_ROLE" -E UTF8 -T template0 "$DB_NAME"

# pg_restore berjalan sebagai postgres; salin dump ke file temp yang bisa dibaca
# bila sumber backup ada di mount NAS dengan permission ketat.
DUMP_SRC="$BACKUP_DIR/${DB_NAME}.dump"
DUMP_FILE="$DUMP_SRC"
DUMP_TMP=""
if ! sudo -u postgres test -r "$DUMP_SRC"; then
  DUMP_TMP="$(mktemp /tmp/sql-ledger-restore-XXXXXX.dump)"
  cp "$DUMP_SRC" "$DUMP_TMP"
  chown postgres:postgres "$DUMP_TMP"
  chmod 600 "$DUMP_TMP"
  DUMP_FILE="$DUMP_TMP"
fi

cleanup_dump_tmp() { [[ -n "$DUMP_TMP" ]] && rm -f "$DUMP_TMP"; }
trap cleanup_dump_tmp EXIT

sudo -u postgres pg_restore -d "$DB_NAME" --no-owner --role="$DB_ROLE" "$DUMP_FILE"
cleanup_dump_tmp
trap - EXIT

if [[ "$DB_ONLY" == "1" ]]; then
  systemctl start apache2
  echo "Restore database selesai (file aplikasi tidak disentuh). Ctrl+F5 in browser."
  exit 0
fi

tar -xzf "$BACKUP_DIR/sql-ledger-app.tar.gz" -C "$APP_DIR"
chown -R www-data:www-data "$APP_DIR"
chmod 711 "$APP_DIR/users" "$APP_DIR/templates" "$APP_DIR/spool" || true

# Hapus penanda sesi lama agar user bisa login setelah restore
# (kalau tidak, muncul "sedang login di perangkat lain").
rm -f "$APP_DIR"/users/*.active

# Restore cron: utamakan file /etc/cron.d; fallback ke crontab root lama.
restored_cron=0
for cron_file in "$BACKUP_DIR"/cron/sql-ledger-*; do
  [[ -f "$cron_file" ]] || continue
  install -m 0644 -o root -g root \
    "$cron_file" "/etc/cron.d/$(basename "$cron_file")"
  restored_cron=1
done

if [[ $restored_cron -eq 0 && -f "$BACKUP_DIR/cron/root.crontab" ]] && \
   grep -q 'generate-invoice-cron\.pl' "$BACKUP_DIR/cron/root.crontab"; then
  tmp_cron="$(mktemp)"
  crontab -u root -l > "$tmp_cron" 2>/dev/null || : > "$tmp_cron"
  grep -v 'generate-invoice-cron\.pl' "$tmp_cron" > "$tmp_cron.new" || true
  grep 'generate-invoice-cron\.pl' "$BACKUP_DIR/cron/root.crontab" >> "$tmp_cron.new" || true
  crontab -u root "$tmp_cron.new"
  rm -f "$tmp_cron" "$tmp_cron.new"
fi
systemctl restart cron 2>/dev/null || true

systemctl start apache2
echo "Restore complete. Ctrl+F5 in browser."
