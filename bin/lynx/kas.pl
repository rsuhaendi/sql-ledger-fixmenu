#=====================================================================
# SQL-Ledger - CashFlow (Rekonsiliasi Kas)
#
# Membandingkan saldo pembukuan (GL SQL-Ledger, acc_trans approved)
# dengan hitungan fisik uang per pecahan (kas) atau input saldo
# aktual (akun bank). Hasil disimpan ke tabel cash_recon dan
# cash_recon_denom sebagai riwayat.
#
# Subs:
#   display  - tampilan aktual / form input rekonsiliasi
#   save     - simpan rekonsiliasi ke database
#   history  - daftar riwayat rekonsiliasi
#   view     - detail satu rekonsiliasi
#   print    - versi cetak detail rekonsiliasi (template reconciliation.html)
#   trace    - lacak selisih per jurnal GL akun
#   overpay  - daftar invoice terbayar lebih (paid > amount, AR/AP)
#   underpay - daftar invoice terbayar kurang / belum bayar
#=====================================================================

require "$form->{path}/js.pl";

# 1010-1015 adalah akun PEMBUKUAN GL. "Kas Aktual" adalah entitas hitungan
# uang fisik yang TIDAK termasuk chart of accounts. Hasil hitungannya
# dibandingkan dengan saldo GL 1015 Kas Rupiah untuk melihat selisih.
my $FISIK_ACCNO   = 'KAS_AKTUAL';
my $FISIK_DESC    = 'Kas Aktual (hitung fisik)';
my $COMPARE_ACCNO = '1015';
my $COMPARE_DESC  = '1015 Kas Rupiah (saldo GL)';

# Akun bank yang masih bisa input saldo aktual manual.
# 1013 Kas Umar / 1014 Kas B'Opi sengaja tidak dipakai di CashFlow.
my %INPUT_ACCOUNTS = (
  '1010' => 'Bank BCA',
  '1011' => 'Bank Mandiri',
  '1012' => 'a/c DANA',
);
my @ALL_ACCOUNTS = ($FISIK_ACCNO, sort keys %INPUT_ACCOUNTS);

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

sub account_dropdown {
  my ($selected) = @_;
  my $out = "\n";
  for my $accno (@ALL_ACCOUNTS) {
    my $desc  = is_fisik($accno) ? $FISIK_DESC : $INPUT_ACCOUNTS{$accno};
    my $label = is_fisik($accno) ? $FISIK_DESC : "$accno - $desc";
    my $sel = ($selected && $selected eq $accno) ? ' selected' : '';
    $out .= qq|<option value="$accno"$sel>$label</option>\n|;
  }
  return $out;
}


sub display {

  $form->{title} = 'CashFlow - Rekonsiliasi';

  my $edit_id = int($form->{id} || 0);
  my $dbh = $form->dbconnect(\%myconfig);

  # diklik tanpa parameter -> langsung ke halaman Detail (record terakhir,
  # atau tampilan live 1015 bila belum ada data).
  # input=1 dipakai tombol "Input Baru" agar tidak di-redirect lagi.
  if (!$form->{accno} && !$edit_id && !$form->{input}) {
    $dbh->disconnect;
    &view;
    return;
  }

  # mode edit: id diberikan -> buka record tersimpan di form hitung
  if ($edit_id) {
    my $stored = $dbh->selectrow_hashref(qq|SELECT accno, note, to_char(recon_date, 'YYYYMMDD') AS rdnum FROM cash_recon WHERE id = $edit_id|);
    $dbh->disconnect;
    $form->error("Data rekonsiliasi #$edit_id tidak ditemukan!") unless $stored;
    $form->{accno} = $stored->{accno};
    $form->{recondate} = $form->format_date($myconfig{dateformat}, $stored->{rdnum}) unless defined $form->{recondate};
    $form->{note} = $stored->{note} unless exists $form->{note};
    $dbh = $form->dbconnect(\%myconfig);
    my $sth = $dbh->prepare(qq|SELECT label, qty FROM cash_recon_denom WHERE recon_id = $edit_id|);
    $sth->execute;
    my %stored_qty = ();
    while (my $d = $sth->fetchrow_hashref) { $stored_qty{$d->{label}} = $d->{qty} }
    $sth->finish;
    $dbh->disconnect;
    if ($form->{clone}) {
      $form->{_stored_qty} = \%stored_qty;
      $edit_id = 0;
    } else {
      $form->{_stored_qty} = \%stored_qty;
      $form->{edit_id} = $edit_id;
    }
  }

  $form->{recondate} = $form->current_date(\%myconfig) unless $form->{recondate};

  my $date_num = $form->datetonum(\%myconfig, $form->{recondate});
  $form->isblank('recondate', $locale->text('Tanggal wajib diisi!')) unless $date_num;
  my $date_sql = sql_date($date_num);

  $dbh = $form->dbconnect(\%myconfig);

  $form->header;
  &calendar;

  if (!$form->{accno}) {
    # langkah 1: pilih akun + tanggal
    my $options = account_dropdown('');
    print qq|
<body onLoad="main.recondate.focus()">
<form method="post" name="main" action=$form->{script}>
<input type="hidden" name="action" value="display">
<input type="hidden" name="path" value="|.htmlescape($form->{path}).qq|">
<input type="hidden" name="login" value="|.htmlescape($form->{login}).qq|">

<table width=100%>
  <tr><th class=listtop>CashFlow - Rekonsiliasi</th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr valign=top>
          <th align=right nowrap>Akun</th>
          <td><select name=accno>$options</select></td>
        </tr>
        <tr valign=top>
          <th align=right nowrap>Tanggal</th>
          <td nowrap><input name=recondate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{recondate}).qq|">|.&js_calendar("main", "recondate").qq|</td>
        </tr>
        <tr valign=top>
          <th align=right nowrap>Catatan</th>
          <td><input name=note size=48></td>
        </tr>
      </table>
    </td>
  </tr>
</table>
<p>
<input class=submit type="submit" value="Tampilkan">
</form>
<p><a href="$form->{script}?action=history&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|">Riwayat Rekonsiliasi</a>
</body>
</html>
|;
    $dbh->disconnect;
    return;
  }

  # langkah 2: form hitung
  my $accno = $form->{accno};
  my $is_cash = is_fisik($accno);
  my $desc = $is_cash ? $FISIK_DESC : ($INPUT_ACCOUNTS{$accno} || '');
  if (!$desc) {
    $dbh->disconnect;
    $form->error('Akun tidak valid: '.htmlescape($accno));
  }

  my $cmp = compare_accno($accno);
  my $book = book_balance($dbh, $cmp, $date_sql);
  my $chart_id = $dbh->selectrow_array(
    qq|SELECT id FROM chart WHERE accno = '|.sqlesc($cmp).qq|'|);
  $dbh->disconnect;

  my $book_fmt = $form->format_amount(\%myconfig, $book, 2, "0");
  my $denoms_js = join(',', map { $_->[1] } @DENOMS);

  my $count_rows = '';
  if ($is_cash) {
    my %stored_qty = $form->{_stored_qty} ? %{ $form->{_stored_qty} } : ();
    my $group = '';
    my $row_i = 0;
    for my $i (0 .. $#DENOMS) {
      my ($label, $denom) = @{ $DENOMS[$i] };
      my $g = ($label =~ /^Koin/) ? 'Uang Koin' : 'Uang Kertas';
      if ($g ne $group) {
        if ($group eq 'Uang Koin') {
          $count_rows .= qq|<tr class=listsubtotal><td class=listsubtotal colspan=4 align=right style="padding:2px 4px"><input name="sub_koin" style="background:transparent;border:0;color:#fff;font-weight:bold;text-align:right" readonly tabindex="-1" value="0"></td></tr>|;
        }
        $group = $g;
        $row_i = 0;
        $count_rows .= qq|<tr class=listrow1 style="color:#336666"><th colspan=4 align=left style="color:#336666">$g</th></tr>|;
      }
      $row_i++; my $rclass = 'listrow' . ($row_i % 2);
      my $qty;
      if (defined $form->{"qty_$i"}) { $qty = int($form->{"qty_$i"} || 0) }
      elsif ($stored_qty{$label})    { $qty = int($stored_qty{$label}) }
      else                           { $qty = 0 }
      $count_rows .= qq|
        <tr class=$rclass>
          <td align=right>|.$form->format_amount(\%myconfig, $denom, 0).qq|</td>
          <td><input name="qty_$i" class="inputright" size=8 value="$qty" onChange="hitung()"></td>
          <td align=right><span id="qty_echo_$i">$qty</span></td>
          <td align=right><span id="amount_$i">0</span></td>
        </tr>|;
    }
    $count_rows .= qq|<tr class=listsubtotal><td class=listsubtotal colspan=4 align=right style="padding:2px 4px"><input name="sub_kertas" style="background:transparent;border:0;color:#fff;font-weight:bold;text-align:right" readonly tabindex="-1" value="0"></td></tr>|;
    $count_rows .= qq|<tr class=listtotal><td class=listtotal colspan=4 align=right style="padding:2px 4px"><input name="actual_total" style="background:transparent;border:0;color:#fff;font-weight:bold;text-align:right" readonly tabindex="-1" value="0"></td></tr>|;
    $count_rows = qq|
      <table width=100% border=0 cellpadding=2 style="table-layout:fixed">
        <colgroup><col style="width:60%"><col style="width:13%"><col style="width:13%"><col style="width:14%"></colgroup>
        <tr><th class=listtop colspan=4 align=left>Hitungan Fisik Uang - |.htmlescape($FISIK_DESC).qq|</th></tr>
         <tr class=listrow0><td colspan=4 align=left>Dibandingkan dengan |.htmlescape($COMPARE_DESC).qq|</td></tr>
        <tr class=listheading><th class=listheading align=right>Nilai</th><th class=listheading align=right>Jumlah</th><th class=listheading align=right>Hasil</th><th class=listheading align=right>Subtotal</th></tr>
        $count_rows
      </table>|;
  } else {
    $count_rows = qq|
      <table width=100% cellpadding=4 cellspacing=0 style="table-layout:fixed">
        <colgroup><col style="width:55%"><col style="width:45%"></colgroup>
        <tr><th class=listtop colspan=2 align=left>Saldo Aktual - |.htmlescape("$accno - $desc").qq|</th></tr>
        <tr>
          <th align=right nowrap>Saldo aktual (rekening koran / fisik)</th>
          <td><input name="actual_manual" class="inputright" size=16 value=""></td>
        </tr>
      </table>|;
  }

  print qq|
<body onLoad="hitung(); if (main.qty_0) main.qty_0.focus();">
<form method="post" name="main" action=$form->{script}>
<input type="hidden" name="action" value="save">
<input type="hidden" name="path" value="|.htmlescape($form->{path}).qq|">
<input type="hidden" name="login" value="|.htmlescape($form->{login}).qq|">
<input type="hidden" name="accno" value="|.htmlescape($accno).qq|">
<input type="hidden" name="chart_id" value="|.htmlescape($chart_id).qq|">
<input type="hidden" name="id" value="|.htmlescape($edit_id).qq|">
<input type="hidden" name="account_desc" value="|.htmlescape($desc).qq|">
<input type="hidden" name="book_balance" value="$book">
<input type="hidden" name="recondate" value="|.htmlescape($form->{recondate}).qq|">

<table width=100%>
  <tr><th class=listtop>|.($edit_id ? "CashFlow - Edit Record #$edit_id" : "CashFlow").qq| - |.htmlescape($accno).qq| |.htmlescape($desc).qq| - |.htmlescape($form->{recondate}).qq|</th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr><th align=right>Saldo Pembukuan (GL, per tanggal)</th><td align=right><b>$book_fmt</b></td></tr>
        <tr><th align=right>Catatan</th><td><input name="note" size=64 value="|.htmlescape($form->{note}).qq|"></td></tr>
      </table>
      <p>
      $count_rows
    </td>
  </tr>
  <tr height="10"></tr>
  <tr><td><input class=submit type="submit" value="Simpan Rekonsiliasi">
      <input class=submit type="button" value="Kembali" onClick="history.back()"></td></tr>
</table>
</form>

<script language="JavaScript">
function hitung() {
  var denoms = [$denoms_js];
  var total = 0, subKoin = 0, subKertas = 0;
  for (var i = 0; i < denoms.length; i++) {
    var q = parseFloat((document.main['qty_' + i].value + '').replace(/[^0-9.-]/g, ''));
    if (isNaN(q)) { q = 0; }
    var sub = q * denoms[i];
    var echo = document.getElementById('qty_echo_' + i);
    if (echo) { echo.textContent = String(q); }
    var el = document.getElementById('amount_' + i);
    if (el) { el.textContent = sub.toLocaleString('en-US', {minimumFractionDigits: 2, maximumFractionDigits: 2}); }
    total += sub;
    if (i < 2) { subKoin += sub; } else { subKertas += sub; }
  }
  var fmt2 = function (n) { return n.toLocaleString('en-US', {minimumFractionDigits: 2, maximumFractionDigits: 2}); };
  if (document.main.actual_total) document.main.actual_total.value = fmt2(total);
  if (document.main.sub_koin) document.main.sub_koin.value = fmt2(subKoin);
  if (document.main.sub_kertas) document.main.sub_kertas.value = fmt2(subKertas);
}
</script>
</body>
</html>
|;
}


sub save {

  $form->{title} = 'CashFlow - Hasil';

  my $accno = $form->{accno};
  my $is_cash = is_fisik($accno);
  my $desc = $is_cash ? $FISIK_DESC : ($INPUT_ACCOUNTS{$accno} || '');
  $form->error('Akun tidak valid!') unless $desc;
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
    } else {
      $actual = $form->parse_amount(\%myconfig, $form->{actual_manual}) || 0;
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
  } else {
    $actual = $form->parse_amount(\%myconfig, $form->{actual_manual}) || 0;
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

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };
  my $status_color = $status eq 'OK' ? '#0a7d12' : '#c00';

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>Rekonsiliasi Tersimpan - |.htmlescape($desc).qq| - |.htmlescape($form->{recondate}).qq|</th></tr>
  <tr height="5"></tr>
  <tr><td>
    <table width=100% border=0 cellpadding=2 style="table-layout:fixed">
      <colgroup><col style="width:78%"><col style="width:22%"></colgroup>
      <tr><th class=listtop colspan=2 align=left>Ringkasan</th></tr>
      <tr class=listrow0><th align=right>Saldo Pembukuan (GL)</th><td align=left>|.&{$fmt}($book).qq|</td></tr>
      <tr class=listrow1><th align=right>Saldo Aktual</th><td align=left>|.&{$fmt}($actual).qq|</td></tr>
      <tr class=listrow0><th align=right>Status</th><td><b style="color:$status_color">|.htmlescape($status).qq|</b></td></tr>
      <tr class=listrow1><th align=right>Selisih</th><td align=left><b style="color:#c00">|.&{$fmt}($diff).qq|</b></td></tr>
    </table>
  </td></tr>
  <tr height="10"></tr>
  <tr><td>
<a href="$form->{script}?action=view&id=$form->{recon_id}&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type="button" value="Lihat Detail"></a>
<a href="$form->{script}?action=display&id=$form->{recon_id}&clone=1&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type="button" value="Input Baru"></a>
<a href="$form->{script}?action=history&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type="button" value="Riwayat"></a>
  </td></tr>
</table>
</body>
</html>
|;
}


sub history {

  $form->{title} = 'CashFlow - Riwayat';

  my $dbh = $form->dbconnect(\%myconfig);
  my ($latest_id) = $dbh->selectrow_array(qq|SELECT max(id) FROM cash_recon|) || 0;

  my $sth = $dbh->prepare(qq|SELECT id,
                                    to_char(recon_date, 'YYYY-MM-DD') AS tgl,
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
        <td>|.htmlescape($r->{tgl}).qq| |.htmlescape($r->{jam}).qq|</td>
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
<a href="$form->{script}?action=display&id=$latest_id&clone=1&path=|.$form->escape($form->{path},1).qq|&login=|.$form->escape($form->{login},1).qq|"><input class=submit type="button" value="Input Baru"></a>
</body>
</html>
|;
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
    $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum FROM cash_recon WHERE id = $id|);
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

  my $period_start = fmt_ymd(period_start($r->{rdnum}));
  my $period_end   = fmt_ymd(period_end($r->{rdnum}));
  my $period_text  = "Periode $period_start s.d. $period_end";

  my $is_fisik_row = is_fisik($r->{accno});
  my $book_label = $is_fisik_row
    ? "$COMPARE_DESC s.d. $period_end"
    : "$r->{accno} $r->{account_desc} (GL) s.d. $period_end";
  my $actual_label = $is_fisik_row
    ? $FISIK_DESC
    : "Saldo Aktual $r->{accno} $r->{account_desc}";
  my $header_subject = $is_fisik_row ? $FISIK_DESC : "$r->{accno} $r->{account_desc}";

  # Saldo aktual GL semua akun kas/bank untuk periode berjalan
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
  my $ar_omset_label = "Omset $period_start s.d. $period_end";

  my $balance_rows_html = join("\n      ", map {
    my $i = $_ + 1;
    my $rclass = ($i % 2) ? 'listrow0' : 'listrow1';
    my $br = $bal_rows[$_];
    qq|<tr class=$rclass><th align=left>|.htmlescape($br->{label}).qq|</th><td align=right>|.$fmt->($br->{awal}).qq|</td><td align=right>|.$fmt->($br->{masuk}).qq|</td><td align=right>|.$fmt->($br->{keluar}).qq|</td><td align=right><b>|.$fmt->($br->{akhir}).qq|</b></td></tr>|
  } 0 .. $#bal_rows);

  # Pecahan uang (kas fisik)
  my $denom_rows = '';
  my ($sub_koin, $sub_kertas) = (0, 0);
  if (is_fisik($r->{accno})) {
    $dbh = $form->dbconnect(\%myconfig);
    my $sth = $dbh->prepare(qq|SELECT label, denomination, qty, amount FROM cash_recon_denom WHERE recon_id = $id|);
    $sth->execute;
    my %by_label = ();
    while (my $d = $sth->fetchrow_hashref) { $by_label{$d->{label}} = $d }
    $sth->finish;
    $dbh->disconnect;

    my $koin_rows = ''; my $kertas_rows = '';
    my $ki = 0; my $ti = 0;
    for my $d0 (@DENOMS) {
      my $label = $d0->[0];
      my $d = $by_label{$label} or next;
      my $is_koin = ($label =~ /^Koin/);
      if ($is_koin) { $ki++; $sub_koin += $d->{amount} || 0 } else { $ti++; $sub_kertas += $d->{amount} || 0 }
      my $rclass = 'listrow' . (($is_koin ? $ki : $ti) % 2);
      my $row = qq|\n        <tr class=$rclass><td align=right>|.$form->format_amount(\%myconfig, $d->{denomination}, 0).qq|</td><td align=right>|.$d->{qty}.qq|</td><td align=right>|.&{$fmt}($d->{amount}).qq|</td></tr>|;
      if ($is_koin) { $koin_rows .= $row } else { $kertas_rows .= $row }
    }

    $denom_rows = qq|
      <table width=100% border=0 cellpadding=2 style="table-layout:fixed">
        <colgroup><col style="width:60%"><col style="width:20%"><col style="width:20%"></colgroup>
        <tr><th class=listtop colspan=3 align=left>Hitungan Fisik Uang - |.htmlescape($FISIK_DESC).qq|</th></tr>
        <tr class=listrow0><td colspan=3 align=left>Dibandingkan dengan |.htmlescape($COMPARE_DESC).qq|</td></tr>
        <tr class=listheading><th class=listheading align=right>Nilai</th><th class=listheading align=right>Jumlah</th><th class=listheading align=right>Subtotal</th></tr>
        <tr class=listrow1 style="color:#336666"><th colspan=3 align=left style="color:#336666">Uang Koin</th></tr>
        $koin_rows
        <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right><b>|.&{$fmt}($sub_koin).qq|</b></td></tr>
        <tr class=listrow1 style="color:#336666"><th colspan=3 align=left style="color:#336666">Uang Kertas</th></tr>
        $kertas_rows
        <tr class=listsubtotal><td class=listsubtotal colspan=3 align=right><b>|.&{$fmt}($sub_kertas).qq|</b></td></tr>
        <tr class=listtotal><td class=listtotal colspan=3 align=right><b>|.&{$fmt}($r->{actual_total}).qq|</b></td></tr>
      </table>|;
  }

  if (!$r->{id}) {
    $denom_rows = qq|<p><b>Belum ada hitungan fisik uang tersimpan. Klik <i>Input Baru</i> untuk mengisi.</b></p>|;
  }

  my $input_by = $r->{id}
    ? htmlescape($r->{entered_by}) . qq| pada | . htmlescape($r->{created_at})
    : '-';

  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);

  my $edit_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=display&id=$id&path=$p&login=$lg"><input class=submit type="button" value="Edit Rekonsiliasi"></a>|
    : '';
  my $input_accno = is_fisik($r->{accno}) ? $FISIK_ACCNO : $r->{accno};
  my $new_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=display&input=1&id=$id&clone=1&accno=$input_accno&path=$p&login=$lg"><input class=submit type="button" value="Input Baru"></a>|
    : qq|<a href="$form->{script}?action=display&input=1&accno=$FISIK_ACCNO&path=$p&login=$lg"><input class=submit type="button" value="Input Baru"></a>|;
  my $trace_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=trace&id=$id&path=$p&login=$lg"><input class=submit type="button" value="Lacak Selisih"></a>|
    : '';
  my $print_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=print&id=$id&path=$p&login=$lg"><input class=submit type="button" value="Print"></a>|
    : '';
  my $over_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=overpay&type=all&recon_id=$id&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kelebihan Pembayaran"></a>|
    : '';
  my $under_btn = $r->{id}
    ? qq|<a href="$form->{script}?action=underpay&type=all&recon_id=$id&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kekurangan Bayar"></a>|
    : '';

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>|.($r->{id} ? "Rekonsiliasi #" . $r->{id} : 'CashFlow - Detail (belum disimpan)').qq| - |.htmlescape($header_subject).qq| - |.fmt_ymd($r->{rdnum}).qq|</th></tr>
  <tr height="5"></tr>
</table>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed; margin-bottom:6px">
  <tr class=listheading><th class=listheading colspan=5 align=left>Saldo Aktual (GL) - |.htmlescape($period_text).qq|</th></tr>
  <tr class=listrow1 style="color:#336666"><th align=left style="color:#336666">Akun</th><th align=right style="color:#336666">Saldo Awal</th><th align=right style="color:#336666">Pemasukan</th><th align=right style="color:#336666">Pengeluaran</th><th align=right style="color:#336666">Saldo Akhir</th></tr>
  $balance_rows_html
  <tr class=listtotal><th class=listtotal align=left></th><td class=listtotal align=right><b>|.$fmt->($tot_awal).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_masuk).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_keluar).qq|</b></td><td class=listtotal align=right><b>|.$fmt->($tot_akhir).qq|</b></td></tr>
</table>

<p style="margin:2pt 0"><b>$cs_total pelanggan &middot; <span style="color:#0a7d12">$cs_active aktif</span> &middot; <span style="color:#c00">$cs_susp suspend</span></b></p>

<table width=100% border=0 cellpadding=2 style="margin-bottom:6px">
  <tr><th class=listtop colspan=8 align=left>Outstanding</th></tr>
  <tr class=listheading>
    <th class=listheading align=center>Difference AR</th>
    <th class=listheading align=center>Difference AP</th>
    <th class=listheading align=center>|.htmlescape($ar_omset_label).qq|</th>
    <th class=listheading align=center>Outstanding AR</th>
    <th class=listheading align=center>Total Paid</th>
    <th class=listheading align=center>Progress</th>
    <th class=listheading align=center>Outstanding AP</th>
    <th class=listheading align=center>Balancing</th>
  </tr>
  <tr class=listrow0>
    <td align=right><b style="color:#0a7d12">|.$fmt->($over_ar).qq|</b></td>
    <td align=right><b style="color:#ff8c00">|.$fmt->($over_ap).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($ar_omset).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($outstanding_ar).qq|</b></td>
    <td align=right><b style="color:#0a7d12">|.$fmt->($ar_paid).qq|</b></td>
    <td align=right><b style="color:#800080">$ar_progress</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($outstanding_ap).qq|</b></td>
    <td align=right><b style="color:#c00">|.$fmt->($balancing).qq|</b></td>
  </tr>
</table>

<table>
  <tr><th align=right>|.htmlescape($book_label).qq|</th><td align=left>|.&{$fmt}($book_live).qq|</td></tr>
  <tr><th align=right>|.htmlescape($actual_label).qq|</th><td align=left>|.&{$fmt}($r->{actual_total}).qq|</td></tr>
  <tr><th align=right>Subtotal Uang Koin</th><td align=left>|.&{$fmt}($sub_koin).qq|</td></tr>
  <tr><th align=right>Subtotal Uang Kertas</th><td align=left>|.&{$fmt}($sub_kertas).qq|</td></tr>
  <tr><th align=right>Status</th><td><b style="color:$status_color">|.htmlescape($status_live).qq|</b></td></tr>
  <tr><th align=right>Selisih</th><td align=left><b style="color:#c00">|.&{$fmt}($diff_live).qq|</b></td></tr>
  <tr><th align=right>Input oleh</th><td>$input_by</td></tr>
  <tr><th align=right>Catatan</th><td>|.htmlescape($r->{note}).qq|</td></tr>
</table>
<p>
$denom_rows
<p>
$edit_btn
$new_btn
<a href="$form->{script}?action=display&input=1&path=$p&login=$lg"><input class=submit type="button" value="Input Bank (1010-1012)"></a>
$trace_btn
$print_btn
<a href="$form->{script}?action=history&path=$p&login=$lg"><input class=submit type="button" value="Riwayat"></a>
$over_btn
$under_btn
<a href="ap.pl?path=bin/mozilla&action=add&type=transaction&login=$lg"><input class=submit type="button" value="Tambah Pengeluaran"></a>
<a href="ar.pl?path=bin/mozilla&action=add&type=transaction&login=$lg"><input class=submit type="button" value="Tambah Penerimaan"></a>
</body>
</html>
|;
}


sub trace {

  $form->{title} = 'CashFlow - Lacak Selisih (GL)';

  my $id = int($form->{id} || 0);
  $form->error('ID tidak valid!') unless $id;

  my $dbh = $form->dbconnect(\%myconfig);
  my $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum FROM cash_recon WHERE id = $id|);
  $form->error('Data tidak ditemukan!') unless $r;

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
  my $start_disp = fmt_ymd($start);
  my $end_disp   = fmt_ymd(period_end($r->{rdnum}));

  $form->header;
  print qq|
<body>
<table width=100%>
  <tr><th class=listtop>Lacak Selisih - |.htmlescape($trace_subject).qq| - Rekonsiliasi #$id</th></tr>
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


sub print {

  $form->{title} = 'CashFlow - Print';

  my $id = int($form->{id} || 0);
  $form->error('ID tidak valid!') unless $id;

  my $dbh = $form->dbconnect(\%myconfig);
  my $r = $dbh->selectrow_hashref(qq|SELECT *, to_char(recon_date, 'YYYYMMDD') AS rdnum FROM cash_recon WHERE id = $id|);
  $dbh->disconnect;
  $form->error('Data tidak ditemukan!') unless $r;

  # Saldo pembukuan dihitung hidup dari jurnal GL sampai akhir siklus berjalan.
  $dbh = $form->dbconnect(\%myconfig);
  my $cmp = compare_accno($r->{accno});
  my $book_live = book_balance_cycle($dbh, $cmp, $r->{rdnum});
  $dbh->disconnect;

  my $diff_live = $r->{actual_total} - $book_live;
  my $status_live = (abs($diff_live) < 0.005) ? 'OK' : 'SELISIH';
  my $status_color = ($status_live eq 'OK') ? '#0a7d12' : '#c00';
  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], 2, "0") };

  my $period_start = fmt_ymd(period_start($r->{rdnum}));
  my $period_end   = fmt_ymd(period_end($r->{rdnum}));
  my $period_text  = "Periode $period_start s.d. $period_end";

  # Sama dengan kotak Saldo Aktual (GL) di halaman Detail.
  my @PRINT_ACCOUNTS = (
    { accno => '1010', label => 'Bank BCA' },
    { accno => '1011', label => 'Bank Mandiri' },
    { accno => '1012', label => 'a/c DANA' },
    { accno => '1015', label => 'Kas Rupiah' },
    { accno => '1014', label => "Kas B'Opi" },
    { accno => '1013', label => 'Kas Umar' },
  );
  my @bal_rows;
  $dbh = $form->dbconnect(\%myconfig);
  for my $a (@PRINT_ACCOUNTS) {
    my $b = period_balance($dbh, $a->{accno}, $r->{rdnum}) || {};
    my $awal = $b->{saldo_awal} || 0;
    my $masuk = $b->{pemasukan} || 0;
    my $keluar = $b->{pengeluaran} || 0;
    push @bal_rows, { label => $a->{label}, awal => $awal, masuk => $masuk, keluar => $keluar, akhir => $awal + $masuk - $keluar };
  }

  my ($tot_awal, $tot_masuk, $tot_keluar, $tot_akhir) = (0, 0, 0, 0);
  for (@bal_rows) {
    $tot_awal += $_->{awal}; $tot_masuk += $_->{masuk};
    $tot_keluar += $_->{keluar}; $tot_akhir += $_->{akhir};
  }

  # Outstanding AR & AP; pelanggan Suspend tidak ikut dihitung.
  my ($outstanding_ar, $ar_total, $ar_paid) = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(a.amount - a.paid), 0), COALESCE(SUM(a.amount), 0), COALESCE(SUM(a.paid), 0)
    FROM ar a JOIN customer c ON (c.id = a.customer_id)
    WHERE a.approved = '1' AND a.paid != a.amount
      AND (c.isp_status IS NULL OR c.isp_status != 'Suspend')|);
  my $outstanding_ap = $dbh->selectrow_array(qq|SELECT COALESCE(SUM(amount - paid), 0) FROM ap WHERE approved = '1' AND paid != amount|);
  my $over_ar = $dbh->selectrow_array(qq|SELECT COALESCE(SUM(paid - amount), 0) FROM ar WHERE approved = '1' AND amount > 0 AND paid > amount|);
  my $over_ap = $dbh->selectrow_array(qq|SELECT COALESCE(SUM(paid - amount), 0) FROM ap WHERE approved = '1' AND amount > 0 AND paid > amount|);
  my $start_sql = sql_date(period_start($r->{rdnum}));
  my $end_sql   = sql_date(period_end($r->{rdnum}));
  my $ar_omset = $dbh->selectrow_array(qq|
    SELECT COALESCE(SUM(amount), 0) FROM ar WHERE approved = '1'
    AND transdate >= date '$start_sql' AND transdate <= date '$end_sql'|);
  my $cs_total  = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer|) || 0;
  my $cs_susp   = $dbh->selectrow_array(qq|SELECT COUNT(*) FROM customer WHERE isp_status = 'Suspend'|) || 0;
  my $cs_active = $cs_total - $cs_susp;

  my %defaults = $form->get_defaults($dbh, [qw(company address tel fax companyemail companywebsite businessnumber)]);
  $dbh->disconnect;
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $balancing = $tot_akhir - $outstanding_ap;
  my $ar_progress = ($ar_total > 0) ? sprintf("%.2f%%", ($ar_paid / $ar_total) * 100) : "0.00%";
  my $ar_omset_label = "Omset $period_start s.d. $period_end";

  # Hitungan pecahan uang (kas) atau saldo rekening (bank).
  my $is_cash = is_fisik($r->{accno});
  my ($sub_koin, $sub_kertas) = (0, 0);
  my $fmt0 = sub { $form->format_amount(\%myconfig, $_[0], 0) };
  my $denom_title = '';
  my $denom_table = '';

  if ($is_cash) {
    my $dbh2 = $form->dbconnect(\%myconfig);
    my $sth = $dbh2->prepare(qq|SELECT label, denomination, qty, amount FROM cash_recon_denom WHERE recon_id = $id|);
    $sth->execute || $form->dberror('SELECT cash_recon_denom');
    my %by_label = ();
    while (my $d = $sth->fetchrow_hashref) { $by_label{$d->{label}} = $d }
    $sth->finish;
    $dbh2->disconnect;

    my ($koin_rows, $kertas_rows) = ('', '');
    for my $d0 (@DENOMS) {
      my ($label, $denom) = @$d0;
      my $d = $by_label{$label} or next;
      my $is_koin = ($label =~ /^Koin/);
      my $row = qq|<tr><td align=right>|.&{$fmt0}($d->{denomination}).qq|</td><td align=right>|.$d->{qty}.qq|</td><td align=right>|.&{$fmt}($d->{amount}).qq|</td></tr>|;
      if ($is_koin) { $sub_koin += $d->{amount} || 0; $koin_rows .= $row }
      else { $sub_kertas += $d->{amount} || 0; $kertas_rows .= $row }
    }

    $denom_title = "Hitungan Fisik Uang - $FISIK_DESC (vs $COMPARE_DESC)";
    $denom_table = qq|<table width=100% border=1 bordercolor=#000 cellpadding=2 cellspacing=0 style="border-collapse:collapse; font-size:8pt">
  <tr><th align=right>Nilai</th><th align=right>Jumlah</th><th align=right>Subtotal</th></tr>
  $koin_rows
  <tr><th colspan=2 align=right>Subtotal Uang Koin</th><td align=right><b>|.&{$fmt}($sub_koin).qq|</b></td></tr>
  $kertas_rows
  <tr><th colspan=2 align=right>Subtotal Uang Kertas</th><td align=right><b>|.&{$fmt}($sub_kertas).qq|</b></td></tr>
  <tr><th colspan=2 align=right>TOTAL</th><td align=right><b>|.&{$fmt}($r->{actual_total}).qq|</b></td></tr>
</table>|;
  } else {
    $denom_title = "Saldo Aktual Manual - $r->{accno} $r->{account_desc}";
    $denom_table = qq|<table width=100% border=1 bordercolor=#000 cellpadding=2 cellspacing=0 style="border-collapse:collapse; font-size:8pt">
  <colgroup><col style="width:90%"><col style="width:10%"></colgroup>
  <tr><th align=right>Saldo Aktual (input manual)</th><td align=right><b>|.&{$fmt}($r->{actual_total}).qq|</b></td></tr>
</table>|;
  }

  my $book_label = $is_cash
    ? "$COMPARE_DESC s.d. $period_end"
    : "$r->{accno} $r->{account_desc} (GL) s.d. $period_end";
  my $actual_label = $is_cash ? $FISIK_DESC : "Saldo Aktual $r->{accno} $r->{account_desc}";

  $form->{cs_total}      = $cs_total;
  $form->{cs_active}     = $cs_active;
  $form->{cs_susp}       = $cs_susp;
  $form->{status_color}  = $status_color;
  $form->{period_text}   = $period_text;
  $form->{recon_id}      = $r->{id};
  $form->{accno}         = $r->{accno};
  $form->{account_desc}  = $r->{account_desc};
  $form->{book_label}    = $book_label;
  $form->{actual_label}  = $actual_label;
  $form->{recon_date}    = fmt_ymd($r->{rdnum});
  $form->{book_balance}  = &$fmt($book_live);
  $form->{actual_total}  = &$fmt($r->{actual_total});
  $form->{sub_koin}      = &$fmt($sub_koin);
  $form->{sub_kertas}    = &$fmt($sub_kertas);
  $form->{diff_live}     = &$fmt($diff_live);
  $form->{status_live}   = $status_live;
  $form->{note}          = $r->{note};
  $form->{entered_by}    = $r->{entered_by};
  $form->{created_at}    = $r->{created_at};

  @{ $form->{gl_name} }   = map { $_->{label} } @bal_rows;
  @{ $form->{gl_awal} }   = map { &$fmt($_->{awal}) } @bal_rows;
  @{ $form->{gl_masuk} }  = map { &$fmt($_->{masuk}) } @bal_rows;
  @{ $form->{gl_keluar} } = map { &$fmt($_->{keluar}) } @bal_rows;
  @{ $form->{gl_akhir} }  = map { &$fmt($_->{akhir}) } @bal_rows;
  $form->{gl_tot_awal}    = &$fmt($tot_awal);
  $form->{gl_tot_masuk}   = &$fmt($tot_masuk);
  $form->{gl_tot_keluar}  = &$fmt($tot_keluar);
  $form->{gl_tot_akhir}   = &$fmt($tot_akhir);

  $form->{difference_ar}   = &$fmt($over_ar);
  $form->{difference_ap}   = &$fmt($over_ap);
  $form->{outstanding_ar}  = &$fmt($outstanding_ar);
  $form->{ar_paid}         = &$fmt($ar_paid);
  $form->{ar_omset}        = &$fmt($ar_omset);
  $form->{ar_omset_label}  = $ar_omset_label;
  $form->{ar_progress}     = $ar_progress;
  $form->{outstanding_ap}  = &$fmt($outstanding_ap);
  $form->{balancing}       = &$fmt($balancing);

  $form->{denom_title}    = $denom_title;
  $form->{denom_table}    = $denom_table;
  $form->{now}            = scalar localtime;

  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{IN}        = 'reconciliation.html';
  $form->{format}    = 'html';
  $form->{media}     = 'screen';
  $form->{formname}  = 'reconciliation';
  $form->{OUT}       = '';
  $form->{copies}    = 1;

  $form->format_string(qw(company address tel fax companyemail companywebsite businessnumber accno account_desc book_label actual_label recon_date note entered_by created_at status_live denom_title));
  $form->parse_template(\%myconfig, $userspath, $dvipdf, $xelatex);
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
        <td>|.htmlescape($r->{transdate}).qq|</td>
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
  my $recon_id = ($form->{recon_id} && $form->{recon_id} =~ /^\d+$/) ? $form->{recon_id} : '';
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $back_btn = $recon_id
    ? qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="Kembali ke Detail"></a>|
    : qq|<input class=submit type="button" value="Kembali" onClick="history.back()">|;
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
  my $recon_id = ($form->{recon_id} && $form->{recon_id} =~ /^\d+$/) ? $form->{recon_id} : '';
  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $back_btn = $recon_id
    ? qq|<a href="$form->{script}?action=view&id=$recon_id&path=$p&login=$lg"><input class=submit type="button" value="Kembali ke Detail"></a>|
    : qq|<input class=submit type="button" value="Kembali" onClick="history.back()">|;
  my $alt_btn = qq|<a href="$form->{script}?action=overpay&type=all|.($recon_id?"&recon_id=$recon_id":'').qq|&path=$p&login=$lg"><input class=submit type="button" value="Lacak Kelebihan Pembayaran"></a>|;
  $form->header;
  print qq|<body>$body<p>$back_btn $alt_btn</body></html>|;
}

1;
# end of main
