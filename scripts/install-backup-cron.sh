#!/usr/bin/env bash
set -euo pipefail

# Pasang backup database harian sebagai /etc/cron.d/sql-ledger-db-backup.
# Jalankan sebagai root: sudo bash scripts/install-backup-cron.sh
#
# Env opsional:
#   CRON_MINUTE=0 CRON_HOUR=2
#   DB_NAMES="ledger" KEEP_DAYS=14

APP_DIR="${APP_DIR:-/sql-ledger}"
CRON_MINUTE="${CRON_MINUTE:-0}"
CRON_HOUR="${CRON_HOUR:-2}"
DB_NAMES="${DB_NAMES:-ledger}"
KEEP_DAYS="${KEEP_DAYS:-14}"
LOG_FILE="${LOG_FILE:-/var/log/sql-ledger-db-backup.log}"
CRON_FILE="/etc/cron.d/sql-ledger-db-backup"

if [[ $EUID -ne 0 ]]; then
  echo "Jalankan sebagai root: sudo bash scripts/install-backup-cron.sh" >&2
  exit 1
fi

if ! command -v crontab >/dev/null 2>&1; then
  echo "Paket cron belum terpasang. Jalankan: apt-get install -y cron" >&2
  exit 1
fi

cat > "$CRON_FILE" <<EOF
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
$CRON_MINUTE $CRON_HOUR * * * root DB_NAMES="$DB_NAMES" KEEP_DAYS="$KEEP_DAYS" $APP_DIR/scripts/backup-db.sh >> $LOG_FILE 2>&1
EOF

chown root:root "$CRON_FILE"
chmod 0644 "$CRON_FILE"

systemctl enable cron >/dev/null 2>&1 || true
systemctl restart cron

echo "Cron backup database terpasang: $CRON_FILE"
echo "Jadwal: $CRON_MINUTE $CRON_HOUR * * * (setiap hari)"
echo "Database: $DB_NAMES"
echo "Retensi: $KEEP_DAYS hari"
echo "Log: $LOG_FILE"
