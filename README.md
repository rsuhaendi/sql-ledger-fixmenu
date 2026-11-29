# SQL-Ledger (fixmenu)

Repo ini sudah menyertakan config, user, dan template agar mudah clone ke server baru.

> Berisi kredensial lokal (`sql-ledger.conf`, `users/*`). Jangan jadikan publik kalau tidak perlu.

## 1. Install

```bash
sudo apt-get update
sudo apt-get install -y apache2 postgresql postgresql-contrib \
  perl libdbi-perl libdbd-pg-perl git \
  texlive-latex-base texlive-latex-extra texlive-fonts-recommended

sudo a2enmod cgi
sudo systemctl restart apache2

sudo git clone --branch fixmenu https://github.com/rsuhaendi/sql-ledger-fixmenu.git /sql-ledger
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members

sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
sudo a2enconf sql-ledger || true
sudo systemctl reload apache2
```

## 2. Database

Config repo ini pakai: DB `db-new`, user `sql-ledger`, password `bc02c45ea85fbfaed6e7b915`.

```bash
sudo -u postgres psql -c "CREATE ROLE \"sql-ledger\" WITH LOGIN PASSWORD 'bc02c45ea85fbfaed6e7b915';"
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 db-new
```

**Punya backup data:**
```bash
sudo -u postgres pg_restore -d db-new --no-owner --role="sql-ledger" /path/backup.dump
```

**DB baru kosong:** buat schema SQL-Ledger standar, lalu buka aplikasi (migrasi custom akan menyesuaikan). Jika perlu, jalankan SQL di folder `sql/`.

## 3. Buka aplikasi

- Login: `http://SERVER/sql-ledger/login.pl`
  - User: `admin@db-new`
  - Password: `0635cb5b5bcbd4abd3ec5de3`
- Admin: `http://SERVER/sql-ledger/admin.pl`
  - Password: `qwerty123456`

Setelah update file UI/template, tekan **Ctrl+F5**.

## 4. Cron tagih otomatis ISP (opsional)

```bash
cd /sql-ledger && perl bin/generate-invoice-cron.pl --dry-run
```

Crontab harian jam 00:00:

```cron
0 0 * * * cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

## 5. Update

```bash
cd /sql-ledger
sudo git pull origin fixmenu
sudo chown -R www-data:www-data /sql-ledger
sudo systemctl reload apache2
```

Lalu **Ctrl+F5**.
