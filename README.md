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

Pilih salah satu jalur. Langkah 1–4 sama untuk keduanya.

### A. Fresh install (database baru)

1. Buka: `http://SERVER/sql-ledger/admin.pl`
2. Password admin: `0d619b2a02ba76733b`
3. Klik **Add Dataset**.
4. Isi:
   - **Database**: nama dataset, mis. `db-1` (jangan gunakan `ledger` karena akan konflik dengan database bawaan repo saat restore)
   - **Host**: `localhost`
   - **Port**: `5432`
   - **User**: `sql-ledger`
   - **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Templates**: pilih template
   - **Chart of Accounts**: pilih chart yang sesuai
   - **Encoding**: `UTF8` / `UNICODE`
5. Simpan, lalu klik **Add User** untuk membuat user login dataset.

### B. Pakai database bawaan repo

Backup repo: `db/ledger.dump` (backup PostgreSQL, berisi data/schema; user login SQL-Ledger tidak termasuk).

> **Penting:** Jangan gunakan nama database `ledger` untuk fresh install/dataset baru, karena nama `ledger` akan konflik dengan database bawaan repo saat restore. Gunakan nama lain, mis. `db-1`.

1. Pastikan file backup ada:

```bash
ls /sql-ledger/db/ledger.dump
```

> Jika file tidak ada, update repo lalu cek ulang:
> ```bash
> cd /sql-ledger
> sudo git config --global --add safe.directory /sql-ledger
> sudo git fetch origin
> sudo git reset --hard origin/fixmenu
> sudo chown -R www-data:www-data /sql-ledger
> sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
> sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
> ```

2. Restore database ke nama DB terpisah (contoh: `ledger_repo`):

```bash
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger_repo
sudo -u postgres pg_restore -d ledger_repo --no-owner --role="sql-ledger" /sql-ledger/db/ledger.dump
```

> Jangan restore ke nama DB yang sudah dipakai (mis. DB fresh install). Gunakan nama baru seperti `ledger_repo`.

3. Buka `admin.pl` > **Add User**, lalu daftarkan user login ke database hasil restore:
   - **Database**: `ledger_repo` (atau nama yang Anda pakai di langkah 2)
   - **Host**: `localhost`
   - **Port**: `5432`
   - **User**: `sql-ledger`
   - **Password**: `bc02c45ea85fbfaed6e7b915`

> Jangan pakai **Add Dataset** untuk database hasil restore.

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

### B. Pakai database bawaan repo

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl
  URL      : http://SERVER/sql-ledger/login.pl
  User     : (dibuat di langkah 5B - Add User)
  Password : (dibuat di langkah 5B - Add User)

PostgreSQL
  Host     : localhost
  Port     : 5432
  Database : (nama DB restore, mis. ledger_repo)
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
