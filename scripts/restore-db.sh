#!/usr/bin/env bash
set -euo pipefail

# Restore DATABASE SAJA dari dump PostgreSQL (hasil scripts/backup-db.sh).
# Tidak menyentuh file aplikasi di /sql-ledger.
#
# Usage:
#   sudo bash scripts/restore-db.sh latest
#   sudo bash scripts/restore-db.sh /var/backups/sql-ledger/db/YYYYMMDD-HHMMSS
#   sudo DB_NAME=db1 bash scripts/restore-db.sh latest
#
# Env:
#   DB_NAME   nama database tujuan (default: ledger)
#   DB_ROLE   role pemilik objek    (default: sql-ledger)

DB_NAME="${DB_NAME:-ledger}"
DB_ROLE="${DB_ROLE:-sql-ledger}"
BACKUP_DIR="${1:-}"

resolve_latest() {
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

if [[ "$BACKUP_DIR" == "latest" ]]; then
  BACKUP_DIR="$(resolve_latest || true)"
  if [[ -z "$BACKUP_DIR" ]]; then
    echo "Backup database terbaru tidak ditemukan di /mnt/nas-db-sql/db atau /var/backups/sql-ledger/db" >&2
    exit 1
  fi
  echo "Menggunakan backup terbaru: $BACKUP_DIR"
fi

# Jika diberi folder induk, pilih subfolder terbaru yang berisi dump.
if [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" && ! -f "$BACKUP_DIR/${DB_NAME}.dump" ]]; then
  picked=""
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    d="${d%/}"
    if [[ -f "$d/${DB_NAME}.dump" ]]; then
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
  echo "Usage: sudo bash scripts/restore-db.sh /path/to/backup-dir|latest" >&2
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

echo "PERINGATAN: database '$DB_NAME' akan di-DROP dan diganti isi dump."
echo "Dataset lain tidak tersentuh. Lanjutkan? (ketik 'ya')"
read -r CONFIRM
if [[ "$CONFIRM" != "ya" && "$CONFIRM" != "yes" ]]; then
  echo "Dibatalkan."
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
  DUMP_TMP="$(mktemp /tmp/sql-ledger-restore-db-XXXXXX.dump)"
  cp "$DUMP_SRC" "$DUMP_TMP"
  chown postgres:postgres "$DUMP_TMP"
  chmod 600 "$DUMP_TMP"
  DUMP_FILE="$DUMP_TMP"
fi

# Selalu bersihkan file temp dan nyalakan Apache kembali. Jika restore
# gagal, tampilkan informasi kegagalan yang jelas.
cleanup_on_exit() {
  local rc=$?
  [[ -n "$DUMP_TMP" ]] && rm -f "$DUMP_TMP"
  systemctl start apache2 2>/dev/null || true
  if [[ $rc -ne 0 ]]; then
    echo "" >&2
    echo "RESTORE GAGAL (kode $rc). Database '$DB_NAME' mungkin setengah ter-restore." >&2
    echo "Periksa pesan error di atas, lalu jalankan ulang restore setelah dump dipastikan lengkap." >&2
  fi
  return $rc
}
trap cleanup_on_exit EXIT

sudo -u postgres pg_restore -d "$DB_NAME" --no-owner --role="$DB_ROLE" "$DUMP_FILE"
trap - EXIT
cleanup_on_exit

echo "Restore database '$DB_NAME' selesai. Ctrl+F5 di browser."
