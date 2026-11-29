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

### B. Restore backup dari repo (migrasi / produksi)

Repo menyertakan backup terpisah di folder `db/`:
- `db/ledger.dump` — backup PostgreSQL dataset produksi `ledger` (`pg_dump -Fc`).
- `db/db-new.dump` — backup PostgreSQL dataset `db-new`.
- `db/ledger.members` — backup `users/members` (user/dataset yang terdaftar di SQL-Ledger).

**Restore DB `ledger`:**

```bash
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger
sudo -u postgres pg_restore -d ledger --no-owner --role="sql-ledger" /sql-ledger/db/ledger.dump
```

**Restore DB `db-new` (opsional):**

```bash
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 db-new
sudo -u postgres pg_restore -d db-new --no-owner --role="sql-ledger" /sql-ledger/db/db-new.dump
```

**Daftarkan user SQL-Ledger:**

- **Opsi aman (disarankan):** di `admin.pl` klik **Add User**, isi koneksi ke DB yang sudah direstore, lalu set username/password login.
- **Opsi cepat (migrasi penuh):** salin backup members. Ini akan mengganti daftar user SQL-Ledger saat ini:

```bash
sudo cp /sql-ledger/db/ledger.members /sql-ledger/users/members
sudo chown www-data:www-data /sql-ledger/users/members
sudo chmod 640 /sql-ledger/users/members
```

> Jangan pakai **Add Dataset** untuk DB yang sudah direstore; Add Dataset membuat database baru.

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

- **Fresh install**: gunakan user dataset yang dibuat di langkah 5.
- **Restore backup `db/ledger.dump` + `db/ledger.members`**: kredensial mengikuti backup yang direstore (cek file backup/internal Anda). Jangan asumsikan password default fresh install.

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
sudo git pull origin fixmenu
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
```

```bash
sudo systemctl restart apache2
```

Setelah update file UI/template/script, tekan **Ctrl+F5** di browser.
