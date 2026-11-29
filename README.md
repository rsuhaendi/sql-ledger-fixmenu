# SQL-Ledger (fixmenu) - Instalasi Fresh

> Repo ini berisi **aplikasi SQL-Ledger yang sudah dimodifikasi** + template/config. **Database PostgreSQL tidak otomatis ikut** saat clone; backup DB disediakan terpisah di folder `db/` dan di-restore manual bila dibutuhkan.

## 1. Install paket

```bash
sudo apt-get update
```

```bash
sudo apt-get install -y apache2 postgresql postgresql-contrib \
  perl libdbi-perl libdbd-pg-perl git \
  texlive-latex-base texlive-latex-extra texlive-fonts-recommended
```

```bash
sudo a2enmod cgi
```

```bash
sudo systemctl enable --now apache2 postgresql
```

## 2. Clone repo

```bash
sudo git clone --branch fixmenu https://github.com/rsuhaendi/sql-ledger-fixmenu.git /sql-ledger
```

```bash
sudo chown -R www-data:www-data /sql-ledger
```

```bash
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
```

```bash
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
```

## 3. Konfigurasi Apache

```bash
sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
```

```bash
sudo a2enconf sql-ledger
```

```bash
sudo systemctl restart apache2
```

Cek: `http://SERVER/sql-ledger/admin.pl` harus bisa dibuka.

## 4. Siapkan PostgreSQL

Jalankan sekali (agar `admin.pl` bisa membuat dataset):

```bash
sudo -u postgres psql -c "CREATE ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';" || \
sudo -u postgres psql -c "ALTER ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';"
```

> Jika muncul `could not change directory ... Permission denied`, abaikan selama output menampilkan `CREATE ROLE` atau `ALTER ROLE`.

## 5. Siapkan dataset

Pilih salah satu:

### A. Fresh install (database baru)

1. Buka: `http://SERVER/sql-ledger/admin.pl`
2. Password admin: `qwerty123456`
3. Klik **Add Dataset**.
4. Isi:
   - **Database**: nama dataset, mis. `db-baru`
   - **Host**: `localhost`
   - **Port**: `5432`
   - **User**: `sql-ledger`
   - **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Templates**: pilih template
   - **Chart of Accounts**: pilih chart yang sesuai
   - **Encoding**: `UTF8` / `UNICODE`
5. Simpan. SQL-Ledger akan membuat database dan mengisi schema awal.
6. Buat user login untuk dataset tersebut lewat `admin.pl` (**Add User**).

### B. Restore database dari backup repo

Repo ini menyertakan backup database di `db/db-new.dump` (data saja, terpisah dari aplikasi). Database PostgreSQL **tidak otomatis ter-load** saat clone.

```bash
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 db-new
```

```bash
sudo -u postgres pg_restore -d db-new --no-owner --role="sql-ledger" /sql-ledger/db/db-new.dump
```

Lalu di `admin.pl`:
1. Buka `http://SERVER/sql-ledger/admin.pl` (password `qwerty123456`).
2. Klik **Add User**.
3. Isi koneksi database: `db-new`, host `localhost`, port `5432`, user `sql-ledger`, password `bc02c45ea85fbfaed6e7b915`.
4. Isi username/password login aplikasi yang Anda inginkan, lalu simpan.

## 6. Login

```text
APLIKASI
  URL login      : http://SERVER/sql-ledger/login.pl
  URL admin      : http://SERVER/sql-ledger/admin.pl
  Path instalasi : /sql-ledger

LOGIN ADMINISTRASI
  URL            : http://SERVER/sql-ledger/admin.pl
  Password       : qwerty123456

POSTGRESQL ROLE
  Host           : localhost
  Port           : 5432
  Role / user    : sql-ledger
  Password       : bc02c45ea85fbfaed6e7b915
```

Gunakan user dataset yang dibuat/didaftarkan di langkah 5 untuk login ke `login.pl`.

## 7. Cron tagih otomatis ISP (opsional)

```bash
cd /sql-ledger && perl bin/generate-invoice-cron.pl --dry-run
```

Crontab harian jam 00:00:

```cron
0 0 * * * cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

## 8. Update

```bash
cd /sql-ledger
```

```bash
sudo git pull origin fixmenu
```

```bash
sudo chown -R www-data:www-data /sql-ledger
```

```bash
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
```

```bash
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
```

```bash
sudo systemctl restart apache2
```

Setelah update file UI/template/script, tekan **Ctrl+F5** di browser.
