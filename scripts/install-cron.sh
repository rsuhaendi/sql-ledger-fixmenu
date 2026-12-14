#!/usr/bin/env bash
set -euo pipefail

# Pasang cron invoice SQL-Ledger sebagai file sistem /etc/cron.d.
# Jalankan sebagai root: sudo bash scripts/install-cron.sh
#
# Jadwal dan login dataset bisa diubah lewat environment variable:
#   CRON_MINUTE=0 CRON_HOUR=23 CRON_LOGIN=admin@db1 sudo -E bash scripts/install-cron.sh
# CRON_LOGIN harus menunjuk config users/<login>.conf dengan database yang
# benar (default script generate-invoice-cron.pl adalah admin@ledger).

APP_DIR="${APP_DIR:-/sql-ledger}"
CRON_MINUTE="${CRON_MINUTE:-0}"
CRON_HOUR="${CRON_HOUR:-23}"
CRON_LOGIN="${CRON_LOGIN:-admin@db1}"
LOG_FILE="${LOG_FILE:-/var/log/sql-ledger-isp-invoice.log}"
CRON_FILE="/etc/cron.d/sql-ledger-isp-invoice"

if [[ $EUID -ne 0 ]]; then
  echo "Jalankan sebagai root: sudo bash scripts/install-cron.sh" >&2
  exit 1
fi

if ! command -v crontab >/dev/null 2>&1; then
  echo "Paket cron belum terpasang. Jalankan: apt-get install -y cron" >&2
  exit 1
fi

# Cegah dobel: cron lama di crontab root harus dihapus dulu.
if crontab -u root -l 2>/dev/null | grep -q 'generate-invoice-cron\.pl'; then
  echo "Cron SQL-Ledger masih ada di crontab root:" >&2
  crontab -u root -l 2>/dev/null | grep 'generate-invoice-cron\.pl' >&2
  echo "Hapus baris itu dulu agar tidak dobel dengan $CRON_FILE." >&2
  echo "Contoh: crontab -u root -e" >&2
  exit 1
fi

cat > "$CRON_FILE" <<EOF
SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
$CRON_MINUTE $CRON_HOUR * * * root cd $APP_DIR && /usr/bin/perl bin/generate-invoice-cron.pl --login=$CRON_LOGIN >> $LOG_FILE 2>&1
EOF

chown root:root "$CRON_FILE"
chmod 0644 "$CRON_FILE"

systemctl enable cron >/dev/null 2>&1 || true
systemctl restart cron

echo "Cron terpasang: $CRON_FILE"
echo "Jadwal: $CRON_MINUTE $CRON_HOUR * * * (setiap hari)"
echo "Login dataset: $CRON_LOGIN"
echo "Log: $LOG_FILE"
