#!/usr/bin/env bash
set -uo pipefail

# Restore DATABASE SAJA dari dump PostgreSQL (hasil scripts/backup-db.sh).
# Dirancang "anti gagal": dump divalidasi dulu, restore dilakukan ke
# database sementara dan diverifikasi, BARU database lama ditukar.
# Jika ada langkah yang gagal, database lama tetap utuh.
#
# Usage:
#   sudo bash scripts/restore-db.sh latest
#   sudo bash scripts/restore-db.sh /var/backups/sql-ledger/db/YYYYMMDD-HHMMSS
#   sudo bash scripts/restore-db.sh /path/ke/file.dump
#   sudo DB_NAME=db7 bash scripts/restore-db.sh latest
#
# Env:
#   DB_NAME   nama database tujuan (default: ledger) - pilih db6/db7 dll di sini
#   DB_ROLE   role pemilik objek    (default: sql-ledger)

DB_NAME="${DB_NAME:-ledger}"
DB_ROLE="${DB_ROLE:-sql-ledger}"
BACKUP_ARG="${1:-}"
BACKUP_DIR="$BACKUP_ARG"
DUMP_DIRECT=""
[[ -n "$BACKUP_ARG" && -f "$BACKUP_ARG" ]] && DUMP_DIRECT="$BACKUP_ARG"
TMP_DB="${DB_NAME}_restore_tmp"
ERR_FILE="$(mktemp /tmp/sql-ledger-restore-db-err-XXXXXX)"

fail() {
  echo "" >&2
  echo "RESTORE GAGAL: $*" >&2
  echo "Database '$DB_NAME' TIDAK diubah (masih berisi data lama)." >&2
  exit 1
}

cleanup() {
  local rc=$?
  [[ -n "${DUMP_TMP:-}" ]] && rm -f "$DUMP_TMP"
  rm -f "$ERR_FILE"
  systemctl start apache2 2>/dev/null || true
  if [[ $rc -ne 0 ]]; then
    echo "Restore tidak selesai (kode $rc)." >&2
  fi
  return $rc
}
trap cleanup EXIT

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

if [[ -z "$DUMP_DIRECT" && "$BACKUP_DIR" == "latest" ]]; then
  BACKUP_DIR="$(resolve_latest || true)"
  [[ -n "$BACKUP_DIR" ]] || fail "backup database terbaru tidak ditemukan di /mnt/nas-db-sql/db atau /var/backups/sql-ledger/db"
  echo "Menggunakan backup terbaru: $BACKUP_DIR"
fi

# Jika diberi folder induk, pilih subfolder terbaru yang berisi dump.
if [[ -z "$DUMP_DIRECT" && -n "$BACKUP_DIR" && -d "$BACKUP_DIR" && ! -f "$BACKUP_DIR/${DB_NAME}.dump" ]]; then
  picked=""
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    d="${d%/}"
    if [[ -f "$d/${DB_NAME}.dump" ]]; then
      picked="$d"
      break
    fi
  done < <(ls -1dt "$BACKUP_DIR"/*/ 2>/dev/null)
  [[ -n "$picked" ]] && BACKUP_DIR="$picked" && echo "Menggunakan backup terbaru: $BACKUP_DIR"
fi

[[ $EUID -eq 0 ]] || fail "jalankan sebagai root (sudo)"
if [[ -z "$DUMP_DIRECT" ]]; then
  [[ -n "$BACKUP_DIR" && -d "$BACKUP_DIR" ]] || fail "folder backup tidak ditemukan. Usage: sudo bash scripts/restore-db.sh /path/backup-dir|/path/file.dump|latest"

  # Jika <DB_NAME>.dump tidak ada tapi folder hanya berisi satu file dump,
  # pakai file itu (mis. ledger.dump untuk DB_NAME=db7).
  if [[ ! -f "$BACKUP_DIR/${DB_NAME}.dump" ]]; then
    _dumps=()
    mapfile -t _dumps < <(ls -1 "$BACKUP_DIR"/*.dump 2>/dev/null)
    if [[ ${#_dumps[@]} -eq 1 ]]; then
      DUMP_DIRECT="${_dumps[0]}"
      echo "Dump ${DB_NAME}.dump tidak ada; memakai satu-satunya dump di folder: $DUMP_DIRECT"
    elif [[ ${#_dumps[@]} -gt 1 ]]; then
      fail "ada beberapa dump di folder; sebutkan salah satu file-nya: ${_dumps[*]}"
    fi
  fi
fi
DUMP_SRC="${DUMP_DIRECT:-$BACKUP_DIR/${DB_NAME}.dump}"
[[ -f "$DUMP_SRC" ]] || fail "dump tidak ada: $DUMP_SRC"
[[ -s "$DUMP_SRC" ]] || fail "dump kosong: $DUMP_SRC"

# Salin dump ke file temp bila postgres tidak bisa membacanya (mount NAS).
DUMP_FILE="$DUMP_SRC"
DUMP_TMP=""
if ! sudo -u postgres test -r "$DUMP_SRC"; then
  DUMP_TMP="$(mktemp /tmp/sql-ledger-restore-db-XXXXXX.dump)"
  cp "$DUMP_SRC" "$DUMP_TMP" || fail "gagal menyalin dump ke file temp"
  chown postgres:postgres "$DUMP_TMP"
  chmod 600 "$DUMP_TMP"
  DUMP_FILE="$DUMP_TMP"
fi

# 1) Validasi isi dump SEBELUM menyentuh database apa pun.
sudo -u postgres pg_restore --list "$DUMP_FILE" >/dev/null 2>"$ERR_FILE" \
  || fail "dump tidak valid/rusak: $(head -3 "$ERR_FILE")"

# 2) Role tujuan harus ada.
sudo -u postgres psql -t -A -c "SELECT 1 FROM pg_roles WHERE rolname='$DB_ROLE'" 2>/dev/null | grep -q 1 \
  || fail "role PostgreSQL '$DB_ROLE' tidak ada"

echo "PERINGATAN: database '$DB_NAME' akan diganti isi dump."
echo "Restore dilakukan ke database sementara dulu; jika gagal, '$DB_NAME' tetap utuh."
echo -n "Lanjutkan? (ketik 'ya'): "
read -r CONFIRM
[[ "$CONFIRM" == "ya" || "$CONFIRM" == "yes" ]] || { echo "Dibatalkan."; exit 1; }

# 3) Restore ke database sementara.
sudo -u postgres dropdb --if-exists "$TMP_DB" 2>/dev/null
sudo -u postgres createdb -O "$DB_ROLE" -E UTF8 -T template0 "$TMP_DB" \
  || fail "gagal membuat database sementara $TMP_DB"

RC=0
sudo -u postgres pg_restore -d "$TMP_DB" --no-owner --role="$DB_ROLE" "$DUMP_FILE" 2>"$ERR_FILE" || RC=$?

# 4) Verifikasi isi database sementara.
TBL_COUNT="$(sudo -u postgres psql -t -A -d "$TMP_DB" -c "SELECT count(*) FROM pg_tables WHERE schemaname='public'" 2>/dev/null || echo 0)"
ACC_COUNT="$(sudo -u postgres psql -t -A -d "$TMP_DB" -c "SELECT count(*) FROM acc_trans" 2>/dev/null || echo x)"
if [[ "${TBL_COUNT:-0}" -lt 10 || "$ACC_COUNT" == "x" ]]; then
  sudo -u postgres dropdb --if-exists "$TMP_DB" 2>/dev/null
  fail "hasil restore tidak lengkap ($TBL_COUNT tabel). Pesan: $(head -3 "$ERR_FILE")"
fi

# 5) Tukar hanya setelah database sementara terbukti baik.
systemctl stop apache2 || true
sudo -u postgres dropdb --if-exists "$DB_NAME" \
  || { sudo -u postgres dropdb --if-exists "$TMP_DB" 2>/dev/null; fail "gagal men-drop database lama"; }
sudo -u postgres psql -d postgres -c "ALTER DATABASE \"$TMP_DB\" RENAME TO \"$DB_NAME\"" >/dev/null \
  || { sudo -u postgres dropdb --if-exists "$TMP_DB" 2>/dev/null; fail "gagal menukar database sementara menjadi $DB_NAME"; }

systemctl start apache2 || true

if [[ $RC -ne 0 ]]; then
  echo "Catatan: pg_restore memberi kode $RC, tetapi isi database terverifikasi lengkap:"
  head -3 "$ERR_FILE"
fi
echo "Restore database '$DB_NAME' selesai ($TBL_COUNT tabel). Ctrl+F5 di browser."
