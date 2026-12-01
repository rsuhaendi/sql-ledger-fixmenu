#!/usr/bin/env bash
set -euo pipefail

# Backup database SQL-Ledger dalam format custom pg_dump.
# Jalankan sebagai root: sudo bash scripts/backup-db.sh
#
# Env opsional:
#   DB_NAMES="ledger"          daftar database, pisahkan dengan spasi
#   OUT_DIR=/var/backups/sql-ledger/db
#   KEEP_DAYS=14               hapus backup lebih lama dari N hari

DB_NAMES="${DB_NAMES:-ledger}"
OUT_DIR="${OUT_DIR:-/var/backups/sql-ledger/db}"
KEEP_DAYS="${KEEP_DAYS:-14}"
TS="$(date +%Y%m%d-%H%M%S)"
DEST="$OUT_DIR/$TS"

if [[ $EUID -ne 0 ]]; then
  echo "Jalankan sebagai root: sudo bash scripts/backup-db.sh" >&2
  exit 1
fi

umask 077
mkdir -p "$OUT_DIR" "$DEST"
chmod 700 "$OUT_DIR" "$DEST"

exec 9>"$OUT_DIR/.backup.lock"
if ! flock -n 9; then
  echo "Backup lain masih berjalan; dilewati."
  exit 0
fi

for db in $DB_NAMES; do
  tmp="$DEST/${db}.dump.tmp"
  trap 'rm -f "$tmp"' EXIT

  if ! sudo -u postgres pg_dump -Fc "$db" > "$tmp"; then
    echo "GAGAL dump database: $db" >&2
    exit 1
  fi

  if [[ ! -s "$tmp" ]]; then
    echo "GAGAL: hasil dump kosong untuk database: $db" >&2
    exit 1
  fi

  mv "$tmp" "$DEST/${db}.dump"
  chmod 600 "$DEST/${db}.dump"
  trap - EXIT
  echo "OK $db -> $DEST/${db}.dump"
done

# Retensi: hapus folder backup yang lebih lama dari KEEP_DAYS.
find "$OUT_DIR" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" \
  -exec rm -rf {} +

echo "Selesai: backup database di $DEST"
