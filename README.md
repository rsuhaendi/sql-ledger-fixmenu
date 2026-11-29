# SQL-Ledger (fixmenu) - Instalasi Fresh

> Repo ini menyertakan config, user, dan template. Berisi kredensial lokal; jangan jadikan repo publik kalau tidak perlu.

## 1. Install paket

```bash
sudo apt-get update
sudo apt-get install -y apache2 postgresql postgresql-contrib \
  perl libdbi-perl libdbd-pg-perl git \
  texlive-latex-base texlive-latex-extra texlive-fonts-recommended

sudo a2enmod cgi
sudo systemctl enable --now apache2 postgresql
```

## 2. Clone repo

```bash
sudo git clone --branch fixmenu https://github.com/rsuhaendi/sql-ledger-fixmenu.git /sql-ledger
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
```

## 3. Konfigurasi Apache

```bash
sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
sudo a2enconf sql-ledger
sudo systemctl restart apache2
```

Cek: `http://SERVER/sql-ledger/admin.pl` harus bisa dibuka.

## 4. Siapkan PostgreSQL

Jalankan sekali (agar `admin.pl` bisa membuat dataset):

```bash
sudo -u postgres psql -c "CREATE ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';" || sudo -u postgres psql -c "ALTER ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';"
```

## 5. Buat dataset lewat admin.pl (fresh install)

1. Buka: `http://SERVER/sql-ledger/admin.pl`
2. Password admin: `qwerty123456`
3. Klik **Add Dataset** / **Create Dataset**.
4. Isi:
   - **Database**: nama dataset, mis. `db-new`
   - **Host**: `localhost`
   - **Port**: `5432`
   - **User**: `sql-ledger`
   - **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Templates**: `db-new` (atau sesuai kebutuhan)
   - **Chart of Accounts**: pilih chart yang sesuai
   - **Encoding**: `UTF8` / `UNICODE`
5. Simpan. SQL-Ledger akan membuat database dan mengisi schema awal.

## 6. Login aplikasi

```text
APLIKASI
  URL login      : http://SERVER/sql-ledger/login.pl
  URL admin      : http://SERVER/sql-ledger/admin.pl
  Path instalasi : /sql-ledger

LOGIN APLIKASI (dataset bawaan repo: db-new)
  Username       : admin@db-new
  Password       : 0635cb5b5bcbd4abd3ec5de3

LOGIN ADMINISTRASI (kelola dataset / user / password)
  URL            : http://SERVER/sql-ledger/admin.pl
  Password       : qwerty123456

POSTGRESQL
  Host           : localhost
  Port           : 5432
  Database       : db-new
  Role / user    : sql-ledger
  Password       : bc02c45ea85fbfaed6e7b915
```

> Jika Anda membuat dataset baru lewat `admin.pl`, gunakan user/password dataset yang Anda buat. Dataset `db-new` bawaan repo hanya bisa dipakai jika database `db-new` sudah ada dan berisi data/schema yang sesuai.

## 7. Jika ingin pakai dataset db-new bawaan repo

Repo ini sudah punya config user `admin@db-new`. Tapi database PostgreSQL-nya **tidak ikut di git**. Pilih salah satu:

**A. Punya backup/dump:**
```bash
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 db-new
sudo -u postgres pg_restore -d db-new --no-owner --role="sql-ledger" /path/backup.dump
```

**B. Fresh dataset baru:** lewati langkah ini, buat dataset lewat `admin.pl` (langkah 5).

## 8. Cron tagih otomatis ISP (opsional)

```bash
cd /sql-ledger && perl bin/generate-invoice-cron.pl --dry-run
```

Crontab harian jam 00:00:

```cron
0 0 * * * cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

## 9. Update

```bash
cd /sql-ledger
sudo git pull origin fixmenu
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
sudo systemctl restart apache2
```

## 10. Masalah umum

- **`login.pl`: `users/...conf : Permission denied`**  
  Permission file user salah. Jalankan:
  ```bash
  sudo chown -R www-data:www-data /sql-ledger
  sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
  sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
  sudo systemctl restart apache2
  ```

- **Add Dataset di `admin.pl` gagal: `permission denied to create database ... SL/User.pm`**  
  Role PostgreSQL belum punya hak `CREATEDB`. Jalankan langkah 4, lalu coba lagi.

- **`sudo -u postgres psql ...` menampilkan `could not change directory ... Permission denied`**  
  Pesan ini biasa, bukan error. Perintah SQL tetap berhasil jika ada output `CREATE ROLE`/`ALTER ROLE`.

- **Tampilan tidak berubah setelah update file UI/template/script**  
  Tekan **Ctrl+F5** di browser.
