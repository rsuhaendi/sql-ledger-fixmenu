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
  my $status_color = $r->{id}
    ? (($status_live eq 'OK') ? '#0a7d12' : '#c00')
    : '#ff8c00';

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
    { accno => '1015', label => 'Kas Rupiah' },
    { accno => '1014', label => "Kas B'Opi" },
    { accno => '1013', label => 'Kas Umar' },
  );
  my @bal_rows;
  for my $a (@VIEW_ACCOUNTS) {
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
  my %stored_qty = ();
  if ($r->{id}) {
    $dbh = $form->dbconnect(\%myconfig);
    my $sth = $dbh->prepare(qq|SELECT label, qty FROM cash_recon_denom WHERE recon_id = $id|);
    $sth->execute;
    while (my $d = $sth->fetchrow_hashref) { $stored_qty{$d->{label}} = $d->{qty} }
    $sth->finish;
    $dbh->disconnect;
  }

  my $qty_rows = '';
  my ($qk, $qt) = (0, 0);
  for my $i (0 .. $#DENOMS) {
    my ($label, $denom) = @{ $DENOMS[$i] };
    my $qty;
    if (defined $form->{"qty_$i"})                 { $qty = int($form->{"qty_$i"} || 0) }
    elsif (defined $stored_qty{$label})            { $qty = int($stored_qty{$label}) }
    else                                           { $qty = 0 }
    $qty = 0 if $qty < 0;
    my $is_koin = ($label =~ /^Koin/);
    $is_koin ? $qk++ : $qt++;
    my $rclass = 'listrow' . (($is_koin ? $qk : $qt) % 2);
    $qty_rows .= qq|<tr class=listsubtotal><td class=listsubtotal colspan=4 align=left><b>|.($is_koin ? 'uang koin' : 'uang kertas').qq|</b></td></tr>| if $i == 0 || $i == 2;
    $qty_rows .= qq|
        <tr class=$rclass>
          <td align=right>|.$form->format_amount(\%myconfig, $denom, 0).qq|</td>
          <td><input name="qty_$i" class="inputright" size=8 value="$qty" onChange="hitung()"></td>
          <td align=right><span id="qty_echo_$i">$qty</span></td>
          <td align=right><span id="amount_$i">0</span></td>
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


  # Panel inline untuk tombol-tombol screenshot. Semua tetap di halaman ini.
  my ($trace_rows, $history_rows, $over_rows, $under_rows) = ('', '', '', '');
  my $dbh2 = $form->dbconnect(\%myconfig);

  if ($id) {
    my $start_sql = sql_date(period_start($r->{rdnum}));
    my $end_sql   = sql_date(period_end($r->{rdnum}));
    my $acc       = sqlesc(compare_accno($r->{accno}));
    my $tr = $dbh2->selectall_arrayref(qq|
        SELECT ac.trans_id, ac.transdate, ac.amount, ac.source, ac.memo
        FROM acc_trans ac JOIN chart ch ON (ch.id = ac.chart_id)
        WHERE ch.accno = '$acc' AND ac.approved = '1'
          AND ac.transdate >= date '$start_sql' AND ac.transdate <= date '$end_sql'
        ORDER BY ac.transdate, ac.trans_id|, { Slice => {} });
    my ($n, $masuk, $keluar) = (0, 0, 0);
    for my $t (@$tr) {
      $n++;
      my $eff = -($t->{amount} || 0);
      if ($eff > 0) { $masuk += $eff } else { $keluar += -$eff }
      my $tgl = $form->format_date($myconfig{dateformat},
                $form->datetonum(\%myconfig, $t->{transdate}));
      my $ket = '';
      $ket .= '<b>'.htmlescape($t->{source}).'</b> ' if $t->{source};
      $ket .= htmlescape($t->{memo}) if $t->{memo};
      $ket = '&nbsp;' unless $ket;
      $trace_rows .= qq|<tr class=listrow|.(($n % 2) ? 1 : 2).qq|>
        <td nowrap>$tgl</td><td align=center>$t->{trans_id}</td><td>$ket</td>
        <td align=right>|.(($eff > 0) ? $fmt->($eff) : '').qq|</td>
        <td align=right>|.(($eff < 0) ? $fmt->(-$eff) : '').qq|</td></tr>|;
    }
    $trace_rows = qq|<tr class=listrow1><td colspan=5>Tidak ada jurnal.</td></tr>| unless $trace_rows;
    $trace_rows .= qq|<tr class=listtotal><td class=listtotal colspan=3 align=right><b>Total</b></td>
      <td class=listtotal align=right><b>|.$fmt->($masuk).qq|</b></td>
      <td class=listtotal align=right><b>|.$fmt->($keluar).qq|</b></td></tr>|;
  } else {
    $trace_rows = qq|<tr class=listrow1><td colspan=5>Simpan rekonsiliasi dulu untuk melihat jurnal.</td></tr>|;
  }

  my $hp = $form->escape($form->{path}, 1);
  my $hl = $form->escape($form->{login}, 1);
  my $hist = $dbh2->selectall_arrayref(qq|
      SELECT id, to_char(recon_date, 'YYYYMMDD') AS dnum, accno, actual_total, status, entered_by
      FROM cash_recon ORDER BY id DESC|, { Slice => {} });
  my $hi = 0;
  for my $h (@$hist) {
    $hi++;
    my $dt = $form->format_date($myconfig{dateformat}, $h->{dnum});
    my $lab = is_fisik($h->{accno}) ? 'Kas Aktual' : $h->{accno};
    $history_rows .= qq|<tr class=listrow|.(($hi % 2) ? 1 : 2).qq|>
      <td align=center><a href="$form->{script}?action=view&id=$h->{id}&path=$hp&login=$hl">$h->{id}</a></td>
      <td nowrap>$dt</td><td>|.htmlescape($lab).qq|</td>
      <td align=right>|.$fmt->($h->{actual_total}).qq|</td>
      <td align=center>|.htmlescape($h->{status}).qq|</td>
      <td>|.htmlescape($h->{entered_by}).qq|</td></tr>|;
  }
  $history_rows = qq|<tr class=listrow1><td colspan=6>Belum ada data.</td></tr>| unless $history_rows;

  for my $mode ('over', 'under') {
    my $cond = ($mode eq 'over') ? 't.paid > t.amount' : 't.paid < t.amount';
    my $col  = ($mode eq 'over') ? 'Lebih Bayar' : 'Kurang Bayar';
    for my $typ (['ar', 'customer', 'customer_id', 'Pelanggan'],
                 ['ap', 'vendor', 'vendor_id', 'Supplier']) {
      my ($tab, $vc, $idf, $lbl) = @$typ;
      my $rows = $dbh2->selectall_arrayref(qq|
          SELECT t.id, t.invnumber, t.transdate, t.amount, t.paid, v.name
          FROM $tab t JOIN $vc v ON (v.id = t.$idf)
          WHERE t.approved = '1' AND t.amount > 0 AND $cond
          ORDER BY t.transdate DESC, t.id DESC|, { Slice => {} });
      my $html = ''; my $tot = 0; my $i = 0;
      for my $x (@$rows) {
        $i++;
        my $val = ($mode eq 'over') ? ($x->{paid} - $x->{amount}) : ($x->{amount} - $x->{paid});
        $tot += $val;
        my $dt = $form->format_date($myconfig{dateformat},
                 $form->datetonum(\%myconfig, $x->{transdate}));
        $html .= qq|<tr class=listrow|.(($i % 2) ? 1 : 2).qq|>
          <td nowrap>$dt</td><td>|.htmlescape($x->{invnumber}).qq|</td>
          <td>|.htmlescape($x->{name}).qq|</td>
          <td align=right>|.$fmt->($x->{amount}).qq|</td>
          <td align=right>|.$fmt->($x->{paid}).qq|</td>
          <td align=right><b>|.$fmt->($val).qq|</b></td></tr>|;
      }
      $html = qq|<tr class=listrow1><td colspan=6>Tidak ada data.</td></tr>| unless $html;
      $html .= qq|<tr class=listtotal><td class=listtotal colspan=5 align=right><b>Total $col</b></td>
        <td class=listtotal align=right><b>|.$fmt->($tot).qq|</b></td></tr>|;
      my $title = ($mode eq 'over' ? 'Kelebihan Pembayaran ' : 'Kekurangan Pembayaran ')
                . uc($tab) . " ($lbl)";
      my $block = qq|<table width=100%><tr><th class=listtop>$title</th></tr></table>
<table width=100% border=0 cellpadding=2>
  <tr class=listheading><th class=listheading>Tanggal</th><th class=listheading>No Invoice</th>
  <th class=listheading>$lbl</th><th class=listheading align=right>Invoice</th>
  <th class=listheading align=right>Dibayar</th><th class=listheading align=right>$col</th></tr>
  $html
</table>|;
      if ($mode eq 'over') { $over_rows .= $block } else { $under_rows .= $block }
    }
  }
  $dbh2->disconnect;

  my $btn_edit   = qq|<input class=submit type=button value="Edit Uang Fisik" onClick="document.main.qty_0.focus()">|;
  my $btn_trace  = qq|<input class=submit type=button value="Lacak Selisih" onClick="togglePanel('trace_panel')">|;
  my $btn_print  = qq|<input class=submit type=button value="Print" onClick="window.print()">|;
  my $btn_hist   = qq|<input class=submit type=button value="History" onClick="togglePanel('history_panel')">|;
  my $btn_over   = qq|<input class=submit type=button value="Lacak Kelebihan Pembayaran" onClick="togglePanel('over_panel')">|;
  my $btn_under  = qq|<input class=submit type=button value="Lacak Kekurangan Bayar" onClick="togglePanel('under_panel')">|;
  my $btn_receive= qq|<a href="cp.pl?action=payments&type=receipt&path=$p&login=$lg"><input class=submit type=button value="Tambah Penerimaan"></a>|;
  my $btn_pay    = qq|<a href="ap.pl?action=add&path=$p&login=$lg"><input class=submit type=button value="Tambah Pengeluaran"></a>|;
  my $panels = qq|
<div id=trace_panel style="display:none"><table width=100%><tr><th class=listtop>Lacak Selisih - $COMPARE_DESC</th></tr></table>
<table width=100% border=0 cellpadding=2><tr class=listheading><th class=listheading>Tanggal</th><th class=listheading>ID</th><th class=listheading>Keterangan</th><th class=listheading align=right>Masuk</th><th class=listheading align=right>Keluar</th></tr>
$trace_rows</table></div>
<div id=history_panel style="display:none"><table width=100%><tr><th class=listtop>History CashFlow</th></tr></table>
<table width=100% border=0 cellpadding=2><tr class=listheading><th class=listheading>ID</th><th class=listheading>Tanggal</th><th class=listheading>Entitas</th><th class=listheading align=right>Kas Aktual</th><th class=listheading>Status</th><th class=listheading>Input oleh</th></tr>
$history_rows</table></div>
<div id=over_panel style="display:none">$over_rows</div>
<div id=under_panel style="display:none">$under_rows</div>|;

  $form->{title} = 'CashFlow';
  $form->header;
  print qq|
<body onLoad="hitung()">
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

<form method=post name=main action=$form->{script}>
<input type=hidden name=action value=save>
<input type=hidden name=path value="|.htmlescape($form->{path}).qq|">
<input type=hidden name=login value="|.htmlescape($form->{login}).qq|">
<input type=hidden name=accno value="$FISIK_ACCNO">
<input type=hidden name=id value="$id">
<input type=hidden name=book_balance value="$book_live">

<table width=100% border=0 cellpadding=2>
  <tr><th align=right>Tanggal</th><td nowrap><input name=recondate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($recondate_disp).qq|">|.&js_calendar("main", "recondate").qq|</td></tr>
  <tr><th align=right>|.htmlescape($book_label).qq|</th><td><b>|.&{$fmt}($book_live).qq|</b></td></tr>
  <tr><th align=right>|.htmlescape($actual_label).qq|</th><td><b><span id=actual_view>0.00</span></b></td></tr>
  <tr><th align=right>Selisih</th><td><b><span id=selisih_view>0.00</span></b></td></tr>
  <tr><th align=right>Status</th><td><b><span id=status_view>|.htmlescape($status_live).qq|</span></b></td></tr>
  <tr><th align=right>by</th><td>$input_by</td></tr>
  <tr><th align=right>Catatan</th><td><input name=note size=64 value="|.htmlescape($r->{note}).qq|"></td></tr>
</table>
<p>
<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup><col style="width:60%"><col style="width:13%"><col style="width:13%"><col style="width:14%"></colgroup>
  <tr><th class=listtop colspan=4 align=left>Hitungan Fisik</th></tr>
  <tr class=listheading><th class=listheading align=right>Nilai</th><th class=listheading align=right>Jumlah</th><th class=listheading align=right>Hasil</th><th class=listheading align=right>Subtotal</th></tr>
  $qty_rows
  <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right style="font-weight:bold"><b>Subtotal Uang Koin</b></td><td class=listsubtotal align=right style="font-weight:bold"><b><span id=sub_koin_view>0.00</span></b></td></tr>
  <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right style="font-weight:bold"><b>Subtotal Uang Kertas</b></td><td class=listsubtotal align=right style="font-weight:bold"><b><span id=sub_kertas_view>0.00</span></b></td></tr>
  <tr class=listtotal><td class=listtotal colspan=3 align=right style="font-weight:bold"><b>TOTAL KAS AKTUAL</b></td><td class=listtotal align=right style="font-weight:bold"><b><span id=total_view>0.00</span></b></td></tr>
</table>
<p>
<table width=100%><tr>
  <td align=left nowrap>$btn_edit $btn_trace $btn_print $btn_hist $btn_over $btn_under $btn_receive $btn_pay</td>
  <td align=right><input class=submit type=submit value="Simpan"></td>
</tr></table>
$panels
</form>

<script language="JavaScript">
function togglePanel(id) { var e = document.getElementById(id); if (e) { e.style.display = (e.style.display == 'none') ? 'block' : 'none'; } }
function fmt2(n) { return n.toLocaleString('en-US', {minimumFractionDigits:2, maximumFractionDigits:2}); }
function hitung() {
  var denoms = [$denoms_js];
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
  function set(id, val) { var el = document.getElementById(id); if (el) { el.textContent = val; } }
  set('actual_view', fmt2(total));
  set('selisih_view', fmt2(diff));
  set('sub_koin_view', fmt2(koin));
  set('sub_kertas_view', fmt2(kertas));
  set('total_view', fmt2(total));
  set('status_view', ($is_new && total === 0) ? 'BELUM DIHITUNG' : (Math.abs(diff) < 0.005 ? 'OK' : 'SELISIH'));
}
</script>
</body>
</html>
|;
}


1;
# end of main
