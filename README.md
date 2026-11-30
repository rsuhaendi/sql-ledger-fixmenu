# SQL-Ledger ISP Fork

> Repo ini berisi **aplikasi SQL-Ledger yang sudah dimodifikasi untuk kebutuhan ISP (Internet Service Provider)** + template/config.  
> Fitur utama tambahan: tagih otomatis paket internet, field jaringan per-customer, komisi salesperson, manajemen status pelanggan (Aktif / Suspend), dan pencatatan cashflow harian.  
> **Fresh install tetap bersih**: `users/members` default kosong (hanya `root login`).  
> **Backup produksi** disediakan terpisah di folder `db/` (dump DB + backup members) untuk restore/migrasi, **tidak otomatis aktif** saat clone.

---

## Fitur Tambahan (vs SQL-Ledger vanilla)

| Fitur | Keterangan |
|---|---|
| **Paket Internet** | Pilih paket dari Goods & Services → Biaya Bulanan & Bandwidth otomatis terisi |
| **Status ISP** | Customer bisa di-set **Aktif** atau **Suspend** melalui form |
| **Tagih otomatis** | Cron harian menghasilkan invoice per siklus; customer Suspend dilewati |
| **Field jaringan** | Site, ODP, PON, kabel, sinyal, IP, PPPoE, koordinat GPS |
| **Komisi salesperson** | Komisi otomatis per invoice, potongan, laporan & pembayaran |
| **Filter & export** | Filter customer per status ISP, billing type, PPN; export CSV |
| **No. KTP** | Field KTP terpisah dari Title pada data kontak |
| **CashFlow** | Satu halaman: hitung fisik uang per pecahan (**Kas Aktual**), bandingkan ke GL 1015, lalu Simpan |

---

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

> Template default repo ada di `templates/ledger`. Config user/dataset harus memakai `templates => 'ledger'`. **Jangan rename/hapus folder `templates/ledger`** (logo cetak HTML/TeX mengacu ke path ini).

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

> Jika muncul `could not change directory ... Permission denied`, abaikan — lihat apakah output menampilkan `CREATE ROLE` atau `ALTER ROLE`.

## 5. Siapkan dataset

Pilih salah satu jalur. `admin.pl` **hanya menyediakan tombol Add Dataset** (tidak ada tombol Add User) — user login `admin@<nama_dataset>` dibuat otomatis dari field **Password** saat Add Dataset.

### A. Fresh install (database baru)

1. Buka: `http://SERVER/sql-ledger/admin.pl`
2. Password admin: `0d619b2a02ba76733b`
3. Klik **Add Dataset**, isi:
   - **Dataset**: nama database baru, mis. `db-1` (**jangan pakai `ledger`** karena akan konflik dengan database bawaan repo saat restore)
   - **Host**: `localhost` · **Port**: `5432`
   - **User**: `sql-ledger` · **Password**: `bc02c45ea85fbfaed6e7b915`
   - **Password** (Administrator): password login `admin@db-1` yang Anda inginkan
   - **Use Templates**: `ledger` · **Create Chart of Accounts**: sesuai kebutuhan · **Multibyte Encoding**: `UTF8`
4. Simpan sampai dataset berhasil dibuat, lalu jalankan migrasi skema kustom:

```bash
psql -U sql-ledger -d db-1 -f /sql-ledger/sql/Pg-upgrade-all-custom.sql
```

5. Login ke `http://SERVER/sql-ledger/login.pl` dengan `admin@db-1` dan password Administrator dari langkah 3.

### B. Restore database bawaan repo

1. Buka `http://SERVER/sql-ledger/admin.pl` (password `0d619b2a02ba76733b`), klik **Add Dataset**.
2. Isi dengan nama **baru**, mis. `ledger_repo` (jangan sama dengan DB yang sudah dipakai), lengkap dengan field **Password** untuk login `admin@ledger_repo`. Field Templates/Chart/Encoding bebas karena akan terganti oleh dump.
3. Simpan sampai berhasil, lalu timpa isi DB `ledger_repo` dengan backup repo:

```bash
sudo -u postgres dropdb ledger_repo
sudo -u postgres createdb -O "sql-ledger" -E UTF8 -T template0 ledger_repo
sudo -u postgres pg_restore -d ledger_repo --no-owner --role="sql-ledger" /sql-ledger/db/ledger.dump
```

4. Login ke `http://SERVER/sql-ledger/login.pl` dengan `admin@ledger_repo` dan password dari langkah 2.

> **Jangan salin `db/ledger.members` pada alur 5B.** File itu adalah backup members produksi dan tidak boleh otomatis aktif saat clone/fresh install.  
> Jangan restore ke nama database yang sedang dipakai. Nama `ledger_repo` hanya contoh; jika memakai nama lain, sesuaikan perintah dan login (`admin@<nama_db>`).

## 6. Kredensial

```text
admin.pl
  URL      : http://SERVER/sql-ledger/admin.pl
  Password : 0d619b2a02ba76733b

login.pl  (fresh install)
  URL      : http://SERVER/sql-ledger/login.pl
  User     : admin@<nama_dataset>
  Password : (field Password saat Add Dataset)

login.pl  (restore repo)
  URL      : http://SERVER/sql-ledger/login.pl
  User     : admin@ledger_repo
  Password : (field Password saat Add Dataset)

PostgreSQL
  Host     : localhost  |  Port : 5432
  User     : sql-ledger |  Password : bc02c45ea85fbfaed6e7b915
```

## 7. Cron tagih otomatis ISP

Cron menghasilkan invoice bulanan untuk setiap customer yang punya paket aktif.  
Customer dengan **Status = Suspend** dilewati otomatis.

```bash
# Test dulu tanpa membuat invoice sungguhan:
cd /sql-ledger && perl bin/generate-invoice-cron.pl --dry-run

# Jika login bukan admin@ledger:
perl bin/generate-invoice-cron.pl --login=admin@nama_dataset --dry-run
```

Tambahkan ke crontab (jalankan tiap hari pukul 00:00):

```cron
0 0 * * * cd /sql-ledger && /usr/bin/perl bin/generate-invoice-cron.pl >> /var/log/sql-ledger-isp-invoice.log 2>&1
```

Untuk memantau antreannya, buka menu **AR → Reports → Status Cron**.

Gaya filter mengikuti halaman **AR → Reports → Transactions**: form filter di bagian atas, tombol **Continue**, serta checkbox **Include in Report** untuk memilih kolom yang tampil. Kolom yang bisa dicentang: **Cycle, Customer, Address, Site, Salesperson, Jenis, Status ISP, Paket, Amount, Status Tagihan, Invoice**.

- **Status ISP** menampilkan `Aktif` (hijau) atau `Suspend` (merah) sesuai field Status di Edit Customer.
- **Status Tagihan** menampilkan `Belum` (belum punya invoice) atau `Sudah` (sudah ada invoice, bisa diklik).

Perhatikan: filter **Status ISP** defaultnya **Aktif**, mengikuti perilaku cron yang melewati customer Suspend. Pilih **Semua** bila ingin melihat juga customer Suspend beserta invoice yang sudah dibuat untuknya.

Filter yang tersedia:

- **Customer** — pencarian nama atau nomor customer.
- **From / To** — keduanya defaultnya hari ini, sama dengan batas cron. Kosongkan **From** untuk melihat semua siklus sampai **To**, atau kosongkan keduanya untuk melihat semua siklus.
- **Jenis Pembayaran** — Semua / Prabayar / Pascabayar.
- **Status ISP** — Aktif (default, sesuai cron) / Suspend / Semua.
- **Tagihan** — Belum ditagih (default) / Sudah ditagih / Semua.
- **Salesperson** — filter berdasarkan salesperson customer.
- **Paket** — pencarian deskripsi paket.
- **Invoice Number** — pencarian nomor invoice.

Baris **Belum** berarti siklus belum punya invoice (`ar.billing_cycle` kosong); baris **Sudah** menautkan ke invoice yang sudah dibuat.

**Jumlah baris tidak dibatasi** — semua siklus yang cocok dengan filter ditampilkan, dengan baris **Total** di bawah. Gunakan filter periode/customer untuk mempersempit hasil bila data besar.

## 8. Manajemen Status Customer (Aktif / Suspend)

Status customer diatur di form **Edit Customer → field Status**:

- **Aktif** — customer aktif, tagihan berjalan normal.
- **Suspend** — tagihan dihentikan sementara; cron billing melewati customer ini.

Untuk mengaktifkan kembali, cukup ubah Status ke **Aktif** dan simpan.

**Siklus saat layanan mati tidak ditagih.** Saat status diubah dari **Suspend** ke **Aktif**, sistem otomatis mencatat awal siklus baru di awal bulan berjalan (kolom internal `customer.billing_resume`). Cron hanya membuat invoice untuk siklus dari awal bulan itu onward, jadi bulan-bulan saat customer suspend **tidak di-backfill**. Contoh: aktif Jan–Mar, suspend Apr–Mei, aktif lagi Jun → invoice Jan–Mar sudah ada, **Apr–Mei dilewati**, dan cron berikutnya hanya membuat invoice **Jun**.

Di halaman **Search Customer**, tersedia filter **Status ISP** (Semua / Aktif / Suspend)
untuk memudahkan melihat daftar pelanggan yang sedang di-suspend.

> **Migrasi data lama:** jalankan sekali untuk mengisi default status pada customer lama:
> ```bash
> psql -U sql-ledger -d <nama_dataset> -f /sql-ledger/sql/Pg-upgrade-customer-isp-status-default.sql
> ```
>
> Kolom `billing_resume` dan tabel `customer_isp_status_history` ditambahkan oleh `sql/Pg-upgrade-all-custom.sql` (aman dijalankan berulang kali).

### Customers → Reports → History Suspend

Menu **Customers → Reports → History Suspend** menampilkan riwayat perubahan Status ISP lengkap dengan **tanggal dan jam** (`Waktu`), Customer, **Address**, Site, Salesperson, Status, **Awal Siklus**, dan Petugas yang mengubah.

- Filter: **Customer** (nama/nomor), **From / To** (tanggal), dan **Status** (Semua / Suspend / Aktif).
- Baris **Suspend** merah, **Aktif** hijau.
- **Awal Siklus** diisi otomatis saat reaktivasi, yaitu **tanggal 1 bulan berjalan** saat status diubah ke Aktif (bukan tanggal reaktivasi persis; tanggal/jam reaktivasi ada di kolom **Waktu**). Siklus sebelum tanggal itu tidak ditagih. Contoh: diaktifkan kembali 30 Nov 2026 → Awal Siklus **11-01-2026**, dan invoice Nov tetap ditagih.
- Riwayat hanya mulai tercatat sejak fitur ini aktif; perubahan lama sebelum migrasi tidak bisa direkonstruksi.

## 9. CashFlow (Rekonsiliasi)

Klik **Cash → CashFlow** langsung masuk ke **halaman Detail CashFlow**. Menu **Reports → CashFlow** sudah dihapus; tidak ada halaman Result/Input tersendiri.

Halaman Detail berisi hitungan uang fisik per pecahan, catatan, status **OK/SELISIH**, dan tombol **Edit** yang berubah menjadi **Simpan**. Baris ringkasan hanya **Selisih**, **Status**, **by**, dan **Catatan** — baris **1015 Kas Rupiah** dan **Kas Aktual** sudah dihapus karena nilainya tersedia di tabel Saldo GL atas dan Total Kas Fisik bawah. **Tidak ada lagi input Tanggal**: tanggal diambil otomatis dari hari ini saat Simpan dan hanya ditampilkan sebagai teks di judul halaman serta di History. Setiap kali halaman dibuka (termasuk setelah Simpan), **kolom Jumlah dan Catatan dikosongkan**; Jumlah juga dinonaktifkan (`disabled`, tidak bisa diklik/ditgetik) — tanpa angka 0 dan tanpa isian lama. **Jumlah yang kosong dibaca sebagai `0`**, jadi kolom **Hasil** menampilkan `0` dan **Subtotal** menampilkan `0.00` (bukan kosong). Perubahan pada satu baris hanya memperbarui Hasil/Subtotal baris itu sendiri — baris lain tidak ikut tertimpa `0`. Total Keseluruhan, Subtotal Uang Koin/Kertas, dan **Total Kas Fisik** tetap dihitung dari semua baris.

**Setiap Simpan selalu membuat baris baru** di `cash_recon`, jadi halaman **History** bertambah dan data lama tidak tertimpa. Catatan yang diketik tersimpan di baris tersebut dan bisa dilihat di History.

Klik **Edit** untuk membuka kolom isian: kolom Jumlah diisi ulang dengan jumlah lama, menjadi bisa diketik, dan tombolnya berubah menjadi **Simpan**. Total dihitung ulang dari semua baris lama, jadi mengubah satu baris tidak menghilangkan baris lain. **Baris yang tidak disentuh ikut tersimpan** (mewarisi jumlah lama); cukup ubah baris yang perlu diperbarui. Jika suatu baris **sengaja dikosongkan**, baris itu disimpan sebagai `0` — bukan mewarisi nilai lama. Simpan ditolak bila kolom isian belum dibuka lewat **Edit** atau belum ada jumlah yang diubah, sehingga klik tidak sengaja tidak akan menulis saldo fisik 0.

Tabel **Saldo GL** menampilkan akun 1010–1015 secara berurutan: Bank BCA (1010), Bank Mandiri (1011), a/c DANA (1012), Kas Umar (1013), Kas B'Opi (1014), Kas Rupiah (1015).

Warna status: **OK hijau**, **SELISIH orange** bila Kas Fisik lebih besar dari 1015, **SELISIH merah** bila Kas Fisik lebih kecil dari 1015. Nilai **Selisih** selalu merah.

Baris tombol: **Lacak Selisih**, **Print**, **History**, **Lacak Kelebihan Pembayaran**, **Lacak Kekurangan Bayar**, **Tambah Penerimaan**, **Tambah Pengeluaran**, dan **Edit / Simpan**.

- **Lacak Selisih**, **History**, **Lacak Kelebihan Pembayaran**, dan **Lacak Kekurangan Bayar** sekarang membuka **halaman tersendiri**; masing-masing punya tombol **Kembali** dengan label yang seragam.
- **Print** memakai `window.print()` (tetap di halaman yang sama).
- **Tambah Penerimaan** membuka menu **Cash → Receipts** (`cp.pl?action=payments&type=receipt`); **Tambah Pengeluaran** masih membuka form AP bawaan.
- Tabel **Invoices** di Cash → Receipts menampilkan kolom tambahan **Address** (gabungan `address1`, `address2`, `city`, `state`, `zipcode`, `country` dari tabel `address` dengan `trans_id = customer.id`), **Site** (dari `customer.site`), dan **Salesperson** (dari `ar.employee_id`, fallback ke `customer.employee_id`). Kolom ini hanya tampil untuk Receipt, bukan Payment/check.
- Halaman **Lacak Kelebihan Pembayaran** dan **Lacak Kekurangan Bayar** memakai kolom **Address | Site | Salesperson** yang sama pada bagian **AR (pelanggan)**. Bagian **AP (supplier)** sengaja tidak diubah.
- **Monitoring Summary**: **Revenue**, **Paid**, dan **Progress** dihitung dari AR yang di-approve **pada periode yang sama**, sehingga invoice lunas ikut dihitung. **Outstanding AR** tetap berasal dari invoice belum lunas dengan customer non-Suspend.

### AR → Reports → Transactions

- Checkbox **Include in Report** kini juga punya **Site** dan **Status ISP** (khusus sisi customer / AR).
- **Site** diambil dari `customer.site`; **Status ISP** dari `customer.isp_status`, tampil sebagai **Aktif** (hijau) atau **Suspend** (merah).
- Keduanya bisa dicentang bersama kolom lain. Sisi **AP / vendor** sengaja tidak mendapat dua kolom ini.
- Saat form dibuka, checkbox **Address**, **Site**, **Status ISP**, dan **Salesperson** sudah **tercentang** secara default di sisi AR. Sisi AP tidak berubah.

### Konsep: Kas Aktual bukan akun GL

Akun **1010–1015** adalah akun **pembukuan GL**. CashFlow menambahkan entitas tersendiri bernama **Kas Aktual (hitung fisik)** yang **bukan bagian dari chart of accounts**. Entitas ini berisi hitungan uang fisik per pecahan, lalu dibandingkan dengan saldo GL **1015 Kas Rupiah** untuk menentukan **OK** atau **SELISIH**. Jadi nilai aktual dan nilai pembukuan adalah dua hal yang terpisah.

| Entitas / Akun | Nama | Peran di CashFlow |
|---|---|---|
| *(bukan akun)* | **Kas Aktual (hitung fisik)** | **Satu-satunya input**: uang fisik per pecahan; dibandingkan ke GL 1015 |
| 1015 | Kas Rupiah | **Pembanding GL** (saldo pembukuan) |
| 1010–1014 | Bank BCA, Bank Mandiri, a/c DANA, Kas Umar, Kas B'Opi | Akun pembukuan GL — **tidak ada input di CashFlow**; hanya tampil sebagai informasi saldo |

Tidak ada dropdown akun dan tidak ada tombol **Input Bank**. CashFlow hanya satu alur: **Kas Aktual vs 1015**.

### Cara pakai

1. Klik **Cash → CashFlow** di menu → langsung masuk ke satu halaman CashFlow.
2. Klik **Edit** → kolom Jumlah terbuka dan tombol berubah menjadi **Simpan**.
3. Isi jumlah tiap pecahan uang dan catatan bila perlu (tanggal otomatis hari ini). Total **Kas Fisik**, **Selisih**, dan status **OK/SELISIH** dihitung otomatis saat jumlah diubah.
4. Klik **Simpan** → data tersimpan sebagai **baris baru** dan halaman yang sama ditampilkan kembali dengan kolom Jumlah/Catatan kosong serta ringkasan data yang baru disimpan.

Jika belum ada data tersimpan, status menampilkan **BELUM DIHITUNG**. Semua tanggal (judul, periode, catatan waktu input) memakai urutan/pemisah dari **Preferences → dateformat**, tetapi tahun selalu ditampilkan **4 digit** (mis. `11-30-2026`) supaya sama dengan halaman lain; tidak ada lagi tanggal bergaya Inggris seperti `Mon Nov 30 ...`.

### Migrasi database (wajib dijalankan sekali)

```bash
psql -U sql-ledger -d <nama_dataset> -f /sql-ledger/sql/Pg-upgrade-kas-bank-aktual.sql
```

> File `sql/Pg-upgrade-all-custom.sql` sudah mencakup perintah ini — cukup jalankan satu file untuk semua migrasi kustom.

## 10. Update aplikasi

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

> Setelah update, tekan **Ctrl+F5** di browser untuk membersihkan cache.  
> Jika ada perubahan skema DB, jalankan ulang `Pg-upgrade-all-custom.sql`.

---

## Changelog ringkas

| Versi/Commit | Perubahan |
|---|---|
| *(terbaru)* | **Fitur:** CashFlow — satu halaman hitung fisik uang per pecahan, bandingkan ke GL 1015; menu Cash (Reports→CashFlow dihapus) |
| sebelumnya | **Bug fix:** tombol di list customer/vendor/hr/ic tidak muncul (foreach %button); **Fitur:** Status ISP dropdown Aktif/Suspend, filter search, cron skip Suspend |
| lebih lama | Komisi salesperson, export CSV, filter PPN, field koordinat GPS |
| awal | Fork SQL-Ledger vanilla: field ISP, paket internet, tagih otomatis |
