#!/usr/bin/env bash
set -euo pipefail

# Pasang cron backup penuh SQL-Ledger ke /etc/cron.d.
# Jalankan sebagai root: sudo bash scripts/install-full-backup-cron.sh
#
# Env opsional:
#   CRON_MINUTE=0 CRON_HOUR=2
#   NAS_DIR=/mnt/nas-db-sql/full       direktori mount NAS (default: full)
#   NAS_REQUIRED=0                      1 = gagal jika NAS tidak aktif
#   NAS_KEEP_COUNT=1                    simpan N backup terbaru di NAS (default: 1)
#   NAS_KEEP_DAYS=30                    retensi folder backup di NAS (default: 30)
#   KEEP_DAYS=14                        retensi backup lokal (default: 14)
#   KEEP_COUNT=1                        simpan N backup terbaru di lokal (default: 1)

APP_DIR="${APP_DIR:-/sql-ledger}"
CRON_MINUTE="${CRON_MINUTE:-0}"
CRON_HOUR="${CRON_HOUR:-2}"
NAS_DIR="${NAS_DIR:-/mnt/nas-db-sql/full}"
NAS_REQUIRED="${NAS_REQUIRED:-0}"
NAS_KEEP_COUNT="${NAS_KEEP_COUNT:-1}"
NAS_KEEP_DAYS="${NAS_KEEP_DAYS:-30}"
KEEP_DAYS="${KEEP_DAYS:-14}"
KEEP_COUNT="${KEEP_COUNT:-1}"
DB_NAMES="${DB_NAMES:-ledger}"
LOG_FILE="${LOG_FILE:-/var/log/sql-ledger-full-backup.log}"
CRON_FILE="/etc/cron.d/sql-ledger-full-backup"

if [[ $EUID -ne 0 ]]; then
  echo "Jalankan sebagai root: sudo bash scripts/install-full-backup-cron.sh" >&2
  exit 1
fi

if ! command -v crontab >/dev/null 2>&1; then
  echo "Paket cron belum terpasang. Jalankan: apt-get install -y cron" >&2
  exit 1
fi

cat > "$CRON_FILE" <<EOF
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
$CRON_MINUTE $CRON_HOUR * * * root DB_NAMES="$DB_NAMES" KEEP_DAYS="$KEEP_DAYS" KEEP_COUNT="$KEEP_COUNT" NAS_DIR="$NAS_DIR" NAS_REQUIRED="$NAS_REQUIRED" NAS_KEEP_COUNT="$NAS_KEEP_COUNT" NAS_KEEP_DAYS="$NAS_KEEP_DAYS" $APP_DIR/scripts/backup.sh >> $LOG_FILE 2>&1
EOF

chown root:root "$CRON_FILE"
chmod 0644 "$CRON_FILE"

systemctl enable cron >/dev/null 2>&1 || true
systemctl restart cron 2>/dev/null || true

echo "Cron backup penuh terpasang: $CRON_FILE"
echo "Jadwal: $CRON_MINUTE $CRON_HOUR * * * (setiap hari)"
echo "NAS: $NAS_DIR (NAS_REQUIRED=$NAS_REQUIRED, simpan $NAS_KEEP_COUNT terbaru)"
echo "Retensi lokal: $KEEP_DAYS hari, $KEEP_COUNT terbaru"
echo "Log: $LOG_FILE"