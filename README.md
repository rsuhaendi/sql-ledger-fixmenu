# SQL-Ledger ISP Fork

Fork SQL-Ledger untuk kebutuhan ISP: paket internet, status pelanggan **Aktif/Suspend**, tagih otomatis, field jaringan, komisi salesperson, dan CashFlow.

Fresh install tetap bersih.

## Fitur utama

- Paket internet: pilih paket, biaya bulanan dan bandwidth terisi otomatis.
- Status ISP: Aktif/Suspend, filter di Search Customer, dan riwayat perubahan.
- Tagih otomatis bulanan; customer Suspend dilewati dan tidak di-backfill.
- Field jaringan: Site, ODP, PON, kabel, sinyal, IP, PPPoE, koordinat.
- Komisi salesperson per invoice, pembayaran komisi, dan laporan.
- CashFlow: hitung uang fisik per pecahan, bandingkan dengan GL 1015.
- AR Transactions: kolom Site dan Status ISP untuk customer.

## 1. Install paket

```bash
sudo apt-get update
sudo apt-get install -y apache2 postgresql postgresql-contrib cron \
  perl libdbi-perl libdbd-pg-perl git \
  texlive-latex-base texlive-latex-extra texlive-fonts-recommended
sudo a2enmod cgi
sudo systemctl enable --now apache2 postgresql cron
```

## 2. Clone dan permission

```bash
sudo git clone --branch main https://github.com/rsuhaendi/sql-ledger-fixmenu.git /sql-ledger
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/members
# users/*.conf baru ada setelah login pertama, jadi jangan gagal bila belum ada:
sudo chmod 640 /sql-ledger/users/*.conf 2>/dev/null || true
# agar git sebagai root tidak menolak "unsafe repository":
sudo git config --global --add safe.directory /sql-ledger
```

Template default ada di `templates/ledger`; jangan rename atau hapus folder itu. File runtime `users/*.conf` tidak di-commit.

## 3. Apache

```bash
sudo cp /sql-ledger/config/examples/sql-ledger-apache.conf /etc/apache2/conf-available/sql-ledger.conf
sudo a2enconf sql-ledger
```

```bash
sudo systemctl restart apache2
```

Buka `http://SERVER/sql-ledger/admin.pl` untuk memastikan Apache berjalan.

## 4. Role PostgreSQL

```bash
sudo -u postgres psql -c "CREATE ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';" || \
sudo -u postgres psql -c "ALTER ROLE \"sql-ledger\" WITH LOGIN CREATEDB PASSWORD 'bc02c45ea85fbfaed6e7b915';"
```

Abaikan pesan `could not change directory ... Permission denied` selama hasilnya `CREATE ROLE` atau `ALTER ROLE`.

## 5. Dataset

`admin.pl` hanya punya tombol **Add Dataset**; tidak ada tombol Add User. Login `admin@<nama_dataset>` dibuat otomatis dari field **Password** saat Add Dataset. Pada instalasi fresh, daftar dataset kosong (hanya entri `root login` di `users/members`) sampai Anda membuat dataset pertama.

> Pastikan repo di server sudah versi terbaru (`git pull`) **sebelum** Add Dataset: chart default diambil dari `sql/Default-chart.sql` yang ada di repo, dan chart hanya dimuat saat dataset dibuat. Dataset yang sudah ada tidak ikut berubah.

### A. Fresh install

1. Buka `http://SERVER/sql-ledger/admin.pl`, password `0d619b2a02ba76733b`.
2. Klik **Add Dataset**, isi:
   - **Dataset**: `db1` (hindari nama `ledger` karena dipakai script backup/restore default)
   - **Host**: `localhost`, **Port**: `5432`
   - **User**: `sql-ledger`, **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Password** Administrator: password untuk `admin@db1`
   - **Use Templates**: `ledger`, **Multibyte Encoding**: `UTF8`
3. Terapkan seluruh penyesuaian kustom setelah dataset dibuat (skema asli dulu, baru custom). Perintah ini idempotent dan aman diulang:

```bash
sudo -u postgres psql -d db1 -f /sql-ledger/sql/Pg-upgrade-all-custom.sql
```

Catatan: sebagian skema kustom juga dimuat otomatis saat Add Dataset melalui `sql/Pg-custom_tables.sql`, tetapi menjalankan langkah ini memastikan semuanya terpasang (termasuk untuk database lama).

4. Login di `http://SERVER/sql-ledger/login.pl` sebagai `admin@db1`.

### B. Migrasi dataset lama (opsional)

Dipakai **hanya** jika dataset sudah ada sebelumnya (dibuat dengan versi lama, atau hasil restore backup lama) sehingga ada tabel/kolom kustom yang belum terpasang. Untuk instalasi fresh, lewati bagian ini.

```bash
# ganti db1 dengan nama dataset Anda
sudo -u postgres psql -d db1 -f /sql-ledger/sql/Pg-upgrade-all-custom.sql
```

Script ini hanya menambah yang belum ada (`IF NOT EXISTS`) dan aman dijalankan berulang kali.

Setelah itu, untuk customer lama yang status ISP-nya masih kosong, isi nilai default-nya:

```bash
sudo -u postgres psql -d db1 -f /sql-ledger/sql/Pg-upgrade-customer-isp-status-default.sql
```

## 6. Kredensial

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl (fresh install)
  User     : admin@<nama_dataset>
  Password : field Password saat Add Dataset

PostgreSQL
  Host     : localhost | Port: 5432
  User     : sql-ledger | Password: bc02c45ea85fbfaed6e7b915
```

> Password `admin.pl` tersimpan di `users/members` bagian `[root login]`. Jika server pernah di-restore dari backup lama, file itu bisa tertimpa sehingga password berubah — cek isi `users/members` bila login admin.pl ditolak.

## 7. Cron tagih otomatis

Cron membuat invoice bulanan untuk customer yang punya paket dan status bukan Suspend.

- **Prabayar**: siklus pertama = `startdate`.
- **Pascabayar**: siklus pertama = `startdate + 1 bulan`.
- **Toleransi/terms** hanya menggeser `duedate`; tidak menunda pembuatan invoice.
- **Suspend**: siklus selama suspend dilewati. Setelah Aktif kembali, `billing_resume` diisi awal bulan berjalan sehingga bulan suspend tidak di-backfill.

Tes tanpa membuat invoice:

```bash
cd /sql-ledger
perl bin/generate-invoice-cron.pl --dry-run
perl bin/generate-invoice-cron.pl --login=admin@nama_dataset --dry-run
```

Pasang cron sebagai file sistem `/etc/cron.d/sql-ledger-isp-invoice`:

```bash
sudo bash /sql-ledger/scripts/install-cron.sh
```

Default jadwalnya setiap hari pukul **23:00 WIB**. Untuk mengganti jam, pilih salah satu:

```bash
# pasang ulang dengan jam baru
sudo env CRON_HOUR=0 CRON_MINUTE=0 bash /sql-ledger/scripts/install-cron.sh

# atau edit langsung file cron yang sudah terpasang (kolom 1 = menit, 2 = jam)
sudo nano /etc/cron.d/sql-ledger-isp-invoice
```

Isi file cron setelah terpasang:

```cron
0 23 * * * root cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

`install-cron.sh` menolak memasang jika masih ada baris `generate-invoice-cron.pl` di crontab root, supaya invoice tidak dibuat dua kali. Hapus baris lama dengan `crontab -u root -e` bila pindah dari crontab root ke `/etc/cron.d`. Helper `scripts/install-ubuntu.sh` juga memanggil installer cron ini.

Pantau antrean di **AR → Reports → Status Cron**. Filter utama: Customer, From/To, Jenis Pembayaran, Status ISP, Tagihan, Salesperson, Paket, dan Invoice Number. Kolom bisa dipilih lewat **Include in Report**; jumlah baris tidak dibatasi dan ada baris **Total**.

## 8. Backup dan restore

### 8.1 Backup penuh (DB + Aplikasi + Konfigurasi + Cron)

Backup penuh menyimpan seluruh konfigurasi dan data agar bisa dipulihkan ke keadaan sebelumnya.

```bash
sudo bash /sql-ledger/scripts/backup.sh
# Hasil: /var/backups/sql-ledger/<tanggal-jam>/
```

Isi backup:

- `ledger.dump` — dump PostgreSQL format custom.
- `sql-ledger-app.tar.gz` — aplikasi & konfigurasi: `sql-ledger.conf`, `users`, `templates`, `spool`, `menu.ini`, `config`, `scripts`, `sql`, `bin`, `SL`, `css`, `js`, `locale`, `images`, `*.pl`.
- `cron/` — file sistem `/etc/cron.d/sql-ledger-*` dan `cron/root.crontab` (jika ada).

Backup disimpan di `/var/backups/sql-ledger/<tanggal-jam>/`. Isi bersifat sensitif; jangan bagikan ke publik.

**Opsional: salin ke NAS Synology**

```bash
sudo env NAS_DIR=/mnt/nas-db-sql/full NAS_REQUIRED=0 NAS_KEEP_DAYS=30 NAS_KEEP_COUNT=1 \
  bash /sql-ledger/scripts/backup.sh
```

Jika `NAS_DIR` diisi dan mount point NAS aktif (`/mnt/nas-db-sql`), backup penuh akan disalin ke NAS. `NAS_KEEP_COUNT=1` menyimpan hanya 1 backup terbaru di NAS (lainnya otomatis dihapus). `NAS_REQUIRED=1` akan gagal jika NAS tidak aktif.

### 8.2 Backup database harian (otomatis)

Backup database dibuat otomatis tiap hari pukul **02:00 WIB** melalui cron.

```bash
sudo env DB_NAMES="ledger" KEEP_DAYS=14 NAS_DIR=/mnt/nas-db-sql/db NAS_REQUIRED=0 NAS_KEEP_DAYS=14 NAS_KEEP_COUNT=1 \
  bash /sql-ledger/scripts/install-backup-cron.sh
```

Hasil:

- Lokal: `/var/backups/sql-ledger/db/<tanggal-jam>/ledger.dump`
- NAS: `/mnt/nas-db-sql/db/<tanggal-jam>/ledger.dump`
- Retensi: 14 hari di lokal, **1 terbaru** di NAS (`NAS_KEEP_COUNT=1`).
- Log: `/var/log/sql-ledger-db-backup.log`.

### 8.3 Restore

```bash
sudo bash /sql-ledger/scripts/restore.sh latest
```

Atau restore dari folder spesifik:

```bash
sudo bash /sql-ledger/scripts/restore.sh /var/backups/sql-ledger/<tanggal-jam>
# atau dari NAS:
sudo bash /sql-ledger/scripts/restore.sh /mnt/nas-db-sql/full/<tanggal-jam>
```

Script akan:

1. Memilih backup terbaru jika argumen `latest`.
2. Menghentikan Apache.
3. Menyimpan dump ke file temp (kalo sumber dari mount NAS/CIFS punya permission ketat).
4. `dropdb` → `createdb` → `pg_restore` ke database `ledger`.
5. Extract `sql-ledger-app.tar.gz` kembali ke `/sql-ledger`.
6. Restore konfigurasi cron dari backup.
7. Menjalankan Apache kembali.
8. Pesan akhir: `Ctrl+F5 di browser`.

Folder backup bisa berasal dari mana saja (lokal, NAS, atau hasil salin manual) selama isinya `ledger.dump` + `sql-ledger-app.tar.gz`.

**Restore database saja** (mis. dari backup harian di `db/` yang hanya berisi dump):

```bash
DUMP=/mnt/nas-db-sql/db/<tanggal-jam>/ledger.dump      # atau /var/backups/sql-ledger/db/<tanggal-jam>/ledger.dump
sudo systemctl stop apache2
sudo -u postgres dropdb --if-exists ledger
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger
sudo -u postgres pg_restore -d ledger --no-owner --role="sql-ledger" "$DUMP"
sudo systemctl start apache2
```

Sesuaikan nama database (`ledger`/`db1`) dengan dataset yang ingin dipulihkan. Jangan restore ke database yang sedang dipakai.

**Catatan penting:**

- Restore **menimpa** database `ledger` (default `DB_NAME`) dan seluruh file aplikasi di `/sql-ledger`.
- Jangan jalankan dengan `DB_NAME=db1` jika tidak ingin database aktif `db1` di-**drop** dan diganti isi backup.
- File `users/` ikut kembali ke versi saat backup dibuat: entri `users/members` dan login seperti `admin@db1` yang dibuat setelahnya bisa **hilang/berubah**.
- Penanda sesi `users/*.active` otomatis dibersihkan setelah restore agar bisa login.
- Sebaiknya amankan kondisi sekarang dulu: `sudo bash /sql-ledger/scripts/backup.sh`.
- Pastikan tidak ada transaksi sedang dibaca sebelum restore.

## 9. Update aplikasi

```bash
cd /sql-ledger
sudo git config --global --add safe.directory /sql-ledger
sudo git fetch origin
sudo git reset --hard origin/main
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/members
sudo chmod 640 /sql-ledger/users/*.conf 2>/dev/null || true
sudo systemctl restart apache2
```

Setelah update, tekan **Ctrl+F5** di browser. Jika ada perubahan skema, jalankan ulang `sql/Pg-upgrade-all-custom.sql`.
