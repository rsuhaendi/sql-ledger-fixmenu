#=====================================================================
# SQL-Ledger - CashFlow (Rekonsiliasi Kas)
#
# Membandingkan saldo pembukuan (GL SQL-Ledger, acc_trans approved)
# dengan hitungan fisik uang per pecahan (kas) atau input saldo
# aktual (akun bank). Hasil disimpan ke tabel cash_recon dan
# cash_recon_denom sebagai riwayat.
#
# SATU HALAMAN SAJA: menu CashFlow langsung ke sub view().
# Di halaman itu: input uang fisik per pecahan, bandingkan dengan GL 1015,
# lalu Simpan. Semua halaman/tombol lain sengaja dihapus.
#   view - satu-satunya halaman (tampilan + input + simpan)
#   save - handler penyimpanan, lalu kembali ke view()
#=====================================================================

require "$form->{path}/js.pl";

# Halaman CashFlow selalu diambil segar: posisi dan tabel deposit dihitung
# dari database saat halaman dibuka, jangan sampai browser menyajikan
# salinan lama setelah transaksi pembayaran.
$form->{nocache} = 1;

# 1010-1015 adalah akun PEMBUKUAN GL. "Kas Aktual" adalah entitas hitungan
# uang fisik yang TIDAK termasuk chart of accounts. Hasil hitungannya
# dibandingkan dengan saldo GL 1015 Kas Rupiah untuk melihat selisih.
my $FISIK_ACCNO   = 'KAS_AKTUAL';
my $FISIK_DESC    = 'Kas Aktual (hitung fisik)';
my $COMPARE_ACCNO = '1015';
my $COMPARE_DESC  = '1015 Kas Rupiah (saldo GL)';

# CashFlow HANYA satu alur: hitung uang fisik Kas Aktual vs GL 1015.
# Tidak ada pilihan akun/bank di sini (1010-1015 tetap akun pembukuan GL).

sub is_fisik {
  my ($accno) = @_;
  return defined($accno) && $accno eq $FISIK_ACCNO;
}

# Akun GL yang dipakai sebagai pembanding (Kas Aktual -> 1015).
sub compare_accno {
  my ($accno) = @_;
  return is_fisik($accno) ? $COMPARE_ACCNO : $accno;
}

# Pecahan uang Rupiah yang bisa dihitung fisik
my @DENOMS = (
  ['Koin 500',         500],
  ['Koin 1.000',      1000],
  ['Kertas 1.000',    1000],
  ['Kertas 2.000',    2000],
  ['Kertas 5.000',    5000],
  ['Kertas 10.000',  10000],
  ['Kertas 20.000',  20000],
  ['Kertas 50.000',  50000],
  ['Kertas 75.000',  75000],
  ['Kertas 100.000',100000],
);

sub htmlescape {
  my ($s) = @_;
  $s = '' if !defined $s;
  $s =~ s/&/&amp;/g;
  $s =~ s/</&lt;/g;
  $s =~ s/>/&gt;/g;
  $s =~ s/"/&quot;/g;
  return $s;
}

sub sqlesc {
  my ($s) = @_;
  $s = '' if !defined $s;
  $s =~ s/'/''/g;
  return $s;
}

sub sql_date {
  my ($num) = @_;
  return '' unless $num && length($num) == 8;
  return substr($num,0,4).'-'.substr($num,4,2).'-'.substr($num,6,2);
}

# Akhir periode satu bulan: tanggal 15, kecuali jatuh hari Minggu -> 14.
sub cutoff_end {
  my ($y, $m) = @_;
  require Time::Local;
  my $d = ((gmtime(Time::Local::timegm(0, 0, 0, 15, $m - 1, $y)))[6] == 0) ? 14 : 15;
  return sprintf('%04d%02d%02d', $y, $m, $d);
}

sub period_start {
  # Siklus tagih: sehari setelah cutoff bulan sebelumnya.
  my ($rdnum) = @_;
  my $pe = period_end($rdnum);
  my ($y, $m) = (int(substr($pe, 0, 4)), int(substr($pe, 4, 2)));
  $m--;
  if ($m < 1) { $m = 12; $y-- }
  my $prev = cutoff_end($y, $m);
  return substr($prev, 0, 6).sprintf('%02d', int(substr($prev, 6, 2)) + 1);
}

sub period_end {
  my ($rdnum) = @_;
  my $y = int(substr($rdnum, 0, 4));
  my $m = int(substr($rdnum, 4, 2));
  my $pe = cutoff_end($y, $m);
  if ($rdnum gt $pe) {
    $m++;
    if ($m > 12) { $m = 1; $y++ }
    $pe = cutoff_end($y, $m);
  }
  return $pe;
}

sub fmt_ymd {
  my ($n) = @_;
  return "$1-$2-$3" if $n =~ /^(\d{4})(\d{2})(\d{2})$/;
  return $n;
}

# Selisih hari antara dua tanggal ISO: hasil = $to - $from.
sub overdue_days {
  my ($from, $to) = @_;
  return 0 unless $from && $to;
  require Time::Local;
  my @a = split /-/, $from;
  my @b = split /-/, $to;
  return 0 unless @a == 3 && @b == 3;
  return 0 unless ($a[1] >= 1 && $a[1] <= 12 && $a[2] >= 1 && $a[2] <= 31
                && $b[1] >= 1 && $b[1] <= 12 && $b[2] >= 1 && $b[2] <= 31);
  my $t1 = Time::Local::timegm(0, 0, 12, $a[2], $a[1] - 1, $a[0]);
  my $t2 = Time::Local::timegm(0, 0, 12, $b[2], $b[1] - 1, $b[0]);
  return int(($t2 - $t1) / 86400);
}

# Tanggal invoice berikutnya (>= hari ini dan >= billing_resume bila ada).
sub next_invoice_date {
  my ($bday, $today, $resume) = @_;
  return '' unless $bday && $today;
  my $y = int(substr($today, 0, 4));
  my $m = int(substr($today, 5, 2));
  my @md = (31,28,31,30,31,30,31,31,30,31,30,31);
  for my $k (0 .. 24) {
    my $mm = $m + $k;
    my $yy = $y + int(($mm - 1) / 12);
    $mm = (($mm - 1) % 12) + 1;
    my $last = $md[$mm - 1];
    $last = 29 if ($mm == 2 && (($yy % 4 == 0 && $yy % 100 != 0) || $yy % 400 == 0));
    my $dd = ($bday > $last) ? $last : $bday;
    my $cand = sprintf('%04d-%02d-%02d', $yy, $mm, $dd);
    return $cand if $cand ge $today && (!$resume || $cand ge $resume);
  }
  return '';
}

# Halaman lain memakai current_date() yang selalu menampilkan tahun 4 digit.
# CashFlow sebelumnya memakai format_date(dateformat) yang memotong tahun
# menjadi 2 digit bila dateformat = mm-dd-yy. Samakan ke 4 digit di sini saja
# tanpa mengubah Preferences/config user.
sub cf_date {
  my ($num) = @_;
  my $df = $myconfig{dateformat} || 'mm-dd-yy';
  $df =~ s/yy/yyyy/ unless $df =~ /yyyy/;
  return $form->format_date($df, $num);
}

sub book_balance {
  my ($dbh, $accno, $date_sql) = @_;
  my $query = qq|SELECT COALESCE(SUM(eff), 0) FROM (
      SELECT -ac.amount AS eff
      FROM acc_trans ac
      JOIN chart ch ON (ch.id = ac.chart_id)
      WHERE ch.accno = '|.sqlesc($accno).qq|'
      AND ac.approved = '1'
      AND ac.transdate <= date '$date_sql'
    ) sub|;
  my ($balance) = $dbh->selectrow_array($query);
  return $balance || 0;
}

sub book_balance_cycle {
  my ($dbh, $accno, $rdnum) = @_;
  return book_balance($dbh, $accno, sql_date(period_end($rdnum)));
}

sub period_balance {
  my ($dbh, $accno, $rdnum) = @_;
  my $start_sql = sql_date(period_start($rdnum));
  my $end_sql   = sql_date(period_end($rdnum));
  my $query = qq|SELECT
      SUM(CASE WHEN transdate < date '$start_sql' THEN eff ELSE 0 END) AS saldo_awal,
      SUM(CASE WHEN transdate >= date '$start_sql' AND transdate <= date '$end_sql' AND eff > 0 THEN eff ELSE 0 END) AS pemasukan,
      SUM(CASE WHEN transdate >= date '$start_sql' AND transdate <= date '$end_sql' AND eff < 0 THEN -eff ELSE 0 END) AS pengeluaran
    FROM (
      SELECT ac.transdate, -ac.amount AS eff
      FROM acc_trans ac
      JOIN chart ch ON (ch.id = ac.chart_id)
      WHERE ch.accno = '|.sqlesc($accno).qq|'
      AND ac.approved = '1'
    ) sub
    WHERE transdate <= date '$end_sql'|;
  return $dbh->selectrow_hashref($query);
}

# Nilai tagihan cron untuk periode: invoice yang sudah terbit dalam periode
# ditambah prediksi siklus yang belum terbit sampai akhir periode (mengikuti
# logika antrian cron). Dipakai sebagai penyebut Progress.
sub ar_billed {
  my ($dbh, $start_sql, $end_sql, $asof) = @_;

  my ($billed) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.amount), 0)
      FROM ar a
     WHERE a.approved = '1'
       AND a.billing_cycle IS NOT NULL
       AND a.billing_cycle >= date '$start_sql'
       AND a.billing_cycle <= date '$end_sql'
       |.($asof ? "AND a.billing_cycle <= date '$asof'" : '')) || 0;

  # Siklus yang belum terbit: cron menagih siklus <= hari ini, sisanya
  # diprediksi memakai harga paket sampai akhir periode.
  # Siklus hari ini tetap diprediksi sampai cron menagihnya (cron jalan malam).
  my $pred_from = $asof ? "s.cycle > date '$asof'" : 's.cycle >= current_date';
  my ($predicted) = $dbh->selectrow_array(qq|
    WITH base AS (
      SELECT c.id AS customer_id, c.enddate, c.isp_status, c.billing_resume,
             coalesce(c.billing_day, date_part('day', c.startdate)::int) AS billing_day,
             p.sellprice,
             (c.startdate
               + (CASE WHEN lower(coalesce(c.billing_type, '')) = 'prabayar'
                       THEN 0 ELSE 1 END \|\| ' months')::interval)::date AS base_cycle
        FROM customer c
        JOIN parts p ON (p.id = c.package_part_id)
       WHERE c.startdate IS NOT NULL
    ), due0 AS (
      SELECT b.*, GREATEST(b.base_cycle, COALESCE(b.billing_resume, b.base_cycle)) AS fc0
        FROM base b
    ), due AS (
      SELECT d0.*,
             CASE WHEN billing_cycle_date(d0.fc0, 0, d0.billing_day) >= d0.fc0
                  THEN billing_cycle_date(d0.fc0, 0, d0.billing_day)
                  ELSE billing_cycle_date(d0.fc0, 1, d0.billing_day) END AS first_cycle
        FROM due0 d0
    ), cycles AS (
      SELECT d.*,
             billing_cycle_date(d.first_cycle, g.n, d.billing_day) AS cycle
        FROM due d
        CROSS JOIN LATERAL generate_series(
          GREATEST(0, ((date_part('year', date '$start_sql')::int * 12
                      + date_part('month', date '$start_sql')::int)
                     - (date_part('year', d.first_cycle)::int * 12
                      + date_part('month', d.first_cycle)::int)) - 1),
          GREATEST(0, (date_part('year', date '$end_sql')::int * 12
                     + date_part('month', date '$end_sql')::int)
                    - (date_part('year', d.first_cycle)::int * 12
                     + date_part('month', d.first_cycle)::int))
        ) AS g(n)
    )
    SELECT COALESCE(SUM(s.sellprice), 0)
      FROM cycles s
     WHERE $pred_from
       AND s.cycle >= date '$start_sql'
       AND s.cycle <= date '$end_sql'
       AND (s.enddate IS NULL OR s.cycle <= s.enddate)
       AND (s.isp_status IS NULL OR s.isp_status != 'Suspend')
       AND (s.billing_resume IS NULL OR s.cycle >= s.billing_resume)
       AND NOT EXISTS (SELECT 1 FROM ar a
                        WHERE a.customer_id = s.customer_id
                          AND a.billing_cycle = s.cycle)|) || 0;


  return $billed + $predicted;
}

sub save {

  $form->{title} = 'CashFlow - Hasil';

  $form->error('Akun tidak valid!') unless is_fisik($form->{accno});
  my $accno = $FISIK_ACCNO;
  my $is_cash = 1;
  my $desc = $FISIK_DESC;
  my $cmp = compare_accno($accno);

  # Tanggal diambil otomatis dari hari ini. Halaman CashFlow sengaja
  # tidak menampilkan input tanggal karena dianggap tidak penting.
  $form->{recondate} = $form->current_date(\%myconfig);
  my $date_num = $form->datetonum(\%myconfig, $form->{recondate});
  $form->error('Tanggal tidak valid!') unless $date_num;
  my $date_sql = sql_date($date_num);

  # Simpan hanya boleh terjadi setelah tombol Edit dibuka dan ada jumlah
  # yang benar-benar diisi. Mencegah simpan tidak sengaja menjadi 0 semua.
  $form->error('Buka kolom isian dulu dengan tombol Edit!')
    unless int($form->{editmode} || 0) == 1;
  $form->error('Ubah jumlah uang fisik dulu sebelum menyimpan!')
    unless int($form->{changed} || 0) == 1;

  # Baris yang tidak disentuh mewarisi jumlah dari record yang sedang dilihat.
  # Jadi mengisi satu baris tidak menghapus baris lain.
  my $filled = 0;
  for my $i (0 .. $#DENOMS) {
    my $v = $form->{"qty_$i"};
    $filled++ if (defined($v) && $v ne '') || int($form->{"base_qty_$i"} || 0);
  }
  $form->error('Isi jumlah uang fisik dulu sebelum menyimpan!') unless $filled;

  my $dbh = $form->dbconnect(\%myconfig);

  # Setiap Simpan selalu membuat baris baru agar History bertambah.

  # INSERT baru
  my $actual = 0;
  my @denom_rows;
  if ($is_cash) {
    for my $i (0 .. $#DENOMS) {
      my ($label, $denom) = @{ $DENOMS[$i] };
      my $v = $form->{"qty_$i"};
      # Baris yang sengaja dikosongkan (chg_i=1) menjadi 0. Baris yang tidak
      # disentuh mewarisi nilai lama.
      my $qty = int($form->{"chg_$i"} || 0)
        ? ((defined($v) && $v ne '') ? int($v) : 0)
        : int($form->{"base_qty_$i"} || 0);
      $qty = 0 if $qty < 0;
      $actual += $qty * $denom;
      push @denom_rows, [$label, $denom, $qty, $qty * $denom];
    }
  }

  my $book = book_balance($dbh, $cmp, $date_sql);
  my $chart_id = $dbh->selectrow_array(qq|SELECT id FROM chart WHERE accno = '|.sqlesc($cmp).qq|'|);
  my $diff = $actual - $book;
  my $status = (abs($diff) < 0.005) ? 'OK' : 'SELISIH';

  $dbh->begin_work;
  my $ok = 1;
  my $q = qq|INSERT INTO cash_recon
             (recon_date, chart_id, accno, account_desc, book_balance, actual_total, selisih, status, note, entered_by)
             VALUES (date '$date_sql', $chart_id, '|.sqlesc($accno).qq|', '|.sqlesc($desc).qq|',
                     $book, $actual, $diff, '$status', '|.sqlesc($form->{note}).qq|', '|.sqlesc($form->{login}).qq|')|;
  $ok &&= $dbh->do($q);
  if ($ok) {
    my ($id) = $dbh->selectrow_array(qq|SELECT currval('cash_recon_id_seq')|);
    if ($is_cash) {
      for my $row (@denom_rows) {
        my ($label, $denom, $qty, $amount) = @$row;
        $ok &&= $dbh->do(qq|INSERT INTO cash_recon_denom (recon_id, label, denomination, qty, amount)
                             VALUES ($id, '|.sqlesc($label).qq|', $denom, $qty, $amount)|);
      }
    }
    $form->{recon_id} = $id;
  }

  if ($ok) { $dbh->commit } else { $dbh->rollback; $dbh->disconnect; $form->dberror($q) }
  $dbh->disconnect;

  $form->{id} = $form->{recon_id};
  &view;
  return;
}


sub view {

  $form->{title} = 'CashFlow - Detail';

  my $id = int($form->{id} || 0);
  my $dbh = $form->dbconnect(\%myconfig);

  # Klik menu tanpa id -> rekonsiliasi terakhir.
  if (!$id) {
    ($id) = $dbh->selectrow_array(qq|SELECT max(id) FROM cash_recon|);
    $id = int($id || 0);
  }

  my $r;
  if ($id) {
    $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum, to_char(created_at, 'YYYY-MM-DD HH24:MI:SS') AS created_num FROM cash_recon WHERE id = $id|);
    $form->error('Data tidak ditemukan!') unless $r;
  } else {
    # Belum ada rekonsiliasi: tampilkan detail live Kas Aktual vs 1015.
    my @now = localtime;
    my $today = sprintf('%04d%02d%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
    $r = {
      id => 0,
      accno => $FISIK_ACCNO,
      account_desc => $FISIK_DESC,
      recon_date => sql_date($today),
      rdnum => $today,
      actual_total => 0,
      entered_by => '',
      created_at => '',
      note => '',
    };
  }
  $dbh->disconnect;

  $dbh = $form->dbconnect(\%myconfig);
  my $cmp = compare_accno($r->{accno});
  my $book_live  = book_balance_cycle($dbh, $cmp, $r->{rdnum});
  my $diff_live  = $r->{actual_total} - $book_live;
  my $status_live = $r->{id}
    ? ((abs($diff_live) < 0.005) ? 'OK' : 'SELISIH')
    : 'BELUM DIHITUNG';
  # Warna status: OK hijau; SELISIH orange bila fisik > 1015 (lebih),
  # merah bila fisik < 1015 (kurang). Belum dihitung = orange.
  my $status_color;
  if (!$r->{id})                 { $status_color = '#ff8c00' }
  elsif ($status_live eq 'OK')   { $status_color = '#0a7d12' }
  elsif ($diff_live > 0)         { $status_color = '#ff8c00' }
  else                           { $status_color = '#c00' }

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };

  my $period_start_num = period_start($r->{rdnum});
  my $period_end_num   = period_end($r->{rdnum});
  my $period_start = cf_date($period_start_num);
  my $period_end   = cf_date($period_end_num);
  my $period_text  = "Periode $period_start s/d $period_end";

  my $is_fisik_row = is_fisik($r->{accno});
  my $header_subject = $is_fisik_row ? $FISIK_DESC : "$r->{accno} $r->{account_desc}";

  # Saldo pembukuan GL (informasi) untuk periode berjalan
  my @VIEW_ACCOUNTS = (
    { accno => '1010', label => 'Bank BCA' },
    { accno => '1011', label => 'Bank Mandiri' },
    { accno => '1012', label => 'a/c DANA' },
    { accno => '1013', label => 'Kas Umar' },
    { accno => '1014', label => "Kas B'Opi" },
    { accno => '1015', label => 'Kas Rupiah' },
  );
  my @bal_rows;
  my $saldo_1010 = 0;
  for my $a (sort { $a->{accno} <=> $b->{accno} } @VIEW_ACCOUNTS) {
    my $b = period_balance($dbh, $a->{accno}, $r->{rdnum}) || {};
    my $awal = $b->{saldo_awal} || 0;
    my $masuk = $b->{pemasukan} || 0;
    my $keluar = $b->{pengeluaran} || 0;
    my $akhir = $awal + $masuk - $keluar;
    push @bal_rows, { accno => $a->{accno}, label => $a->{label}, awal => $awal, masuk => $masuk, keluar => $keluar, akhir => $akhir };
    $saldo_1010 = $akhir if $a->{accno} eq '1010';
  }

  my ($tot_awal, $tot_masuk, $tot_keluar, $tot_akhir) = (0, 0, 0, 0);
  for my $br (@bal_rows) {
    $tot_awal += $br->{awal}; $tot_masuk += $br->{masuk};
    $tot_keluar += $br->{keluar}; $tot_akhir += $br->{akhir};
  }

  # Proyeksi BHP/USO+PPN dari customer yang ditandai PPN.
  # Angka rupiah memakai invoice lunas periode ini; hitungan pelanggan
  # memakai SEMUA customer yang ditandai PPN (bukan hanya yang lunas).
  # Proyeksi memakai periode BULAN KALENDER (1 s/d akhir bulan),
  # berbeda dari siklus tagihan 16-15 yang dipakai bagian lain.
  # Default: bulan SEBELUM tanggal rekonsiliasi (recon Des -> November),
  # bisa diganti dengan parameter projmonth=YYYYMM.
  my $recon_ym = substr($r->{rdnum}, 0, 6);
  my $proj_ym;
  if ($form->{projmonth} && $form->{projmonth} =~ /^(\d{6})$/) {
    $proj_ym = $1;
  } else {
    my $py = int(substr($recon_ym,0,4));
    my $pm = int(substr($recon_ym,4,2)) - 1;
    if ($pm == 0) { $pm = 12; $py--; }
    $proj_ym = sprintf('%04d%02d', $py, $pm);
  }
  my ($pjy, $pjm) = (int(substr($proj_ym,0,4)), int(substr($proj_ym,4,2)));
  my ($pry, $prm) = ($pjm == 1) ? ($pjy-1, 12) : ($pjy, $pjm-1);
  my ($nxy, $nxm) = ($pjm == 12) ? ($pjy+1, 1) : ($pjy, $pjm+1);
  my $proj_prev_ym = sprintf('%04d%02d', $pry, $prm);
  my $proj_next_ym = sprintf('%04d%02d', $nxy, $nxm);
  my @pj_mdays = (31,28,31,30,31,30,31,31,30,31,30,31);
  my $pj_days = $pj_mdays[$pjm-1];
  $pj_days = 29 if ($pjm == 2 && (($pjy % 4 == 0 && $pjy % 100 != 0) || $pjy % 400 == 0));
  my $proj_period_start_sql = sprintf('%04d-%02d-01', $pjy, $pjm);
  my $proj_period_end_sql   = sprintf('%04d-%02d-%02d', $pjy, $pjm, $pj_days);
  # Cash = invoice lunas; Accrual = semua invoice terbit di bulan itu.
  # Customer Suspend (atau sudah enddate) tidak ikut dihitung.
  my ($proj_base_1010, $proj_base_accrual) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(CASE WHEN a.amount = a.paid THEN a.amount ELSE 0 END), 0),
           COALESCE(SUM(a.amount), 0)
    FROM ar a
    JOIN customer c ON c.id = a.customer_id
    WHERE a.approved = '1'
      AND a.transdate >= date '$proj_period_start_sql'
      AND a.transdate <= date '$proj_period_end_sql'
      AND coalesce(c.isp_status,'Aktif') != 'Suspend'
      AND c.enddate IS NULL
      AND EXISTS (
        SELECT 1 FROM customertax ct
        JOIN chart ch ON ch.id = ct.chart_id
        WHERE ct.customer_id = c.id AND ch.accno = '2310'
      )|);
  my ($proj_cust_total, $proj_cust_aktif, $proj_cust_suspend) = $dbh->selectrow_array(qq|
    SELECT COUNT(DISTINCT c.id),
           COUNT(DISTINCT c.id) FILTER (WHERE coalesce(c.isp_status,'Aktif') != 'Suspend' AND c.enddate IS NULL),
           COUNT(DISTINCT c.id) FILTER (WHERE coalesce(c.isp_status,'Aktif') = 'Suspend' OR c.enddate IS NOT NULL)
    FROM customer c
    WHERE EXISTS (
      SELECT 1 FROM customertax ct
      JOIN chart ch ON ch.id = ct.chart_id
      WHERE ct.customer_id = c.id AND ch.accno = '2310'
    )|);
  $proj_base_1010 ||= 0;
  $proj_base_accrual ||= 0;
  $proj_cust_total ||= 0;
  $proj_cust_aktif ||= 0;
  $proj_cust_suspend ||= 0;
  my $proj_cust_label = $proj_cust_total . ' customers, ' . $proj_cust_aktif . ' aktif, ' . $proj_cust_suspend . ' suspend';
  my $proj_dpp_1010   = $proj_base_1010 / 1.11;
  my $proj_ppn_1010   = $proj_dpp_1010 * 0.11;
  my $proj_bhp_1010   = $proj_dpp_1010 * 0.0175;
  my $proj_total_1010 = $proj_ppn_1010 + $proj_bhp_1010;
  my $proj_dpp_acc    = $proj_base_accrual / 1.11;
  my $proj_ppn_acc    = $proj_dpp_acc * 0.11;
  my $proj_bhp_acc    = $proj_dpp_acc * 0.0175;
  my $proj_total_acc  = $proj_ppn_acc + $proj_bhp_acc;
  my @proj_mnames = qw(January February March April May June July August September October November December);
  my $proj_period_text = 'Periode '.$proj_mnames[$pjm-1].', '.$pjy;

  # Outstanding AR & AP
  my $outstanding_ar = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.amount - a.paid), 0)
    FROM ar a JOIN customer c ON (c.id = a.customer_id)
    WHERE a.approved = '1' AND a.paid != a.amount
      AND (c.isp_status IS NULL OR c.isp_status != 'Suspend')|);
  my ($outstanding_ap, $ap_open_count) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(amount - paid), 0), COUNT(*) FROM ap WHERE approved = '1' AND paid != amount|);
  $outstanding_ap ||= 0;
  $ap_open_count   ||= 0;
  my $ap_outstanding = $outstanding_ap;
  # Komisi belum dibayar ikut Outstanding AP, tetapi hanya untuk invoice AR
  # yang sudah lunas. Komisi dari invoice yang belum dibayar belum menjadi
  # kewajiban kas dan sengaja tidak dihitung.
  my ($commission_outstanding, $commission_count) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(cp.net - cp.paid), 0), COUNT(*)
      FROM commission_payable cp
      JOIN ar a ON a.id = cp.ar_id
     WHERE cp.paid < cp.net
       AND a.invoice = true
       AND a.paid >= a.amount - 0.005|);
  $commission_outstanding ||= 0;
  $commission_count       ||= 0;
  $outstanding_ap += $commission_outstanding;
  # Total Deposit Customer: sisa deposit/kelebihan bayar yang belum terpakai.
  my ($customer_deposit_total, $deposit_customer_count) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(deposit), 0), COUNT(*) FROM (
      SELECT c.id, SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
        FROM ar a JOIN customer c ON c.id = a.customer_id
       WHERE a.approved = '1'
       GROUP BY c.id
      HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
    ) deposit_rows|);
  $customer_deposit_total ||= 0;
  $deposit_customer_count ||= 0;
  $outstanding_ap += $customer_deposit_total;
  my $period_start_sql = sql_date(period_start($r->{rdnum}));
  my $period_end_sql   = sql_date(period_end($r->{rdnum}));
  # Revenue, Paid, dan Progress memakai satu dasar yang sama: AR approved
  # dalam periode. Revenue = nilai tagihan cron untuk periode (invoice yang
  # sudah terbit + prediksi siklus yang belum terbit), bukan potensi
  # monthly_fee. Paid = total pembayaran dari invoice cron
  # (billing_cycle IS NOT NULL) yang dibuat dalam periode ini.
  my $ar_omset = ar_billed($dbh, $period_start_sql, $period_end_sql);
  my ($ar_paid) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.paid), 0)
    FROM ar a
    WHERE a.approved = '1'
      AND a.billing_cycle IS NOT NULL
      AND a.transdate >= date '$period_start_sql' AND a.transdate <= date '$period_end_sql'|);

  # Deposit customer: sisa deposit yang belum terpakai per customer.
  # Invoice yang belum dibayar tidak mengurangi deposit; baru berkurang
  # setelah invoice dibayar. Tanggal/akun diambil dari setoran deposit
  # terakhir (fallback: baris kelebihan bayar terakhir).
  my $dep_rows = $dbh->selectall_arrayref(qq|
    SELECT d.name, d.billing_day, d.billing_resume, d.lastpaid, d.accno, d.acctdesc, n.deposit
      FROM (
        SELECT DISTINCT ON (c.id) c.id AS cid, c.name,
               coalesce(c.billing_day, date_part('day', c.startdate)::int) AS billing_day,
               to_char(c.billing_resume, 'YYYY-MM-DD') AS billing_resume,
               a.datepaid AS lastpaid, ch.accno, ch.description AS acctdesc
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN LATERAL (
            SELECT ch2.accno, ch2.description
              FROM acc_trans ac2 JOIN chart ch2 ON ch2.id = ac2.chart_id
             WHERE ac2.trans_id = a.id AND ch2.accno LIKE '10%'
             ORDER BY abs(ac2.amount) DESC
             LIMIT 1
          ) ch ON true
         WHERE a.approved = '1' AND a.paid > 0
           AND coalesce(c.customernumber, '') <> 'KSB-EMP'
           AND (a.invoice = false OR a.paid > a.amount + 0.005)
         ORDER BY c.id,
                  CASE WHEN a.invoice = false THEN 0 ELSE 1 END,
                  a.datepaid DESC NULLS LAST
      ) d
      JOIN (
        SELECT c.id AS cid, SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
          FROM ar a JOIN customer c ON c.id = a.customer_id
         WHERE a.approved = '1' AND coalesce(c.customernumber, '') <> 'KSB-EMP'
         GROUP BY c.id
        HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
      ) n ON n.cid = d.cid
     ORDER BY d.lastpaid DESC NULLS LAST, d.name|, { Slice => {} });
  my $dep_total = 0;
  my $deposit_rows_html = '';
  my @now = localtime;
  my $today_iso = sprintf('%04d-%02d-%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
  for my $d (@$dep_rows) {
    $dep_total += $d->{deposit};
    my $depdate = $d->{lastpaid} || '';
    $depdate =~ s/\D//g;
    $depdate = cf_date($depdate) if $depdate;
    my $akun = $d->{acctdesc} || $d->{accno} || '-';
    # Overdue seperti di cash receipts: hitung mundur ke invoice berikutnya.
    my $nextinv = next_invoice_date($d->{billing_day}, $today_iso, $d->{billing_resume});
    my $overdue = $nextinv ? overdue_days($nextinv, $today_iso) : '';
    $deposit_rows_html .= qq|<tr><td align=left>|.
      ($depdate ? $depdate.' - ' : '').
      htmlescape($d->{name}).
      qq|</td><td align=right style="color:#0a7d12" title="Deposit">$overdue&nbsp;</td><td align=left>|.htmlescape($akun).
      qq|</td><td align=right>|.$fmt->($d->{deposit}).qq|</td></tr>|;
}
  # Deposit Employee: sisa deposit karyawan pada customer generik Employee
  # Loan (KSB-EMP), per karyawan. Ditampilkan pada tabel tersendiri di
  # atas Deposit Customer dengan nama karyawan saja (tanpa awalan
  # Kasbon, karena ini tabel deposit). OverDue deposit HR dihitung
  # + hari sejak deposit terakhir (hijau); deposit invoice customer
  # biasa di atas tidak berubah. Total $customer_deposit_total tetap
  # mencakup HR agar snapshot/outstanding tidak berubah.
  my $hr_dep_rows = [];
  if (eval { $dbh->selectrow_array(qq|SELECT 1 FROM information_schema.tables WHERE table_name = 'kasbon'|) }) {
    $hr_dep_rows = $dbh->selectall_arrayref(qq|
    SELECT e.name, d.lastpaid, d.accno, d.acctdesc, n.deposit
      FROM (
        SELECT DISTINCT ON (coalesce(k.employee_id, a.employee_id))
               coalesce(k.employee_id, a.employee_id) AS empkey,
               a.datepaid AS lastpaid, ch.accno, ch.description AS acctdesc
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN kasbon k ON k.ar_id = a.id
          LEFT JOIN LATERAL (
            SELECT ch2.accno, ch2.description
              FROM acc_trans ac2 JOIN chart ch2 ON ch2.id = ac2.chart_id
             WHERE ac2.trans_id = a.id AND ch2.accno LIKE '10%'
             ORDER BY abs(ac2.amount) DESC
             LIMIT 1
          ) ch ON true
         WHERE c.customernumber = 'KSB-EMP' AND a.approved = '1' AND a.paid > 0
           AND (a.invoice = false OR a.paid > a.amount + 0.005)
           AND coalesce(k.employee_id, a.employee_id, 0) > 0
         ORDER BY coalesce(k.employee_id, a.employee_id),
                  CASE WHEN a.invoice = false THEN 0 ELSE 1 END,
                  a.datepaid DESC NULLS LAST
      ) d
      JOIN (
        SELECT coalesce(k.employee_id, a.employee_id) AS empkey,
               SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN kasbon k ON k.ar_id = a.id
         WHERE c.customernumber = 'KSB-EMP' AND a.approved = '1'
           AND coalesce(k.employee_id, a.employee_id, 0) > 0
         GROUP BY coalesce(k.employee_id, a.employee_id)
        HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
      ) n ON n.empkey = d.empkey
      JOIN employee e ON e.id = d.empkey
     ORDER BY d.lastpaid DESC NULLS LAST, e.name|, { Slice => {} });
  }
  my $hr_dep_total = 0;
  my $hr_deposit_rows_html = '';
  for my $d (@$hr_dep_rows) {
    $hr_dep_total += $d->{deposit};
    my $depdate = $d->{lastpaid} || '';
    $depdate =~ s/\D//g;
    # Urutan tanggal mengikuti Preferences (dateformat): YYYY-MM-DD
    # selalu tahun dulu; selain itu komponen pertama adalah bulan
    # bila format diawali mm, hari bila diawali dd. Jangan anggap
    # digit selalu YYYYMMDD (format DB bisa MM-DD-YYYY).
    my $dep_iso = '';
    if ($d->{lastpaid} =~ /(\d{4})-(\d{1,2})-(\d{1,2})/) {
      $dep_iso = sprintf('%04d-%02d-%02d', $1, $2, $3);
    } elsif ($d->{lastpaid} =~ /(\d{1,2})-(\d{1,2})-(\d{4})/) {
      my ($ca, $cb, $cy) = ($1, $2, $3);
      if (($myconfig{dateformat} || 'mm-dd-yy') =~ /^dd/) {
        $dep_iso = sprintf('%04d-%02d-%02d', $cy, $cb, $ca);
      } else {
        $dep_iso = sprintf('%04d-%02d-%02d', $cy, $ca, $cb);
      }
    } elsif ($depdate =~ /^(\d{4})(\d{2})(\d{2})$/) {
      $dep_iso = sprintf('%04d-%02d-%02d', $1, $2, $3);
    }
    my $overdue = $dep_iso ? overdue_days($dep_iso, $today_iso) : '';
    $hr_deposit_rows_html .= qq|<tr><td align=left>|.
      ($depdate ? cf_date($depdate).' - ' : '').
      htmlescape($d->{name}).
      qq|</td><td align=right style="color:#0a7d12" title="Deposit">$overdue&nbsp;</td><td align=left>|.htmlescape($d->{acctdesc} || $d->{accno} || '-').
      qq|</td><td align=right>|.$fmt->($d->{deposit}).qq|</td></tr>|;
  }
  my $hr_dep_count = scalar @$hr_dep_rows;
  my $hr_deposit_table_html = '';
  if ($hr_dep_count) {
    $hr_deposit_table_html = qq|
    <table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse; table-layout:fixed">
      <colgroup><col style="width:55%"><col style="width:10%"><col style="width:17%"><col style="width:18%"></colgroup>
      <tr><th colspan=4 align=left style="padding:4px 2px;border-bottom:1px solid #999">Deposit Employee</th></tr>
      $hr_deposit_rows_html
      <tr><td align=left colspan=3 style="border-top:1px solid #999"></td><td align=right style="border-top:1px solid #999"><b>|.$fmt->($hr_dep_total).qq|</b></td></tr>
    </table>|;
  }

  # Ringkasan pelanggan aktif/suspend
  my $cs_total  = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer|) || 0;
  my $cs_susp   = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer WHERE isp_status = 'Suspend'|) || 0;
  my $cs_active = $cs_total - $cs_susp;
  $dbh->disconnect;

  # Card Outstanding AP menampilkan AP + total proyeksi Accrual,
  # dan Balancing memakai nilai yang sama (basis Accrual).
  my $outstanding_ap_acc = $outstanding_ap + $proj_total_acc;
  # Tooltip rincian supaya isi angka card mudah diingat.
  my $outstanding_ap_tip = join("\n",
    'Rincian Outstanding AP:',
    'AP belum dibayar ('.$ap_open_count.' tagihan): '.$fmt->($ap_outstanding),
    'Komisi belum dibayar ('.$commission_count.' baris): '.$fmt->($commission_outstanding),
    'Deposit Employee ('.$hr_dep_count.' karyawan): '.$fmt->($hr_dep_total),
    'Deposit customer ('.($deposit_customer_count - ($hr_dep_count ? 1 : 0)).' customer): '.$fmt->($customer_deposit_total - $hr_dep_total),
    'Proyeksi PPN+BHP USO Accrual: '.$fmt->($proj_total_acc),
    'Total: '.$fmt->($outstanding_ap_acc),
  );
  my $balancing  = $tot_akhir - $outstanding_ap_acc;
  my $ar_progress = ($ar_omset > 0) ? sprintf("%.2f%%", ($ar_paid / $ar_omset) * 100) : "0.00%";
  my $ar_omset_label = "Outstanding AR";

  # Laporan periode otomatis: snapshot periode berjalan disimpan/diperbarui.
  # Periode lama tidak ditimpa, dan periode yang terlewat diisi supaya
  # setiap periode punya satu baris di Laporan Bulanan.
  {
    my @now = localtime;
    my $today_num = sprintf('%04d%02d%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
    my $pdbh = $form->dbconnect(\%myconfig);
    if (period_start($r->{rdnum}) eq period_start($today_num)) {
      my $p_start = sql_date(period_start($r->{rdnum}));
      my $p_end   = sql_date(period_end($r->{rdnum}));
      my $prog_num = ($ar_omset > 0) ? ($ar_paid / $ar_omset * 100) : 0;
      $pdbh->do(qq|INSERT INTO cashflow_period
        (period_start, period_end, saved_by, auto, revenue, paid, progress,
         out_ar, out_ap, deposit_total, proj_acc, proj_cash, balancing, gl_total)
        VALUES (date '$p_start', date '$p_end', 'system', true,
                $ar_omset, $ar_paid, $prog_num,
                $outstanding_ar, $outstanding_ap_acc, $customer_deposit_total,
                $proj_total_acc, $proj_total_1010, $balancing, $tot_akhir)
        ON CONFLICT (period_start, period_end) WHERE auto
        DO UPDATE SET saved_at = now(), revenue = EXCLUDED.revenue, paid = EXCLUDED.paid,
                      progress = EXCLUDED.progress, out_ar = EXCLUDED.out_ar, out_ap = EXCLUDED.out_ap,
                      deposit_total = EXCLUDED.deposit_total, proj_acc = EXCLUDED.proj_acc,
                      proj_cash = EXCLUDED.proj_cash, balancing = EXCLUDED.balancing,
                      gl_total = EXCLUDED.gl_total|);
    }
    ensure_cashflow_periods($pdbh, $today_num);
    $pdbh->disconnect;
  }

  my $balance_rows_html = join("\n      ", map {
    my $i = $_ + 1;
    my $br = $bal_rows[$_];
    # Baris data terakhir tanpa border-bottom: garis di atas TOTAL sudah
    # ada dari border-top sel total, supaya tidak menumpuk dua garis.
    my $bb = ($_ == $#bal_rows) ? '' : 'border-bottom:1px solid #efe7d2;';
    qq|<tr><td align=left style="padding:6px 8px; $bb color:#4a3f28">|.htmlescape($br->{label}).qq|</td><td align=right style="padding:6px 8px; $bb">|.$fmt->($br->{awal}).qq|</td><td align=right style="padding:6px 8px; $bb">|.$fmt->($br->{masuk}).qq|</td><td align=right style="padding:6px 8px; $bb">|.$fmt->($br->{keluar}).qq|</td><td align=right style="padding:6px 8px; $bb color:#4a3f28"><b>|.$fmt->($br->{akhir}).qq|</b></td></tr>|
  } 0 .. $#bal_rows);

  # Form tunggal: hitung uang fisik + bandingkan GL 1015 di satu halaman.
  my %stored_amt = ();
  my %stored_qty = ();
  if ($r->{id}) {
    $dbh = $form->dbconnect(\%myconfig);
    my $sth = $dbh->prepare(qq|SELECT label, qty, amount FROM cash_recon_denom WHERE recon_id = $id|);
    $sth->execute;
    while (my $d = $sth->fetchrow_hashref) {
      $stored_amt{$d->{label}} = $d->{amount} || 0;
      $stored_qty{$d->{label}} = $d->{qty} || 0;
    }
    $sth->finish;
    $dbh->disconnect;
  }

  # Hanya kolom Jumlah yang dikosongkan. Kolom Hasil menampilkan jumlah
  # tersimpan dan kolom Subtotal menampilkan nilai pecahan tersimpan.
  my $qty_rows = '';
  # Kolom isian benar-benar nonaktif (tidak bisa diklik/ditgetik) sampai
  # tombol Edit ditekan. hitung() dipanggil dengan index baris yang diubah
  # supaya baris lain tidak ikut tertimpa 0.
  my $qty_attrs = ' disabled autocomplete="off" style="width:100%;box-sizing:border-box;background:#f0f0f0;pointer-events:none"';
  my ($qk, $qt) = (0, 0);
  for my $i (0 .. $#DENOMS) {
    my ($label, $denom) = @{ $DENOMS[$i] };
    my $qty = '';
    # Kosong dibaca sebagai 0, jadi Hasil/Subtotal tetap menampilkan angka 0.
    my $hasil_init = defined($stored_qty{$label}) ? int($stored_qty{$label}) : 0;
    my $amount_init = defined($stored_amt{$label})
      ? $form->format_amount(\%myconfig, $stored_amt{$label}, 2, "0")
      : $form->format_amount(\%myconfig, 0, 2, "0");
    my $is_koin = ($label =~ /^Koin/);
    $qty_rows .= qq|<tr><td colspan=4 align=left style="padding-top:8px">|.($is_koin ? '<img src="images/koin.png" alt="Koin" style="height:22px;vertical-align:middle"> <span style="font-size:12px;font-weight:bold">Koin</span>' : '<img src="images/kertas.png" alt="Kertas" style="height:22px;vertical-align:middle"> <span style="font-size:12px;font-weight:bold">Kertas</span>').qq|</td></tr>| if $i == 0 || $i == 2;
    $qty_rows .= qq|
        <tr>
          <td align=right>|.$form->format_amount(\%myconfig, $denom, 0).qq|</td>
          <td align=right><input id="qty_$i" name="qty_$i" class="inputright" size=8 value="$qty" onChange="hitung($i)"$qty_attrs></td>
          <td align=right><span id="qty_echo_$i">$hasil_init</span></td>
          <td align=right><span id="amount_$i">$amount_init</span></td>
        </tr>|;
  }

  my $created_disp = '-';
  if ($r->{id} && $r->{created_num}) {
    my ($cdate, $ctime) = split /\s+/, $r->{created_num}, 2;
    $cdate =~ s/\D//g;
    $created_disp = cf_date($cdate);
    $created_disp .= " $ctime" if $ctime;
  }
  my $input_by = $r->{id}
    ? htmlescape($r->{entered_by}) . qq| pada | . htmlescape($created_disp)
    : '-';
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $denoms_js = join(',', map { $_->[1] } @DENOMS);
  my $is_new = $r->{id} ? 0 : 1;

  # Nilai lama dibawa sebagai hidden supaya baris yang tidak diedit tetap
  # ikut tersimpan saat Simpan.
  my $base_hidden = '';
  for my $i (0 .. $#DENOMS) {
    my ($label) = @{ $DENOMS[$i] };
    my $bq = int($stored_qty{$label} || 0);
    $base_hidden .= qq|<input type=hidden name=base_qty_$i value="$bq">|;
    $base_hidden .= qq|<input type=hidden name=chg_$i id=chg_$i value="0">|;
  }

  # Ringkasan selalu memakai data tersimpan; tidak ada hitung() otomatis
  # yang bisa mengisi kembali kolom Jumlah/Hasil dari angka lama.
  my ($init_koin, $init_kertas) = (0, 0);
  for my $i (0 .. $#DENOMS) {
    my ($label) = @{ $DENOMS[$i] };
    if ($label =~ /^Koin/) { $init_koin += $stored_amt{$label} || 0 }
    else                   { $init_kertas += $stored_amt{$label} || 0 }
  }
  my $init_diff     = &{$fmt}($diff_live);
  my $init_koin_s   = &{$fmt}($init_koin);
  my $init_kertas_s = &{$fmt}($init_kertas);
  my $init_total    = &{$fmt}($r->{actual_total});

  # Opsi 1: Ringkasan Mutasi / Transaksi Terakhir
  my $mdbh = $form->dbconnect(\%myconfig);
  # Urutkan berdasarkan AKTIVITAS terakhir per transaksi: timestamp dari
  # audittrail (posting/pembayaran), fallback ke tanggal jurnal untuk
  # transaksi lama. Batas 18 berlaku per transaksi.
  my $mrows = $mdbh->selectall_arrayref(qq|
    SELECT ac.transdate, ac.trans_id, ac.source, ac.memo, ac.amount, ch.accno, ch.description
    FROM acc_trans ac
    JOIN chart ch ON (ch.id = ac.chart_id)
    JOIN (
      SELECT ac2.trans_id, MAX(COALESCE(at.lastact, ac2.transdate::timestamp)) AS lastact
      FROM acc_trans ac2
      LEFT JOIN (SELECT trans_id, MAX(transdate) AS lastact FROM audittrail GROUP BY trans_id) at ON at.trans_id = ac2.trans_id
      WHERE ac2.approved = '1'
      GROUP BY ac2.trans_id
      ORDER BY lastact DESC, ac2.trans_id DESC
      LIMIT 24
    ) lt ON lt.trans_id = ac.trans_id
    WHERE ac.approved = '1'
    ORDER BY lt.lastact DESC, ac.trans_id DESC, ac.chart_id DESC|, { Slice => {} });
  my %mopp;
  my @mids = map { $_->{trans_id} } @$mrows;
  if (@mids) {
    my $min = join(',', map { int($_) } @mids);
    my $mo = $mdbh->selectall_arrayref(qq|
        SELECT ac2.id, ac2.trans_id, ch2.accno, ch2.description, ac2.amount, ac2.memo
        FROM acc_trans ac2 JOIN chart ch2 ON (ch2.id = ac2.chart_id)
        WHERE ac2.trans_id IN ($min)
        ORDER BY ac2.trans_id, ac2.chart_id|, { Slice => {} });
    for (@$mo) { push @{ $mopp{$_->{trans_id}} }, $_ }
  }
  my (%mlink, %mname, %mglmemo, %mtype);
  if (@mids) {
    my $min = join(',', map { int($_) } @mids);
    for (@{ $mdbh->selectall_arrayref("SELECT a.id, a.invoice, c.name FROM ar a LEFT JOIN customer c ON c.id = a.customer_id WHERE a.id IN ($min)", { Slice => {} }) }) {
      $mlink{$_->{id}} = ($_->{invoice} && $_->{invoice} ne '0' && $_->{invoice} ne 'f') ? "is.pl?action=edit&id=$_->{id}" : "ar.pl?action=edit&id=$_->{id}";
      $mname{$_->{id}} = $_->{name} if $_->{name};
      $mtype{$_->{id}} = 'AR';
    }
    for (@{ $mdbh->selectall_arrayref("SELECT a.id, a.invoice, v.name FROM ap a LEFT JOIN vendor v ON v.id = a.vendor_id WHERE a.id IN ($min)", { Slice => {} }) }) {
      $mlink{$_->{id}} = ($_->{invoice} && $_->{invoice} ne '0' && $_->{invoice} ne 'f') ? "ir.pl?action=edit&id=$_->{id}" : "ap.pl?action=edit&id=$_->{id}";
      $mname{$_->{id}} = $_->{name} if $_->{name};
      $mtype{$_->{id}} = 'AP';
    }
    for (@{ $mdbh->selectall_arrayref("SELECT id, description, notes FROM gl WHERE id IN ($min)", { Slice => {} }) }) {
      $mlink{$_->{id}} = "gl.pl?action=edit&id=$_->{id}";
      $mname{$_->{id}} = $_->{description} if $_->{description};
      $mglmemo{$_->{id}} = $_->{notes} if $_->{notes};
      $mtype{$_->{id}} = 'G';
    }
  }
  $mdbh->disconnect;
  my $mutasi_rows = '';
  my $mi = 0;
  # Satu baris per transaksi; source/memo diambil dari baris mana pun
  # yang memilikinya.
  my (%m_src, %m_memo, %m_seen, %m_memo_uniq);
  for my $mr (@$mrows) {
    my $tid = $mr->{trans_id};
    $m_src{$tid} = $mr->{source} if $mr->{source};
    # Gabungkan SEMUA memo berbeda per transaksi (bisa lebih dari satu baris).
    my $mm = $mr->{memo} || '';
    if ($mm ne '' && !$m_memo_uniq{"$tid|$mm"}++) {
      $m_memo{$tid} = defined $m_memo{$tid} ? "$m_memo{$tid}; $mm" : $mm;
    }
  }
  for my $mr (@$mrows) {
    my $mtid = $mr->{trans_id};
    next if $m_seen{$mtid}++;
    $mi++; my $mrclass = ($mi % 2) ? 'listrow1' : 'listrow0';
    my @pieces;
    # Penanda tipe: AR turun hijau, AP naik merah, GL "G".
    my $tmark = '';
    if (($mtype{$mtid} || '') eq 'AR')     { $tmark = '<span style="color:#0a7d12">&#8595;</span> ' }
    elsif (($mtype{$mtid} || '') eq 'AP')  { $tmark = '<span style="color:#c00">&#8593;</span> ' }
    elsif (($mtype{$mtid} || '') eq 'G')   { $tmark = '<span style="color:#333">&#9675;</span> ' }
    push @pieces, $tmark.$mname{$mtid} if $mname{$mtid};
    push @pieces, $tmark if ! $mname{$mtid} && $tmark;
    push @pieces, htmlescape($m_src{$mtid}) if $m_src{$mtid};
    my @memo_lines = $mopp{$mtid} ? grep { defined $_->{memo} && $_->{memo} ne '' } @{ $mopp{$mtid} } : ();
    push @pieces, htmlescape($m_memo{$mtid}) if $m_memo{$mtid} && ! @memo_lines;
    push @pieces, htmlescape($mglmemo{$mtid}) if $mglmemo{$mtid} && ! $m_memo{$mtid};
    if ($mopp{$mtid}) {
      # Urutan tampil: memo diikuti baris akunnya sendiri, lalu sisa baris
      # dikelompokkan: kas/bank (10xx), pendapatan/beban (4-6xx), terakhir
      # akun lainnya (piutang/hutang). Masing-masing tetap urut chart.
      my %used;
      for my $ml (@memo_lines) {
        next if $used{$ml->{id}}++;
        push @pieces, htmlescape($ml->{memo}).'; '
          .htmlescape($ml->{accno}).' '.htmlescape(substr($ml->{description}, 0, 24)).' '.$fmt->($ml->{amount});
      }
      my @rest = grep { !$used{$_->{id}} } @{ $mopp{$mtid} };
      for my $grp (
        [ grep { ($_->{accno} || '') =~ /^10/ } @rest ],
        [ grep { ($_->{accno} || '') =~ /^[456]/ } @rest ],
        [ grep { ($_->{accno} || '') !~ /^(10|[456])/ } @rest ],
      ) {
        for my $ln (@$grp) {
          push @pieces, htmlescape($ln->{accno}).' '.htmlescape(substr($ln->{description}, 0, 24)).' '.$fmt->($ln->{amount});
        }
      }
    }
    my $ket = join('; ', @pieces);
    $ket = '&nbsp;' unless $ket;
    my $tlink = $mlink{$mtid} ? qq|<a href="$mlink{$mtid}&path=$p&login=$lg">$mtid</a>| : htmlescape($mtid);
    $mutasi_rows .= qq|
      <tr class=$mrclass>
        <td align=center>$tlink</td>
        <td style="color:#555">$ket</td>
      </tr>|;
  }
  $mutasi_rows = $mutasi_rows || qq|<tr><td colspan=2>Belum ada mutasi.</td></tr>|;

  my $btn_print  = qq|<input class=submit type=button value="Print" onClick="window.print()">|;
  my $btn_laporan= qq|<a href="$form->{script}?action=laporan_bulanan&path=$p&login=$lg"><input class=submit type=button value="Laporan Bulanan"></a>|;
  my $btn_prevmonth = qq|<input class=submit type=button value="&lt;" onClick="window.location='$form->{script}?action=view&id=$id&path=$p&login=$lg&projmonth=$proj_prev_ym'">|;
  my $btn_nextmonth = qq|<input class=submit type=button value="&gt;" onClick="window.location='$form->{script}?action=view&id=$id&path=$p&login=$lg&projmonth=$proj_next_ym'">|;
  my $btn_receive= qq|<a href="cp.pl?action=payments&type=receipt&path=$p&login=$lg"><input class=submit type=button value="+ Penerimaan"></a>|;
  my $btn_pay    = qq|<a href="ap.pl?action=add&path=$p&login=$lg"><input class=submit type=button value="+ Pengeluaran"></a>|;

  # Jam hidup: baris memanjang penuh di bawah 5 card ringkasan, gradien
  # kuning transparan terpusat (tengah putih). Animasi tengah dipilih dari
  # Preferences ($myconfig{cf_clock_anim}: wave|dots|shuttle|bar|ring|apt|pulse|orbit|bars|salju|hujan|bintang|firefly|comet|gauge|off,
  # default wave). Titik live berkedip pelan tanpa halo, angka detik
  # berganti dengan tabular-nums anti-jitter.
  my @cf_hari  = qw(Minggu Senin Selasa Rabu Kamis Jumat Sabtu);
  my @cf_bulan = qw(Januari Februari Maret April Mei Juni Juli Agustus September Oktober November Desember);
  my @cf_now   = localtime;
  my $cf_clock_date_init = sprintf("%s, %02d %s %04d",
    $cf_hari[$cf_now[6]], $cf_now[3], $cf_bulan[$cf_now[4]], $cf_now[5] + 1900);
  my $cf_clock_hh_init = sprintf("%02d", $cf_now[2]);
  my $cf_clock_mm_init = sprintf("%02d", $cf_now[1]);
  my $cf_clock_ss_init = sprintf("%02d", $cf_now[0]);
  my $cf_anim = $myconfig{cf_clock_anim} || 'wave';
  $cf_anim = 'wave' unless $cf_anim =~ /^(wave|dots|shuttle|bar|ring|apt|pulse|orbit|bars|salju|hujan|bintang|firefly|comet|gauge|off)$/;
  # Card jam bisa dimatikan dari Preferences (cf_clock_show Y|N, default Y).
  my $cf_show = (($myconfig{cf_clock_show} // 'Y') ne 'N') ? 1 : 0;
  my $cf_bar_init = sprintf("%.2f", $cf_now[0] * 100 / 60);
  my $cf_ring_off_init = sprintf("%.2f", 94.25 * (1 - $cf_now[0] / 60));
  my $cf_gauge_off_init = sprintf("%.2f", 75.4 * (1 - $cf_now[0] / 60));
  my $cf_gauge_needle_init = sprintf("%.2f", $cf_now[0] * 3 - 90);
  my $cf_mid = '';
  if ($cf_anim eq 'wave') {
    $cf_mid = q~<svg id=cf_wave class=cf-wave viewBox="0 0 600 26" preserveAspectRatio="none"><defs><linearGradient id=cf_wgrad x1=0 y1=0 x2=1 y2=0><stop offset=0 stop-color="#ffc078"></stop><stop offset=1 stop-color="#ff8f1f"></stop></linearGradient></defs><path fill=none stroke="#ffcc80" stroke-opacity=".55" stroke-width="1.8" stroke-linecap=round d="M-80 13 Q-60 19 -40 13 T0 13 T40 13 T80 13 T120 13 T160 13 T200 13 T240 13 T280 13 T320 13 T360 13 T400 13 T440 13 T480 13 T520 13 T560 13 T600 13 T640 13 T680 13"><animateTransform attributeName="transform" type="translate" from="-80 0" to="0 0" dur="5s" repeatCount="indefinite"></animateTransform></path><path fill=none stroke="url(#cf_wgrad)" stroke-width="2.2" stroke-linecap=round d="M-80 13 Q-60 3 -40 13 T0 13 T40 13 T80 13 T120 13 T160 13 T200 13 T240 13 T280 13 T320 13 T360 13 T400 13 T440 13 T480 13 T520 13 T560 13 T600 13 T640 13 T680 13"><animateTransform attributeName="transform" type="translate" from="0 0" to="-80 0" dur="3.2s" repeatCount="indefinite"></animateTransform></path></svg>~;
  } elsif ($cf_anim eq 'dots') {
    my $dots = '';
    for my $i (0 .. 23) {
      my $f = $i / 23;
      $dots .= sprintf('<span class=cf-mdot style="background:#%02x%02x%02x; animation-delay:%.3fs"></span>',
        255, int(204 + (143 - 204) * $f), int(128 + (31 - 128) * $f), $i * 0.08 - 2.4);
    }
    $cf_mid = '<div class=cf-mid-dots>' . $dots . '</div>';
  } elsif ($cf_anim eq 'shuttle') {
    $cf_mid = '<div class=cf-mid-track><div class=cf-mid-shuttle></div></div>';
  } elsif ($cf_anim eq 'bar') {
    $cf_mid = '<div class=cf-mid-track><div id=cf_bar class=cf-mid-fill style="width:' . $cf_bar_init . '%"></div></div>';
  } elsif ($cf_anim eq 'apt') {
    $cf_mid = q~<svg class=cf-apt-nsvg viewBox="0 0 600 40" preserveAspectRatio="xMidYMax meet"><rect class=cf-apt-sil x=0 y=39 width=600 height=1 opacity=.6></rect><path class=cf-apt-wire d="M22 11 Q102 23 182 9"></path><path class=cf-apt-wire d="M22 17 Q102 28 182 15"></path><path class=cf-apt-wire d="M182 9 Q269 21 356 10"></path><path class=cf-apt-wire d="M182 15 Q269 26 356 16"></path><path class=cf-apt-wire d="M356 10 Q434 22 512 11"></path><path class=cf-apt-wire d="M356 16 Q434 27 512 17"></path><rect class=cf-apt-sil x=30 y=25 width=34 height=15></rect><polygon class=cf-apt-sil points="26,25 47,15 68,25"></polygon><rect class=cf-apt-sil x=77 y=27 width=3 height=13></rect><circle class=cf-apt-sil cx=79 cy=20 r=8></circle><circle class=cf-apt-sil cx=71 cy=24 r=6></circle><circle class=cf-apt-sil cx=87 cy=24 r=6></circle><rect class=cf-apt-sil x=94 y=9 width=44 height=31></rect><rect class=cf-apt-sil x=110 y=5 width=12 height=4></rect><rect class=cf-apt-sil x=144 y=17 width=28 height=23></rect><rect class=cf-apt-sil x=152 y=13 width=14 height=4></rect><rect class=cf-apt-sil x=216 y=23 width=38 height=17></rect><polygon class=cf-apt-sil points="212,23 235,13 258,23"></polygon><rect class=cf-apt-sil x=266 y=27 width=3 height=13></rect><circle class=cf-apt-sil cx=268 cy=20 r=8></circle><circle class=cf-apt-sil cx=260 cy=24 r=6></circle><circle class=cf-apt-sil cx=276 cy=24 r=6></circle><path class=cf-apt-sil d="M282 39 L282 32 Q282 28 288 28 L296 28 L304 20 L320 20 L328 28 L336 29 Q342 30 342 34 L342 39 Z"></path><circle class=cf-apt-sil cx=296 cy=35.5 r=4.5></circle><circle class=cf-apt-sil cx=328 cy=35.5 r=4.5></circle><rect class=cf-apt-sil x=366 y=8 width=46 height=32></rect><rect class=cf-apt-sil x=382 y=4 width=12 height=4></rect><circle class=cf-apt-sil cx=430 cy=37 r=3></circle><circle class=cf-apt-sil cx=446 cy=37 r=3></circle><rect class=cf-apt-sil x=524 y=18 width=34 height=22></rect><rect class=cf-apt-sil x=566 y=26 width=28 height=14></rect><polygon class=cf-apt-sil points="562,26 580,17 598,26"></polygon><rect class=cf-apt-sil x=478 y=28 width=3 height=12></rect><circle class=cf-apt-sil cx=479 cy=21 r=8></circle><circle class=cf-apt-sil cx=471 cy=25 r=6></circle><circle class=cf-apt-sil cx=487 cy=25 r=6></circle><rect class=cf-apt-sil x=17.5 y=7 width=3 height=33></rect><rect class=cf-apt-sil x=6 y=10 width=26 height=2.5></rect><rect class=cf-apt-sil x=10 y=16 width=18 height=2></rect><rect class=cf-apt-sil x=180.5 y=5 width=3 height=35></rect><rect class=cf-apt-sil x=169 y=8 width=26 height=2.5></rect><rect class=cf-apt-sil x=173 y=14 width=18 height=2></rect><rect class=cf-apt-sil x=354.5 y=6 width=3 height=34></rect><rect class=cf-apt-sil x=343 y=9 width=26 height=2.5></rect><rect class=cf-apt-sil x=347 y=15 width=18 height=2></rect><rect class=cf-apt-sil x=510.5 y=7 width=3 height=33></rect><rect class=cf-apt-sil x=499 y=10 width=26 height=2.5></rect><rect class=cf-apt-sil x=503 y=16 width=18 height=2></rect><circle class=cf-apt-sil cx=205 cy=25 r=3></circle><rect class=cf-apt-sil x=203 y=28 width=4 height=7></rect><path fill=none stroke="#1d1a13" stroke-width=2 stroke-linecap=round d="M204 35 L201 40 M205 35 L208 40 M205 30 L209 34"></path><circle class=cf-apt-sil cx=466 cy=27 r=2.6></circle><rect class=cf-apt-sil x=464.5 y=30 width=3 height=6></rect><path fill=none stroke="#1d1a13" stroke-width=1.8 stroke-linecap=round d="M466 36 L464 40 M466 36 L468 40"></path><path fill=none stroke="#1d1a13" stroke-width=1.6 stroke-linecap=round stroke-linejoin=round d="M430 37 L437 31 L444 31 L446 37 M437 31 L434 37 M445 31 L447 26 L450 26"></path><circle class=cf-apt-sil cx=438 cy=24 r=2.2></circle><path fill=none stroke="#1d1a13" stroke-width=2.2 stroke-linecap=round d="M438 26 L436 31"></path><path fill=none stroke="#1d1a13" stroke-width=1.6 stroke-linecap=round d="M437 28 L443 29 M436 31 L441 33"></path><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.6s;animation-delay:-.7s" x=36 y=29 width=5 height=4></rect><rect class=cf-apt-win x=48 y=29 width=5 height=4></rect><rect class=cf-apt-lit x=55 y=34 width=4 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.4s;animation-delay:-.3s" x=99 y=13 width=6 height=4></rect><rect class=cf-apt-win x=109 y=13 width=6 height=4></rect><rect class=cf-apt-lit x=119 y=13 width=6 height=4></rect><rect class=cf-apt-win x=129 y=13 width=6 height=4></rect><rect class=cf-apt-win x=99 y=20 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3.1s;animation-delay:-1.4s" x=109 y=20 width=6 height=4></rect><rect class=cf-apt-win x=119 y=20 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.2s;animation-delay:-2s" x=129 y=20 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3.4s;animation-delay:-.9s" x=99 y=27 width=6 height=4></rect><rect class=cf-apt-win x=109 y=27 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.7s;animation-delay:-2.3s" x=119 y=27 width=6 height=4></rect><rect class=cf-apt-win x=129 y=27 width=6 height=4></rect><rect class=cf-apt-win x=99 y=34 width=6 height=4></rect><rect class=cf-apt-lit x=109 y=34 width=6 height=4></rect><rect class=cf-apt-win x=119 y=34 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.9s;animation-delay:-1.7s" x=129 y=34 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.5s;animation-delay:-1s" x=149 y=21 width=6 height=4></rect><rect class=cf-apt-win x=158 y=21 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3.2s;animation-delay:-2.1s" x=167 y=21 width=5 height=4></rect><rect class=cf-apt-win x=149 y=28 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.3s;animation-delay:-.6s" x=158 y=28 width=6 height=4></rect><rect class=cf-apt-win x=167 y=28 width=5 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3s;animation-delay:-1.8s" x=149 y=34 width=6 height=4></rect><rect class=cf-apt-lit x=158 y=34 width=6 height=4></rect><rect class=cf-apt-win x=167 y=34 width=5 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.8s;animation-delay:-1.2s" x=223 y=27 width=5 height=4></rect><rect class=cf-apt-win x=235 y=27 width=5 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.4s;animation-delay:-2s" x=247 y=27 width=5 height=4></rect><rect class=cf-apt-win x=229 y=34 width=4 height=4></rect><rect class=cf-apt-lit x=241 y=34 width=4 height=4></rect><rect fill="#fff3c4" x=306 y=23 width=7 height=4 rx=1></rect><rect fill="#fff3c4" x=315 y=23 width=7 height=4 rx=1></rect><circle fill="#fff3c4" cx=296 cy=35.5 r=1.6></circle><circle fill="#fff3c4" cx=328 cy=35.5 r=1.6></circle><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.6s;animation-delay:-1.3s" x=371 y=12 width=6 height=4></rect><rect class=cf-apt-win x=382 y=12 width=6 height=4></rect><rect class=cf-apt-lit x=393 y=12 width=6 height=4></rect><rect class=cf-apt-win x=404 y=12 width=6 height=4></rect><rect class=cf-apt-win x=371 y=19 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3.3s;animation-delay:-2.2s" x=382 y=19 width=6 height=4></rect><rect class=cf-apt-win x=393 y=19 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.4s;animation-delay:-.8s" x=404 y=19 width=6 height=4></rect><rect class=cf-apt-lit x=371 y=26 width=6 height=4></rect><rect class=cf-apt-win x=382 y=26 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.8s;animation-delay:-1.6s" x=393 y=26 width=6 height=4></rect><rect class=cf-apt-win x=404 y=26 width=6 height=4></rect><rect class=cf-apt-win x=371 y=33 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3s;animation-delay:-2.6s" x=382 y=33 width=6 height=4></rect><rect class=cf-apt-win x=393 y=33 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.5s;animation-delay:-1.1s" x=404 y=33 width=6 height=4></rect><circle fill="#fff3c4" cx=430 cy=37 r=1.1></circle><circle fill="#fff3c4" cx=446 cy=37 r=1.1></circle><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.9s;animation-delay:-1s" x=530 y=22 width=6 height=4></rect><rect class=cf-apt-win x=541 y=22 width=6 height=4></rect><rect class=cf-apt-win x=550 y=22 width=5 height=4></rect><rect class=cf-apt-win x=530 y=29 width=6 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.3s;animation-delay:-2s" x=541 y=29 width=6 height=4></rect><rect class=cf-apt-lit x=550 y=29 width=5 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:3.2s;animation-delay:-1.6s" x=530 y=35 width=6 height=4></rect><rect class=cf-apt-win x=541 y=35 width=6 height=4></rect><rect class=cf-apt-win x=550 y=35 width=5 height=4></rect><rect class="cf-apt-lit cf-apt-tw" style="animation-duration:2.7s;animation-delay:-.9s" x=572 y=30 width=5 height=4></rect><rect class=cf-apt-win x=584 y=30 width=5 height=4></rect><rect class=cf-apt-lit x=579 y=35 width=4 height=4></rect></svg>~;
  } elsif ($cf_anim eq 'pulse') {
    $cf_mid = q~<svg class=cf-pulse-svg viewBox="0 0 600 26" preserveAspectRatio="xMidYMid meet"><circle cx=300 cy=13 r=3 fill="#ffcc80"><animate attributeName="r" values="2;3.2;2" dur="2s" repeatCount="indefinite"></animate></circle><circle cx=300 cy=13 r=4 fill=none stroke="#ff9f2e" stroke-width="1.6"><animate attributeName="r" values="3;11" dur="2s" repeatCount="indefinite"></animate><animate attributeName="stroke-opacity" values=".9;0" dur="2s" repeatCount="indefinite"></animate></circle><circle cx=300 cy=13 r=4 fill=none stroke="#ffcc80" stroke-width="1.6"><animate attributeName="r" values="3;11" dur="2s" begin="-1s" repeatCount="indefinite"></animate><animate attributeName="stroke-opacity" values=".9;0" dur="2s" begin="-1s" repeatCount="indefinite"></animate></circle></svg>~;
  } elsif ($cf_anim eq 'orbit') {
    $cf_mid = q~<svg class=cf-orbit-svg viewBox="0 0 600 26" preserveAspectRatio="xMidYMid meet"><defs><path id=cf_orbit_path d="M254 13 a46 9 0 1 0 92 0 a46 9 0 1 0 -92 0" fill=none></path></defs><circle cx=300 cy=13 r=3 fill="#ff9f2e"></circle><circle r=3 fill="#ffcc80"><animateMotion dur="6s" repeatCount="indefinite"><mpath href="#cf_orbit_path"></mpath></animateMotion></circle></svg>~;
  } elsif ($cf_anim eq 'bars') {
    my $eqbars = '';
    for my $i (0 .. 11) {
      my $f = $i / 11;
      $eqbars .= sprintf('<span class=cf-eq style="background:#%02x%02x%02x; animation-delay:%.3fs"></span>',
        255, int(204 + (143 - 204) * $f), int(128 + (31 - 128) * $f), $i * 0.13);
    }
    $cf_mid = '<div class=cf-mid-eq>' . $eqbars . '</div>';
  } elsif ($cf_anim eq 'ring') {
    $cf_mid = q~<div class=cf-mid-ring><svg class=cf-ring-svg viewBox="0 0 36 36"><circle class=cf-ring-bg cx=18 cy=18 r=15></circle><circle id=cf_ring class=cf-ring-fg cx=18 cy=18 r=15 stroke-dasharray=94.25 stroke-dashoffset=~ . $cf_ring_off_init . q~></circle></svg><span id=cf_ring_sec class=cf-ring-sec>~ . $cf_clock_ss_init . q~</span></div>~;
  } elsif ($cf_anim eq 'salju') {
    my $snow = '';
    for my $i (0 .. 11) {
      my $left  = sprintf('%.1f', ($i * 83) % 100);
      my $size  = 2 + ($i % 3);
      my $dur   = 3.0 + ($i % 5) * 0.8;
      my $delay = sprintf('-%.1f', $i * 1.37);
      my $col   = ($i % 3 == 0) ? '#ffffff' : (($i % 3 == 1) ? '#ffcc80' : '#ffd9a0');
      $snow .= sprintf('<span class=cf-snowflake style="left:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
        $left, $size, $size, $col, $dur, $delay);
    }
    $cf_mid = '<div class=cf-mid-snow>' . $snow . '</div>';
  } elsif ($cf_anim eq 'hujan') {
    my $rain = '';
    for my $i (0 .. 13) {
      my $left  = sprintf('%.1f', ($i * 71) % 100);
      my $h     = 7 + ($i % 4);
      my $dur   = 0.9 + ($i % 4) * 0.22;
      my $delay = sprintf('-%.2f', $i * 0.31);
      $rain .= sprintf('<span class=cf-raindrop style="left:%s%%; height:%dpx; animation-duration:%.2fs; animation-delay:%ss"></span>',
        $left, $h, $dur, $delay);
    }
    $cf_mid = '<div class=cf-mid-rain>' . $rain . '</div>';
  } elsif ($cf_anim eq 'bintang') {
    my $stars = '';
    for my $i (0 .. 9) {
      my $left  = sprintf('%.1f', ($i * 89 + 7) % 100);
      my $top   = sprintf('%.1f', ($i * 53) % 70);
      my $size  = 5 + ($i % 3) * 3;
      my $dur   = 1.8 + ($i % 4) * 0.5;
      my $delay = sprintf('-%.1f', $i * 0.61);
      my $col   = ($i % 2 == 0) ? '#ffcc80' : '#ff9f2e';
      $stars .= sprintf('<span class=cf-star style="left:%s%%; top:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
        $left, $top, $size, $size, $col, $dur, $delay);
    }
    $cf_mid = '<div class=cf-mid-stars>' . $stars . '</div>';
  } elsif ($cf_anim eq 'firefly') {
    my $flys = '';
    for my $i (0 .. 13) {
      my $left  = sprintf('%.1f', ($i * 67 + 11) % 100);
      my $top   = sprintf('%.1f', ($i * 37 + 13) % 76);
      my $size  = 3 + ($i % 3);
      my $dur   = 4.5 + ($i % 5) * 0.9;
      my $delay = sprintf('-%.2f', $i * 1.13);
      my $col   = ($i % 2 == 0) ? '#ffd34d' : '#ffcc80';
      $flys .= sprintf('<span class=cf-fly style="left:%s%%; top:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
        $left, $top, $size, $size, $col, $dur, $delay);
    }
    $cf_mid = '<div class=cf-mid-fly>' . $flys . '</div>';
  } elsif ($cf_anim eq 'comet') {
    $cf_mid = '<div class=cf-mid-comet><span class=cf-comet></span></div>';
  } elsif ($cf_anim eq 'gauge') {
    $cf_mid = q~<div class=cf-mid-gauge><svg class=cf-gauge-svg viewBox="0 0 60 34"><path class=cf-gauge-bg fill=none d="M6 30 A24 24 0 0 1 54 30"></path><path id=cf_gauge_arc class=cf-gauge-fg fill=none d="M6 30 A24 24 0 0 1 54 30" stroke-dasharray=75.4 stroke-dashoffset=~ . $cf_gauge_off_init . q~></path><line id=cf_gauge_needle class=cf-gauge-needle x1=30 y1=30 x2=30 y2=9 transform="rotate(~ . $cf_gauge_needle_init . q~ 30 30)"></line><circle class=cf-gauge-hub cx=30 cy=30 r=2.4></circle></svg></div>~;
  }
  my $cf_clock = q~<style>
@keyframes cfBlinkSoft { 0%,100% {opacity:1; transform:scale(1)} 50% {opacity:.3; transform:scale(.8)} }
@keyframes cfDotWave { 0%,100% {opacity:.25; transform:scale(.75)} 35% {opacity:1; transform:scale(1.3)} 60% {opacity:.45; transform:scale(.9)} }
@keyframes cfShuttle { from {transform:translateX(0)} to {transform:translateX(355%)} }
@keyframes cfAptTwinkle { 0%,100% {opacity:1} 50% {opacity:.45} }
@keyframes cfEq { 0%,100% {transform:scaleY(.35)} 50% {transform:scaleY(1)} }
@keyframes cfSnowFall { 0% {transform:translate(0,-24px); opacity:0} 10% {opacity:.95} 85% {opacity:.8} 100% {transform:translate(7px,26px); opacity:0} }
@keyframes cfRainFall { 0% {transform:translate(0,-28px) rotate(13deg); opacity:0} 12% {opacity:.9} 100% {transform:translate(-16px,32px) rotate(13deg); opacity:0} }
@keyframes cfStarTwinkle { 0%,100% {opacity:.2; transform:scale(.55)} 50% {opacity:1; transform:scale(1.1)} }
@keyframes cfFly { 0%,100% {transform:translate(0,0); opacity:.15} 25% {opacity:.95} 50% {transform:translate(9px,-7px); opacity:.5} 75% {opacity:1} }
@keyframes cfCometMove { from {left:-12%} to {left:104%} }
.cf-clock-bar {position:relative; overflow:hidden; display:flex; align-items:center; flex-wrap:wrap; background:radial-gradient(ellipse 75% 170% at center, rgba(255,255,255,.96) 0%, rgba(255,255,255,.85) 30%, rgba(251,255,231,.97) 68%, rgba(251,255,231,1) 100%); border:1px solid #d9ceb2; border-radius:8px; padding:6px 12px; color:#222}
.cf-clock-left {display:flex; align-items:center; min-width:0}
.cf-live-dot {flex:none; width:8px; height:8px; margin-right:8px; border-radius:50%; background:#ff9f2e; animation:cfBlinkSoft 1.5s ease-in-out infinite}
.cf-clock-label {font-size:9px; font-weight:bold; letter-spacing:1.5px; text-transform:uppercase; color:#5a4a2f; white-space:nowrap}
.cf-clock-date {margin-left:12px; font-size:12px; color:#7a6a4a; white-space:nowrap}
.cf-clock-mid {flex:1 1 auto; min-width:48px; margin:0 22px; display:flex; align-items:center}
.cf-wave {display:block; width:100%; height:22px}
.cf-mid-dots {position:relative; display:flex; justify-content:space-between; align-items:center; width:100%}
.cf-mid-dots:before {content:""; position:absolute; left:2px; right:2px; top:50%; height:2px; margin-top:-1px; border-radius:999px; background:#ffcc80}
.cf-mdot {position:relative; flex:none; width:7px; height:7px; border-radius:50%; background:#ffa63d; opacity:.35; animation:cfDotWave 2.4s ease-in-out infinite; animation-fill-mode:both}
.cf-mid-track {position:relative; width:100%; height:4px; border-radius:999px; background:rgba(255,204,128,.38); overflow:hidden}
.cf-mid-shuttle {position:absolute; left:0; top:0; width:22%; height:100%; border-radius:999px; background:linear-gradient(90deg,transparent 0%,#ffcc80 15%,#ffcc80 85%,transparent 100%); animation:cfShuttle 2.4s ease-in-out infinite alternate; filter:drop-shadow(0 0 3px rgba(255,170,60,.8))}
.cf-mid-fill {height:100%; border-radius:999px; background:#ff9f2e}
.cf-mid-ring {position:relative; width:32px; height:32px; margin:0 auto}
.cf-ring-svg {display:block; width:32px; height:32px; transform:rotate(-90deg)}
.cf-ring-bg {fill:none; stroke:#eed27a; stroke-width:3}
.cf-ring-fg {fill:none; stroke:#ff9f2e; stroke-width:3; stroke-linecap:round}
.cf-ring-sec {position:absolute; left:0; top:0; width:100%; height:100%; display:flex; align-items:center; justify-content:center; font-size:11px; font-weight:600; color:#5a4a2f; font-variant-numeric:tabular-nums}
.cf-mid-apt {display:block; width:100%; height:34px}
.cf-apt-nsvg {display:block; width:100%; height:34px}
.cf-apt-sil {fill:#1d1a13}
.cf-apt-wire {fill:none; stroke:#1d1a13; stroke-width:1.2; opacity:.75}
.cf-apt-win {fill:#6e5f3d}
.cf-apt-lit {fill:#ffd34d; filter:drop-shadow(0 0 3px rgba(255,200,70,.85))}
.cf-apt-tw {animation:cfAptTwinkle 2.8s ease-in-out infinite}
.cf-pulse-svg {display:block; width:100%; height:22px}
.cf-orbit-svg {display:block; width:100%; height:22px}
.cf-mid-eq {display:flex; justify-content:space-between; align-items:flex-end; width:100%; height:22px}
.cf-eq {flex:none; width:7px; height:22px; border-radius:3px; transform-origin:bottom; animation:cfEq 1.6s ease-in-out infinite}
.cf-mid-snow {position:relative; width:100%; height:24px; overflow:hidden}
.cf-snowflake {position:absolute; top:0; border-radius:50%; box-shadow:0 0 4px rgba(255,255,255,.75); animation:cfSnowFall 4s linear infinite}
.cf-mid-rain {position:relative; width:100%; height:24px; overflow:hidden}
.cf-raindrop {position:absolute; top:0; width:1.5px; border-radius:2px; background:linear-gradient(180deg, rgba(255,159,46,.05), #ffcc80); animation:cfRainFall 1.1s linear infinite}
.cf-mid-stars {position:relative; width:100%; height:24px}
.cf-star {position:absolute; clip-path:polygon(50% 0%, 61% 39%, 100% 50%, 61% 61%, 50% 100%, 39% 61%, 0% 50%, 39% 39%); animation:cfStarTwinkle 2.6s ease-in-out infinite}
.cf-mid-fly {position:relative; width:100%; height:24px}
.cf-fly {position:absolute; border-radius:50%; box-shadow:0 0 5px rgba(255,211,77,.85); animation:cfFly 5s ease-in-out infinite}
.cf-mid-comet {position:relative; width:100%; height:24px; overflow:hidden}
.cf-comet {position:absolute; left:40%; top:50%; width:56px; height:3px; margin-top:-1.5px; border-radius:3px; background:linear-gradient(90deg, rgba(255,159,46,0) 0%, #ffcc80 70%, #fff3c4 100%); animation:cfCometMove 7s linear infinite}
.cf-comet:after {content:""; position:absolute; right:-2px; top:50%; width:7px; height:7px; margin-top:-3.5px; border-radius:50%; background:#fff3c4; box-shadow:0 0 6px 2px rgba(255,204,128,.9)}
.cf-mid-gauge {width:60px; margin:0 auto}
.cf-gauge-svg {display:block; width:60px; height:34px}
.cf-gauge-bg {fill:none; stroke:#eed27a; stroke-width:3; stroke-linecap:round}
.cf-gauge-fg {fill:none; stroke:#ff9f2e; stroke-width:3; stroke-linecap:round}
.cf-gauge-needle {stroke:#5a4a2f; stroke-width:2; stroke-linecap:round}
.cf-gauge-hub {fill:#5a4a2f}
.cf-clock-time {margin-left:auto; font-size:18px; font-weight:700; letter-spacing:.5px; line-height:1.1; color:#5a4a2f; font-variant-numeric:tabular-nums; white-space:nowrap}
.cf-clock-sec {font-size:12px; font-weight:600; color:rgba(90,74,47,.72)}
@media (max-width:640px) { .cf-clock-date {margin-left:8px; font-size:11px} .cf-clock-mid {margin:0 12px} .cf-mdot:nth-child(n+13) {display:none} }
@media (prefers-reduced-motion: reduce) { .cf-live-dot, .cf-mdot, .cf-mid-shuttle, .cf-apt-tw, .cf-eq, .cf-snowflake, .cf-raindrop, .cf-star, .cf-fly, .cf-comet {animation:none} }
</style>
<table width=100% border=0 cellpadding=0 cellspacing=0 style="margin-bottom:8px">
  <tr><td style="padding:0 8px">
    <div class=cf-clock-bar>
      <div class=cf-clock-left><span class=cf-live-dot></span><span class=cf-clock-label>Waktu Saat ini</span><span class=cf-clock-date id=cf_clock_date>~ . $cf_clock_date_init . q~</span></div>
      <div class=cf-clock-mid aria-hidden=true>~ . $cf_mid . q~</div>
      <div class=cf-clock-time><span id=cf_clock_hh>~ . $cf_clock_hh_init . q~</span>:<span id=cf_clock_mm>~ . $cf_clock_mm_init . q~</span><span class=cf-clock-sec>:<span id=cf_clock_ss>~ . $cf_clock_ss_init . q~</span></span></div>
    </div>
  </td></tr>
</table>
<script>
function cfSetProgress(d) {
  var pct = (d.getSeconds() * 1000 + d.getMilliseconds()) / 60000;
  var bar = document.getElementById('cf_bar');
  if (bar) { bar.style.width = (pct * 100).toFixed(2) + '%'; }
  var ring = document.getElementById('cf_ring');
  if (ring) { ring.setAttribute('stroke-dashoffset', (94.25 * (1 - pct)).toFixed(2)); }
  var gaugeArc = document.getElementById('cf_gauge_arc');
  if (gaugeArc) { gaugeArc.setAttribute('stroke-dashoffset', (75.4 * (1 - pct)).toFixed(2)); }
  var gaugeNeedle = document.getElementById('cf_gauge_needle');
  if (gaugeNeedle) { gaugeNeedle.setAttribute('transform', 'rotate(' + (pct * 180 - 90).toFixed(2) + ' 30 30)'); }
}
function cfClockUpdate() {
  var hari = ['Minggu','Senin','Selasa','Rabu','Kamis','Jumat','Sabtu'];
  var bulan = ['Januari','Februari','Maret','April','Mei','Juni','Juli','Agustus','September','Oktober','November','Desember'];
  var d = new Date();
  function p2(n) { return (n < 10 ? '0' : '') + n; }
  function set(id, v) { var el = document.getElementById(id); if (el) { el.textContent = v; } }
  set('cf_clock_date', hari[d.getDay()] + ', ' + p2(d.getDate()) + ' ' + bulan[d.getMonth()] + ' ' + d.getFullYear());
  set('cf_clock_hh', p2(d.getHours()));
  set('cf_clock_mm', p2(d.getMinutes()));
  set('cf_clock_ss', p2(d.getSeconds()));
  set('cf_ring_sec', p2(d.getSeconds()));
  cfSetProgress(d);
}
cfClockUpdate();
if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
  var cfWave = document.getElementById('cf_wave');
  if (cfWave && cfWave.pauseAnimations) { cfWave.pauseAnimations(); }
  setInterval(cfClockUpdate, 1000);
} else if (window.requestAnimationFrame) {
  var cfLastSS = -1;
  (function cfLoop() {
    var d = new Date();
    if (d.getSeconds() !== cfLastSS) { cfLastSS = d.getSeconds(); cfClockUpdate(); }
    else { cfSetProgress(d); }
    window.requestAnimationFrame(cfLoop);
  })();
} else {
  setInterval(cfClockUpdate, 250);
}
</script>
~;

  my $cf_clock_html = $cf_show ? $cf_clock : '';

  $form->{title} = 'CashFlow';
  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>CashFlow - Detail - |.htmlescape($header_subject).qq| - |.cf_date($r->{rdnum}).qq|</th></tr>
  <tr height="5"></tr>
</table>

<p style="margin:2pt 0; padding-left:2px"><b>$cs_total Customers, <span style="color:#0a7d12">$cs_active aktif</span>, <span style="color:#c00">$cs_susp suspend</span></b></p>

<table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse">
  <colgroup><col><col style="width:18%"><col style="width:13%"></colgroup>
  <tr><th colspan=3 align=left style="padding:4px 2px;border-bottom:1px solid #999"><span style="float:right; font-weight:normal; font-size:11px">|.htmlescape($proj_period_text).qq|</span></th></tr>
  <tr><td align=left>&nbsp;</td><td align=right colspan=2>|.$proj_cust_label.qq|</td></tr>
  <tr><th align=left>Proyeksi BHP/USO+PPN</th><th align=right>Accrual</th><th align=right>Cash</th></tr>
  <tr><td style="border-top:1px solid #999"></td><td align=right style="border-top:1px solid #999"><b>|.$fmt->($proj_total_acc).qq|</b></td><td align=right style="border-top:1px solid #999"><b>|.$fmt->($proj_total_1010).qq|</b></td></tr>
</table>

<table width=100% border=0 cellpadding=6 cellspacing=8 style="table-layout:fixed; margin-bottom:0">
  <tr>
    <td style="border:1px solid #ddd; background:#f8f9fa; padding:10px; border-radius:8px">
      <div style="font-size:11px; color:#666; font-weight:bold">Revenue</div>
      <div style="font-size:18px; font-weight:bold; color:#0000cc; margin-top:4px">|.$fmt->($ar_omset).qq|</div>
    </td>
    <td style="border:1px solid #ddd; background:#f8f9fa; padding:10px; border-radius:8px">
      <div style="font-size:11px; color:#666; font-weight:bold">Paid</div>
      <div style="font-size:18px; font-weight:bold; color:#0a7d12; margin-top:4px">|.$fmt->($ar_paid).qq|</div>
    </td>
    <td style="border:1px solid #ddd; background:#f8f9fa; padding:10px; border-radius:8px">
      <div style="font-size:11px; color:#666; font-weight:bold">Progress</div>
      <div style="font-size:18px; font-weight:bold; color:#800080; margin-top:4px">$ar_progress</div>
    </td>
    <td title="|.htmlescape($outstanding_ap_tip).qq|" style="border:1px solid #ddd; background:#f8f9fa; padding:10px; border-radius:8px; cursor:help">
      <div style="font-size:11px; color:#666; font-weight:bold">Outstanding AP <span style="color:#999; font-weight:normal">&#9432;</span></div>
      <div style="font-size:18px; font-weight:bold; color:#c00; margin-top:4px">|.$fmt->($outstanding_ap_acc).qq|</div>
    </td>
    <td style="border:1px solid #ddd; background:#f8f9fa; padding:10px; border-radius:8px">
      <div style="font-size:11px; color:#666; font-weight:bold">Balancing</div>
      <div style="font-size:18px; font-weight:bold; color:#c00; margin-top:4px">|.$fmt->($balancing).qq|</div>
    </td>
  </tr>
</table>

$cf_clock_html

<form method=post name=main action=$form->{script} autocomplete="off">
<input type=hidden name=action value=save>
<input type=hidden name=path value="|.htmlescape($form->{path}).qq|">
<input type=hidden name=login value="|.htmlescape($form->{login}).qq|">
<input type=hidden name=accno value="$FISIK_ACCNO">
<input type=hidden name=id value="$id">
<input type=hidden name=book_balance value="$book_live">
<input type=hidden name=editmode id=editmode value="0">
<input type=hidden name=changed id=changed value="0">
$base_hidden

<table width=100% border=0 cellpadding=4>
<tr valign=top>
  <td width=60% style="padding-right:0">
    <table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse">
      <colgroup><col><col style="width:33%"></colgroup>
      <tr><th colspan=2 align=left style="padding:4px 2px;border-bottom:1px solid #999">Komisi Marketing</th></tr>
      <tr><td align=left></td><td align=right><b>|.$fmt->($commission_outstanding).qq|</b></td></tr>
    </table>
    <table width=100% border=0 cellspacing=0 cellpadding=0 style="table-layout:fixed; margin-bottom:6px; border:1px solid #d9ceb2; border-radius:8px; border-collapse:separate; overflow:hidden">
      <tr><th colspan=5 align=left style="padding:8px 8px; border-bottom:1px solid #d9ceb2; font-size:12px; color:#5a4a2f; font-weight:600; background:#FBFFE7">Saldo GL &mdash; |.htmlescape($period_text).qq|</th></tr>
      <tr style="background:#f7f3e3; color:#6b5c3e; font-size:11px"><th align=left style="padding:6px 8px; border-bottom:1px solid #d9ceb2">Account</th><th align=right style="padding:6px 8px; border-bottom:1px solid #d9ceb2">Opening</th><th align=right style="padding:6px 8px; border-bottom:1px solid #d9ceb2">Income</th><th align=right style="padding:6px 8px; border-bottom:1px solid #d9ceb2">Expense</th><th align=right style="padding:6px 8px; border-bottom:1px solid #d9ceb2">Ending</th></tr>
      $balance_rows_html
      <tr style="background:#FBFFE7"><th align=left style="padding:7px 8px; border-top:1px solid #d9ceb2; color:#5a4a2f">TOTAL</th><td align=right style="padding:7px 8px; border-top:1px solid #d9ceb2"><b>|.$fmt->($tot_awal).qq|</b></td><td align=right style="padding:7px 8px; border-top:1px solid #d9ceb2"><b>|.$fmt->($tot_masuk).qq|</b></td><td align=right style="padding:7px 8px; border-top:1px solid #d9ceb2"><b>|.$fmt->($tot_keluar).qq|</b></td><td align=right style="padding:7px 8px; border-top:1px solid #d9ceb2"><b>|.$fmt->($tot_akhir).qq|</b></td></tr>
    </table>
    <table width=100% border=0 cellpadding=2 style="table-layout:auto">
      <tr><th colspan=2 align=left style="padding:4px 2px;border-bottom:1px solid #999">Transaksi Terakhir</th></tr>
      <tr><th></th><th align=left>Keterangan</th></tr>
      $mutasi_rows
    </table>
  </td>
  <td width=40% style="padding-left:16px">
    $hr_deposit_table_html
    <table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse; table-layout:fixed">
      <colgroup><col style="width:55%"><col style="width:10%"><col style="width:17%"><col style="width:18%"></colgroup>
      <tr><th colspan=4 align=left style="padding:4px 2px;border-bottom:1px solid #999">Deposit Customer</th></tr>
      $deposit_rows_html
      <tr><td align=left colspan=3 style="border-top:1px solid #999"></td><td align=right style="border-top:1px solid #999"><b>|.$fmt->($dep_total).qq|</b></td></tr>
    </table>
    <table width=100% border=0 cellpadding=4>
      <tr><th colspan=2 align=left style="padding:4px 2px;border-bottom:1px solid #999">Hitungan Terhadap Saldo 1010 Kas rupiah</th></tr>
      <tr><td colspan=2><b>Status :</b> <b><span id=status_view style="color:$status_color">|.htmlescape($status_live).qq|</span></b> &nbsp;(<b><span id=selisih_view style="color:#c00">$init_diff</span></b>)</td></tr>
      <tr><td colspan=2><b>Audit  :</b> $input_by</td></tr>
      <tr><td colspan=2><b>Catatan:</b></td></tr>
      <tr><td colspan=2><input name=note size=32 autocomplete="off" value="" style="width:100%;box-sizing:border-box"></td></tr>
    </table>
    <p>
    <table width=100% border=0 cellspacing=0 cellpadding=2 style="table-layout:fixed; border-collapse:collapse">
      <colgroup><col style="width:40%"><col style="width:8%"><col style="width:19%"><col style="width:33%"></colgroup>
      <tr><th colspan=4 align=left style="padding:4px 2px;border-bottom:1px solid #999">Hitungan Fisik</th></tr>
      <tr><th align=right>Pecahan</th><th align=right>Jumlah</th><th align=right>Hasil</th><th align=right>Subtotal</th></tr>
      $qty_rows
      <tr><td colspan=3 align=right style="border-top:1px solid #999"><b>Subtotal Koin</b></td><td align=right style="border-top:1px solid #999"><b><span id=sub_koin_view>$init_koin_s</span></b></td></tr>
      <tr><td colspan=3 align=right><b>Subtotal Kertas</b></td><td align=right><b><span id=sub_kertas_view>$init_kertas_s</span></b></td></tr>
      <tr><td colspan=3 align=right><b>Total Kas Fisik</b></td><td align=right><b><span id=total_view>$init_total</span></b></td></tr>
    </table>
  </td>
</tr>
</table>
<table width=100%><tr>
  <td align=left nowrap>$btn_laporan $btn_receive $btn_pay</td>
  <td align=right nowrap>$btn_prevmonth $btn_nextmonth $btn_print <input id=editBtn class=submit type=button value="Edit" onClick="bukaEdit()"><input id=saveBtn class=submit type=submit value="Simpan" style="display:none"></td>
</tr></table>
</form>

<script language="JavaScript">
var denoms = [$denoms_js];
function fmt2(n) { return n.toLocaleString('en-US', {minimumFractionDigits:2, maximumFractionDigits:2}); }
function bukaEdit() {
  document.getElementById('editmode').value = '1';
  document.getElementById('changed').value = '0';
  var e = document.getElementById('editBtn'); if (e) { e.style.display = 'none'; }
  var s = document.getElementById('saveBtn'); if (s) { s.style.display = 'inline'; }
  for (var i = 0; i < denoms.length; i++) {
    var q = document.main['qty_' + i];
    var b = document.main['base_qty_' + i];
    if (q) {
      // Isi ulang jumlah lama supaya total tidak hanya menghitung satu baris.
      q.value = b ? b.value : '0';
      q.disabled = false;
      q.style.background = '';
      q.style.pointerEvents = '';
    }
  }
  hitung(-1);
  document.main.qty_0.focus();
}
function hitung(idx) {
  var total = 0, koin = 0, kertas = 0;
  var semua = (typeof idx === 'undefined' \|\| idx < 0);
  if (!semua) {
    document.getElementById('changed').value = '1';
    var c = document.getElementById('chg_' + idx);
    if (c) { c.value = '1'; }
  }
  for (var i = 0; i < denoms.length; i++) {
    var raw = (document.main['qty_' + i].value + '').replace(/[^0-9.-]/g, '');
    var q = (raw === '') ? 0 : parseFloat(raw);
    if (isNaN(q)) { q = 0; }
    var sub = q * denoms[i];
    total += sub;
    if (i < 2) { koin += sub; } else { kertas += sub; }
    // Saat Edit dibuka, semua baris disegarkan. Saat user mengetik, hanya
    // baris yang disentuh yang diubah agar baris lain tidak tertimpa 0.
    if (semua \|\| idx === i) {
      var e = document.getElementById('qty_echo_' + i);
      var a = document.getElementById('amount_' + i);
      if (e) { e.textContent = String(q); }
      if (a) { a.textContent = fmt2(sub); }
    }
  }
  var book = parseFloat((document.main.book_balance.value + '').replace(/[^0-9.-]/g, '') \|\| 0);
  var diff = total - book;
  function set(id, val, color) {
    var el = document.getElementById(id);
    if (el) { el.textContent = val; if (color) { el.style.color = color; } }
  }
  set('selisih_view', fmt2(diff), '#c00');
  set('sub_koin_view', fmt2(koin));
  set('sub_kertas_view', fmt2(kertas));
  set('total_view', fmt2(total));
  var statusText = ($is_new && total === 0) ? 'BELUM DIHITUNG'
    : (Math.abs(diff) < 0.005 ? 'OK' : 'SELISIH');
  var statusColor = ($is_new && total === 0) ? '#ff8c00'
    : (diff > 0.005 ? '#ff8c00' : (diff < -0.005 ? '#c00' : '#0a7d12'));
  set('status_view', statusText, statusColor);
}
</script>
</body>
</html>
|;
}


sub laporan_bulanan_cols {
  return (
    [ periode   => 'Periode' ],
    [ revenue   => 'Revenue' ],
    [ paid      => 'Paid' ],
    [ progress  => 'Progress' ],
    [ newcust   => 'Pelanggan Baru' ],
    [ suspend   => 'Suspend' ],
    [ resume    => 'Aktif Kembali' ],
    [ ap        => 'Outst. AP' ],
    [ deposit   => 'Deposit' ],
    [ acc       => 'Accrual' ],
    [ cash      => 'Cash' ],
    [ gl        => 'GL Total' ],
    [ balancing => 'Balancing' ],
    [ oleh      => 'Oleh' ],
    [ saved     => 'Disimpan' ],
  );
}

sub laporan_bulanan_init_cols {
  my @COLS = &laporan_bulanan_cols();
  if ($form->{cols_submitted}) {
    for my $c (@COLS) { $form->{"l_$c->[0]"} = $form->{"l_$c->[0]"} ? 1 : 0 }
  } else {
    for my $c (@COLS) { $form->{"l_$c->[0]"} = 1 }
  }
  return @COLS;
}

# Jumlah pelanggan baru (tanggal registrasi) dan pelanggan yang
# di-suspend dalam periode laporan.
sub period_customer_counts {
  my ($dbh, $row) = @_;
  my $sd = sql_date($row->{sd});
  my $ed = sql_date($row->{ed});
  $row->{newcust} = $dbh->selectrow_array(qq|
    SELECT COUNT(*) FROM customer
     WHERE registrationdate >= date '$sd'
       AND registrationdate <= date '$ed'|) || 0;
  # Suspend = statusnya masih Suspend di akhir periode, walaupun pernah
  # di-suspend pada periode ini (yang sudah aktif kembali tidak dihitung).
  $row->{suspend} = $dbh->selectrow_array(qq|
    SELECT COUNT(*) FROM (
      SELECT DISTINCT ON (h.customer_id) h.customer_id, h.status
        FROM customer_isp_status_history h
       WHERE h.changed_at::date <= date '$ed'
       ORDER BY h.customer_id, h.changed_at DESC, h.id DESC
    ) l
     WHERE l.status = 'Suspend'
       AND EXISTS (SELECT 1 FROM customer_isp_status_history h2
                    WHERE h2.customer_id = l.customer_id
                      AND h2.status = 'Suspend'
                      AND h2.changed_at::date >= date '$sd'
                      AND h2.changed_at::date <= date '$ed')|) || 0;
  # Aktif kembali = event Aktif yang sebelumnya berstatus Suspend SEBELUM
  # periode ini (masuk periode dalam keadaan suspend) dan statusnya masih
  # Aktif di akhir periode. Suspend lalu aktif lagi di periode yang sama
  # tidak dihitung: status awal dan akhir sama, tidak mengubah omset bersih.
  $row->{resume} = $dbh->selectrow_array(qq|
    WITH ev AS (
      SELECT customer_id, status, changed_at,
             lag(status) OVER (PARTITION BY customer_id ORDER BY changed_at, id) AS prev_status,
             lag(changed_at) OVER (PARTITION BY customer_id ORDER BY changed_at, id) AS prev_changed_at
        FROM customer_isp_status_history
    ), last AS (
      SELECT DISTINCT ON (customer_id) customer_id, status
        FROM customer_isp_status_history
       WHERE changed_at::date <= date '$ed'
       ORDER BY customer_id, changed_at DESC, id DESC
    )
    SELECT COUNT(DISTINCT ev.customer_id) FROM ev
      JOIN last l ON (l.customer_id = ev.customer_id)
     WHERE ev.status = 'Aktif' AND ev.prev_status = 'Suspend'
       AND ev.prev_changed_at::date < date '$sd'
       AND ev.changed_at::date >= date '$sd'
       AND ev.changed_at::date <= date '$ed'
       AND l.status = 'Aktif'|) || 0;
  return $row;
}

# Ambil data periode dan bentuk baris tabel sesuai kolom terpilih.
# Ambil data periode dan bentuk baris tabel sesuai kolom terpilih.
sub laporan_bulanan_data {
  my ($plain, $ids) = @_;
  my @COLS = &laporan_bulanan_cols();

  my $id_where = '';
  if ($ids) {
    my @list = grep { /^\d+$/ } split / /, $ids;
    $id_where = 'WHERE id IN ('.join(',', @list).')' if @list;
  }

  my $dbh = $form->dbconnect(\%myconfig);
  my $sth = $dbh->prepare(qq|SELECT id, to_char(period_start,'YYYYMMDD') AS sd,
                                   to_char(period_end,'YYYYMMDD') AS ed,
                                   to_char(saved_at,'YYYY-MM-DD HH24:MI') AS saved,
                                   saved_by, auto, revenue, paid, progress,
                                   out_ar, out_ap, deposit_total, proj_acc, proj_cash,
                                   balancing, gl_total
                              FROM cashflow_period
                              $id_where
                              ORDER BY period_start DESC, id DESC
                              LIMIT 60|);
  $sth->execute || $form->dberror('SELECT cashflow_period');

  my $pfmt = sub { $form->format_amount(\%myconfig, $_[0] || 0, 2, "0") };
  my %cell = (
    periode   => sub { htmlescape(cf_date($_[0]->{sd}).' - '.cf_date($_[0]->{ed})) },
    revenue   => sub { $pfmt->($_[0]->{revenue}) },
    paid      => sub { $pfmt->($_[0]->{paid}) },
    progress  => sub { sprintf('%.2f%%', $_[0]->{progress} || 0) },
    newcust   => sub { $_[0]->{newcust} },
    suspend   => sub { $_[0]->{suspend} },
    resume    => sub { $_[0]->{resume} },
    ap        => sub { $pfmt->($_[0]->{out_ap}) },
    deposit   => sub { $pfmt->($_[0]->{deposit_total}) },
    acc       => sub { $pfmt->($_[0]->{proj_acc}) },
    cash      => sub { $pfmt->($_[0]->{proj_cash}) },
    balancing => sub { $pfmt->($_[0]->{balancing}) },
    gl        => sub { $pfmt->($_[0]->{gl_total}) },
    oleh      => sub { htmlescape($_[0]->{saved_by}).' <span style="color:#777">('.($_[0]->{auto} ? 'otomatis' : 'manual').')</span>' },
    saved     => sub { htmlescape($_[0]->{saved}) },
  );
  my %numalign = map { $_ => 1 } qw(revenue paid progress newcust suspend resume ap deposit acc cash balancing gl);

  my $prows = '';
  my $k = 0;
  while (my $r = $sth->fetchrow_hashref) {
    period_customer_counts($dbh, $r);
    $k++; $k %= 2;
    my @td;
    push @td, qq|<td align=center><input name="chk_$r->{id}" type=checkbox class=checkbox></td><td align=center><input name="sum_$r->{id}" type=checkbox class=checkbox></td>| unless $plain;
    for my $c (@COLS) {
      next unless $form->{"l_$c->[0]"};
      my $attr = $numalign{$c->[0]} ? 'align=right'
               : (($c->[0] eq 'periode' || $c->[0] eq 'saved') ? 'nowrap' : '');
      push @td, qq|<td $attr>|.$cell{$c->[0]}->($r).qq|</td>|;
    }
    my $tr_attr = $plain ? '' : qq| class=listrow$k|;
    $prows .= qq|      <tr$tr_attr>|.join('', @td).qq|</tr>\n|;
  }
  $sth->finish;
  $dbh->disconnect;

  my $ncols = scalar(grep { $form->{"l_$_->[0]"} } @COLS) + ($plain ? 0 : 2);
  $prows = $prows || qq|<tr><td colspan=$ncols>Belum ada laporan periode tersimpan.</td></tr>|;

  return ($prows, $ncols);
}

sub laporan_bulanan {

  $form->{title} = 'CashFlow - Laporan Bulanan';

  # Pastikan semua periode punya baris, termasuk periode yang terlewat.
  {
    my @now = localtime;
    my $today_num = sprintf('%04d%02d%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
    my $dbh = $form->dbconnect(\%myconfig);
    ensure_cashflow_periods($dbh, $today_num);
    $dbh->disconnect;
  }

  my @COLS = &laporan_bulanan_init_cols();
  my ($prows, $ncols) = &laporan_bulanan_data();

  my %numalign = map { $_ => 1 } qw(revenue paid progress ap deposit acc cash balancing gl);

  my $p_url  = $form->escape($form->{path}, 1);
  my $lg_url = $form->escape($form->{login}, 1);

  $form->header;
  print qq|
<body>
<script language="javascript" type="text/javascript">
function CheckAllPeriods(cb, prefix) {
  var frm = document.main;
  for (var i = 0; i < frm.elements.length; i++) {
    var e = frm.elements[i];
    if (e.type == 'checkbox' && e.name && e.name.indexOf(prefix) == 0) { e.checked = cb.checked; }
  }
}
function CollectPeriodIds() {
  var frm = document.main;
  var ids = [], sids = [];
  for (var i = 0; i < frm.elements.length; i++) {
    var e = frm.elements[i];
    if (e.type == 'checkbox' && e.name && e.name.match(/^chk_/) && e.checked) { ids.push(e.name.substring(4)); }
    if (e.type == 'checkbox' && e.name && e.name.match(/^sum_/) && e.checked) { sids.push(e.name.substring(4)); }
  }
  frm.print_ids.value = ids.join(' ');
  frm.summary_ids.value = sids.join(' ');
  return true;
}
</script>
<form method=post name="main" action="$form->{script}" onSubmit="return CollectPeriodIds()">
<input type=hidden name=action value="laporan_bulanan_print">
<input type=hidden name=path value="|.htmlescape($form->{path}).qq|">
<input type=hidden name=login value="|.htmlescape($form->{login}).qq|">
<input type=hidden name=print_ids value="">
<input type=hidden name=summary_ids value="">
<table width=100%>
  <tr><th class=listtop>CashFlow - Laporan Bulanan</th></tr>
  <tr height="5"></tr>
</table>
<table width=100% border=0 cellpadding=2 style="table-layout:auto">
  <tr class=listheading>
    <th class=listheading colspan=$ncols align=left>Laporan Periode (tutup buku otomatis)</th>
  </tr>
  <tr class=listheading>
    <th class=listheading title="Cetak detail"><input name=allbox type=checkbox onClick="CheckAllPeriods(this, 'chk_')"></th>
    <th class=listheading title="Masukkan ke tabel ringkasan"><input name=allbox2 type=checkbox onClick="CheckAllPeriods(this, 'sum_')"></th>
|;
  for my $c (@COLS) {
    next unless $form->{"l_$c->[0]"};
    my $attr = $numalign{$c->[0]} ? 'align=right' : 'align=left';
    print qq|<th class=listheading $attr>$c->[1]</th>\n|;
  }
  print qq|
  </tr>
  $prows
</table>
<hr size=3 noshade>
<p>
<select name=format><option value="html">HTML</option><option value="pdf">PDF</option></select>
<select name=media><option value="screen">Screen</option><option value="printer">Printer</option></select>
<input class=submit type=submit value="Print">
<a href="$form->{script}?action=view&path=$p_url&login=$lg_url"><input class=submit type=button value="Kembali"></a>
</form>
</body>
</html>
|;
}

# Kumpulkan data untuk cetak (mengikuti isi halaman CashFlow).
sub cashflow_print_data {
  my ($dbh, $rdnum, $r) = @_;
  my %d;
  my $fmt = sub { $form->format_amount(\%myconfig, $_[0] || 0, 2, "0") };
  $d{fmt} = $fmt;
  # Mode historis: nilai posisi (AR/AP/deposit/revenue) dihitung per akhir
  # periode, bukan posisi data sekarang.
  my $asof = $r->{asof} ? sql_date(period_end($rdnum)) : '';

  # Saldo GL per akun + total.
  my @VIEW_ACCOUNTS = (
    { accno => '1010', label => 'Bank BCA' },
    { accno => '1011', label => 'Bank Mandiri' },
    { accno => '1012', label => 'a/c DANA' },
    { accno => '1013', label => 'Kas Umar' },
    { accno => '1014', label => "Kas B'Opi" },
    { accno => '1015', label => 'Kas Rupiah' },
  );
  my @bal_rows;
  for my $a (sort { $a->{accno} <=> $b->{accno} } @VIEW_ACCOUNTS) {
    my $b = period_balance($dbh, $a->{accno}, $rdnum) || {};
    my $awal = $b->{saldo_awal} || 0;
    my $masuk = $b->{pemasukan} || 0;
    my $keluar = $b->{pengeluaran} || 0;
    push @bal_rows, { accno => $a->{accno}, label => $a->{label},
                      awal => $awal, masuk => $masuk, keluar => $keluar,
                      akhir => $awal + $masuk - $keluar };
  }
  $d{bal_rows} = \@bal_rows;
  my ($ta, $tm, $tk, $tx) = (0, 0, 0, 0);
  for my $br (@bal_rows) { $ta += $br->{awal}; $tm += $br->{masuk}; $tk += $br->{keluar}; $tx += $br->{akhir} }
  @d{qw(tot_awal tot_masuk tot_keluar tot_akhir)} = ($ta, $tm, $tk, $tx);

  my $period_start = cf_date(period_start($rdnum));
  my $period_end   = cf_date(period_end($rdnum));
  $d{period_text} = "Periode $period_start s/d $period_end";

  # Proyeksi BHP/USO+PPN (bulan kalender, default bulan sebelum recon).
  my $recon_ym = substr($rdnum, 0, 6);
  my $proj_ym;
  if (($form->{projmonth} || '') =~ /^(\d{6})$/) {
    $proj_ym = $1;
  } else {
    my $py = int(substr($recon_ym, 0, 4));
    my $pm = int(substr($recon_ym, 4, 2)) - 1;
    if ($pm == 0) { $pm = 12; $py--; }
    $proj_ym = sprintf('%04d%02d', $py, $pm);
  }
  my ($pjy, $pjm) = (int(substr($proj_ym, 0, 4)), int(substr($proj_ym, 4, 2)));
  my @pj_mdays = (31,28,31,30,31,30,31,31,30,31,30,31);
  my $pj_days = $pj_mdays[$pjm-1];
  $pj_days = 29 if ($pjm == 2 && (($pjy % 4 == 0 && $pjy % 100 != 0) || $pjy % 400 == 0));
  my $proj_period_start_sql = sprintf('%04d-%02d-01', $pjy, $pjm);
  my $proj_period_end_sql   = sprintf('%04d-%02d-%02d', $pjy, $pjm, $pj_days);
  my ($proj_base_1010, $proj_base_accrual) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(CASE WHEN a.amount = a.paid THEN a.amount ELSE 0 END), 0),
           COALESCE(SUM(a.amount), 0)
    FROM ar a
    JOIN customer c ON c.id = a.customer_id
    WHERE a.approved = '1'
      AND a.transdate >= date '$proj_period_start_sql'
      AND a.transdate <= date '$proj_period_end_sql'
      AND coalesce(c.isp_status,'Aktif') != 'Suspend'
      AND c.enddate IS NULL
      AND EXISTS (
        SELECT 1 FROM customertax ct
        JOIN chart ch ON ch.id = ct.chart_id
        WHERE ct.customer_id = c.id AND ch.accno = '2310'
      )|);
  my ($proj_cust_total, $proj_cust_aktif, $proj_cust_suspend) = $dbh->selectrow_array(qq|
    SELECT COUNT(DISTINCT c.id),
           COUNT(DISTINCT c.id) FILTER (WHERE coalesce(c.isp_status,'Aktif') != 'Suspend' AND c.enddate IS NULL),
           COUNT(DISTINCT c.id) FILTER (WHERE coalesce(c.isp_status,'Aktif') = 'Suspend' OR c.enddate IS NOT NULL)
    FROM customer c
    WHERE EXISTS (
      SELECT 1 FROM customertax ct
      JOIN chart ch ON ch.id = ct.chart_id
      WHERE ct.customer_id = c.id AND ch.accno = '2310'
    )|);
  $proj_base_1010 ||= 0;
  $proj_base_accrual ||= 0;
  $proj_cust_total ||= 0;
  $proj_cust_aktif ||= 0;
  $proj_cust_suspend ||= 0;
  $d{proj_cust_label} = $proj_cust_total . ' customers, ' . $proj_cust_aktif . ' aktif, ' . $proj_cust_suspend . ' suspend';
  my $proj_dpp_1010 = $proj_base_1010 / 1.11;
  my $proj_total_1010 = $proj_dpp_1010 * 0.11 + $proj_dpp_1010 * 0.0175;
  my $proj_dpp_acc = $proj_base_accrual / 1.11;
  my $proj_total_acc = $proj_dpp_acc * 0.11 + $proj_dpp_acc * 0.0175;
  my @proj_mnames = qw(January February March April May June July August September October November December);
  $d{proj_period_text} = 'Periode '.$proj_mnames[$pjm-1].', '.$pjy;
  $d{proj_total_1010} = $proj_total_1010;
  $d{proj_total_acc} = $proj_total_acc;

  # Outstanding AR/AP, komisi, deposit, revenue, paid.
  my $period_start_sql = sql_date(period_start($rdnum));
  my $period_end_sql   = sql_date(period_end($rdnum));
  my ($outstanding_ar, $outstanding_ap, $commission_outstanding,
      $customer_deposit_total, $ar_omset);
  if ($asof) {
    # Rekonstruksi posisi per akhir periode: AR/AP dari saldo buku besar,
    # deposit dari baris AR yang sudah ada pada tanggal itu.
    $outstanding_ar = $dbh->selectrow_array(qq|
      SELECT COALESCE(-SUM(ac.amount), 0)
        FROM acc_trans ac JOIN chart ch ON ch.id = ac.chart_id
       WHERE ch.link = 'AR' AND ac.approved
         AND ac.transdate <= date '$asof'|) || 0;
    $outstanding_ap = $dbh->selectrow_array(qq|
      SELECT COALESCE(-SUM(ac.amount), 0)
        FROM acc_trans ac JOIN chart ch ON ch.id = ac.chart_id
       WHERE ch.link = 'AP' AND ac.approved
         AND ac.transdate <= date '$asof'|) || 0;
    $commission_outstanding = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(cp.net - CASE WHEN cp.paid_date IS NOT NULL AND cp.paid_date <= date '$asof' THEN cp.paid ELSE 0 END), 0)
        FROM commission_payable cp
        JOIN ar a ON a.id = cp.ar_id
       WHERE cp.transdate <= date '$asof' AND a.invoice = true
         AND cp.net > CASE WHEN cp.paid_date IS NOT NULL AND cp.paid_date <= date '$asof' THEN cp.paid ELSE 0 END|) || 0;
    $outstanding_ap += $commission_outstanding;
    $customer_deposit_total = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(GREATEST(a.paid - a.amount, 0)), 0)
        FROM ar a
       WHERE a.approved = '1' AND a.transdate <= date '$asof'|) || 0;
    $outstanding_ap += $customer_deposit_total;
  } else {
    $outstanding_ar = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(a.amount - a.paid), 0)
      FROM ar a JOIN customer c ON (c.id = a.customer_id)
      WHERE a.approved = '1' AND a.paid != a.amount
        AND (c.isp_status IS NULL OR c.isp_status != 'Suspend')|) || 0;
    $outstanding_ap = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(amount - paid), 0) FROM ap WHERE approved = '1' AND paid != amount|) || 0;
    $commission_outstanding = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(cp.net - cp.paid), 0)
        FROM commission_payable cp
        JOIN ar a ON a.id = cp.ar_id
       WHERE cp.paid < cp.net
         AND a.invoice = true
         AND a.paid >= a.amount - 0.005|) || 0;
    $outstanding_ap += $commission_outstanding;
    $customer_deposit_total = $dbh->selectrow_array(qq|
      SELECT COALESCE(SUM(deposit), 0) FROM (
        SELECT c.id, SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
          FROM ar a JOIN customer c ON c.id = a.customer_id
         WHERE a.approved = '1'
         GROUP BY c.id
        HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
      ) deposit_rows|) || 0;
    $outstanding_ap += $customer_deposit_total;
  }
  # Revenue = nilai tagihan cron untuk periode (sama seperti halaman utama).
  $ar_omset = ar_billed($dbh, $period_start_sql, $period_end_sql, $asof);
  my ($ar_paid) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.paid), 0)
    FROM ar a
    WHERE a.approved = '1'
      AND a.billing_cycle IS NOT NULL
      AND a.transdate >= date '$period_start_sql' AND a.transdate <= date '$period_end_sql'|);

  # Deposit = sisa deposit yang belum terpakai. Invoice yang belum dibayar
  # tidak mengurangi deposit; tanggal/akun dari setoran deposit terakhir.
  my $asof_ar = $asof ? "AND a.transdate <= date '$asof'" : '';
  my $dep_rows = $dbh->selectall_arrayref(qq|
    SELECT d.name, d.lastpaid, d.accno, d.acctdesc, n.deposit
      FROM (
        SELECT DISTINCT ON (c.id) c.id AS cid, c.name,
               a.datepaid AS lastpaid, ch.accno, ch.description AS acctdesc
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN LATERAL (
            SELECT ch2.accno, ch2.description
              FROM acc_trans ac2 JOIN chart ch2 ON ch2.id = ac2.chart_id
             WHERE ac2.trans_id = a.id AND ch2.accno LIKE '10%'
             ORDER BY abs(ac2.amount) DESC
             LIMIT 1
          ) ch ON true
         WHERE a.approved = '1' AND a.paid > 0
           AND coalesce(c.customernumber, '') <> 'KSB-EMP'
           AND (a.invoice = false OR a.paid > a.amount + 0.005) $asof_ar
         ORDER BY c.id,
                  CASE WHEN a.invoice = false THEN 0 ELSE 1 END,
                  a.datepaid DESC NULLS LAST
      ) d
      JOIN (
        SELECT c.id AS cid, SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
          FROM ar a JOIN customer c ON c.id = a.customer_id
         WHERE a.approved = '1' AND coalesce(c.customernumber, '') <> 'KSB-EMP' $asof_ar
         GROUP BY c.id
        HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
      ) n ON n.cid = d.cid
     ORDER BY d.lastpaid DESC NULLS LAST, d.name|, { Slice => {} });
  my $dep_total = 0;
  for my $dd (@$dep_rows) {
    $dep_total += $dd->{deposit};
    my $depdate = $dd->{lastpaid} || '';
    $depdate =~ s/\D//g;
    $dd->{dispdate} = $depdate ? cf_date($depdate) : '';
  }
  $d{dep_rows} = $dep_rows;
  $d{dep_total} = $dep_total;
  # Deposit Employee historis: sama seperti halaman utama, per karyawan pada
  # customer generik Employee Loan, dibatasi tanggal $asof.
  $d{hr_dep_rows} = [];
  $d{hr_dep_total} = 0;
  if (eval { $dbh->selectrow_array(qq|SELECT 1 FROM information_schema.tables WHERE table_name = 'kasbon'|) }) {
    $d{hr_dep_rows} = $dbh->selectall_arrayref(qq|
    SELECT e.name, d.lastpaid, d.accno, d.acctdesc, n.deposit
      FROM (
        SELECT DISTINCT ON (coalesce(k.employee_id, a.employee_id))
               coalesce(k.employee_id, a.employee_id) AS empkey,
               a.datepaid AS lastpaid, ch.accno, ch.description AS acctdesc
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN kasbon k ON k.ar_id = a.id
          LEFT JOIN LATERAL (
            SELECT ch2.accno, ch2.description
              FROM acc_trans ac2 JOIN chart ch2 ON ch2.id = ac2.chart_id
             WHERE ac2.trans_id = a.id AND ch2.accno LIKE '10%'
             ORDER BY abs(ac2.amount) DESC
             LIMIT 1
          ) ch ON true
         WHERE c.customernumber = 'KSB-EMP' AND a.approved = '1' AND a.paid > 0
           AND (a.invoice = false OR a.paid > a.amount + 0.005)
           AND coalesce(k.employee_id, a.employee_id, 0) > 0 $asof_ar
         ORDER BY coalesce(k.employee_id, a.employee_id),
                  CASE WHEN a.invoice = false THEN 0 ELSE 1 END,
                  a.datepaid DESC NULLS LAST
      ) d
      JOIN (
        SELECT coalesce(k.employee_id, a.employee_id) AS empkey,
               SUM(GREATEST(a.paid - a.amount, 0)) AS deposit
          FROM ar a JOIN customer c ON c.id = a.customer_id
          LEFT JOIN kasbon k ON k.ar_id = a.id
         WHERE c.customernumber = 'KSB-EMP' AND a.approved = '1'
           AND coalesce(k.employee_id, a.employee_id, 0) > 0 $asof_ar
         GROUP BY coalesce(k.employee_id, a.employee_id)
        HAVING SUM(GREATEST(a.paid - a.amount, 0)) > 0.005
      ) n ON n.empkey = d.empkey
      JOIN employee e ON e.id = d.empkey
     ORDER BY d.lastpaid DESC NULLS LAST, e.name|, { Slice => {} });
    for my $dd (@{ $d{hr_dep_rows} }) {
      $d{hr_dep_total} += $dd->{deposit};
      my $depdate = $dd->{lastpaid} || '';
      $depdate =~ s/\D//g;
      $dd->{dispdate} = $depdate ? cf_date($depdate) : '';
    }
  }


  $d{ar_omset} = $ar_omset;
  $d{ar_paid} = $ar_paid;
  $d{ar_progress} = ($ar_omset > 0) ? sprintf("%.2f%%", ($ar_paid / $ar_omset) * 100) : "0.00%";
  $d{outstanding_ar} = $outstanding_ar;
  $d{commission_outstanding} = $commission_outstanding;
  $d{outstanding_ap_acc} = $outstanding_ap + $proj_total_acc;
  $d{balancing} = $tx - $d{outstanding_ap_acc};

  # Hitungan terhadap saldo 1015.
  my $book_live = book_balance_cycle($dbh, compare_accno($r->{accno}), $rdnum);
  my $diff_live = ($r->{actual_total} || 0) - $book_live;
  $d{book_live} = $book_live;
  $d{actual_total} = $r->{actual_total} || 0;
  $d{diff_live} = $diff_live;
  $d{status_live} = $r->{id}
    ? ((abs($diff_live) < 0.005) ? 'OK' : 'SELISIH')
    : 'BELUM DIHITUNG';
  $d{entered_by} = $r->{entered_by} || '-';

  return \%d;
}

# Simpan snapshot satu periode bila belum ada. Nilainya dihitung lewat
# cashflow_print_data() supaya sama dengan isi halaman CashFlow.
sub save_cashflow_period {
  my ($dbh, $rdnum, $asof) = @_;

  my $p_start = sql_date(period_start($rdnum));
  my $p_end   = sql_date(period_end($rdnum));

  my $exists = $dbh->selectrow_array(qq|
    SELECT 1 FROM cashflow_period
     WHERE period_start = date '$p_start' AND period_end = date '$p_end'
     LIMIT 1|);
  return if $exists;

  # projmonth dari URL tidak boleh ikut saat mengisi periode lain.
  local $form->{projmonth} = '';
  my $r = { id => 0, accno => $FISIK_ACCNO, actual_total => 0, entered_by => '',
            asof => $asof };
  my $d = cashflow_print_data($dbh, $rdnum, $r);

  my $prog_num = ($d->{ar_omset} > 0) ? ($d->{ar_paid} / $d->{ar_omset} * 100) : 0;
  $dbh->do(qq|INSERT INTO cashflow_period
    (period_start, period_end, saved_by, auto, revenue, paid, progress,
     out_ar, out_ap, deposit_total, proj_acc, proj_cash, balancing, gl_total)
    VALUES (date '$p_start', date '$p_end', 'system', true,
            |.($d->{ar_omset} || 0).qq|, |.($d->{ar_paid} || 0).qq|, $prog_num,
            |.($d->{outstanding_ar} || 0).qq|, |.($d->{outstanding_ap_acc} || 0).qq|,
            |.(($d->{dep_total} || 0) + ($d->{hr_dep_total} || 0)).qq|, |.($d->{proj_total_acc} || 0).qq|,
            |.($d->{proj_total_1010} || 0).qq|, |.($d->{balancing} || 0).qq|,
            |.($d->{tot_akhir} || 0).qq|)
    ON CONFLICT (period_start, period_end) WHERE auto DO NOTHING|);
}

# Pastikan setiap periode sejak transaksi paling awal sampai periode $upto_num
# punya baris di cashflow_period.
sub ensure_cashflow_periods {
  my ($dbh, $upto_num) = @_;

  # Mulai dari periode customer paling awal (fallback: transaksi paling awal).
  my $first = $dbh->selectrow_array(qq|
    SELECT to_char(COALESCE((SELECT MIN(startdate) FROM customer),
                            LEAST((SELECT MIN(transdate) FROM ar),
                                  (SELECT MIN(transdate) FROM ap),
                                  (SELECT MIN(transdate) FROM acc_trans))), 'YYYYMMDD')|);
  return unless $first;

  my $first_start = period_start($first);

  my %have = map { $_ => 1 } @{ $dbh->selectcol_arrayref(
    qq|SELECT concat(to_char(period_start, 'YYYYMMDD'), to_char(period_end, 'YYYYMMDD'))
         FROM cashflow_period|) };

  my $last_start = period_start($upto_num);
  my ($y, $m)   = (int(substr($first_start, 0, 4)), int(substr($first_start, 4, 2)));
  my ($ly, $lm) = (int(substr($last_start, 0, 4)), int(substr($last_start, 4, 2)));

  while ($y < $ly || ($y == $ly && $m <= $lm)) {
    my $key = sprintf('%04d%02d16', $y, $m);
    my $ps  = period_start($key);
    my $pe  = period_end($key);
    my $is_current = ($ps eq $last_start);
    unless ($have{"$ps$pe"}) {
      my $ps_sql = sql_date($ps);
      my $pe_sql = sql_date($pe);
      my $has_trx = $dbh->selectrow_array(qq|
        SELECT (EXISTS (SELECT 1 FROM acc_trans WHERE transdate >= date '$ps_sql' AND transdate <= date '$pe_sql')
             OR EXISTS (SELECT 1 FROM ar WHERE transdate >= date '$ps_sql' AND transdate <= date '$pe_sql')
             OR EXISTS (SELECT 1 FROM ap WHERE transdate >= date '$ps_sql' AND transdate <= date '$pe_sql'))|);
      # Periode berjalan selalu dibuat; periode lama hanya kalau ada transaksi.
      if ($has_trx || $is_current) {
        save_cashflow_period($dbh, $is_current ? $upto_num : $pe, $is_current ? 0 : 1);
      }
    }
    $m++;
    if ($m > 12) { $m = 1; $y++ }
  }
}

sub laporan_bulanan_print {

  my @COLS = &laporan_bulanan_init_cols();
  my @ids = grep { /^\d+$/ } split / /, ($form->{print_ids} || '');
  $form->error($locale->text('Nothing selected!')) unless @ids;
  # Periode untuk tabel ringkasan; default sama dengan periode yang dicetak.
  my @sids = grep { /^\d+$/ } split / /, ($form->{summary_ids} || '');
  @sids = @ids unless @sids;
  my @all_ids = @ids;
  my %seen_id = map { $_ => 1 } @ids;
  for my $sid (@sids) { push @all_ids, $sid unless $seen_id{$sid}++ }

  # Format: html (layar) atau pdf (LaTeX) - sama seperti print invoice.
  $form->{format} = (($form->{format} || '') =~ /(pdf|ps)/) ? 'pdf' : 'html';
  $form->{media} = $form->{media} || 'screen';
  $form->{media} = 'screen' if $form->{format} eq 'html';
  # Konfirmasi sebelum mencetak ke printer (halaman, bukan popup JS),
  # mengikuti pola bawaan SQL-Ledger.
  if ($form->{media} ne 'screen' && ! $form->{confirmed}) {
    $form->header;
    print qq|<body>
<form method=post action=$form->{script}>
|;
    $form->hide_form(qw(path login print_ids summary_ids format media));
    print qq|<input type=hidden name=action value="laporan_bulanan_print">
<input type=hidden name=confirmed value=1>
<h2 class=confirm>|.$locale->text('Confirm!').qq|</h2>
<h4>Confirm print to EpsonL210?</h4>
<p><input class=submit type=submit value="Yes">
<a href="$form->{script}?action=laporan_bulanan&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type=button value="|.$locale->text('Cancel').qq|"></a>
</form>
</body>
</html>|;
    return;
  }

  my $dbh = $form->dbconnect(\%myconfig);

  my %defaults = $form->get_defaults($dbh, \@{[qw(company address tel fax companyemail companywebsite)]});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $sth = $dbh->prepare(qq|SELECT id, to_char(period_start,'YYYYMMDD') AS sd,
                                   to_char(period_end,'YYYYMMDD') AS ed,
                                   to_char(saved_at,'YYYY-MM-DD HH24:MI') AS saved,
                                   saved_by, auto, revenue, paid, progress,
                                   out_ar, out_ap, deposit_total, proj_acc, proj_cash,
                                   balancing, gl_total
                              FROM cashflow_period
                              WHERE id IN (|.join(',', @all_ids).qq|)
                              ORDER BY period_start DESC, id DESC|);
  $sth->execute || $form->dberror('SELECT cashflow_period');
  my @fetched;
  while (my $row = $sth->fetchrow_hashref) { push @fetched, $row }
  $sth->finish;
  for my $row (@fetched) { period_customer_counts($dbh, $row) }
  my %is_detail = map { $_ => 1 } @ids;
  my %is_sum    = map { $_ => 1 } @sids;
  my @rows     = grep { $is_detail{$_->{id}} } @fetched;
  my @sum_rows = grep { $is_sum{$_->{id}} } @fetched;
  $form->error('Data tidak ditemukan!') unless @rows;

  my @now = localtime;
  my $today_num = sprintf('%04d%02d%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
  my %numalign = map { $_ => 1 } qw(revenue paid progress newcust suspend resume ap deposit acc cash balancing gl);
  my @pdf_files;
  my $seq = 0;
  my $fmt;

  # Cetak satu laporan lengkap untuk setiap periode yang dipilih.
  for my $sel (@rows) {
    $seq++;

    # Hitungan fisik diambil dari rekonsiliasi di dalam periode itu;
    # kalau tidak ada, statusnya BELUM DIHITUNG.
    my $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum
                                       FROM cash_recon
                                      WHERE recon_date >= date '|.sql_date($sel->{sd}).qq|'
                                        AND recon_date <= date '|.sql_date($sel->{ed}).qq|'
                                      ORDER BY recon_date DESC, id DESC LIMIT 1|);
    my $rdnum = $r ? $r->{rdnum}
                   : (($sel->{sd} eq period_start($today_num)) ? $today_num : $sel->{ed});
    if (! $r) {
      $r = { id => 0, accno => $FISIK_ACCNO, account_desc => $FISIK_DESC,
            recon_date => sql_date($rdnum), rdnum => $rdnum, actual_total => 0,
            entered_by => '', created_at => '', note => '' };
    }
    # Periode lama memakai rekonstruksi per akhir periode.
    $r->{asof} = ($sel->{sd} ne period_start($today_num)) ? 1 : 0;

    my $d = &cashflow_print_data($dbh, $rdnum, $r);

    $fmt = $d->{fmt};

    # Jumlah pelanggan pada akhir periode (ringkasan di atas tabel periode).
    {
      my $ed = sql_date($sel->{ed});
      my ($total, $susp) = $dbh->selectrow_array(qq|
        SELECT COUNT(*),
               COUNT(*) FILTER (WHERE COALESCE(st.status, c.isp_status, 'Aktif') = 'Suspend')
          FROM customer c
          LEFT JOIN LATERAL (
            SELECT h.status
              FROM customer_isp_status_history h
             WHERE h.customer_id = c.id
               AND h.changed_at::date <= date '$ed'
             ORDER BY h.changed_at DESC, h.id DESC LIMIT 1
          ) st ON true
         WHERE COALESCE(c.registrationdate, c.startdate) <= date '$ed'
           AND (c.enddate IS NULL OR c.enddate >= date '$ed')|);
      my $active = $total - $susp;
      $form->{customer_stats} = qq|<p style="margin:4px 0"><b>Total $total pelanggan, $active aktif, $susp suspend</b></p>|;
      $form->{customer_stats_tex} = '\\textbf{Total '.$total.' pelanggan, '.$active.' aktif, '.$susp.' suspend}'."\\\\[1mm]\n";
    }

    # Detail pelanggan baru periode ini (untuk koreksi input admin).
    my @newcust = ();
    {
      my $sd = sql_date($sel->{sd});
      my $ed = sql_date($sel->{ed});
      my $nsth = $dbh->prepare(qq|
        SELECT c.name, ct.firstname, c.site,
               e.name AS salesperson,
               c.registration_fee, c.registrationdate, c.bandwidth, c.monthly_fee,
               c.created_by,
               ad.address
          FROM customer c
          LEFT JOIN LATERAL (
            SELECT concat_ws(', ', NULLIF(address1, ''), NULLIF(address2, ''),
                                   NULLIF(city, '')) AS address
              FROM address WHERE trans_id = c.id ORDER BY id LIMIT 1) ad ON true
          LEFT JOIN LATERAL (
            SELECT firstname FROM contact WHERE trans_id = c.id ORDER BY id LIMIT 1) ct ON true
          LEFT JOIN employee e ON (e.id = c.employee_id)
         WHERE c.registrationdate >= date '$sd'
           AND c.registrationdate <= date '$ed'
         ORDER BY c.registrationdate, c.name|);
      $nsth->execute || $form->dberror('SELECT new customers');
      while (my $nr = $nsth->fetchrow_hashref) { push @newcust, $nr }
      $nsth->finish;
    }

    # Detail pelanggan yang di-suspend periode ini (event terakhir per
    # pelanggan, sama dengan hitungan kolom Suspend).
    my @suspcust = ();
    {
      my $sd = sql_date($sel->{sd});
      my $ed = sql_date($sel->{ed});
      my $ssth = $dbh->prepare(qq|
        SELECT * FROM (
          SELECT DISTINCT ON (c.id)
                 c.name, ct.firstname, c.site,
                 e.name AS salesperson,
                 c.bandwidth, c.monthly_fee,
                 to_char(h.changed_at, 'YYYYMMDD') AS suspend_date,
                 to_char(h.changed_at, 'HH24:MI') AS suspend_time,
                 h.login AS suspend_by,
                 ad.address
            FROM customer_isp_status_history h
            JOIN customer c ON (c.id = h.customer_id)
            LEFT JOIN LATERAL (
              SELECT concat_ws(', ', NULLIF(address1, ''), NULLIF(address2, ''),
                                     NULLIF(city, '')) AS address
                FROM address WHERE trans_id = c.id ORDER BY id LIMIT 1) ad ON true
            LEFT JOIN LATERAL (
              SELECT firstname FROM contact WHERE trans_id = c.id ORDER BY id LIMIT 1) ct ON true
            LEFT JOIN employee e ON (e.id = c.employee_id)
           WHERE h.status = 'Suspend'
             AND h.changed_at::date >= date '$sd'
             AND h.changed_at::date <= date '$ed'
             AND NOT EXISTS (
               SELECT 1 FROM customer_isp_status_history x
                WHERE x.customer_id = h.customer_id
                  AND x.status = 'Aktif'
                  AND (x.changed_at, x.id) > (h.changed_at, h.id)
                  AND x.changed_at::date <= date '$ed')
           ORDER BY c.id, h.changed_at DESC, h.id DESC
        ) s ORDER BY s.suspend_date, s.name|);
      $ssth->execute || $form->dberror('SELECT suspended customers');
      while (my $sr = $ssth->fetchrow_hashref) { push @suspcust, $sr }
      $ssth->finish;
    }

    # Detail pelanggan yang aktif kembali periode ini (event Aktif terakhir
    # per pelanggan yang sebelumnya berstatus Suspend sebelum periode ini,
    # sama dengan hitungan kolom Aktif kembali).
    my @resumecust = ();
    {
      my $sd = sql_date($sel->{sd});
      my $ed = sql_date($sel->{ed});
      my $rsth = $dbh->prepare(qq|
        SELECT * FROM (
          SELECT DISTINCT ON (c.id)
                 c.name, ct.firstname, c.site,
                 e.name AS salesperson,
                 c.bandwidth, c.monthly_fee,
                 to_char(ev.changed_at, 'YYYYMMDD') AS aktif_date,
                 to_char(ev.changed_at, 'HH24:MI') AS aktif_time,
                 ev.login AS aktif_by,
                 ad.address
            FROM (
              SELECT h.*, lag(h.status) OVER (PARTITION BY h.customer_id
                                             ORDER BY h.changed_at, h.id) AS prev_status,
                                              lag(h.changed_at) OVER (PARTITION BY h.customer_id
                                                           ORDER BY h.changed_at, h.id) AS prev_changed_at
                FROM customer_isp_status_history h
            ) ev
            JOIN customer c ON (c.id = ev.customer_id)
            LEFT JOIN LATERAL (
              SELECT concat_ws(', ', NULLIF(address1, ''), NULLIF(address2, ''),
                                     NULLIF(city, '')) AS address
                FROM address WHERE trans_id = c.id ORDER BY id LIMIT 1) ad ON true
            LEFT JOIN LATERAL (
              SELECT firstname FROM contact WHERE trans_id = c.id ORDER BY id LIMIT 1) ct ON true
            LEFT JOIN employee e ON (e.id = c.employee_id)
           WHERE ev.status = 'Aktif' AND ev.prev_status = 'Suspend'
       AND ev.prev_changed_at::date < date '$sd'
             AND ev.changed_at::date >= date '$sd'
             AND ev.changed_at::date <= date '$ed'
             AND NOT EXISTS (
               SELECT 1 FROM customer_isp_status_history x
                WHERE x.customer_id = ev.customer_id
                  AND x.status = 'Suspend'
                  AND (x.changed_at, x.id) > (ev.changed_at, ev.id)
                  AND x.changed_at::date <= date '$ed')
           ORDER BY c.id, ev.changed_at DESC, ev.id DESC
        ) s ORDER BY s.aktif_date, s.name|);
      $rsth->execute || $form->dberror('SELECT reactivated customers');
      while (my $rr = $rsth->fetchrow_hashref) { push @resumecust, $rr }
      $rsth->finish;
    }

    # Detail customer yang berpindah paket periode ini (riwayat paket).
    my @pkgcust = ();
    {
      my $sd = sql_date($sel->{sd});
      my $ed = sql_date($sel->{ed});
      my $psth = $dbh->prepare(qq|
        SELECT h.id, h.customer_id,
               c.name, ct.firstname, c.site,
               e.name AS salesperson,
               ad.address,
               COALESCE(NULLIF(op.description, ''), h.old_part_id::text, '-') AS old_part_desc,
               COALESCE(NULLIF(np.description, ''), h.new_part_id::text, '-') AS new_part_desc,
               COALESCE(NULLIF(h.old_monthly_fee, '')::numeric, 0) AS old_fee,
               COALESCE(NULLIF(h.new_monthly_fee, '')::numeric, 0) AS new_fee,
               to_char(h.changed_at, 'YYYYMMDD') AS changed_date,
               to_char(h.changed_at, 'HH24:MI') AS changed_time,
               h.login
          FROM customer_package_history h
          JOIN customer c ON (c.id = h.customer_id)
          LEFT JOIN LATERAL (
            SELECT concat_ws(', ', NULLIF(address1, ''), NULLIF(address2, ''),
                                   NULLIF(city, '')) AS address
              FROM address WHERE trans_id = c.id ORDER BY id LIMIT 1) ad ON true
          LEFT JOIN LATERAL (
            SELECT firstname FROM contact WHERE trans_id = c.id ORDER BY id LIMIT 1) ct ON true
          LEFT JOIN employee e ON (e.id = c.employee_id)
          LEFT JOIN parts op ON (op.id = h.old_part_id)
          LEFT JOIN parts np ON (np.id = h.new_part_id)
         WHERE h.changed_at::date >= date '$sd'
           AND h.changed_at::date <= date '$ed'
           AND COALESCE(h.old_part_id, 0) <> COALESCE(h.new_part_id, 0)
         ORDER BY h.changed_at, c.name|);
      $psth->execute || $form->dberror('SELECT package changes');
      while (my $pr = $psth->fetchrow_hashref) { push @pkgcust, $pr }
      $psth->finish;
    }

  # ===== Bagian HTML =====
  my $card = sub {
    my ($label, $value, $color) = @_;
    qq|<td style="border:1px solid #ddd; background:#f8f9fa; padding:8px; border-radius:8px"><div style="font-size:11px;color:#666;font-weight:bold">$label</div><div style="font-size:15px;font-weight:bold;color:$color;margin-top:4px">$value</div></td>|;
  };
  $form->{cards} = qq|<table width=100% border=0 cellpadding=6 cellspacing=8 style="table-layout:fixed; margin-bottom:8px"><tr>|.
    $card->('Revenue', $fmt->($d->{ar_omset}), '#0000cc').
    $card->('Paid', $fmt->($d->{ar_paid}), '#0a7d12').
    $card->('Progress', $d->{ar_progress}, '#800080').
    $card->('Outstanding AP', $fmt->($d->{outstanding_ap_acc}), '#c00').
    $card->('Balancing', $fmt->($d->{balancing}), '#c00').
    qq|</tr></table>|;

  my $gl_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=5 align=left style="padding:4px 2px;border-bottom:1px solid #999">Saldo GL &mdash; |.htmlescape($d->{period_text}).qq|</th></tr>
  <tr><th align=left style="border-bottom:1px solid #999">Akun</th><th align=right style="border-bottom:1px solid #999">Awal</th><th align=right style="border-bottom:1px solid #999">Masuk</th><th align=right style="border-bottom:1px solid #999">Keluar</th><th align=right style="border-bottom:1px solid #999">Akhir</th></tr>|;
  for my $br (@{ $d->{bal_rows} }) {
    $gl_html .= qq|<tr><td align=left >|.htmlescape($br->{label}).qq|</td><td align=right >|.$fmt->($br->{awal}).qq|</td><td align=right >|.$fmt->($br->{masuk}).qq|</td><td align=right >|.$fmt->($br->{keluar}).qq|</td><td align=right ><b>|.$fmt->($br->{akhir}).qq|</b></td></tr>|;
  }
  $gl_html .= qq|<tr><td colspan=5 style="padding:0;border-top:1px solid #999"></td></tr>
<tr><td align=left></td><td align=right><b>|.$fmt->($d->{tot_awal}).qq|</b></td><td align=right><b>|.$fmt->($d->{tot_masuk}).qq|</b></td><td align=right><b>|.$fmt->($d->{tot_keluar}).qq|</b></td><td align=right><b>|.$fmt->($d->{tot_akhir}).qq|</b></td></tr>
</table>|;
  $form->{gl_table} = $gl_html;

  $form->{proj_table} = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=3 align=left style="padding:4px 2px;border-bottom:1px solid #999">Proyeksi BHP/USO+PPN &mdash; |.htmlescape($d->{proj_period_text}).qq|</th></tr>
  <tr><td align=left>&nbsp;</td><td align=right colspan=2>|.htmlescape($d->{proj_cust_label}).qq|</td></tr>
  <tr><th align=left>&nbsp;</th><th align=right>Accrual</th><th align=right>Cash</th></tr>
  <tr><td colspan=3 style="padding:0;border-top:1px solid #999"></td></tr>
  <tr><td></td><td align=right><b>|.$fmt->($d->{proj_total_acc}).qq|</b></td><td align=right><b>|.$fmt->($d->{proj_total_1010}).qq|</b></td></tr>
  </table>|;

  my $dep_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=3 align=left style="padding:4px 2px;border-bottom:1px solid #999">Deposit Customer</th></tr>|;
  for my $dd (@{ $d->{dep_rows} }) {
    my $akun = $dd->{acctdesc} || $dd->{accno} || '-';
    $dep_html .= qq|<tr><td align=left >|.($dd->{dispdate} ? htmlescape($dd->{dispdate}).' - ' : '').htmlescape($dd->{name}).qq|</td><td align=left >|.htmlescape($akun).qq|</td><td align=right >|.$fmt->($dd->{deposit}).qq|</td></tr>|;
  }
  $dep_html .= qq|<tr><td colspan=3 style="padding:0;border-top:1px solid #999"></td></tr>
<tr><td colspan=2></td><td align=right><b>|.$fmt->($d->{dep_total}).qq|</b></td></tr>
</table>|;
  my $hr_dep_html = '';
  if (@{ $d->{hr_dep_rows} || [] }) {
    $hr_dep_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=3 align=left style="padding:4px 2px;border-bottom:1px solid #999">Deposit Employee</th></tr>|;
    for my $dd (@{ $d->{hr_dep_rows} }) {
      my $akun = $dd->{acctdesc} || $dd->{accno} || '-';
      $hr_dep_html .= qq|<tr><td align=left >|.($dd->{dispdate} ? htmlescape($dd->{dispdate}).' - ' : '').htmlescape($dd->{name}).qq|</td><td align=left >|.htmlescape($akun).qq|</td><td align=right >|.$fmt->($dd->{deposit}).qq|</td></tr>|;
    }
    $hr_dep_html .= qq|<tr><td colspan=3 style="padding:0;border-top:1px solid #999"></td></tr>
<tr><td colspan=2></td><td align=right><b>|.$fmt->($d->{hr_dep_total}).qq|</b></td></tr>
</table>|;
  }
  $form->{dep_table} = $hr_dep_html . $dep_html;

  $form->{komisi_table} = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=2 align=left style="padding:4px 2px;border-bottom:1px solid #999">Komisi Marketing</th></tr>
  <tr><td align=left >&nbsp;</td><td align=right ><b>|.$fmt->($d->{commission_outstanding}).qq|</b></td></tr>
</table>|;
  $form->{komisi_tex} = 'Komisi Marketing & '.$fmt->($d->{commission_outstanding}).' \\';

  $form->{status_table} = qq|<table width=100% border=0 cellpadding=3 style="margin-bottom:10px">
  <tr><th align=left style="padding:4px 2px;border-bottom:1px solid #999">Hitungan Terhadap Saldo 1015 Kas Rupiah &mdash; |.htmlescape($d->{period_text}).qq|</th></tr>
  <tr><td>Status: <b>|.htmlescape($d->{status_live}).qq|</b> (|.$fmt->($d->{diff_live}).qq|) &nbsp; GL: |.$fmt->($d->{book_live}).qq| &nbsp; Fisik: |.$fmt->($d->{actual_total}).qq|</td></tr>
  <tr><td>Audit: |.htmlescape($d->{entered_by}).qq|</td></tr>
</table>|;

  # Tabel periode terpilih.
  my $pcols = [ @COLS ];
  my $pheaders = join('', map { my $align = $numalign{$_->[0]} ? 'align=right' : 'align=left'; qq|<th $align style="border-bottom:1px solid #999; padding:3px 4px; background:none; color:#000">$_->[1]</th>| } @$pcols);
  my $prows = '';
  for my $row (@sum_rows) {
    my @td;
    for my $c (@$pcols) {
      my $v = '';
      if    ($c->[0] eq 'periode')   { $v = cf_date($row->{sd}).' - '.cf_date($row->{ed}) }
      elsif ($c->[0] eq 'revenue')   { $v = $fmt->($row->{revenue}) }
      elsif ($c->[0] eq 'paid')      { $v = $fmt->($row->{paid}) }
      elsif ($c->[0] eq 'progress')  { $v = sprintf('%.2f%%', $row->{progress} || 0) }
      elsif ($c->[0] eq 'newcust')   { $v = $row->{newcust} }
      elsif ($c->[0] eq 'suspend')   { $v = $row->{suspend} }
      elsif ($c->[0] eq 'resume')    { $v = $row->{resume} }
      elsif ($c->[0] eq 'ap')        { $v = $fmt->($row->{out_ap}) }
      elsif ($c->[0] eq 'deposit')   { $v = $fmt->($row->{deposit_total}) }
      elsif ($c->[0] eq 'acc')       { $v = $fmt->($row->{proj_acc}) }
      elsif ($c->[0] eq 'cash')      { $v = $fmt->($row->{proj_cash}) }
      elsif ($c->[0] eq 'balancing') { $v = $fmt->($row->{balancing}) }
      elsif ($c->[0] eq 'gl')        { $v = $fmt->($row->{gl_total}) }
      elsif ($c->[0] eq 'oleh')      { $v = ($row->{saved_by} || '').' ('.($row->{auto} ? 'otomatis' : 'manual').')' }
      elsif ($c->[0] eq 'saved')     { $v = $row->{saved} || '' }
      my $attr = $numalign{$c->[0]} ? 'align=right' : 'align=left';
      push @td, qq|<td $attr style="border-bottom:1px solid #ddd; padding:3px 4px">|.htmlescape($v).qq|</td>|;
    }
    $prows .= qq|<tr>|.join('', @td).qq|</tr>|;
  }
  $form->{period_headers} = $pheaders;
  $form->{period_rows} = $prows;
  $form->{period_ncols} = scalar(@$pcols);

  # Tabel detail pelanggan baru (HTML).
  my $nc_html = '';
  if (@newcust) {
    $nc_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=9 align=left style="padding:4px 2px;border-top:1px solid #999;border-bottom:1px solid #999">|.scalar(@newcust).qq| pelanggan baru periode |.cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed}).qq|</th></tr>
  <tr><th align=left style="border-bottom:1px solid #999">Customer</th><th align=left style="border-bottom:1px solid #999">Address</th><th align=left style="border-bottom:1px solid #999">Site</th><th align=left style="border-bottom:1px solid #999">Salesperson</th><th align=right style="border-bottom:1px solid #999">Biaya Registrasi</th><th align=center style="border-bottom:1px solid #999">Tanggal Registrasi</th><th align=left style="border-bottom:1px solid #999">Oleh</th><th align=right style="border-bottom:1px solid #999">Paket (Mbps)</th><th align=right style="border-bottom:1px solid #999">Biaya Bulanan</th></tr>|;
    my $nc_total = 0;
    for my $nr (@newcust) {
      $nc_total += $nr->{monthly_fee} || 0;
      my $nm = htmlescape($nr->{name});
      $nm .= ' / '.htmlescape($nr->{firstname}) if $nr->{firstname} && lc($nr->{firstname}) ne lc($nr->{name});
      $nc_html .= qq|<tr><td align=left>|.$nm
        .qq|</td><td align=left>|.htmlescape($nr->{address})
        .qq|</td><td align=left>|.htmlescape($nr->{site})
        .qq|</td><td align=left>|.htmlescape($nr->{salesperson})
        .qq|</td><td align=right>|.$fmt->($nr->{registration_fee})
        .qq|</td><td align=center nowrap>|.cf_date($nr->{registrationdate})
        .qq|</td><td align=left>|.htmlescape($nr->{created_by})
        .qq|</td><td align=right>|.htmlescape($nr->{bandwidth})
        .qq|</td><td align=right>|.$fmt->($nr->{monthly_fee}).qq|</td></tr>|;
    }
    $nc_html .= qq|<tr><td colspan=8 align=right><b>Total Biaya Bulanan</b></td><td align=right><b>|.$fmt->($nc_total).qq|</b></td></tr>|;
    $nc_html .= qq|</table>|;
  }
  $form->{newcust_table} = $nc_html;

  # Tabel detail pelanggan suspend (HTML).
  my $sp_html = '';
  if (@suspcust) {
    $sp_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=8 align=left style="padding:4px 2px;border-top:1px solid #999;border-bottom:1px solid #999">|.scalar(@suspcust).qq| pelanggan suspend periode |.cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed}).qq|</th></tr>
  <tr><th align=left style="border-bottom:1px solid #999">Customer</th><th align=left style="border-bottom:1px solid #999">Address</th><th align=left style="border-bottom:1px solid #999">Site</th><th align=left style="border-bottom:1px solid #999">Salesperson</th><th align=center style="border-bottom:1px solid #999">Tanggal Suspend</th><th align=left style="border-bottom:1px solid #999">Oleh</th><th align=right style="border-bottom:1px solid #999">Paket (Mbps)</th><th align=right style="border-bottom:1px solid #999">Biaya Bulanan</th></tr>|;
    my $sp_total = 0;
    for my $sr (@suspcust) {
      $sp_total += $sr->{monthly_fee} || 0;
      my $nm = htmlescape($sr->{name});
      $nm .= ' / '.htmlescape($sr->{firstname}) if $sr->{firstname} && lc($sr->{firstname}) ne lc($sr->{name});
      $sp_html .= qq|<tr><td align=left>|.$nm
        .qq|</td><td align=left>|.htmlescape($sr->{address})
        .qq|</td><td align=left>|.htmlescape($sr->{site})
        .qq|</td><td align=left>|.htmlescape($sr->{salesperson})
        .qq|</td><td align=center nowrap>|.cf_date($sr->{suspend_date}).' '.htmlescape($sr->{suspend_time})
        .qq|</td><td align=left>|.htmlescape($sr->{suspend_by})
        .qq|</td><td align=right>|.htmlescape($sr->{bandwidth})
        .qq|</td><td align=right>|.$fmt->($sr->{monthly_fee}).qq|</td></tr>|;
    }
    $sp_html .= qq|<tr><td colspan=7 align=right><b>Total Biaya Bulanan</b></td><td align=right><b>|.$fmt->($sp_total).qq|</b></td></tr>|;
    $sp_html .= qq|</table>|;
  }
  $form->{suspend_table} = $sp_html;

  # Tabel detail pelanggan aktif kembali (HTML).
  my $rs_html = '';
  if (@resumecust) {
    $rs_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=8 align=left style="padding:4px 2px;border-top:1px solid #999;border-bottom:1px solid #999">|.scalar(@resumecust).qq| pelanggan aktif kembali periode |.cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed}).qq|</th></tr>
  <tr><th align=left style="border-bottom:1px solid #999">Customer</th><th align=left style="border-bottom:1px solid #999">Address</th><th align=left style="border-bottom:1px solid #999">Site</th><th align=left style="border-bottom:1px solid #999">Salesperson</th><th align=center style="border-bottom:1px solid #999">Tanggal Aktif</th><th align=left style="border-bottom:1px solid #999">Oleh</th><th align=right style="border-bottom:1px solid #999">Paket (Mbps)</th><th align=right style="border-bottom:1px solid #999">Biaya Bulanan</th></tr>|;
    my $rs_total = 0;
    for my $rr (@resumecust) {
      $rs_total += $rr->{monthly_fee} || 0;
      my $nm = htmlescape($rr->{name});
      $nm .= ' / '.htmlescape($rr->{firstname}) if $rr->{firstname} && lc($rr->{firstname}) ne lc($rr->{name});
      $rs_html .= qq|<tr><td align=left>|.$nm
        .qq|</td><td align=left>|.htmlescape($rr->{address})
        .qq|</td><td align=left>|.htmlescape($rr->{site})
        .qq|</td><td align=left>|.htmlescape($rr->{salesperson})
        .qq|</td><td align=center nowrap>|.cf_date($rr->{aktif_date}).' '.htmlescape($rr->{aktif_time})
        .qq|</td><td align=left>|.htmlescape($rr->{aktif_by})
        .qq|</td><td align=right>|.htmlescape($rr->{bandwidth})
        .qq|</td><td align=right>|.$fmt->($rr->{monthly_fee}).qq|</td></tr>|;
    }
    $rs_html .= qq|<tr><td colspan=7 align=right><b>Total Biaya Bulanan</b></td><td align=right><b>|.$fmt->($rs_total).qq|</b></td></tr>|;
    $rs_html .= qq|</table>|;
  }
  $form->{resume_table} = $rs_html;

  # Tabel detail customer pindah paket (HTML).
  my $pk_html = '';
  if (@pkgcust) {
    $pk_html = qq|<table width=100% border=0 cellpadding=3 style="border-collapse:collapse; margin-bottom:10px">
  <tr><th colspan=11 align=left style="padding:4px 2px;border-top:1px solid #999;border-bottom:1px solid #999">|.scalar(@pkgcust).qq| customer pindah paket periode |.cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed}).qq|</th></tr>
  <tr><th align=left style="border-bottom:1px solid #999">Customer</th><th align=left style="border-bottom:1px solid #999">Address</th><th align=left style="border-bottom:1px solid #999">Site</th><th align=left style="border-bottom:1px solid #999">Salesperson</th><th align=center style="border-bottom:1px solid #999">Tanggal</th><th align=left style="border-bottom:1px solid #999">Paket Lama</th><th align=right style="border-bottom:1px solid #999">Biaya Lama</th><th align=left style="border-bottom:1px solid #999">Paket Baru</th><th align=right style="border-bottom:1px solid #999">Biaya Baru</th><th align=right style="border-bottom:1px solid #999">Selisih</th><th align=left style="border-bottom:1px solid #999">Oleh</th></tr>|;
    my ($pk_old, $pk_new) = (0, 0);
    for my $pr (@pkgcust) {
      my $of = $pr->{old_fee} || 0;
      my $nf = $pr->{new_fee} || 0;
      my $delta = $nf - $of;
      $pk_old += $of; $pk_new += $nf;
      my $color = $delta > 0 ? '#0a7d12' : ($delta < 0 ? '#c00' : '#555');
      my $nm = htmlescape($pr->{name});
      $nm .= ' / '.htmlescape($pr->{firstname}) if $pr->{firstname} && lc($pr->{firstname}) ne lc($pr->{name});
      $pk_html .= qq|<tr><td align=left>$nm</td><td align=left>|.htmlescape($pr->{address}).qq|</td><td align=left>|.htmlescape($pr->{site}).qq|</td><td align=left>|.htmlescape($pr->{salesperson}).qq|</td><td align=center nowrap>|.cf_date($pr->{changed_date}).' '.htmlescape($pr->{changed_time}).qq|</td><td align=left>|.htmlescape($pr->{old_part_desc}).qq|</td><td align=right>|.$fmt->($of).qq|</td><td align=left>|.htmlescape($pr->{new_part_desc}).qq|</td><td align=right>|.$fmt->($nf).qq|</td><td align=right><b style="color:$color">|.$fmt->($delta).qq|</b></td><td align=left>|.htmlescape($pr->{login}).qq|</td></tr>|;
    }
    $pk_html .= qq|<tr><td colspan=6 align=right><b>Total</b></td><td align=right><b>|.$fmt->($pk_old).qq|</b></td><td></td><td align=right><b>|.$fmt->($pk_new).qq|</b></td><td align=right><b>|.$fmt->($pk_new - $pk_old).qq|</b></td><td></td></tr>|;
    $pk_html .= qq|</table>|;
  }
  $form->{package_table} = $pk_html;

  # Ringkasan omset: pelanggan baru + aktif kembali - suspend + selisih pindah paket.
  my $nc_fee = 0; $nc_fee += $_->{monthly_fee} || 0 for @newcust;
  my $rs_fee = 0; $rs_fee += $_->{monthly_fee} || 0 for @resumecust;
  my $sp_fee = 0; $sp_fee += $_->{monthly_fee} || 0 for @suspcust;
  # Pindah paket: selisih biaya baru - lama ikut menentukan NAIK/TURUN.
  my $pk_fee = 0; $pk_fee += ($_->{new_fee} || 0) - ($_->{old_fee} || 0) for @pkgcust;
  my $net_fee = $nc_fee + $rs_fee - $sp_fee + $pk_fee;
  my $net_cnt = scalar(@newcust) + scalar(@resumecust) - scalar(@suspcust);
  my $net_label = $net_fee > 0 ? 'NAIK' : $net_fee < 0 ? 'TURUN' : 'TETAP';
  my $net_color = $net_fee >= 0 ? '#0a7d12' : '#c00';
  $form->{omset_summary} = qq|<p style="margin:6px 0"><b>Omset:</b> |
    .scalar(@newcust).qq| baru + |.scalar(@resumecust).qq| aktif kembali - |.scalar(@suspcust).qq| suspend = |.($net_cnt > 0 ? "+$net_cnt" : $net_cnt).qq| pelanggan; biaya bulanan |
    .$fmt->($nc_fee).' + '.$fmt->($rs_fee).' - '.$fmt->($sp_fee)
    .' '.($pk_fee < 0 ? '-' : '+').' '.$fmt->(abs($pk_fee)).' ('.scalar(@pkgcust).' pindah paket)'
    .' = <b>'.$fmt->($net_fee).qq|</b> (<b style="color:$net_color">$net_label</b>)</p>|;

  # ===== Bagian LaTeX =====
  my $tex_esc = sub { my $s = shift; $s = '' unless defined $s; $s =~ s/([&%\$#_{}])/\\$1/g; $s };

  # Ringkasan card: 3 pasang label/nilai per baris.
  my @card_pairs = (
    ['Revenue', $fmt->($d->{ar_omset})],
    ['Paid', $fmt->($d->{ar_paid})],
    ['Progress', $d->{ar_progress}],
    ['Outstanding AP', $fmt->($d->{outstanding_ap_acc})],
    ['Balancing', $fmt->($d->{balancing})],
  );
  my @card_lines;
  while (@card_pairs) {
    my @row;
    for (1 .. 3) {
      my $pr = shift @card_pairs;
      push @row, $pr ? ('\textbf{'.$tex_esc->($pr->[0]).'}', $tex_esc->($pr->[1])) : ('', '');
    }
    push @card_lines, join(' & ', @row).' \\\\';
  }
  $form->{cards_tex} = join("\n", @card_lines);

  my @gl_tex;
  for my $br (@{ $d->{bal_rows} }) {
    push @gl_tex, join(' & ', map { $tex_esc->($_) } ($br->{label}, $fmt->($br->{awal}), $fmt->($br->{masuk}), $fmt->($br->{keluar}), $fmt->($br->{akhir}))).' \\\\';
  }
  push @gl_tex, '\\hline';
  push @gl_tex, join(' & ', '', $fmt->($d->{tot_awal}), $fmt->($d->{tot_masuk}), $fmt->($d->{tot_keluar}), $fmt->($d->{tot_akhir})).' \\\\';
  $form->{gl_tex} = join("\n", @gl_tex);

  $form->{proj_tex} = join("\n",
    $tex_esc->($d->{proj_period_text}).' & Accrual & Cash \\\\',
    $tex_esc->($d->{proj_cust_label}).' & & \\\\',
    '\\hline',
    ' & '.$fmt->($d->{proj_total_acc}).' & '.$fmt->($d->{proj_total_1010}).' \\\\');

  my @dep_tex;
  for my $dd (@{ $d->{dep_rows} }) {
    my $akun = $dd->{acctdesc} || $dd->{accno} || '-';
    my $nm = ($dd->{dispdate} ? $dd->{dispdate}.' - ' : '').$dd->{name};
    push @dep_tex, join(' & ', map { $tex_esc->($_) } ($nm, $akun, $fmt->($dd->{deposit}))).' \\\\';
  }
  push @dep_tex, '\\hline';
  push @dep_tex, '\\multicolumn{2}{r}{} & '.$fmt->($d->{dep_total}).' \\\\';
  my @hr_dep_tex;
  if (@{ $d->{hr_dep_rows} || [] }) {
    push @hr_dep_tex, '\\textbf{Deposit Employee}\\\\';
    push @hr_dep_tex, '\\begin{tabular*}{\\textwidth}{@{\\extracolsep{\\fill}}llr@{}}';
    push @hr_dep_tex, '\\hline';
    for my $dd (@{ $d->{hr_dep_rows} }) {
      my $akun = $dd->{acctdesc} || $dd->{accno} || '-';
      my $nm = ($dd->{dispdate} ? $dd->{dispdate}.' - ' : '').$dd->{name};
      push @hr_dep_tex, join(' & ', map { $tex_esc->($_) } ($nm, $akun, $fmt->($dd->{deposit}))).' \\\\';
    }
    push @hr_dep_tex, '\\hline';
    push @hr_dep_tex, '\\multicolumn{2}{r}{} & '.$fmt->($d->{hr_dep_total}).' \\\\';
    push @hr_dep_tex, '\\end{tabular*}';
  }
  $form->{hr_dep_tex} = join("\n", @hr_dep_tex);
  $form->{dep_tex} = join("\n", @dep_tex);

  $form->{status_tex} = $tex_esc->($d->{period_text}.'  Status: '.$d->{status_live}.' ('.$fmt->($d->{diff_live}).')  GL: '.$fmt->($d->{book_live}).'  Fisik: '.$fmt->($d->{actual_total}).'  Oleh: '.$d->{entered_by});

  my @per_tex;
  for my $row (@sum_rows) {
    my @tv;
    for my $c (@$pcols) {
      my $v = '';
      if    ($c->[0] eq 'periode')   { $v = cf_date($row->{sd}).' - '.cf_date($row->{ed}) }
      elsif ($c->[0] eq 'revenue')   { $v = $fmt->($row->{revenue}) }
      elsif ($c->[0] eq 'paid')      { $v = $fmt->($row->{paid}) }
      elsif ($c->[0] eq 'progress')  { $v = sprintf('%.2f%%', $row->{progress} || 0) }
      elsif ($c->[0] eq 'newcust')   { $v = $row->{newcust} }
      elsif ($c->[0] eq 'suspend')   { $v = $row->{suspend} }
      elsif ($c->[0] eq 'resume')    { $v = $row->{resume} }
      elsif ($c->[0] eq 'ap')        { $v = $fmt->($row->{out_ap}) }
      elsif ($c->[0] eq 'deposit')   { $v = $fmt->($row->{deposit_total}) }
      elsif ($c->[0] eq 'acc')       { $v = $fmt->($row->{proj_acc}) }
      elsif ($c->[0] eq 'cash')      { $v = $fmt->($row->{proj_cash}) }
      elsif ($c->[0] eq 'balancing') { $v = $fmt->($row->{balancing}) }
      elsif ($c->[0] eq 'gl')        { $v = $fmt->($row->{gl_total}) }
      elsif ($c->[0] eq 'oleh')      { $v = ($row->{saved_by} || '').' ('.($row->{auto} ? 'otomatis' : 'manual').')' }
      elsif ($c->[0] eq 'saved')     { $v = $row->{saved} || '' }
      push @tv, $tex_esc->($v);
    }
    push @per_tex, join(' & ', @tv).' \\\\ \\hline';
  }
  $form->{period_tex} = join("\n", @per_tex);
  $form->{period_headers_tex} = join(' & ', map { '\textbf{'.$tex_esc->($_->[1]).'}' } @$pcols);
  my %colwidth = (periode => 'p{2.6cm}', oleh => 'p{2.2cm}', saved => 'p{1.7cm}');
  $form->{period_colspec} = join('', map { $numalign{$_->[0]} ? 'r' : ($colwidth{$_->[0]} || 'l') } @$pcols);

  # Tabel detail pelanggan baru (LaTeX).
  my $nc_tex = '';
  if (@newcust) {
    my @th = ('Customer', 'Address', 'Site', 'Salesperson', 'Biaya Registrasi',
              'Tanggal Registrasi', 'Oleh', 'Paket (Mbps)', 'Biaya Bulanan');
    my @nc_rows;
    my $nc_total = 0;
    for my $nr (@newcust) {
      $nc_total += $nr->{monthly_fee} || 0;
      my $nm = $nr->{name} || '';
      $nm .= ' / '.$nr->{firstname} if $nr->{firstname} && lc($nr->{firstname}) ne lc($nr->{name});
      push @nc_rows, join(' & ', (
        map { $tex_esc->($_) } (
          $nm, $nr->{address} || '', $nr->{site} || '', $nr->{salesperson} || ''),
        '\\hfill '.$fmt->($nr->{registration_fee}),
        '\\hfill '.cf_date($nr->{registrationdate}),
        $tex_esc->($nr->{created_by} || ''),
        '\\hfill '.($nr->{bandwidth} || ''),
        '\\hfill '.$fmt->($nr->{monthly_fee}))).' \\\\';
    }
    $nc_tex = '\vspace{3mm}'."\n"
      .'\\begin{longtable}{p{2.6cm}p{2.9cm}p{1cm}p{2.1cm}p{1.8cm}p{1.8cm}p{1.8cm}p{1.4cm}p{1.6cm}}'."\n"
      .'\\multicolumn{9}{l}{\\textbf{'.scalar(@newcust).' pelanggan baru periode '.$tex_esc->(cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed})).'}}'."\\\\[1mm]\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endfirsthead'."\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endhead'."\n"
      .join("\n", @nc_rows)."\n"
      .'\\hline'."\n"
      .'\\multicolumn{8}{r}{\\textbf{Total Biaya Bulanan}} & \\hfill '.$fmt->($nc_total).' \\\\'."\n"
      .'\\end{longtable}'."\n";
  }
  $form->{newcust_tex} = $nc_tex;

  # Tabel detail pelanggan suspend (LaTeX).
  my $sp_tex = '';
  if (@suspcust) {
    my @th = ('Customer', 'Address', 'Site', 'Salesperson', 'Tanggal Suspend',
              'Oleh', 'Paket (Mbps)', 'Biaya Bulanan');
    my @sp_rows;
    my $sp_total = 0;
    for my $sr (@suspcust) {
      $sp_total += $sr->{monthly_fee} || 0;
      my $nm = $sr->{name} || '';
      $nm .= ' / '.$sr->{firstname} if $sr->{firstname} && lc($sr->{firstname}) ne lc($sr->{name});
      push @sp_rows, join(' & ', map { $tex_esc->($_) } (
        $nm, $sr->{address} || '', $sr->{site} || '', $sr->{salesperson} || '',
        cf_date($sr->{suspend_date}).' '.($sr->{suspend_time} || ''),
        $sr->{suspend_by} || '', $sr->{bandwidth} || '',
        $fmt->($sr->{monthly_fee}))).' \\\\';
    }
    $sp_tex = '\vspace{3mm}'."\n"
      .'\\begin{longtable}{p{2.8cm}p{3.2cm}p{1cm}p{2.1cm}p{2.4cm}p{1.9cm}p{1.4cm}r}'."\n"
      .'\\multicolumn{8}{l}{\\textbf{'.scalar(@suspcust).' pelanggan suspend periode '.$tex_esc->(cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed})).'}}'."\\\\[1mm]\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endfirsthead'."\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endhead'."\n"
      .join("\n", @sp_rows)."\n"
      .'\\hline'."\n"
      .'\\multicolumn{7}{r}{\\textbf{Total Biaya Bulanan}} & '.$fmt->($sp_total).' \\\\'."\n"
      .'\\end{longtable}'."\n";
  }
  $form->{suspend_tex} = $sp_tex;

  # Tabel detail pelanggan aktif kembali (LaTeX).
  my $rs_tex = '';
  if (@resumecust) {
    my @th = ('Customer', 'Address', 'Site', 'Salesperson', 'Tanggal Aktif',
              'Oleh', 'Paket (Mbps)', 'Biaya Bulanan');
    my @rs_rows;
    my $rs_total = 0;
    for my $rr (@resumecust) {
      $rs_total += $rr->{monthly_fee} || 0;
      my $nm = $rr->{name} || '';
      $nm .= ' / '.$rr->{firstname} if $rr->{firstname} && lc($rr->{firstname}) ne lc($rr->{name});
      push @rs_rows, join(' & ', map { $tex_esc->($_) } (
        $nm, $rr->{address} || '', $rr->{site} || '', $rr->{salesperson} || '',
        cf_date($rr->{aktif_date}).' '.($rr->{aktif_time} || ''),
        $rr->{aktif_by} || '', $rr->{bandwidth} || '',
        $fmt->($rr->{monthly_fee}))).' \\\\';
    }
    $rs_tex = '\vspace{3mm}'."\n"
      .'\\begin{longtable}{p{2.8cm}p{3.2cm}p{1cm}p{2.1cm}p{2.4cm}p{1.9cm}p{1.4cm}r}'."\n"
      .'\\multicolumn{8}{l}{\\textbf{'.scalar(@resumecust).' pelanggan aktif kembali periode '.$tex_esc->(cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed})).'}}'."\\\\[1mm]\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endfirsthead'."\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endhead'."\n"
      .join("\n", @rs_rows)."\n"
      .'\\hline'."\n"
      .'\\multicolumn{7}{r}{\\textbf{Total Biaya Bulanan}} & '.$fmt->($rs_total).' \\\\'."\n"
      .'\\end{longtable}'."\n";
  }
  $form->{resume_tex} = $rs_tex;

  # Tabel detail customer pindah paket (LaTeX).
  my $pk_tex = '';
  if (@pkgcust) {
    my @th = ('Customer', 'Tanggal', 'Paket Lama',
              '\\hfill Biaya Lama', 'Paket Baru', '\\hfill Biaya Baru',
              '\\hfill Selisih', 'Oleh');
    my @pk_rows;
    my ($pk_old, $pk_new) = (0, 0);
    for my $pr (@pkgcust) {
      my $of = $pr->{old_fee} || 0;
      my $nf = $pr->{new_fee} || 0;
      $pk_old += $of; $pk_new += $nf;
      my $nm = $pr->{name} || '';
      $nm .= ' / '.$pr->{firstname} if $pr->{firstname} && lc($pr->{firstname}) ne lc($pr->{name});
      push @pk_rows, join(' & ', (
        $tex_esc->($nm),
        $tex_esc->(cf_date($pr->{changed_date}).' '.($pr->{changed_time} || '')),
        $tex_esc->($pr->{old_part_desc} || ''), '\\hfill '.$fmt->($of),
        $tex_esc->($pr->{new_part_desc} || ''), '\\hfill '.$fmt->($nf),
        '\\hfill '.$fmt->($nf - $of), $tex_esc->($pr->{login} || ''))).' \\\\';
    }
    $pk_tex = '\vspace{3mm}'."\n"
      .'{\\footnotesize\\setlength{\\tabcolsep}{2pt}'."\n"
      .'\\begin{longtable}{@{}p{2.8cm}p{2.1cm}p{2.5cm}p{2.3cm}p{2.5cm}p{2.3cm}p{2.0cm}p{1.5cm}@{}}'."\n"
      .'\\multicolumn{8}{l}{\\textbf{'.scalar(@pkgcust).' customer pindah paket periode '.$tex_esc->(cf_date($sel->{sd}).' s/d '.cf_date($sel->{ed})).'}}'."\\\\[1mm]\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endfirsthead'."\n"
      .'\\hline'."\n"
      .join(' & ', map { '\\textbf{'.$tex_esc->($_).'}' } @th).' \\\\ \\hline'."\n"
      .'\\endhead'."\n"
      .join("\n", @pk_rows)."\n"
      .'\\hline'."\n"
      .'\\multicolumn{3}{r}{\\textbf{Total}} & \\hfill '.$fmt->($pk_old).' & & \\hfill '.$fmt->($pk_new).' & \\hfill '.$fmt->($pk_new - $pk_old).' \\\\'."\n"
      .'\\end{longtable}'."\n"
      .'}'."\n";
  }
  $form->{package_tex} = $pk_tex;

  # Ringkasan omset (nilai dihitung di bagian HTML).
  $form->{omset_tex} = '\vspace{2mm}'."\n"
    .'\\textbf{Omset:} '.scalar(@newcust).' baru + '.scalar(@resumecust).' aktif kembali - '.scalar(@suspcust).' suspend = '.($net_cnt > 0 ? "+$net_cnt" : $net_cnt).' pelanggan; biaya bulanan '
    .$fmt->($nc_fee).' + '.$fmt->($rs_fee).' - '.$fmt->($sp_fee)
    .' '.($pk_fee < 0 ? '-' : '+').' '.$fmt->(abs($pk_fee)).' ('.scalar(@pkgcust).' pindah paket)'
    .' = \\textbf{'.$fmt->($net_fee).'} ('.$net_label.')'."\n";

  $form->{dateprinted} = 'Dicetak: '.$form->current_date(\%myconfig);
  $form->{currency_note} = $form->{defaultcurrency} || 'IDR';

  # Logo untuk PDF (LaTeX berjalan di folder users/, jadi pakai path absolut).
  require Cwd;
  my $logo = "";
  for my $ext (qw(png eps)) {
    my $f = "templates/$myconfig{templates}/logo.$ext";
    if (-f $f) { $logo = Cwd::getcwd()."/$f"; last; }
  }
  $form->{logopath} = $logo;

  # Template dipilih seperti invoice: .html untuk layar, .tex untuk PDF.
  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{IN} = "laporan_bulanan.$form->{format}";
  $form->{IN} =~ s/pdf$/tex/;
  $form->{fileid} = "laporan_bulanan";

  my $pdf_out;
  if ($form->{format} eq 'pdf') {
    $pdf_out = "$userspath/lapbul_$$_$seq.pdf";
    unlink $pdf_out;
    $form->{OUT} = ">$pdf_out";
  }

  # Laporan ini memakai pdflatex agar orientasi landscape & logo PNG berlaku.
  $form->parse_template(\%myconfig, $userspath, 0, 0);

  push @pdf_files, $pdf_out if $pdf_out;
  }

  $dbh->disconnect;

  if ($form->{format} eq 'pdf') {
    my $cat = (@pdf_files > 1)
      ? 'pdftk '.join(' ', @pdf_files).' cat output -'
      : 'cat '.$pdf_files[0];

    if ($form->{media} ne 'screen') {
      system("$cat | lp -d EpsonL210 >/dev/null");
      my $print_rc = $?;
      my $p_url = $form->escape($form->{path}, 1);
      my $lg_url = $form->escape($form->{login}, 1);
      my $k = 0;
      my $list = '';
      for my $row (@sum_rows) {
        $k++; $k %= 2;
        $list .= qq|<tr class=listrow$k><td nowrap>|.htmlescape(cf_date($row->{sd}).' - '.cf_date($row->{ed})).qq|</td><td align=right>|.$fmt->($row->{revenue}).qq|</td><td align=right>|.$fmt->($row->{paid}).qq|</td><td align=right>|.$fmt->($row->{deposit_total}).qq|</td><td align=right>|.$fmt->($row->{gl_total}).qq|</td></tr>|;
      }
      my $status = ($print_rc >> 8)
        ? '<b style="color:#c00">Gagal mengirim ke printer.</b>'
        : '<b style="color:#0a7d12">Document Printed</b>';
      $form->header;
      print qq|<body>
<table width=100%><tr><th class=listtop>Cetak Laporan Bulanan</th></tr></table>
<p>$status</p>
<table width=100% border=0 cellpadding=2>
  <tr class=listheading><th align=left>Periode</th><th align=right>Revenue</th><th align=right>Paid</th><th align=right>Deposit</th><th align=right>GL Total</th></tr>
  $list
</table>
<p><a href="$form->{script}?action=laporan_bulanan&path=$p_url&login=$lg_url"><input class=submit type=button value="Kembali"></a></p>
</body></html>|;
    } else {
      print qq|Content-Type: application/pdf\nContent-Disposition: inline; filename=laporan_bulanan.pdf\n\n|;
      system($cat);
    }
    unlink @pdf_files;
  }
}

sub _overpay_underpay_section {
  my ($dbh, $type, $mode) = @_;  # mode: 'over' or 'under'

  my $table     = ($type eq 'ap') ? 'ap' : 'ar';
  my $idfield   = ($type eq 'ap') ? 'vendor_id' : 'customer_id';
  my $vc        = ($type eq 'ap') ? 'vendor' : 'customer';
  my $vc_label  = ($type eq 'ap') ? 'Supplier' : 'Pelanggan';
  my $type_label= ($type eq 'ap') ? 'AP (supplier)' : 'AR (pelanggan)';
  my $title     = ($mode eq 'over') ? "Kelebihan Pembayaran $type_label" : "Kekurangan Pembayaran $type_label";
  my $color     = ($mode eq 'over') ? '#0a7d12' : '#c00';
  my $col_label = ($mode eq 'over') ? 'Lebih Bayar' : 'Kurang Bayar';
  my $where_cond = ($mode eq 'over') ? "t.amount > 0 AND t.paid > t.amount" : "t.amount > 0 AND t.paid > 0 AND t.paid < t.amount";

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);

  # Sama seperti Cash -> Receipts: bagian AR pada halaman Lacak Kelebihan
  # Bayar dan Lacak Kekurangan Bayar menampilkan
  # Address | Site | Salesperson. Bagian AP sengaja tidak diubah.
  my $show_extra = ($type eq 'ar') ? 1 : 0;
  my ($extra_fields, $extra_join) = ('', '');
  if ($show_extra) {
    $extra_fields = ", concat_ws(', ', NULLIF(addr.address1, ''), NULLIF(addr.address2, ''), NULLIF(addr.city, ''), NULLIF(addr.state, ''), NULLIF(addr.zipcode, ''), NULLIF(addr.country, '')) AS address, vc.site, COALESCE(emp.name, cemp.name) AS salesperson";
    $extra_join = qq| LEFT JOIN address addr ON (addr.trans_id = vc.id)
                      LEFT JOIN employee emp ON (emp.id = t.employee_id)
                      LEFT JOIN employee cemp ON (cemp.id = vc.employee_id)|;
  }

  my $sth = $dbh->prepare(qq|SELECT t.id, t.invnumber, t.transdate, t.amount, t.paid, t.invoice, vc.name AS vc_name$extra_fields
                             FROM $table t JOIN $vc vc ON (vc.id = t.$idfield)$extra_join
                             WHERE t.approved = '1' AND $where_cond
                             ORDER BY t.transdate DESC, t.id DESC|);
  $sth->execute || $form->dberror('SELECT '.$mode.'pay');

  my $rows = '';
  my $total = 0;
  my $i = 0;
  while (my $r = $sth->fetchrow_hashref) {
    $i++; $i %= 2;
    my $val = ($mode eq 'over') ? ($r->{paid} - $r->{amount}) : ($r->{amount} - $r->{paid});
    $total += $val;
    my $is_inv = ($r->{invoice} && $r->{invoice} ne '0' && $r->{invoice} ne 'f') ? 1 : 0;
    my $emod = ($type eq 'ap') ? ($is_inv ? 'ir.pl' : 'ap.pl') : ($is_inv ? 'is.pl' : 'ar.pl');
    my $extra_cells = '';
    if ($show_extra) {
      $extra_cells = qq|
        <td>|.htmlescape($r->{address} || '').qq|</td>
        <td>|.htmlescape($r->{site} || '').qq|</td>
        <td>|.htmlescape($r->{salesperson} || '').qq|</td>|;
    }
    $rows .= qq|
      <tr class=listrow$i>
        <td>|.htmlescape(cf_date($form->datetonum(\%myconfig, $r->{transdate}))).qq|</td>
        <td><a href="$emod?action=edit&id=|.$r->{id}.qq|&path=$p&login=$lg">|.htmlescape($r->{invnumber}).qq|</a></td>
        <td>|.htmlescape($r->{vc_name}).qq|</td>|;
    $rows .= $extra_cells if $show_extra;
    $rows .= qq|
        <td align=right>|.&{$fmt}($r->{amount}).qq|</td>
        <td align=right>|.&{$fmt}($r->{paid}).qq|</td>
        <td align=right><b style="color:$color">|.&{$fmt}($val).qq|</b></td>
      </tr>|;
  }
  $sth->finish;

  my $colspan = $show_extra ? 9 : 6;
  $rows = $rows || qq|<tr class=listrow1><td colspan=$colspan>Tidak ada data.</td></tr>|;

  my $colgroup = $show_extra
    ? '<colgroup><col style="width:10%"><col style="width:11%"><col style="width:13%"><col style="width:20%"><col style="width:11%"><col style="width:11%"><col style="width:8%"><col style="width:8%"><col style="width:8%"></colgroup>'
    : '<colgroup><col style="width:19%"><col style="width:16%"><col style="width:27%"><col style="width:12%"><col style="width:13%"><col style="width:13%"></colgroup>';
  my $extra_head = $show_extra
    ? '<th class=listheading align=left>Address</th><th class=listheading align=left>Site</th><th class=listheading align=left>Salesperson</th>'
    : '';

  return qq|<table width=100%><tr><th class=listtop>$title</th></tr><tr height="5"></tr></table>
<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  $colgroup
  <tr class=listheading><th class=listheading align=left>Tanggal</th><th class=listheading align=left>No Invoice</th><th class=listheading align=left>$vc_label</th>$extra_head<th class=listheading align=right>Invoice</th><th class=listheading align=right>Dibayar</th><th class=listheading align=right>$col_label</th></tr>
  $rows
  <tr class=listtotal><td class=listtotal colspan=$colspan align=right><b style="color:#fff">|.&{$fmt}($total).qq|</b></td></tr>
</table>|;
}

sub overpay {
  my $type = lc($form->{type} || 'ar');
  $form->{title} = 'CashFlow - Kelebihan Pembayaran';
  my $dbh = $form->dbconnect(\%myconfig);
  my $body = '';
  if ($type eq 'all') {
    $body .= &_overpay_underpay_section($dbh, 'ar', 'over');
    $body .= "<table><tr height='8'></tr></table>\n";
    $body .= &_overpay_underpay_section($dbh, 'ap', 'over');
  } else {
    $body .= &_overpay_underpay_section($dbh, $type, 'over');
  }
  $dbh->disconnect;
  my $recon_id = int($form->{recon_id} || $form->{id} || 0);
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $back_btn = qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="Kembali"></a>|;
  my $alt_btn = qq|<a href="$form->{script}?action=underpay&type=all|.($recon_id?"&recon_id=$recon_id":'').qq|&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kekurangan Bayar"></a>|;
  $form->header;
  print qq|<body>$body<p>$back_btn $alt_btn</body></html>|;
}

sub underpay {
  my $type = lc($form->{type} || 'ar');
  $form->{title} = 'CashFlow - Kekurangan Pembayaran';
  my $dbh = $form->dbconnect(\%myconfig);
  my $body = '';
  if ($type eq 'all') {
    $body .= &_overpay_underpay_section($dbh, 'ar', 'under');
    $body .= "<table><tr height='8'></tr></table>\n";
    $body .= &_overpay_underpay_section($dbh, 'ap', 'under');
  } else {
    $body .= &_overpay_underpay_section($dbh, $type, 'under');
  }
  $dbh->disconnect;
  my $recon_id = int($form->{recon_id} || $form->{id} || 0);
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $back_btn = qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="Kembali"></a>|;
  my $alt_btn = qq|<a href="$form->{script}?action=overpay&type=all|.($recon_id?"&recon_id=$recon_id":'').qq|&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kelebihan Pembayaran"></a>|;
  $form->header;
  print qq|<body>$body<p>$back_btn $alt_btn</body></html>|;
}


sub payment_errors {

  $form->{title} = 'Cash - Payment Errors';
  my $dbh = $form->dbconnect(\%myconfig);

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);

  my @rows;

  for my $type (qw(ar ap)) {
    for my $mode (qw(over under)) {
      my $table    = ($type eq 'ap') ? 'ap' : 'ar';
      my $idfield  = ($type eq 'ap') ? 'vendor_id' : 'customer_id';
      my $vc       = ($type eq 'ap') ? 'vendor' : 'customer';
      my $type_lbl = ($type eq 'ap') ? 'AP' : 'AR';
      my $where_cond = ($mode eq 'over')
        ? "t.amount > 0 AND t.paid > t.amount"
        : "t.amount > 0 AND t.paid > 0 AND t.paid < t.amount";

      my ($extra_fields, $extra_join) = ('', '');
      if ($type eq 'ar') {
        $extra_fields = ", concat_ws(', ', NULLIF(addr.address1, ''), NULLIF(addr.address2, ''), NULLIF(addr.city, ''), NULLIF(addr.state, ''), NULLIF(addr.zipcode, ''), NULLIF(addr.country, '')) AS address, vc.site, COALESCE(emp.name, cemp.name) AS salesperson";
        $extra_join = qq| LEFT JOIN address addr ON (addr.trans_id = vc.id)
                          LEFT JOIN employee emp ON (emp.id = t.employee_id)
                          LEFT JOIN employee cemp ON (cemp.id = vc.employee_id)|;
      }

      my $sth = $dbh->prepare(qq|
        SELECT t.id, t.invnumber, t.transdate, t.amount, t.paid, t.invoice,
               vc.name AS vc_name$extra_fields
          FROM $table t
          JOIN $vc vc ON (vc.id = t.$idfield)$extra_join
         WHERE t.approved = '1' AND $where_cond
         ORDER BY t.transdate DESC, t.id DESC|);
      $sth->execute || $form->dberror('SELECT payment_errors');

      while (my $r = $sth->fetchrow_hashref) {
        my $diff = ($mode eq 'over') ? ($r->{paid} - $r->{amount}) : ($r->{amount} - $r->{paid});
        push @rows, {
          transdate   => $r->{transdate},
          invnumber   => $r->{invnumber},
          id          => $r->{id},
          invoice     => $r->{invoice},
          type        => $type_lbl,
          name        => $r->{vc_name},
          address     => $r->{address} || '',
          site        => $r->{site} || '',
          salesperson => $r->{salesperson} || '',
          amount      => $r->{amount},
          paid        => $r->{paid},
          diff        => $diff,
          mode        => $mode,
        };
      }
      $sth->finish;
    }
  }

  $dbh->disconnect;

  # Urutkan: underpayment dulu, lalu overpayment, lalu tanggal desc
  @rows = sort {
    ($a->{mode} cmp $b->{mode}) || ($b->{transdate} cmp $a->{transdate}) || ($b->{id} <=> $a->{id})
  } @rows;

  my $rows_html = '';
  my $i = 0;
  my ($total_under, $total_over) = (0, 0);
  for my $r (@rows) {
    $i++; $i %= 2;
    my $is_inv = ($r->{invoice} && $r->{invoice} ne '0' && $r->{invoice} ne 'f') ? 1 : 0;
    my $emod = ($r->{type} eq 'AP')
      ? ($is_inv ? 'ir.pl' : 'ap.pl')
      : ($is_inv ? 'is.pl' : 'ar.pl');
    my $status = ($r->{mode} eq 'over')
      ? '<b style="color:#0a7d12">Lebih</b>'
      : '<b style="color:#c00">Kurang</b>';
    my $diff_color = ($r->{mode} eq 'over') ? '#0a7d12' : '#c00';
    if ($r->{mode} eq 'over') { $total_over += $r->{diff} } else { $total_under += $r->{diff} }

    $rows_html .= qq|
      <tr class=listrow$i>
        <td>|.htmlescape(cf_date($form->datetonum(\%myconfig, $r->{transdate}))).qq|</td>
        <td><a href="$emod?action=edit&id=$r->{id}&path=$p&login=$lg">|.htmlescape($r->{invnumber}).qq|</a></td>
        <td>|.htmlescape($r->{type}).qq|</td>
        <td>|.htmlescape($r->{name}).qq|</td>
        <td>|.htmlescape($r->{address}).qq|</td>
        <td>|.htmlescape($r->{site}).qq|</td>
        <td>|.htmlescape($r->{salesperson}).qq|</td>
        <td align=right>|.&{$fmt}($r->{amount}).qq|</td>
        <td align=right>|.&{$fmt}($r->{paid}).qq|</td>
        <td>$status</td>
        <td align=right><b style="color:$diff_color">|.&{$fmt}($r->{diff}).qq|</b></td>
      </tr>|;
  }

  $rows_html = qq|<tr class=listrow1><td colspan=11>Tidak ada kesalahan pembayaran.</td></tr>| unless @rows;

  my $total_html = qq|
    <tr class=listtotal>
      <td class=listtotal colspan=9 align=right><b>Total Kekurangan / Kelebihan</b></td>
      <td class=listtotal>&nbsp;</td>
      <td class=listtotal align=right><b style="color:#fff">|.&{$fmt}($total_under).qq|</b> / <b style="color:#fff">|.&{$fmt}($total_over).qq|</b></td>
    </tr>|;

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>Cash - Reports - Payment Errors</th></tr>
  <tr height="5"></tr>
</table>

<p style="margin:4pt 0">Menampilkan transaksi AR/AP yang <b>sudah dibayar</b> tetapi memiliki <b style="color:#c00">kekurangan bayar</b> (underpayment) atau <b style="color:#0a7d12">kelebihan bayar</b> (overpayment). Invoice yang belum dibayar (outstanding) tidak ditampilkan.</p>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup>
    <col style="width:8%"><col style="width:9%"><col style="width:4%"><col style="width:12%">
    <col style="width:16%"><col style="width:8%"><col style="width:9%">
    <col style="width:8%"><col style="width:8%"><col style="width:10%"><col style="width:8%">
  </colgroup>
  <tr class=listheading>
    <th class=listheading align=left>Tanggal</th>
    <th class=listheading align=left>No Invoice</th>
    <th class=listheading align=left>Tipe</th>
    <th class=listheading align=left>Nama</th>
    <th class=listheading align=left>Address</th>
    <th class=listheading align=left>Site</th>
    <th class=listheading align=left>Salesperson</th>
    <th class=listheading align=right>Invoice</th>
    <th class=listheading align=right>Dibayar</th>
    <th class=listheading align=left>Status</th>
    <th class=listheading align=right>Selisih</th>
  </tr>
  $rows_html
  $total_html
</table>
</body>
</html>
|;
}



1;
# end of main
