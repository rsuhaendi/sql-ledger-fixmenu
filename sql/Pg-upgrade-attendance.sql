-- Absensi manual: satu record per karyawan per hari.
-- Nominal deduction_amount per record adalah snapshot potongan hari itu
-- (diisi manual, default dari potongan/hari untuk status Alpa).
-- Payroll mengambil total bulan berjalan sebagai deduction 'Potongan Absensi'.
-- Run once on an existing PostgreSQL database:
--   psql -d db1 -f sql/Pg-upgrade-attendance.sql
-- Tabel yang sama juga dimuat oleh Pg-upgrade-all-custom.sql (otomatis
-- saat dataset dipakai) dan Pg-custom_tables.sql (dataset baru).

CREATE TABLE IF NOT EXISTS employee_attendance (
    id serial PRIMARY KEY,
    employee_id integer NOT NULL REFERENCES employee(id) ON DELETE CASCADE,
    attdate date NOT NULL,
    status varchar(2) NOT NULL DEFAULT 'H',
    deduction_amount numeric(14,2) NOT NULL DEFAULT 0,
    deduction_id integer,
    notes text,
    entered_by text,
    created_at timestamp NOT NULL DEFAULT now(),
    updated_at timestamp NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS employee_attendance_emp_date_key ON employee_attendance (employee_id, attdate);
CREATE INDEX IF NOT EXISTS employee_attendance_date_idx ON employee_attendance (attdate);
ALTER TABLE employee_attendance OWNER TO "sql-ledger";
ALTER SEQUENCE employee_attendance_id_seq OWNER TO "sql-ledger";
ALTER TABLE employee_attendance ADD COLUMN IF NOT EXISTS piket_amount numeric(14,2) NOT NULL DEFAULT 0;
