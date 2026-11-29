-- CashFlow: tabel rekonsiliasi kas harian.
-- Aman dijalankan berulang kali (IF NOT EXISTS).
--
-- Catatan: "Kas Aktual" adalah entitas hitungan uang fisik di luar chart of
-- accounts. Baris kas fisik memakai accno = 'KAS_AKTUAL' dan chart_id dari
-- akun GL 1015 (Kas Rupiah) sebagai pembanding. Akun bank memakai accno 1010-1012.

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

CREATE INDEX IF NOT EXISTS cash_recon_date_idx  ON cash_recon (recon_date DESC);
CREATE INDEX IF NOT EXISTS cash_recon_accno_idx ON cash_recon (accno);
CREATE INDEX IF NOT EXISTS cash_recon_denom_recon_idx ON cash_recon_denom (recon_id);
