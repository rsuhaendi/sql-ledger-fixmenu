# SQL-Ledger (fixmenu) - Instalasi Fresh

> Repo ini berisi **aplikasi SQL-Ledger yang sudah dimodifikasi** + template/config.  
> **Fresh install tetap bersih**: `users/members` default kosong (hanya `root login`).  
> **Backup produksi** disediakan terpisah di folder `db/` (dump DB + backup members) untuk restore/migrasi, tidak otomatis aktif saat clone.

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

> Jika `/sql-ledger` sudah ada dan bukan repo yang benar, update dengan:
> ```bash
> cd /sql-ledger
> sudo git config --global --add safe.directory /sql-ledger
> sudo git fetch origin
> sudo git reset --hard origin/fixmenu
> sudo chown -R www-data:www-data /sql-ledger
> sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
> sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
> ```

## 3. Konfigurasi Apache

```bash
sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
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
2. Password admin: `0d619b2a02ba76733b`
3. Klik **Add Dataset**.
4. Isi:
   - **Database**: nama dataset, mis. `ledger`
   - **Host**: `localhost`
   - **Port**: `5432`
   - **User**: `sql-ledger`
   - **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Templates**: pilih template
   - **Chart of Accounts**: pilih chart yang sesuai
   - **Encoding**: `UTF8` / `UNICODE`
5. Simpan. SQL-Ledger akan membuat database dan mengisi schema awal.
6. Klik **Add User** untuk membuat user login dataset.

### B. Pakai database bawaan repo (migrasi penuh)

Backup repo: `db/ledger.dump` (database) dan `db/ledger.members` (user SQL-Ledger).

1. Pastikan file backup ada:

```bash
ls /sql-ledger/db/ledger.dump /sql-ledger/db/ledger.members
```

Jika file tidak ada, update repo ke versi terbaru lalu cek ulang:

```bash
cd /sql-ledger
sudo git config --global --add safe.directory /sql-ledger
sudo git fetch origin
sudo git reset --hard origin/fixmenu
ls /sql-ledger/db/ledger.dump /sql-ledger/db/ledger.members
```

2. Restore database (hapus DB `ledger` lama jika ada, lalu buat ulang):

```bash
sudo -u postgres dropdb --if-exists ledger
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger
sudo -u postgres pg_restore -d ledger --no-owner --role="sql-ledger" /sql-ledger/db/ledger.dump
```

3. Restore user SQL-Ledger:

```bash
sudo cp /sql-ledger/db/ledger.members /sql-ledger/users/members
sudo chown www-data:www-data /sql-ledger/users/members
sudo chmod 640 /sql-ledger/users/members
```

4. Pastikan permission benar, lalu reload Apache:

```bash
sudo chown -R www-data:www-data /sql-ledger/users
sudo chmod 711 /sql-ledger/users
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
sudo systemctl restart apache2
```

> Jangan pakai **Add Dataset** untuk database hasil restore. Jika hanya restore DB tanpa `ledger.members`, daftarkan user lewat `admin.pl` > **Add User**.

## 6. Kredensial

### A. Fresh install (database baru)

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl
  URL      : http://SERVER/sql-ledger/login.pl
  User     : (dibuat di langkah 5A - Add User)
  Password : (dibuat di langkah 5A - Add User)

PostgreSQL
  Host     : localhost
  Port     : 5432
  User     : sql-ledger
  Password : bc02c45ea85fbfaed6e7b915
```

### B. Pakai database bawaan repo (migrasi penuh)

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl
  URL      : http://SERVER/sql-ledger/login.pl
  User     : admin@ledger
  Password : 0635cb5b5bcbd4abd3ec5de3

PostgreSQL
  Host     : localhost
  Port     : 5432
  Database : ledger
  User     : sql-ledger
  Password : bc02c45ea85fbfaed6e7b915
```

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
sudo git config --global --add safe.directory /sql-ledger
sudo git fetch origin
sudo git reset --hard origin/fixmenu
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
```

```bash
sudo systemctl restart apache2
```

Setelah update file UI/template/script, tekan **Ctrl+F5** di browser.
