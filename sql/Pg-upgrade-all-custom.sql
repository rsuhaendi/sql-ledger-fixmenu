-- Bootstrap seluruh penyesuaian skema SQL-Ledger fork ini untuk database baru.
-- Aman dijalankan berulang kali.
--   psql -d db-vanaja -f sql/Pg-upgrade-all-custom.sql

-- ---------------------------------------------------------------------------
-- Customer: field jaringan / ISP, koordinat, status, PPN
-- ---------------------------------------------------------------------------
ALTER TABLE customer ADD COLUMN IF NOT EXISTS site text;
ALTER TABLE customer ADD COLUMN IF NOT EXISTS coordinate varchar(100);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS odp_location text;
ALTER TABLE customer ADD COLUMN IF NOT EXISTS pon varchar(64);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS cable_length varchar(32);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS signal_dbm varchar(32);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS device_type varchar(64);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS ip_address varchar(64);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS pppoe_username varchar(64);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS pppoe_password varchar(64);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS bandwidth varchar(32);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS registration_fee varchar(32);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS monthly_fee varchar(32);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS billing_type varchar(16);
ALTER TABLE vendor ADD COLUMN IF NOT EXISTS billing_type varchar(16);
ALTER TABLE customer ADD COLUMN IF NOT EXISTS isp_status varchar(32);
UPDATE customer SET isp_status = 'Aktif' WHERE isp_status IS NULL;
-- Awal siklus tagih setelah reaktivasi dari Suspend.
-- Siklus sebelum tanggal ini sengaja dilewati (layanan mati), tidak di-backfill.
ALTER TABLE customer ADD COLUMN IF NOT EXISTS billing_resume date;

-- Hari tagih (tanggal invoice tiap bulan). Kalau bulan lebih pendek dari
-- hari tagih, dipakai hari terakhir bulan itu; bulan berikutnya kembali ke
-- hari tagih semula (seri dihitung dari bulan, bukan dari tanggal terakhir).
ALTER TABLE customer ADD COLUMN IF NOT EXISTS billing_day int;
UPDATE customer SET billing_day = EXTRACT(day FROM GREATEST(
         (startdate + (CASE WHEN lower(coalesce(billing_type, '')) = 'prabayar'
                            THEN 0 ELSE 1 END || ' months')::interval)::date,
         COALESCE(billing_resume,
                  (startdate + (CASE WHEN lower(coalesce(billing_type, '')) = 'prabayar'
                                     THEN 0 ELSE 1 END || ' months')::interval)::date)))::int
 WHERE billing_day IS NULL AND startdate IS NOT NULL;

-- Tanggal siklus ke-n dari sebuah anchor: bulan anchor + n, hari billing_day
-- (dibatasi akhir bulan). Ditulis sebagai satu ekspresi agar di-inline
-- Postgres - kalau tidak, pemanggilan per baris jadi sangat lambat.
CREATE OR REPLACE FUNCTION billing_cycle_date(anchor date, n int, bday int)
RETURNS date LANGUAGE sql IMMUTABLE AS $$
  SELECT (date_trunc('month', anchor) + (n || ' months')::interval)::date
         + (LEAST(bday,
                  date_part('day',
                    (date_trunc('month', anchor)
                     + ((n + 1) || ' months')::interval
                     - interval '1 day')::date)::int) - 1)
$$;

-- Riwayat perubahan Status ISP (Suspend / Aktif) lengkap dengan waktu.
CREATE TABLE IF NOT EXISTS customer_isp_status_history (
  id int DEFAULT nextval('id'),
  customer_id int NOT NULL,
  status varchar(32) NOT NULL,
  changed_at timestamp NOT NULL DEFAULT now(),
  login text,
  resume_date date,
  PRIMARY KEY (id)
);
CREATE INDEX IF NOT EXISTS customer_isp_status_history_customer_idx
  ON customer_isp_status_history (customer_id, changed_at DESC);
GRANT ALL ON customer_isp_status_history TO "sql-ledger";
CREATE TABLE IF NOT EXISTS customer_package_history (
  id int DEFAULT nextval('id'),
  customer_id int NOT NULL,
  changed_at timestamp NOT NULL DEFAULT now(),
  old_part_id int,
  new_part_id int,
  old_monthly_fee varchar(32),
  new_monthly_fee varchar(32),
  login text,
  PRIMARY KEY (id)
);
CREATE INDEX IF NOT EXISTS customer_package_history_customer_idx
  ON customer_package_history (customer_id, changed_at DESC);
GRANT ALL ON customer_package_history TO "sql-ledger";
ALTER TABLE customer ADD COLUMN IF NOT EXISTS latitude double precision;
ALTER TABLE customer ADD COLUMN IF NOT EXISTS longitude double precision;
ALTER TABLE customer ADD COLUMN IF NOT EXISTS package_part_id integer;
ALTER TABLE customer ADD COLUMN IF NOT EXISTS lokasi_patokan_rumah text;
ALTER TABLE address ADD COLUMN IF NOT EXISTS address3 varchar(32);
ALTER TABLE address ADD COLUMN IF NOT EXISTS address4 varchar(32);

UPDATE customer
   SET latitude = NULLIF(split_part(replace(coordinate, ' ', ''), ',', 1), '')::double precision,
       longitude = NULLIF(split_part(replace(coordinate, ' ', ''), ',', 2), '')::double precision
 WHERE coordinate IS NOT NULL
   AND coordinate LIKE '%,%'
   AND latitude IS NULL
   AND longitude IS NULL
   AND split_part(replace(coordinate, ' ', ''), ',', 1) ~ '^-?[0-9]+(\.[0-9]+)?$'
   AND split_part(replace(coordinate, ' ', ''), ',', 2) ~ '^-?[0-9]+(\.[0-9]+)?$';

-- ---------------------------------------------------------------------------
-- Contact: No. KTP terpisah dari Title
-- ---------------------------------------------------------------------------
ALTER TABLE contact ADD COLUMN IF NOT EXISTS ktp varchar(64);

UPDATE contact
   SET ktp = contacttitle
 WHERE contacttitle ~ '^[0-9]{16}$'
   AND (ktp IS NULL OR ktp = '')
   AND trans_id IN (SELECT id FROM customer);

UPDATE contact
   SET contacttitle = NULL
 WHERE contacttitle ~ '^[0-9]{16}$'
   AND trans_id IN (SELECT id FROM customer);

-- ---------------------------------------------------------------------------
-- Daftar Site (Customers > Tampilkan Site)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS site (
  id int DEFAULT nextval('id'),
  site text
);
CREATE INDEX IF NOT EXISTS site_id_key ON site (id);
CREATE UNIQUE INDEX IF NOT EXISTS site_key ON site (site);

INSERT INTO site (site)
SELECT DISTINCT btrim(c.site)
  FROM customer c
 WHERE c.site IS NOT NULL
   AND btrim(c.site) <> ''
   AND NOT EXISTS (SELECT 1 FROM site s WHERE s.site = btrim(c.site));

-- ---------------------------------------------------------------------------
-- Komisi salesperson: employee, ar, dan hutang komisi
-- ---------------------------------------------------------------------------
ALTER TABLE employee ADD COLUMN IF NOT EXISTS employeenumber varchar(32);
ALTER TABLE employee ADD COLUMN IF NOT EXISTS commission_amount numeric(14,2) NOT NULL DEFAULT 0;
ALTER TABLE employee ADD COLUMN IF NOT EXISTS commission_deduction numeric(5,2) NOT NULL DEFAULT 10;

-- Penanda karyawan (dicentang di Add/Edit Employee, di samping Sales).
ALTER TABLE employee ADD COLUMN IF NOT EXISTS karyawan boolean NOT NULL DEFAULT false;

-- Absensi karyawan: satu baris per karyawan per tanggal.
CREATE TABLE IF NOT EXISTS employee_attendance (
    id serial PRIMARY KEY,
    employee_id integer NOT NULL REFERENCES employee(id) ON DELETE CASCADE,
    attdate date NOT NULL,
    absen boolean NOT NULL DEFAULT false,
    lainnya boolean NOT NULL DEFAULT false,
    keterangan text,
    hadir boolean NOT NULL DEFAULT true,
    piket boolean NOT NULL DEFAULT false,
    lembur boolean NOT NULL DEFAULT false,
    keterangan_lembur text,
    entered_by text,
    updated_at timestamp NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS employee_attendance_emp_date_key
    ON employee_attendance (employee_id, attdate);
CREATE INDEX IF NOT EXISTS employee_attendance_date_idx
    ON employee_attendance (attdate);

-- Tabel lama (modul absensi sebelumnya) mungkin sudah ada tanpa kolom ini.
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS absen boolean NOT NULL DEFAULT false;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS lainnya boolean NOT NULL DEFAULT false;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS keterangan text;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS hadir boolean NOT NULL DEFAULT true;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS piket boolean NOT NULL DEFAULT false;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS lembur boolean NOT NULL DEFAULT false;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS keterangan_lembur text;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS entered_by text;
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS updated_at timestamp NOT NULL DEFAULT now();

-- Salespersons imported from a name only had no employeenumber. Give every
-- existing employee a stable, unique number before exporting them again.
WITH empties AS (
  SELECT id, row_number() OVER (ORDER BY id) AS rn
    FROM employee
   WHERE employeenumber IS NULL OR btrim(employeenumber) = ''
), base AS (
  SELECT COALESCE(max(employeenumber::int), 0) AS mx
    FROM employee
   WHERE employeenumber ~ '^[0-9]+$'
)
UPDATE employee e
   SET employeenumber = (base.mx + empties.rn)::text
  FROM empties, base
 WHERE e.id = empties.id;

ALTER TABLE ar ADD COLUMN IF NOT EXISTS commission_amount numeric(14,2) NOT NULL DEFAULT 0;
ALTER TABLE ar ADD COLUMN IF NOT EXISTS commission_deduction numeric(5,2) NOT NULL DEFAULT 10;
ALTER TABLE ar ADD COLUMN IF NOT EXISTS commission_net numeric(14,2) NOT NULL DEFAULT 0;
ALTER TABLE ar ADD COLUMN IF NOT EXISTS commission_posted boolean NOT NULL DEFAULT false;

CREATE TABLE IF NOT EXISTS commission_payable (
  id             integer PRIMARY KEY DEFAULT nextval('id'),
  ar_id          integer NOT NULL UNIQUE,
  invnumber      text,
  employee_id    integer NOT NULL,
  gross          numeric(14,2) NOT NULL DEFAULT 0,
  deduction      numeric(14,2) NOT NULL DEFAULT 0,
  net            numeric(14,2) NOT NULL DEFAULT 0,
  transdate      date NOT NULL,
  accrual_posted boolean NOT NULL DEFAULT false,
  paid           numeric(14,2) NOT NULL DEFAULT 0,
  paid_date      date,
  payment_accno  text,
  payment_source text,
  payment_id     integer,
  gl_id          integer
);

INSERT INTO defaults (fldname, fldvalue)
SELECT 'commission_deduction', '10'
WHERE NOT EXISTS (SELECT 1 FROM defaults WHERE fldname = 'commission_deduction');

-- ---------------------------------------------------------------------------
-- Tagih otomatis paket internet (item pada Parts Group "Paket Internet")
-- ---------------------------------------------------------------------------
-- Pastikan penomoran invoice sudah ada agar post_invoice tidak commit di tengah
-- transaksi saat nomor pertama kali dibuat.
INSERT INTO defaults (fldname, fldvalue)
SELECT 'sinumber', '1'
WHERE NOT EXISTS (SELECT 1 FROM defaults WHERE fldname = 'sinumber');

INSERT INTO defaults (fldname, fldvalue)
SELECT 'isp_package_partsgroup_id', ''
WHERE NOT EXISTS (SELECT 1 FROM defaults WHERE fldname = 'isp_package_partsgroup_id');

UPDATE defaults
   SET fldvalue = (SELECT id::text FROM partsgroup
                    WHERE lower(partsgroup) = 'paket internet'
                    ORDER BY id LIMIT 1)
 WHERE fldname = 'isp_package_partsgroup_id'
   AND (fldvalue IS NULL OR fldvalue = '')
   AND EXISTS (SELECT 1 FROM partsgroup WHERE lower(partsgroup) = 'paket internet');

ALTER TABLE ar ADD COLUMN IF NOT EXISTS billing_cycle date;
CREATE UNIQUE INDEX IF NOT EXISTS ar_billing_cycle_key
    ON ar (customer_id, billing_cycle)
 WHERE billing_cycle IS NOT NULL;

-- ---------------------------------------------------------------------------
-- Akun-akun yang dipakai fitur fork
-- ---------------------------------------------------------------------------
-- Kas/bank: dipakai sebagai payment account di AR/AP. Aman dijalankan ulang.
INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1010', 'Bank BCA', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1010');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1011', 'Bank Mandiri', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1011');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1012', 'a/c DANA', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1012');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1013', 'Kas Umar', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1013');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1014', 'Kas B''Opi', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1014');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1015', 'Kas Rupiah', 'A', 'A', 'AR_paid:AP_paid'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1015');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1016', 'Tabungan Toriq', 'A', 'A', ''
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1016');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '1017', 'Tabungan THR', 'A', 'A', ''
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '1017');

-- Akun jasa internet final: 4310 (di bawah heading PENDAPATAN KONSULTASI).
-- DB lama yang masih memakai 4010/4040 ikut diganti nomornya.
UPDATE chart
   SET accno = '4310', link = 'AR_amount:IC_income'
 WHERE accno IN ('4010', '4040')
   AND description = 'Jasa Layanan Koneksi Internet'
   AND NOT EXISTS (SELECT 1 FROM chart WHERE accno = '4310');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '4310', 'Jasa Layanan Koneksi Internet', 'A', 'I', 'AR_amount:IC_income'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '4310');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '5480', 'Biaya Komisi', 'E', 'E', ''
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '5480');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '2290', 'Hutang Komisi', 'L', 'L', ''
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '2290');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '4490', 'Pendapatan Potongan Komisi', 'I', 'I', ''
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '4490');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '2310', 'PPn (11%)', 'A', 'L', 'AR_tax:AP_tax:IC_taxpart:IC_taxservice'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '2310');

-- Deskripsi dan tarif harus konsisten: PPn 11%.
UPDATE chart SET description = 'PPn (11%)' WHERE accno = '2310';
UPDATE tax SET rate = 0.11
 WHERE chart_id = (SELECT id FROM chart WHERE accno = '2310');
INSERT INTO tax (chart_id, rate)
SELECT c.id, 0.11
  FROM chart c
 WHERE c.accno = '2310'
   AND NOT EXISTS (SELECT 1 FROM tax t WHERE t.chart_id = c.id);

INSERT INTO chart (accno, description, charttype, category, link, contra, closed)
SELECT '3400', 'Prive', 'A', 'Q', '', true, false
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '3400');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '5018', 'Pembelian ATK', 'A', 'E', 'AP_amount:IC_expense:IC_cogs'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '5018');

INSERT INTO chart (accno, description, charttype, category, link)
SELECT '5101', 'Jasa Koneksi JLA', 'A', 'E', 'AP_amount'
WHERE NOT EXISTS (SELECT 1 FROM chart WHERE accno = '5101');

-- ---------------------------------------------------------------------------
-- Perbaiki typo mata uang bawaan chart Bahasa Indonesia: IRD -> IDR
-- ---------------------------------------------------------------------------
UPDATE curr SET curr = 'IDR'
 WHERE curr = 'IRD'
   AND NOT EXISTS (SELECT 1 FROM curr WHERE curr = 'IDR');

DELETE FROM curr
 WHERE curr = 'IRD'
   AND EXISTS (SELECT 1 FROM curr WHERE curr = 'IDR');

UPDATE customer SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE vendor SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE ar SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE ap SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE gl SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE oe SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE partscustomer SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE partsvendor SET curr = 'IDR' WHERE curr = 'IRD';
UPDATE exchangerate SET curr = 'IDR' WHERE curr = 'IRD';

-- ---------------------------------------------------------------------------
-- CashFlow: tabel rekonsiliasi kas harian
-- Kas Aktual = entitas uang fisik di luar chart of accounts (accno 'KAS_AKTUAL'),
-- dibandingkan dengan saldo GL 1015 Kas Rupiah (chart_id). Satu-satunya alur input.
-- ---------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS cash_recon_id_seq
    AS integer START WITH 1 INCREMENT BY 1 NO MINVALUE NO MAXVALUE CACHE 1;

CREATE TABLE IF NOT EXISTS cash_recon (
    id           integer NOT NULL DEFAULT nextval('cash_recon_id_seq'),
    recon_date   date NOT NULL,
    chart_id     integer NOT NULL,
    accno        text NOT NULL,
    account_desc text,
    book_balance double precision NOT NULL DEFAULT 0,
    actual_total double precision NOT NULL DEFAULT 0,
    selisih      double precision NOT NULL DEFAULT 0,
    status       text NOT NULL DEFAULT 'OK',
    note         text,
    entered_by   text,
    created_at   timestamp without time zone NOT NULL DEFAULT now(),
    CONSTRAINT cash_recon_pkey PRIMARY KEY (id)
);

CREATE TABLE IF NOT EXISTS cash_recon_denom (
    recon_id     integer NOT NULL,
    label        text NOT NULL,
    denomination integer NOT NULL,
    qty          integer NOT NULL DEFAULT 0,
    amount       double precision NOT NULL DEFAULT 0,
    CONSTRAINT cash_recon_denom_recon_id_fkey
        FOREIGN KEY (recon_id) REFERENCES cash_recon(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS cash_recon_date_idx       ON cash_recon (recon_date DESC);
CREATE INDEX IF NOT EXISTS cash_recon_accno_idx      ON cash_recon (accno);
CREATE INDEX IF NOT EXISTS cash_recon_denom_recon_idx ON cash_recon_denom (recon_id);

-- ---------------------------------------------------------------------------
-- CashFlow: laporan ringkas per periode (tutup buku otomatis)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cashflow_period (
  id serial PRIMARY KEY,
  period_start date NOT NULL,
  period_end date NOT NULL,
  saved_at timestamp NOT NULL DEFAULT now(),
  saved_by text,
  auto boolean NOT NULL DEFAULT false,
  revenue double precision DEFAULT 0,
  paid double precision DEFAULT 0,
  progress double precision DEFAULT 0,
  out_ar double precision DEFAULT 0,
  out_ap double precision DEFAULT 0,
  deposit_total double precision DEFAULT 0,
  proj_acc double precision DEFAULT 0,
  proj_cash double precision DEFAULT 0,
  balancing double precision DEFAULT 0,
  gl_total double precision DEFAULT 0
);
CREATE UNIQUE INDEX IF NOT EXISTS cashflow_period_auto_key ON cashflow_period (period_start, period_end) WHERE auto;
CREATE INDEX IF NOT EXISTS cashflow_period_period_idx ON cashflow_period (period_start DESC);

-- ---------------------------------------------------------------------------
-- Customer: catat admin (login) yang membuat customer, untuk laporan
-- pelanggan baru di Laporan Bulanan. Data lama akan kosong.
-- ---------------------------------------------------------------------------
ALTER TABLE customer ADD COLUMN IF NOT EXISTS created_by text;

-- ---------------------------------------------------------------------------
-- Hari libur nasional (kalender Indonesia) untuk jadwal piket
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS holiday (
    id serial PRIMARY KEY,
    holidaydate date NOT NULL,
    description text
);
CREATE UNIQUE INDEX IF NOT EXISTS holiday_date_key ON holiday (holidaydate);
GRANT ALL ON holiday TO "sql-ledger";
GRANT ALL ON SEQUENCE holiday_id_seq TO "sql-ledger";

INSERT INTO holiday (holidaydate, description)
SELECT h.d::date, h.description
  FROM (VALUES
    ('2026-01-01', 'Tahun Baru 2026'),
    ('2026-01-16', 'Isra Mikraj'),
    ('2026-02-17', 'Tahun Baru Imlek'),
    ('2026-03-19', 'Hari Suci Nyepi'),
    ('2026-03-21', 'Idul Fitri'),
    ('2026-03-22', 'Idul Fitri'),
    ('2026-04-03', 'Wafat Yesus Kristus'),
    ('2026-04-05', 'Paskah'),
    ('2026-05-01', 'Hari Buruh'),
    ('2026-05-14', 'Kenaikan Yesus Kristus'),
    ('2026-05-27', 'Idul Adha'),
    ('2026-05-31', 'Waisak'),
    ('2026-06-01', 'Hari Lahir Pancasila'),
    ('2026-06-16', '1 Muharam'),
    ('2026-08-17', 'Kemerdekaan'),
    ('2026-08-25', 'Maulid Nabi'),
    ('2026-12-25', 'Natal'),
    ('2027-01-01', 'Tahun Baru 2027'),
    ('2027-01-05', 'Isra Mikraj'),
    ('2027-02-06', 'Tahun Baru Imlek'),
    ('2027-03-08', 'Hari Suci Nyepi'),
    ('2027-03-10', 'Idul Fitri'),
    ('2027-03-11', 'Idul Fitri'),
    ('2027-03-26', 'Wafat Yesus Kristus'),
    ('2027-03-28', 'Paskah'),
    ('2027-05-01', 'Hari Buruh'),
    ('2027-05-06', 'Kenaikan Yesus Kristus'),
    ('2027-05-17', 'Idul Adha'),
    ('2027-05-20', 'Waisak'),
    ('2027-06-01', 'Hari Lahir Pancasila'),
    ('2027-06-06', '1 Muharam'),
    ('2027-08-15', 'Maulid Nabi'),
    ('2027-08-17', 'Kemerdekaan'),
    ('2027-12-25', 'Natal'),
    ('2027-12-26', 'Isra Mikraj')
  ) AS h(d, description)
 WHERE NOT EXISTS (SELECT 1 FROM holiday x WHERE x.holidaydate = h.d::date);

-- URL sumber update hari libur otomatis (halaman HR > Absensi > Hari Libur)
INSERT INTO defaults (fldname, fldvalue)
SELECT 'holiday_url', 'https://dayoffapi.vercel.app/api'
WHERE NOT EXISTS (SELECT 1 FROM defaults WHERE fldname = 'holiday_url');

-- ---------------------------------------------------------------------------
-- Jadwal piket tersimpan sendiri (tidak mengubah absensi karyawan)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS piket_schedule (
    id serial PRIMARY KEY,
    period_from date NOT NULL,
    period_to date NOT NULL,
    slots integer NOT NULL DEFAULT 1,
    created_at timestamp NOT NULL DEFAULT now(),
    created_by text
);

CREATE TABLE IF NOT EXISTS piket_schedule_detail (
    id serial PRIMARY KEY,
    schedule_id integer NOT NULL REFERENCES piket_schedule(id) ON DELETE CASCADE,
    piket_date date NOT NULL,
    employee_id integer,
    note text
);

-- Baris jadwal boleh tanpa karyawan (kosong: masuk semua / libur semua)
-- dan mempunyai isian keterangan.
ALTER TABLE piket_schedule_detail ALTER COLUMN employee_id DROP NOT NULL;
ALTER TABLE piket_schedule_detail ADD COLUMN IF NOT EXISTS note text;

CREATE INDEX IF NOT EXISTS piket_schedule_detail_schedule_idx
    ON piket_schedule_detail (schedule_id);

GRANT ALL ON piket_schedule TO "sql-ledger";
GRANT ALL ON SEQUENCE piket_schedule_id_seq TO "sql-ledger";
GRANT ALL ON piket_schedule_detail TO "sql-ledger";
GRANT ALL ON SEQUENCE piket_schedule_detail_id_seq TO "sql-ledger";

-- ---------------------------------------------------------------------------
-- Kasbon (cash advance / piutang karyawan) - recorded as AR
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS kasbon (
  id            serial PRIMARY KEY,
  ar_id         integer,
  employee_id   integer,
  employee_name text,
  transdate     date DEFAULT current_date,
  duedate       date,
  amount        numeric(14,2) DEFAULT 0,
  description   text,
  notes         text,
  created_at    timestamp DEFAULT now()
);

CREATE INDEX IF NOT EXISTS kasbon_ar_id_idx ON kasbon(ar_id);
CREATE INDEX IF NOT EXISTS kasbon_employee_id_idx ON kasbon(employee_id);

GRANT ALL ON kasbon TO "sql-ledger";
GRANT ALL ON SEQUENCE kasbon_id_seq TO "sql-ledger";

-- Nama customer generik kasbon yang tampil di Cash Receipt / laporan AR.
-- Karyawan pemilik kasbon terlihat dari deskripsi transaksi dan
-- ar.employee_id, bukan dari nama customer ini.
UPDATE customer SET name = 'Employee Loan' WHERE customernumber = 'KSB-EMP';
