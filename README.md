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

1. Buka `http://SERVER/sql-ledger/admin.pl`, password `0d619b2a02ba76733b`.
2. Klik **Add Dataset** → layar pertama (koneksi database):
   - **Host**: `localhost`, **Port**: `5432`
   - **User**: `sql-ledger`, **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Database default**: `template1`
   - Klik **Continue**.
3. Layar kedua (data dataset):
   - **Dataset**: `db1` (hindari nama `ledger` karena dipakai script backup/restore default)
   - **Company**: nama perusahaan Anda
   - **Name**: `Admin`
   - **Password** Administrator: password untuk `admin@db1`
   - **Use Templates**: `ledger`
   - **Chart of Accounts**: `Bahasa-Indonesia-Default` (chart Indonesia 76 akun)
   - **Multibyte Encoding**: `UTF8`
   - Klik **Continue**.
4. Login di `http://SERVER/sql-ledger/login.pl` sebagai `admin@db1` dengan password yang Anda isi tadi.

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

## 7. Cron tagih otomatis

Pasang cron ini agar invoice bulanan dibuat otomatis (cukup sekali):

```bash
sudo bash /sql-ledger/scripts/install-cron.sh
```

Pada fresh install tidak ada langkah tambahan. Jika `install-cron.sh` menolak dengan pesan cron lama, artinya server itu dulu pernah memakai cron versi lama di crontab root (supaya invoice tidak dibuat dua kali). Hapus baris lamanya dengan:

```bash
sudo crontab -u root -e    # hapus baris yang memuat generate-invoice-cron.pl
```

Cron membuat invoice bulanan untuk customer yang punya paket dan status bukan Suspend.

- **Prabayar**: siklus pertama = `startdate`.
- **Pascabayar**: siklus pertama = `startdate + 1 bulan`.
- **Toleransi/terms** hanya menggeser `duedate`; tidak menunda pembuatan invoice.
- **Suspend**: siklus selama suspend dilewati. Setelah Aktif kembali, `billing_resume` diisi awal bulan berjalan sehingga bulan suspend tidak di-backfill.
- **Batas bawah tagih**: siklus sebelum tanggal di `config/billing-start` tidak dibuat. File berisi satu tanggal `YYYY-MM-DD` (boleh didahului baris komentar `#`). Batas ini juga berlaku di **AR → Status Cron** dan untuk generate manual dari halaman itu, supaya saldo/remaining customer hasil migrasi tidak berubah. Untuk sementara bisa dioverride dengan `--from=YYYY-MM-DD`.

Tes tanpa membuat invoice:

```bash
cd /sql-ledger
perl bin/generate-invoice-cron.pl --dry-run
perl bin/generate-invoice-cron.pl --login=admin@nama_dataset --dry-run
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

Cek apakah cron sudah terpasang dan jadwalnya benar:

```bash
# 1. service cron berjalan
systemctl is-active cron

# 2. file cron ada dan jadwalnya (kolom 1 = menit, 2 = jam)
cat /etc/cron.d/sql-ledger-isp-invoice

# 3. tidak ada cron dobel di crontab root
sudo crontab -u root -l | grep -i generate-invoice || echo "tidak ada cron dobel"

# 4. hasil tagih terakhir (setelah jadwal berjalan)
tail -20 /var/log/sql-ledger-isp-invoice.log
```

Catatan: file di `/etc/cron.d/` tidak muncul di `crontab -l` — itu normal, cron membacanya terpisah dari crontab user.

Hasil tagih otomatis bisa dipantau di **AR → Reports → Status Cron**: daftar antrean invoice yang dibuat cron, lengkap dengan filter (Customer, From/To, Status ISP, Tagihan, Salesperson, Paket, Invoice Number, dll.), pilihan kolom lewat **Include in Report**, dan baris **Total**.

## 8. Backup dan restore

### 8.1 Backup penuh (DB + Aplikasi + Konfigurasi + Cron)

Backup penuh menyimpan seluruh konfigurasi dan data agar bisa dipulihkan ke keadaan sebelumnya.

```bash
sudo bash /sql-ledger/scripts/backup.sh
# Hasil: /var/backups/sql-ledger/<tanggal-jam>/
```

Isi backup:

- `<DB_NAME>.dump` — dump PostgreSQL (default `ledger`; mengikuti `DB_NAME`, mis. `db1`, `db6`, `db7`).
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
sudo env KEEP_DAYS=14 NAS_DIR=/mnt/nas-db-sql/db NAS_REQUIRED=0 NAS_KEEP_DAYS=14 NAS_KEEP_COUNT=1 \
  bash /sql-ledger/scripts/install-backup-cron.sh
```

Tanpa `DB_NAMES`, **semua database aplikasi** (selain `postgres` dan template) otomatis dibackup masing-masing. Untuk membatasi ke database tertentu, isi daftarnya dipisah spasi, mis. `DB_NAMES="db6 db7"`. Satu database gagal tidak menghentikan backup database lainnya.

Hasil:

- Lokal: `/var/backups/sql-ledger/db/<tanggal-jam>/<nama_db>.dump`
- NAS: `/mnt/nas-db-sql/db/<tanggal-jam>/<nama_db>.dump`
- Retensi: 14 hari di lokal, **1 terbaru** di NAS (`NAS_KEEP_COUNT=1`).
- Log: `/var/log/sql-ledger-db-backup.log`.

Cek cron backup sudah terpasang dan jadwalnya:

```bash
# 1. file cron backup (harian) dan backup penuh
cat /etc/cron.d/sql-ledger-db-backup
cat /etc/cron.d/sql-ledger-full-backup

# 2. hasil backup terakhir
tail -20 /var/log/sql-ledger-db-backup.log

# 3. file backup terbaru
ls -lt /var/backups/sql-ledger/db/ | head -3
```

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
4. `dropdb` → `createdb` → `pg_restore` ke database `ledger` (atau `DB_NAME` yang Anda tentukan).
5. Extract `sql-ledger-app.tar.gz` kembali ke `/sql-ledger`.
6. Restore konfigurasi cron dari backup.
7. Menjalankan Apache kembali.
8. Pesan akhir: `Ctrl+F5 di browser`.

Folder backup bisa berasal dari mana saja (lokal, NAS, atau hasil salin manual) selama isinya `ledger.dump` + `sql-ledger-app.tar.gz`.

**Restore database saja** (dari backup harian `backup-db.sh` yang hanya berisi dump) memakai script terpisah. Pilih database tujuan dengan `DB_NAME`:

```bash
# database default (ledger)
sudo bash /sql-ledger/scripts/restore-db.sh latest

# database tertentu, mis. db7 (jika ada db6 dan db7)
sudo DB_NAME=db7 bash /sql-ledger/scripts/restore-db.sh latest

# dari folder backup atau file dump tertentu
sudo bash /sql-ledger/scripts/restore-db.sh /var/backups/sql-ledger/db/<tanggal-jam>
sudo DB_NAME=db7 bash /sql-ledger/scripts/restore-db.sh /path/ke/ledger.dump

# contoh lengkap: restore ke db7 dari folder backup tertentu
sudo DB_NAME=db7 bash /sql-ledger/scripts/restore-db.sh /home/ubuntu/backup-sql/db/20261212-020001
```

Jika argumennya folder, script mencari `<DB_NAME>.dump`; bila tidak ada tetapi folder hanya berisi **satu** file dump (mis. `ledger.dump`), file itu otomatis dipakai. Kalau ada beberapa dump, sebutkan salah satu file-nya langsung.

Script ini dirancang aman dari kegagalan: dump divalidasi dulu, restore dilakukan ke database sementara dan diverifikasi, **baru** database lama ditukar. Jika ada yang gagal, database lama tidak diubah dan muncul pesan `RESTORE GAGAL`. File aplikasi di `/sql-ledger` tidak disentuh.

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
# simpan file runtime yang dikelola aplikasi (akan tertimpa git reset):
sudo mkdir -p /tmp/sl-users-runtime
sudo cp -a users/members "users/root login.conf" /tmp/sl-users-runtime/ 2>/dev/null || true
sudo git fetch origin
sudo git reset --hard origin/main
sudo cp -a /tmp/sl-users-runtime/members users/members 2>/dev/null || true
sudo cp -a "/tmp/sl-users-runtime/root login.conf" "users/root login.conf" 2>/dev/null || true
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/members
sudo chmod 640 /sql-ledger/users/*.conf 2>/dev/null || true
sudo systemctl restart apache2
```

> `git reset --hard` akan mengembalikan file yang ter-track di git ke versi repo. `users/members` dan `users/root login.conf` adalah file runtime — tanpa langkah simpan/pulihkan di atas, daftar dataset dan password admin.pl bisa hilang.

Setelah update, tekan **Ctrl+F5** di browser.

Jika ada perubahan skema (update dari versi lama), jalankan penyesuaian kustom untuk dataset Anda:

```bash
sudo -u postgres psql -d db1 -f /sql-ledger/sql/Pg-upgrade-all-custom.sql
```

Untuk customer lama yang status ISP-nya masih kosong:

```bash
sudo -u postgres psql -d db1 -f /sql-ledger/sql/Pg-upgrade-customer-isp-status-default.sql
```

Kedua script hanya menambah/mengisi yang belum ada dan aman dijalankan berulang kali; tidak menghapus data.

## 10. Tampilan HP (mobile)

Tampilan HP aktif otomatis tanpa pengaturan: di layar sempit aplikasi memakai `css/sql-ledger-mobile.css`, sedangkan desktop tetap memakai stylesheet tema seperti biasa. Yang berubah hanya tampilan; fungsi, logika, dan database tidak berubah.

- `SL/Form.pm` menambahkan `<meta name=viewport>`, stylesheet mobile, dan `js/sql-ledger-mobile.js` (hanya di halaman HP).
- Di HP, `menu.pl?action=display` langsung menampilkan menu (tanpa frameset) sebagai daftar kartu yang bisa dibuka-tutup dan dicari; tautan menu membuka halaman di tab yang sama.
- Halaman isi mendapat navigasi bawah **Menu / Atas / Logout**.
- Form ditumpuk (label di atas field), tabel laporan lebar bisa digeser di dalam kotaknya, dan tombol aksi dikelompokkan sebagai grid.
- Untuk uji di desktop: tambahkan `&sl_mobile=1` pada URL (paksa tampilan HP) atau `&sl_mobile=0` (paksa tampilan desktop). Berlaku untuk request itu saja. `&mobile=1` / `&mobile=0` juga masih didukung.
- Tampilan HP hanya aktif di perangkat sentuh (pointer kasar) berlayar ≤ 1366px; desktop tidak tersentuh. Aturannya ada di `css/sql-ledger-mobile.css`.

## 11. Alternatif Apache: PSGI/Plack

Aplikasi yang sama bisa dilayani server PSGI modern tanpa mengubah logika maupun database:

```bash
sudo cpanm --installdeps .                          # Plack, CGI::Compile, CGI::Emulate::PSGI, dll.
plackup app.psgi                                   # tes cepat (HTTP::Server::PSGI)
plackup -s Starman --workers 4 --port 5000 app.psgi # produksi
```

`app.psgi` hanya melayani `*.pl` di root, folder `css/`, `js/`, `images/`, `index.html`, dan `favicon.ico`. File konfigurasi, `users/`, `sql/`, `.git`, dan `setup.pl` tidak pernah terekspos. Setiap request dijalankan sebagai proses CGI baru (mode aman, perilaku sama dengan Apache CGI). Jika dipasang di belakang reverse proxy dengan prefix `/sql-ledger`, teruskan path tanpa prefix ke aplikasi.

Test regresi logika inti (tanpa database): `prove -l t/`.
