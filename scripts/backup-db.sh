#!/usr/bin/env bash
set -euo pipefail

# Backup database SQL-Ledger dalam format custom pg_dump.
# Jalankan sebagai root: sudo bash scripts/backup-db.sh
#
# Env opsional:
#   DB_NAMES="db1 ledger"      daftar database, pisahkan dengan spasi.
#                              Jika kosong: otomatis SEMUA database aplikasi.
#   OUT_DIR=/var/backups/sql-ledger/db
#   KEEP_DAYS=14               hapus backup lebih lama dari N hari

if [[ -z "${DB_NAMES:-}" ]]; then
  # Deteksi otomatis semua database non-template (kecuali postgres).
  # Jalankan dari / : user postgres tidak bisa mengakses direktori kerja
  # pemanggil (mis. /home/ubuntu) dan tool PostgreSQL akan mencetak
  # "could not change directory ... Permission denied".
  DB_NAMES="$(cd / && sudo -u postgres psql -t -A -d postgres \
      -c "SELECT datname FROM pg_database WHERE datistemplate = false AND datname <> 'postgres'" 2>/dev/null | tr '\n' ' ')"
  DB_NAMES="${DB_NAMES:-ledger}"
  echo "Database terdeteksi otomatis: $DB_NAMES"
fi
OUT_DIR="${OUT_DIR:-/var/backups/sql-ledger/db}"
KEEP_DAYS="${KEEP_DAYS:-14}"
KEEP_COUNT="${KEEP_COUNT:-1}"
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

DUMP_RC=0
for db in $DB_NAMES; do
  tmp="$DEST/${db}.dump.tmp"
  trap 'rm -f "$tmp"' EXIT

  # cd / : lihat catatan di bagian deteksi database di atas.
  if ! ( cd / && sudo -u postgres pg_dump -Fc "$db" ) > "$tmp"; then
    echo "GAGAL dump database: $db (lanjut ke database berikutnya)" >&2
    rm -f "$tmp"
    trap - EXIT
    DUMP_RC=1
    continue
  fi

  if [[ ! -s "$tmp" ]]; then
    echo "GAGAL: hasil dump kosong untuk database: $db" >&2
    rm -f "$tmp"
    trap - EXIT
    DUMP_RC=1
    continue
  fi

  mv "$tmp" "$DEST/${db}.dump"
  chmod 600 "$DEST/${db}.dump"
  trap - EXIT
  echo "OK $db -> $DEST/${db}.dump"
done

# Salin opsional ke NAS/share yang sudah di-mount.
# NAS_DIR bisa mount point atau subfolder di dalam mount point aktif.
# NAS_REQUIRED=1 akan menggagalkan script bila salin ke NAS gagal.
# NAS_KEEP_COUNT=1 hanya menyimpan 1 backup terbaru di NAS (override NAS_KEEP_DAYS).
NAS_DIR="${NAS_DIR:-/mnt/nas-db-sql/db}"
NAS_REQUIRED="${NAS_REQUIRED:-0}"
NAS_KEEP_DAYS="${NAS_KEEP_DAYS:-$KEEP_DAYS}"
NAS_KEEP_COUNT="${NAS_KEEP_COUNT:-1}"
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
        # Simpan N backup terbaru; hapus sisanya, kecuali backup yang baru disalin.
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
    [[ "$(basename "${d%/}")" =~ ^[0-9]{8}-[0-9]{6}$ ]] || continue
    rm -rf "$d"
  done
else
  find "$OUT_DIR" -mindepth 1 -maxdepth 1 -type d -mtime +"$KEEP_DAYS" \
    -exec rm -rf {} +
fi

echo "Selesai: backup database di $DEST"
[[ $DUMP_RC -eq 0 ]] || { echo "PERINGATAN: ada database yang gagal di-dump." >&2; exit 1; }
