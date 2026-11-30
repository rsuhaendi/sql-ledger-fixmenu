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

sub period_start {
  # Siklus tagih: cutoff 16 s.d. 15 bulan berikutnya
  my ($rdnum) = @_;
  my $y = int(substr($rdnum, 0, 4));
  my $m = int(substr($rdnum, 4, 2));
  require Time::Local;
  my $cutoff = sub {
    my ($yy, $mm) = @_;
    my $d = 16;
    if ((gmtime(Time::Local::timegm(0, 0, 0, 16, $mm - 1, $yy)))[6] == 0) {
      $d = 15;
    }
    return sprintf('%04d%02d%02d', $yy, $mm, $d);
  };
  my $start = $cutoff->($y, $m);
  if ($rdnum lt $start) {
    my ($py, $pm) = ($m == 1) ? ($y - 1, 12) : ($y, $m - 1);
    $start = $cutoff->($py, $pm);
  }
  return $start;
}

sub period_end {
  my ($rdnum) = @_;
  my $start = &period_start($rdnum);
  my $y = int(substr($start, 0, 4));
  my $m = int(substr($start, 4, 2));
  my ($ey, $em) = ($m == 12) ? ($y + 1, 1) : ($y, $m + 1);
  require Time::Local;
  my $d = 15;
  if ((gmtime(Time::Local::timegm(0, 0, 0, 15, $em - 1, $ey)))[6] == 0) {
    $d = 14;
  }
  return sprintf('%04d%02d%02d', $ey, $em, $d);
}

sub fmt_ymd {
  my ($n) = @_;
  return "$1-$2-$3" if $n =~ /^(\d{4})(\d{2})(\d{2})$/;
  return $n;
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

sub save {

  $form->{title} = 'CashFlow - Hasil';

  $form->error('Akun tidak valid!') unless is_fisik($form->{accno});
  my $accno = $FISIK_ACCNO;
  my $is_cash = 1;
  my $desc = $FISIK_DESC;
  my $cmp = compare_accno($accno);

  my $date_num = $form->datetonum(\%myconfig, $form->{recondate});
  $form->isblank('recondate', $locale->text('Tanggal wajib diisi!')) unless $date_num;
  my $date_sql = sql_date($date_num);

  # Simpan hanya boleh terjadi setelah tombol Edit dibuka dan ada jumlah
  # yang benar-benar diisi. Mencegah simpan tidak sengaja menjadi 0 semua.
  $form->error('Buka kolom isian dulu dengan tombol Edit!')
    unless int($form->{editmode} || 0) == 1;
  my $filled = 0;
  for my $i (0 .. $#DENOMS) {
    my $v = $form->{"qty_$i"};
    $filled++ if defined($v) && $v ne '';
  }
  $form->error('Isi jumlah uang fisik dulu sebelum menyimpan!') unless $filled;

  my $dbh = $form->dbconnect(\%myconfig);

  my $edit_id = int($form->{id} || 0);
  if ($edit_id) {
    my $exists = $dbh->selectrow_array(qq|SELECT id FROM cash_recon WHERE id = $edit_id|);
    if (!$exists) { $dbh->disconnect; $form->error("Data rekonsiliasi #$edit_id tidak ditemukan!") }

    my $actual = 0;
    my @denom_rows;
    if ($is_cash) {
      for my $i (0 .. $#DENOMS) {
        my ($label, $denom) = @{ $DENOMS[$i] };
        my $qty = int($form->{"qty_$i"} || 0);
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
    my $q = qq|UPDATE cash_recon SET recon_date = date '$date_sql', chart_id = $chart_id,
               accno = '|.sqlesc($accno).qq|', account_desc = '|.sqlesc($desc).qq|',
               book_balance = $book, actual_total = $actual, selisih = $diff, status = '$status',
               note = '|.sqlesc($form->{note}).qq|', entered_by = '|.sqlesc($form->{login}).qq|', created_at = now()
               WHERE id = $edit_id|;
    $ok &&= $dbh->do($q);
    $ok &&= $dbh->do(qq|DELETE FROM cash_recon_denom WHERE recon_id = $edit_id|);
    if ($ok && $is_cash) {
      for my $row (@denom_rows) {
        my ($label, $denom, $qty, $amount) = @$row;
        $ok &&= $dbh->do(qq|INSERT INTO cash_recon_denom (recon_id, label, denomination, qty, amount)
                             VALUES ($edit_id, '|.sqlesc($label).qq|', $denom, $qty, $amount)|);
      }
    }
    if ($ok) { $dbh->commit } else { $dbh->rollback; $dbh->disconnect; $form->dberror($q) }
    $dbh->disconnect;
    $form->{id} = $edit_id;
    &view;
    return;
  }

  # INSERT baru
  my $actual = 0;
  my @denom_rows;
  if ($is_cash) {
    for my $i (0 .. $#DENOMS) {
      my ($label, $denom) = @{ $DENOMS[$i] };
      my $qty = int($form->{"qty_$i"} || 0);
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
  if ($form->{id}) {
    # Setelah simpan, kolom jumlah sengaja dikirim kosong oleh view().
  }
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
  my $period_start = $form->format_date($myconfig{dateformat}, $period_start_num);
  my $period_end   = $form->format_date($myconfig{dateformat}, $period_end_num);
  my $period_text  = "Periode $period_start s/d $period_end";

  my $is_fisik_row = is_fisik($r->{accno});
  my $book_label   = $is_fisik_row ? '1015 Kas Rupiah' : "$r->{accno} $r->{account_desc}";
  my $actual_label = $is_fisik_row ? 'Kas Aktual' : "Saldo Aktual $r->{accno} $r->{account_desc}";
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
  for my $a (sort { $a->{accno} <=> $b->{accno} } @VIEW_ACCOUNTS) {
    my $b = period_balance($dbh, $a->{accno}, $r->{rdnum}) || {};
    my $awal = $b->{saldo_awal} || 0;
    my $masuk = $b->{pemasukan} || 0;
    my $keluar = $b->{pengeluaran} || 0;
    push @bal_rows, { label => $a->{label}, awal => $awal, masuk => $masuk, keluar => $keluar, akhir => $awal + $masuk - $keluar };
  }

  my ($tot_awal, $tot_masuk, $tot_keluar, $tot_akhir) = (0, 0, 0, 0);
  for my $br (@bal_rows) {
    $tot_awal += $br->{awal}; $tot_masuk += $br->{masuk};
    $tot_keluar += $br->{keluar}; $tot_akhir += $br->{akhir};
  }

  # Outstanding AR & AP
  my ($outstanding_ar, $ar_total, $ar_paid) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.amount - a.paid), 0), COALESCE(SUM(a.amount), 0), COALESCE(SUM(a.paid), 0)
    FROM ar a JOIN customer c ON (c.id = a.customer_id)
    WHERE a.approved = '1' AND a.paid != a.amount
      AND (c.isp_status IS NULL OR c.isp_status != 'Suspend')|);
  my $outstanding_ap = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(amount - paid), 0) FROM ap WHERE approved = '1' AND paid != amount|);
  my $over_ar = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(paid - amount), 0) FROM ar WHERE approved = '1' AND amount > 0 AND paid > amount|);
  my $over_ap = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(paid - amount), 0) FROM ap WHERE approved = '1' AND amount > 0 AND paid > amount|);
  my $period_start_sql = sql_date(period_start($r->{rdnum}));
  my $period_end_sql   = sql_date(period_end($r->{rdnum}));
  my $ar_omset = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(amount), 0) FROM ar WHERE approved = '1'
    AND transdate >= date '$period_start_sql' AND transdate <= date '$period_end_sql'|);

  # Ringkasan pelanggan aktif/suspend
  my $cs_total  = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer|) || 0;
  my $cs_susp   = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer WHERE isp_status = 'Suspend'|) || 0;
  my $cs_active = $cs_total - $cs_susp;
  $dbh->disconnect;

  my $balancing  = $tot_akhir - $outstanding_ap;
  my $ar_progress = ($ar_total > 0) ? sprintf("%.2f%%", ($ar_paid / $ar_total) * 100) : "0.00%";
  my $ar_omset_label = "Outstanding AR";

  my $balance_rows_html = join("\n      ", map {
    my $i = $_ + 1;
    my $rclass = ($i % 2) ? 'listrow0' : 'listrow1';
    my $br = $bal_rows[$_];
    qq|<tr class=$rclass><th align=left>|.htmlescape($br->{label}).qq|</th><td align=right>|.$fmt->($br->{awal}).qq|</td><td align=right>|.$fmt->($br->{masuk}).qq|</td><td align=right>|.$fmt->($br->{keluar}).qq|</td><td align=right><b>|.$fmt->($br->{akhir}).qq|</b></td></tr>|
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
  # tombol Edit ditekan.
  my $qty_attrs = ' disabled onChange="hitung()" autocomplete="off" style="background:#f0f0f0;pointer-events:none"';
  my ($qk, $qt) = (0, 0);
  for my $i (0 .. $#DENOMS) {
    my ($label, $denom) = @{ $DENOMS[$i] };
    my $qty = '';
    my $hasil_init = defined($stored_qty{$label}) ? int($stored_qty{$label}) : '';
    my $amount_init = defined($stored_amt{$label})
      ? $form->format_amount(\%myconfig, $stored_amt{$label}, 2, "0")
      : '';
    my $is_koin = ($label =~ /^Koin/);
    $is_koin ? $qk++ : $qt++;
    my $rclass = 'listrow' . (($is_koin ? $qk : $qt) % 2);
    $qty_rows .= qq|<tr class=listsubtotal><td class=listsubtotal colspan=4 align=left><b>|.($is_koin ? 'Uang Koin' : 'Uang Kertas').qq|</b></td></tr>| if $i == 0 || $i == 2;
    $qty_rows .= qq|
        <tr class=$rclass>
          <td align=right>|.$form->format_amount(\%myconfig, $denom, 0).qq|</td>
          <td><input id="qty_$i" name="qty_$i" class="inputright" size=8 value="$qty"$qty_attrs></td>
          <td align=right><span id="qty_echo_$i">$hasil_init</span></td>
          <td align=right><span id="amount_$i">$amount_init</span></td>
        </tr>|;
  }

  my $created_disp = '-';
  if ($r->{id} && $r->{created_num}) {
    my ($cdate, $ctime) = split /\s+/, $r->{created_num}, 2;
    $cdate =~ s/\D//g;
    $created_disp = $form->format_date($myconfig{dateformat}, $cdate);
    $created_disp .= " $ctime" if $ctime;
  }
  my $input_by = $r->{id}
    ? htmlescape($r->{entered_by}) . qq| pada | . htmlescape($created_disp)
    : '-';
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $recondate_disp = $form->{recondate};
  $recondate_disp = $form->format_date($myconfig{dateformat}, $r->{rdnum})
    if !$recondate_disp && $r->{rdnum};
  $recondate_disp = $form->current_date(\%myconfig) unless $recondate_disp;
  my $denoms_js = join(',', map { $_->[1] } @DENOMS);
  my $is_new = $r->{id} ? 0 : 1;

  # Ringkasan selalu memakai data tersimpan; tidak ada hitung() otomatis
  # yang bisa mengisi kembali kolom Jumlah/Hasil dari angka lama.
  my ($init_koin, $init_kertas) = (0, 0);
  for my $i (0 .. $#DENOMS) {
    my ($label) = @{ $DENOMS[$i] };
    if ($label =~ /^Koin/) { $init_koin += $stored_amt{$label} || 0 }
    else                   { $init_kertas += $stored_amt{$label} || 0 }
  }
  my $init_actual   = &{$fmt}($r->{actual_total});
  my $init_diff     = &{$fmt}($diff_live);
  my $init_koin_s   = &{$fmt}($init_koin);
  my $init_kertas_s = &{$fmt}($init_kertas);
  my $init_total    = &{$fmt}($r->{actual_total});


  my $btn_trace  = qq|<a href="$form->{script}?action=trace&id=$id&path=$p&login=$lg"><input class=submit type=button value="Lacak Selisih"></a>|;
  my $btn_print  = qq|<input class=submit type=button value="Print" onClick="window.print()">|;
  my $btn_hist   = qq|<a href="$form->{script}?action=history&path=$p&login=$lg"><input class=submit type=button value="History"></a>|;
  my $btn_over   = qq|<a href="$form->{script}?action=overpay&type=all&recon_id=$id&path=$p&login=$lg"><input class=submit type=button value="Lacak Kelebihan Pembayaran"></a>|;
  my $btn_under  = qq|<a href="$form->{script}?action=underpay&type=all&recon_id=$id&path=$p&login=$lg"><input class=submit type=button value="Lacak Kekurangan Bayar"></a>|;
  my $btn_receive= qq|<a href="cp.pl?action=payments&type=receipt&path=$p&login=$lg"><input class=submit type=button value="Tambah Penerimaan"></a>|;
  my $btn_pay    = qq|<a href="ap.pl?action=add&path=$p&login=$lg"><input class=submit type=button value="Tambah Pengeluaran"></a>|;

  $form->{title} = 'CashFlow';
  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>CashFlow - Detail - |.htmlescape($header_subject).qq| - |.$form->format_date($myconfig{dateformat}, $r->{rdnum}).qq|</th></tr>
  <tr height="5"></tr>
</table>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed; margin-bottom:6px">
  <tr class=listheading><th class=listheading colspan=5 align=left>Saldo GL - |.htmlescape($period_text).qq|</th></tr>
  <tr class=listrow1 style="color:#336666"><th align=left style="color:#336666">account</th><th align=right style="color:#336666">Opening Balance</th><th align=right style="color:#336666">Income</th><th align=right style="color:#336666">Expense</th><th align=right style="color:#336666">Ending Balance</th></tr>
  $balance_rows_html
  <tr class=listtotal><th class=listtotal align=left></th><td class=listtotal align=right><b>|.$fmt->($tot_awal).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_masuk).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_keluar).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_akhir).qq|</b></td></tr>
</table>

<p style="margin:2pt 0"><b>$cs_total Customers &middot; <span style="color:#0a7d12">$cs_active aktif</span> &middot; <span style="color:#c00">$cs_susp suspend</span></b></p>

<table width=100% border=0 cellpadding=2 style="margin-bottom:6px">
  <tr><th class=listtop colspan=8 align=left>Monitoring Summary</th></tr>
  <tr class=listheading>
    <th class=listheading align=center>Difference AR</th>
    <th class=listheading align=center>Difference AP</th>
    <th class=listheading align=center>|.htmlescape($ar_omset_label).qq|</th>
    <th class=listheading align=center>Revenue</th>
    <th class=listheading align=center>Paid</th>
    <th class=listheading align=center>Progress</th>
    <th class=listheading align=center>Outstanding AP</th>
    <th class=listheading align=center>Balancing</th>
  </tr>
  <tr class=listrow0>
    <td align=right><b style="color:#0a7d12">|.$fmt->($over_ar).qq|</b></td>
    <td align=right><b style="color:#ff8c00">|.$fmt->($over_ap).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($outstanding_ar).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($ar_omset).qq|</b></td>
    <td align=right><b style="color:#0a7d12">|.$fmt->($ar_paid).qq|</b></td>
    <td align=right><b style="color:#800080">$ar_progress</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($outstanding_ap).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($balancing).qq|</b></td>
  </tr>
</table>

<form method=post name=main action=$form->{script} autocomplete="off">
<input type=hidden name=action value=save>
<input type=hidden name=path value="|.htmlescape($form->{path}).qq|">
<input type=hidden name=login value="|.htmlescape($form->{login}).qq|">
<input type=hidden name=accno value="$FISIK_ACCNO">
<input type=hidden name=id value="$id">
<input type=hidden name=book_balance value="$book_live">
<input type=hidden name=editmode id=editmode value="0">

<table width=100% border=0 cellpadding=2>
  <tr><th align=right>Tanggal</th><td nowrap><input name=recondate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($recondate_disp).qq|">|.&js_calendar("main", "recondate").qq|</td></tr>
  <tr><th align=right>|.htmlescape($book_label).qq|</th><td><b>|.&{$fmt}($book_live).qq|</b></td></tr>
  <tr><th align=right>|.htmlescape($actual_label).qq|</th><td><b><span id=actual_view>$init_actual</span></b></td></tr>
  <tr><th align=right>Selisih</th><td><b><span id=selisih_view style="color:#c00">$init_diff</span></b></td></tr>
  <tr><th align=right>Status</th><td><b><span id=status_view style="color:$status_color">|.htmlescape($status_live).qq|</span></b></td></tr>
  <tr><th align=right>by</th><td>$input_by</td></tr>
  <tr><th align=right>Catatan</th><td><input name=note size=64 value="|.htmlescape($r->{note}).qq|"></td></tr>
</table>
<p>
<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup><col style="width:60%"><col style="width:13%"><col style="width:13%"><col style="width:14%"></colgroup>
  <tr><th class=listtop colspan=4 align=left>Hitungan Fisik</th></tr>
  <tr class=listheading><th class=listheading align=right>Nilai</th><th class=listheading align=right>Jumlah</th><th class=listheading align=right>Hasil</th><th class=listheading align=right>Subtotal</th></tr>
  $qty_rows
  <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right style="font-weight:bold"><b>Subtotal Uang Koin</b></td><td class=listsubtotal align=right style="font-weight:bold"><b><span id=sub_koin_view>$init_koin_s</span></b></td></tr>
  <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right style="font-weight:bold"><b>Subtotal Uang Kertas</b></td><td class=listsubtotal align=right style="font-weight:bold"><b><span id=sub_kertas_view>$init_kertas_s</span></b></td></tr>
  <tr class=listtotal><td class=listtotal colspan=3 align=right style="font-weight:bold"><b>Total Kas Fisik</b></td><td class=listtotal align=right style="font-weight:bold"><b><span id=total_view>$init_total</span></b></td></tr>
</table>
<p>
<table width=100%><tr>
  <td align=left nowrap>$btn_trace $btn_print $btn_hist $btn_over $btn_under $btn_receive $btn_pay</td>
  <td align=right nowrap><input id=editBtn class=submit type=button value="Edit" onClick="bukaEdit()"><input id=saveBtn class=submit type=submit value="Simpan" style="display:none"></td>
</tr></table>
</form>

<script language="JavaScript">
var denoms = [$denoms_js];
function fmt2(n) { return n.toLocaleString('en-US', {minimumFractionDigits:2, maximumFractionDigits:2}); }
function bukaEdit() {
  document.getElementById('editmode').value = '1';
  var e = document.getElementById('editBtn'); if (e) { e.style.display = 'none'; }
  var s = document.getElementById('saveBtn'); if (s) { s.style.display = 'inline'; }
  for (var i = 0; i < denoms.length; i++) {
    var q = document.main['qty_' + i];
    if (q) {
      q.disabled = false;
      q.style.background = '';
      q.style.pointerEvents = '';
    }
  }
  document.main.qty_0.focus();
}
function hitung() {
  var total = 0, koin = 0, kertas = 0;
  for (var i = 0; i < denoms.length; i++) {
    var q = parseFloat((document.main['qty_' + i].value + '').replace(/[^0-9.-]/g, ''));
    if (isNaN(q)) { q = 0; }
    var sub = q * denoms[i];
    total += sub;
    if (i < 2) { koin += sub; } else { kertas += sub; }
    var e = document.getElementById('qty_echo_' + i); if (e) { e.textContent = String(q); }
    var a = document.getElementById('amount_' + i); if (a) { a.textContent = fmt2(sub); }
  }
  var book = parseFloat((document.main.book_balance.value + '').replace(/[^0-9.-]/g, '') \|\| 0);
  var diff = total - book;
  function set(id, val, color) {
    var el = document.getElementById(id);
    if (el) { el.textContent = val; if (color) { el.style.color = color; } }
  }
  set('actual_view', fmt2(total));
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


sub history {

  $form->{title} = 'CashFlow - Riwayat';

  my $dbh = $form->dbconnect(\%myconfig);
  my ($latest_id) = $dbh->selectrow_array(qq|SELECT max(id) FROM cash_recon|) || 0;

  my $sth = $dbh->prepare(qq|SELECT id,
                                    to_char(recon_date, 'YYYYMMDD') AS dnum,
                                    to_char(created_at, 'HH24:MI:SS') AS jam,
                                    accno, account_desc, book_balance, actual_total, selisih, status,
                                    entered_by, note
                             FROM cash_recon
                             ORDER BY recon_date DESC, id DESC
                             LIMIT 100|);
  $sth->execute || $form->dberror('SELECT cash_recon');

  my $rows = '';
  my $i = 0;
  while (my $r = $sth->fetchrow_hashref) {
    $i++; $i %= 2;
    my $status_color = ($r->{status} eq 'OK') ? '#0a7d12' : '#c00';
    my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
    my $acc_label = is_fisik($r->{accno})
      ? $FISIK_DESC
      : "$r->{accno} $r->{account_desc}";
    $rows .= qq|
      <tr class=listrow$i>
        <td>|.htmlescape($form->format_date($myconfig{dateformat}, $r->{dnum})).qq| |.htmlescape($r->{jam}).qq|</td>
        <td>|.htmlescape($acc_label).qq|</td>
        <td align=right>|.&{$fmt}($r->{book_balance}).qq|</td>
        <td align=right>|.&{$fmt}($r->{actual_total}).qq|</td>
        <td align=right>|.&{$fmt}($r->{selisih}).qq|</td>
        <td><b style="color:$status_color">|.htmlescape($r->{status}).qq|</b></td>
        <td>|.htmlescape($r->{entered_by}).qq|</td>
        <td>|.htmlescape($r->{note}).qq|</td>
        <td><a href="$form->{script}?action=view&id=|.$r->{id}.qq|&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|">Detail</a></td>
      </tr>|;
  }
  $sth->finish;
  $dbh->disconnect;

  $rows = $rows || qq|<tr><td colspan=9>Belum ada data rekonsiliasi.</td></tr>|;

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>CashFlow - Riwayat (100 terakhir)</th></tr>
  <tr height="5"></tr>
</table>
<table width=100% border=0 cellpadding=2 style="table-layout:auto">
  <tr class=listheading>
    <th class=listheading align=left>Tanggal / Jam</th>
    <th class=listheading align=left>Akun</th>
    <th class=listheading align=right>Pembukuan</th>
    <th class=listheading align=right>Aktual</th>
    <th class=listheading align=right>Selisih</th>
    <th class=listheading align=left>Status</th>
    <th class=listheading align=left>Input oleh</th>
    <th class=listheading align=left>Catatan</th>
    <th class=listheading align=center></th>
  </tr>
  $rows
</table>
<p>
<a href="$form->{script}?action=view&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type="button" value="&lt;- Kembali ke Detail"></a>
</body>
</html>
|;
}




sub trace {

  $form->{title} = 'CashFlow - Lacak Selisih (GL)';

  my $id = int($form->{id} || 0);
  $form->error('ID tidak valid!') unless $id;

  my $dbh = $form->dbconnect(\%myconfig);
  my $r;
  if ($id) {
    $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum FROM cash_recon WHERE id = $id|);
    $form->error('Data tidak ditemukan!') unless $r;
  } else {
    my @now = localtime;
    my $today = sprintf('%04d%02d%02d', $now[5] + 1900, $now[4] + 1, $now[3]);
    $r = { id => 0, accno => $FISIK_ACCNO, account_desc => $FISIK_DESC,
           rdnum => $today, actual_total => 0 };
  }

  my $accno    = compare_accno($r->{accno});
  my $trace_subject = is_fisik($r->{accno})
    ? "$COMPARE_DESC vs $FISIK_DESC"
    : "$accno $r->{account_desc}";
  my $start    = period_start($r->{rdnum});
  my $start_sql = sql_date($start);
  my $end_sql  = sql_date(period_end($r->{rdnum}));

  my ($saldo_awal) = $dbh->selectrow_array(qq|SELECT COALESCE(SUM(eff), 0) FROM (
      SELECT -ac.amount AS eff FROM acc_trans ac JOIN chart ch ON (ch.id = ac.chart_id)
      WHERE ch.accno = '|.sqlesc($accno).qq|' AND ac.approved = '1' AND ac.transdate < date '$start_sql'
    ) sub|);

  my $rows = $dbh->selectall_arrayref(qq|
      SELECT ac.trans_id, ac.transdate, ac.amount, ac.source, ac.memo, -ac.amount AS eff
      FROM acc_trans ac JOIN chart ch ON (ch.id = ac.chart_id)
      WHERE ch.accno = '|.sqlesc($accno).qq|' AND ac.approved = '1'
      AND ac.transdate >= date '$start_sql' AND ac.transdate <= date '$end_sql'
      ORDER BY ac.transdate, ac.trans_id, ac.chart_id
    |, { Slice => {} });

  my %opp;
  my @ids = map { $_->{trans_id} } @$rows;
  if (@ids) {
    my $in = join(',', map { int($_) } @ids);
    my $o = $dbh->selectall_arrayref(qq|
        SELECT ac2.trans_id, ch2.accno, ch2.description, ac2.amount
        FROM acc_trans ac2 JOIN chart ch2 ON (ch2.id = ac2.chart_id)
        WHERE ac2.trans_id IN ($in) AND ch2.accno <> '|.sqlesc($accno).qq|'
        ORDER BY ac2.trans_id, ac2.chart_id|, { Slice => {} });
    for (@$o) { push @{ $opp{$_->{trans_id}} }, $_ }
  }

  my %link;
  if (@ids) {
    my $in = join(',', map { int($_) } @ids);
    for (@{ $dbh->selectall_arrayref("SELECT id, invoice FROM ar WHERE id IN ($in)", { Slice => {} }) }) {
      $link{$_->{id}} = ($_->{invoice} && $_->{invoice} ne '0' && $_->{invoice} ne 'f') ? "is.pl?action=edit&id=$_->{id}" : "ar.pl?action=edit&id=$_->{id}";
    }
    for (@{ $dbh->selectall_arrayref("SELECT id, invoice FROM ap WHERE id IN ($in)", { Slice => {} }) }) {
      $link{$_->{id}} = ($_->{invoice} && $_->{invoice} ne '0' && $_->{invoice} ne 'f') ? "ir.pl?action=edit&id=$_->{id}" : "ap.pl?action=edit&id=$_->{id}";
    }
    for (@{ $dbh->selectall_arrayref("SELECT id FROM gl WHERE id IN ($in)", { Slice => {} }) }) {
      $link{$_->{id}} = "gl.pl?action=edit&id=$_->{id}";
    }
  }
  $dbh->disconnect;

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);

  my $running = $saldo_awal;
  my ($masuk, $keluar) = (0, 0);
  my $rows_html = '';
  my $n = 0;
  for my $row (@$rows) {
    $n++;
    my $eff = $row->{eff} || 0;
    $running += $eff;
    if ($eff > 0) { $masuk += $eff } else { $keluar += -$eff }
    my $rclass = 'listrow' . ($n % 2);
    my $tid = $row->{trans_id};
    my $tgl = $form->format_date($myconfig{dateformat}, $form->datetonum(\%myconfig, $row->{transdate}));
    my $ket = '';
    $ket .= '<b>'.htmlescape($row->{source}).'</b> ' if $row->{source};
    $ket .= htmlescape($row->{memo}) if $row->{memo};
    if ($opp{$tid}) {
      my $o = join('; ', map { htmlescape($_->{accno}).' '.htmlescape(substr($_->{description}, 0, 24)).' '.$fmt->($_->{amount}) } @{ $opp{$tid} });
      $ket .= ($ket ? '<br>' : '') . '<span style="color:#555">'.$o.'</span>';
    }
    $ket = '&nbsp;' unless $ket;
    my $tlink = $link{$tid} ? qq|<a href="$link{$tid}&path=$p&login=$lg">$tid</a>| : htmlescape($tid);
    my $masuk_txt = ($eff > 0) ? $fmt->($eff) : '';
    my $keluar_txt = ($eff < 0) ? $fmt->(-$eff) : '';
    $rows_html .= qq|
      <tr class=$rclass>
        <td nowrap>$tgl</td><td align=center>$tlink</td><td>$ket</td>
        <td align=right>$masuk_txt</td><td align=right>$keluar_txt</td>
        <td align=right><b>|.$fmt->($running).qq|</b></td>
      </tr>|;
  }
  my $saldo_akhir = $saldo_awal + $masuk - $keluar;
  my $diff = $r->{actual_total} - $saldo_akhir;
  my $diff_color = (abs($diff) < 0.005) ? '#0a7d12' : '#c00';
  my $start_disp = $form->format_date($myconfig{dateformat}, $start);
  my $end_disp   = $form->format_date($myconfig{dateformat}, period_end($r->{rdnum}));

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>Lacak Selisih - |.htmlescape($trace_subject).qq| - |.($id ? "Rekonsiliasi #$id" : "Belum disimpan").qq|</th></tr>
  <tr height="5"></tr>
</table>
<p style="margin:4pt 0">Jurnal GL <b>|.htmlescape($trace_subject).qq|</b> periode <b>$start_disp s.d. $end_disp</b>. Klik nomor transaksi untuk membuka voucher.</p>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup><col style="width:11%"><col style="width:9%"><col style="width:40%"><col style="width:12%"><col style="width:12%"><col style="width:16%"></colgroup>
  <tr><th class=listtop colspan=6>Jurnal Periode Berjalan</th></tr>
  <tr class=listheading><th class=listheading align=left>Tanggal</th><th class=listheading align=center>Trans</th><th class=listheading align=left>Keterangan</th><th class=listheading align=right>Masuk</th><th class=listheading align=right>Keluar</th><th class=listheading align=right>Saldo</th></tr>
  <tr class=listrow0><td>$start_disp</td><td>&nbsp;</td><td><b>Saldo Awal</b></td><td>&nbsp;</td><td>&nbsp;</td><td align=right><b>|.$fmt->($saldo_awal).qq|</b></td></tr>
  $rows_html
  <tr class=listtotal><td colspan=3 align=right><b>JUMLAH PERIODE</b></td><td class=listtotal align=right><b>|.$fmt->($masuk).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($keluar).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($saldo_akhir).qq|</b></td></tr>
</table>
<p>
<table>
  <tr><th align=right>Saldo Pembukuan (GL, s.d. $end_disp)</th><td align=left>|.$fmt->($saldo_akhir).qq|</td></tr>
  <tr><th align=right>Saldo Aktual (kas fisik)</th><td align=left>|.$fmt->($r->{actual_total}).qq|</td></tr>
  <tr><th align=right>Selisih</th><td align=left><b style="color:$diff_color">|.$fmt->($diff).qq|</b></td></tr>
</table>
<p>
<a href="$form->{script}?action=view&id=$id&path=$p&login=$lg"><input class=submit type="button" value="&lt;- Kembali ke Detail"></a>
</body>
</html>
|;
}




sub _overpay_underpay_section {
  my ($dbh, $type, $mode) = @_;  # mode: 'over' or 'under'

  my $table     = ($type eq 'ap') ? 'ap' : 'ar';
  my $idfield   = ($type eq 'ap') ? 'vendor_id' : 'customer_id';
  my $vc        = ($type eq 'ap') ? 'vendor' : 'customer';
  my $vc_label  = ($type eq 'ap') ? 'Supplier' : 'Pelanggan';
  my $type_label= ($type eq 'ap') ? 'AP (supplier)' : 'AR (pelanggan)';
  my $title     = ($mode eq 'over') ? "Kelebihan Pembayaran $type_label" : "Kekurangan Pembayaran $type_label";
  my $color     = ($mode eq 'over') ? (($type eq 'ap') ? '#ff8c00' : '#0a7d12') : '#c00';
  my $col_label = ($mode eq 'over') ? 'Lebih Bayar' : 'Kurang Bayar';
  my $where_cond = ($mode eq 'over') ? "t.amount > 0 AND t.paid > t.amount" : "t.amount > 0 AND t.paid < t.amount";

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);

  my $sth = $dbh->prepare(qq|SELECT t.id, t.invnumber, t.transdate, t.amount, t.paid, t.invoice, vc.name AS vc_name
                             FROM $table t JOIN $vc vc ON (vc.id = t.$idfield)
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
    $rows .= qq|
      <tr class=listrow$i>
        <td>|.htmlescape($form->format_date($myconfig{dateformat}, $form->datetonum(\%myconfig, $r->{transdate}))).qq|</td>
        <td><a href="$emod?action=edit&id=|.$r->{id}.qq|&path=$p&login=$lg">|.htmlescape($r->{invnumber}).qq|</a></td>
        <td>|.htmlescape($r->{vc_name}).qq|</td>
        <td align=right>|.&{$fmt}($r->{amount}).qq|</td>
        <td align=right>|.&{$fmt}($r->{paid}).qq|</td>
        <td align=right><b style="color:$color">|.&{$fmt}($val).qq|</b></td>
      </tr>|;
  }
  $sth->finish;
  $rows = $rows || qq|<tr class=listrow1><td colspan=6>Tidak ada data.</td></tr>|;

  return qq|<table width=100%><tr><th class=listtop>$title</th></tr><tr height="5"></tr></table>
<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup><col style="width:19%"><col style="width:16%"><col style="width:27%"><col style="width:12%"><col style="width:13%"><col style="width:13%"></colgroup>
  <tr class=listheading><th class=listheading align=left>Tanggal</th><th class=listheading align=left>No Invoice</th><th class=listheading align=left>$vc_label</th><th class=listheading align=right>Invoice</th><th class=listheading align=right>Dibayar</th><th class=listheading align=right>$col_label</th></tr>
  $rows
  <tr class=listtotal><td class=listtotal colspan=6 align=right><b style="color:#fff">|.&{$fmt}($total).qq|</b></td></tr>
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
  my $back_btn = qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="&lt;- Kembali ke Detail"></a>|;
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
  my $back_btn = qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="&lt;- Kembali ke Detail"></a>|;
  my $alt_btn = qq|<a href="$form->{script}?action=overpay&type=all|.($recon_id?"&recon_id=$recon_id":'').qq|&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kelebihan Pembayaran"></a>|;
  $form->header;
  print qq|<body>$body<p>$back_btn $alt_btn</body></html>|;
}



1;
# end of main
