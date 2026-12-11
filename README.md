# SQL-Ledger ISP Fork

Fork SQL-Ledger untuk kebutuhan ISP: paket internet, status pelanggan **Aktif/Suspend**, tagih otomatis, field jaringan, komisi salesperson, dan CashFlow.

Fresh install tetap bersih. Backup produksi disimpan terpisah di `db/` dan **tidak aktif otomatis** saat clone.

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
   - **Dataset**: `db1` (jangan `ledger`; nama ini dipakai untuk restore repo)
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

### B. Restore database bawaan repo

1. Di `admin.pl`, klik **Add Dataset** dan buat dataset baru, mis. `ledger_repo`.
2. Isi field **Password** untuk login `admin@ledger_repo`.
3. Timpa isi dataset dengan dump repo:

```bash
sudo -u postgres dropdb ledger_repo
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger_repo
sudo -u postgres pg_restore -d ledger_repo --no-owner --role="sql-ledger" /sql-ledger/db/ledger.dump
```

4. Login sebagai `admin@ledger_repo`.

> Jangan menyalin `db/ledger.members` pada alur restore. File itu backup members produksi dan tidak boleh aktif otomatis saat clone.
>
> Jangan restore ke database yang sedang dipakai. Jika nama dataset berbeda, sesuaikan perintah dan login `admin@<nama_db>`.

### C. Migrasi dataset lama

```bash
sudo -u postgres psql -d <nama_dataset> -f /sql-ledger/sql/Pg-upgrade-all-custom.sql
```

File ini aman dijalankan berulang kali dan mencakup seluruh penyesuaian skema kustom.

## 6. Kredensial

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl (fresh install)
  User     : admin@<nama_dataset>
  Password : field Password saat Add Dataset

login.pl (restore repo)
  User     : admin@ledger_repo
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

Default jadwalnya setiap hari pukul **23:00 WIB**. Untuk mengganti jam:

```bash
sudo env CRON_HOUR=0 CRON_MINUTE=0 bash /sql-ledger/scripts/install-cron.sh
```

Isi file cron setelah terpasang:

```cron
0 23 * * * root cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

`install-cron.sh` menolak memasang jika masih ada baris `generate-invoice-cron.pl` di crontab root, supaya invoice tidak dibuat dua kali. Hapus baris lama dengan `crontab -u root -e` bila pindah dari crontab root ke `/etc/cron.d`. Helper `scripts/install-ubuntu.sh` juga memanggil installer cron ini.

Pantau antrean di **AR → Reports → Status Cron**. Filter utama: Customer, From/To, Jenis Pembayaran, Status ISP, Tagihan, Salesperson, Paket, dan Invoice Number. Kolom bisa dipilih lewat **Include in Report**; jumlah baris tidak dibatasi dan ada baris **Total**.

## 8. Status customer dan History Suspend

Status diatur di **Edit Customer → Status**:

- **Aktif**: tagihan berjalan normal.
- **Suspend**: cron melewati customer; tidak ada invoice baru.

Saat diubah dari Suspend ke Aktif, sistem mencatat `billing_resume` dan riwayat perubahan. Lihat **Customers → Reports → History Suspend** untuk tanggal dan jam perubahan, Address, Site, Salesperson, Status, Awal Siklus, dan Petugas.

Perubahan paket (biaya bulanan) customer juga dicatat otomatis; lihat **Customers → Reports → History Paket** untuk paket lama/baru dan biaya lama/baru.

**Awal Siklus** adalah tanggal 1 bulan saat reaktivasi, bukan tanggal reaktivasi persis. Contoh: diaktifkan kembali 30 Nov 2026 → Awal Siklus `11-01-2026`; invoice November tetap ditagih, April–Mei yang suspend tidak.

Untuk data lama, isi default status customer dengan:

```bash
sudo -u postgres psql -d <nama_dataset> -f /sql-ledger/sql/Pg-upgrade-customer-isp-status-default.sql
```

## 9. CashFlow

Menu **Cash → CashFlow** langsung membuka satu halaman rekonsiliasi.

- Uang fisik diinput per pecahan (**Kas Aktual**), lalu dibandingkan dengan GL **1015 Kas Rupiah**.
- Akun 1010–1015 adalah akun pembukuan GL; tidak ada input bank terpisah.
- Klik **Edit** untuk membuka kolom Jumlah, lalu **Simpan**. Setiap Simpan membuat **baris baru** di `cash_recon`.
- Tanggal otomatis hari ini; format mengikuti Preferences, tahun selalu 4 digit.
- Status: **OK** hijau, **SELISIH** orange bila fisik lebih besar, **SELISIH** merah bila lebih kecil, **BELUM DIHITUNG** orange.

Tabel **Saldo GL**: 1010 Bank BCA, 1011 Bank Mandiri, 1012 a/c DANA, 1013 Kas Umar, 1014 Kas B'Opi, 1015 Kas Rupiah.

Tombol: **Lacak Selisih**, **Print**, **History**, **Tambah Penerimaan**, **Tambah Pengeluaran**, **Edit/Simpan**.

- **Tambah Penerimaan** → Cash → Receipts; **Tambah Pengeluaran** → form AP.
- Kesalahan bayar (underpayment/overpayment) dilihat di **Cash → Reports → Payment Errors**; bagian AR menampilkan **Address | Site | Salesperson**. Bagian AP tidak diubah.
- **AR → Reports → Transactions** punya checkbox **Site** dan **Status ISP**; **Address**, **Site**, **Status ISP**, dan **Salesperson** tercentang default di sisi AR.

## 10. Backup dan restore

### 10.1 Backup penuh (DB + Aplikasi + Konfigurasi + Cron)

Backup penuh menyimpan seluruh konfigurasi dan data agar bisa dipulihkan ke keadaan sebelumnya.

```bash
sudo bash /sql-ledger/scripts/backup.sh
# Hasil: /var/backups/sql-ledger/<tanggal-jam>/
```

Isi backup:

- `ledger.dump` — dump PostgreSQL format custom.
- `sql-ledger-app.tar.gz` — `sql-ledger.conf`, `users`, `templates`, `spool`, `menu.ini`, `config`, `scripts`, `sql`.
- `cron/` — file sistem `/etc/cron.d/sql-ledger-*` dan `cron/root.crontab` (jika ada).

Backup disimpan di `/var/backups/sql-ledger/<tanggal-jam>/`. Isi bersifat sensitif; jangan bagikan ke publik.

**Opsional: salin ke NAS Synology**

```bash
sudo env NAS_DIR=/mnt/nas-db-sql/full NAS_REQUIRED=0 NAS_KEEP_DAYS=30 NAS_KEEP_COUNT=1 \
  bash /sql-ledger/scripts/backup.sh
```

Jika `NAS_DIR` diisi dan mount point NAS aktif (`/mnt/nas-db-sql`), backup penuh akan disalin ke NAS. `NAS_KEEP_COUNT=1` menyimpan hanya 1 backup terbaru di NAS (lainnya otomatis dihapus). `NAS_REQUIRED=1` akan gagal jika NAS tidak aktif.

### 10.2 Backup database harian (otomatis)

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

### 10.3 Restore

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

**Catatan penting:**

- Restore **menimpa** database `ledger` (default `DB_NAME`) dan seluruh file aplikasi di `/sql-ledger`.
- Jangan jalankan dengan `DB_NAME=db1` jika tidak ingin database aktif `db1` di-**drop** dan diganti isi backup.
- File `users/` ikut kembali ke versi saat backup dibuat: entri `users/members` dan login seperti `admin@db1` yang dibuat setelahnya bisa **hilang/berubah**.
- Penanda sesi `users/*.active` otomatis dibersihkan setelah restore agar bisa login.
- Sebaiknya amankan kondisi sekarang dulu: `sudo bash /sql-ledger/scripts/backup.sh`.
- Pastikan tidak ada transaksi sedang dibaca sebelum restore.

## 11. Update aplikasi

```bash
cd /sql-ledger
sudo git config --global --add safe.directory /sql-ledger
sudo git fetch origin
sudo git reset --hard origin/main
sudo chown -R www-data:www-data /sql-ledger
sudo chmod 711 /sql-ledger/users /sql-ledger/templates /sql-ledger/spool /sql-ledger/images
sudo chmod 640 /sql-ledger/users/*.conf /sql-ledger/users/members
sudo systemctl restart apache2
```

Setelah update, tekan **Ctrl+F5** di browser. Jika ada perubahan skema, jalankan ulang `sql/Pg-upgrade-all-custom.sql`.
