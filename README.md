# SQL-Ledger (fork fixmenu)

Fork SQL-Ledger untuk operasional internal: komisi, import/export, template invoice ISP, auto-migrasi DB, dan tagih otomatis paket internet.

> **Repo ini berisi config/kredensial lokal** (`sql-ledger.conf`, `users/members`, `users/*.conf`) agar mudah clone ke server baru. Jangan jadikan repo publik kecuali Anda memang paham risikonya.

## 1. Install cepat (Ubuntu/Debian)

```bash
sudo apt-get update
sudo apt-get install -y apache2 postgresql postgresql-contrib \
  perl libdbi-perl libdbd-pg-perl git \
  texlive-latex-base texlive-latex-extra texlive-fonts-recommended
sudo a2enmod cgi
sudo systemctl restart apache2

sudo git clone --branch fixmenu https://github.com/rsuhaendi/sql-ledger-fixmenu.git /sql-ledger
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool
```

Salin contoh Apache config bila perlu:

```bash
sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
sudo a2enconf sql-ledger
sudo systemctl reload apache2
```

## 2. Database

Buat role/database sesuai `sql-ledger.conf` / `users/members` (default repo ini: DB `db-new`, user `sql-ledger`):

```bash
sudo -u postgres psql -c "CREATE ROLE \"sql-ledger\" WITH LOGIN PASSWORD 'sql-ledger';"
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 db-new
```

Restore dump jika migrasi dari server lama:

```bash
sudo -u postgres pg_restore -d db-new --no-owner --role="sql-ledger" /path/backup.dump
```

Untuk DB baru/kosong, load schema SQL-Ledger lalu jalankan migrasi custom di `sql/` bila diperlukan. Aplikasi juga punya auto-migrasi custom (`Pg-upgrade-all-custom.sql` / mekanisme ensure schema) saat dipakai - pastikan login DB punya hak yang cukup.

## 3. Login & cek

- Admin: `http://SERVER/sql-ledger/admin.pl`
- Login: `http://SERVER/sql-ledger/login.pl`
- Setelah update file UI/template/script, lakukan **Ctrl+F5** di browser.

## 4. Tagih otomatis ISP

Script: `bin/generate-invoice-cron.pl`

Uji manual:

```bash
cd /sql-ledger
perl bin/generate-invoice-cron.pl --dry-run
perl bin/generate-invoice-cron.pl
```

Crontab harian (jam 00:00):

```cron
0 0 * * * cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

Detail aturan: `doc/README-ISP-AUTO-INVOICE`.

## 5. File penting yang ikut terbackup

- Kode app: `bin/`, `SL/`, `*.pl`, `menu.ini`, `locale/`, `css/`, `js/`.
- SQL/migrasi: `sql/`.
- Config/site: `sql-ledger.conf`.
- User/login DB config: `users/members`, `users/admin@db-new.conf`, `users/root login.conf`.
- Template dataset: `templates/db-new/` (termasuk invoice ISP).
- Template master: `doc/templates/Default/`.

## 6. Update

```bash
cd /sql-ledger
sudo git pull origin fixmenu
sudo chown -R www-data:www-data /sql-ledger
sudo systemctl reload apache2
```

Cek migrasi SQL baru di `sql/` sebelum/ sesudah update. Lalu **Ctrl+F5**.

## 7. Troubleshooting singkat

- **Blank/error**: cek `/var/log/apache2/error.log`.
- **Permission**: `chown -R www-data:www-data /sql-ledger`, `chmod 711 users templates spool`.
- **DB tidak connect**: cek `sql-ledger.conf`, `users/members`, password role PostgreSQL, `pg_hba.conf`.
- **PDF tidak keluar**: pastikan LaTeX terpasang dan `latex = 1` di `sql-ledger.conf`.
- **Perubahan UI tidak muncul**: **Ctrl+F5**.
