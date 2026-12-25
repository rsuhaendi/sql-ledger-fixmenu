#=====================================================================
# SQL-Ledger - Kasbon (pinjaman karyawan / piutang)
#
# Kasbon dicatat sebagai transaksi AR agar muncul di laporan/piutang
# AR: debit akun Piutang (link AR), kredit akun kas/bank sumber dana,
# sehingga saldo kas/bank (aset) berkurang sebesar pinjaman.
# Metadata pinjaman disimpan di tabel kasbon dengan link ar_id.
# Pelunasan dilakukan lewat penerimaan AR standar (Cash > Receipt
# atas transaksi AR kasbon) atau pembayaran pada transaksi AR terkait.
#=====================================================================

require "$form->{path}/js.pl";

1;

sub _ensure_table {
  my ($dbh) = @_;
  # Jangan CREATE tiap request: NOTICE "already exists" dari Postgres
  # tertangkap handler warning frontend dan tercetak ke halaman.
  # Cek dulu keberadaan tabel/index-nya; buat hanya yang belum ada,
  # dengan warning diarahkan ke log server (seperti ensure_custom_schema).
  my $has = sub {
    my ($name) = @_;
    my ($ok) = eval { $dbh->selectrow_array("SELECT 1 FROM pg_class WHERE relname = ?", undef, $name) };
    return $ok;
  };
  return if $has->('kasbon') && $has->('kasbon_ar_id_idx') && $has->('kasbon_employee_id_idx');

  local $SIG{__WARN__} = sub { print STDERR $_[0] };
  if (!$has->('kasbon')) {
    $dbh->do(qq|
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
      )|);
  }
  $dbh->do("CREATE INDEX IF NOT EXISTS kasbon_ar_id_idx ON kasbon(ar_id)") if !$has->('kasbon_ar_id_idx');
  $dbh->do("CREATE INDEX IF NOT EXISTS kasbon_employee_id_idx ON kasbon(employee_id)") if !$has->('kasbon_employee_id_idx');
}

sub _iso_date {
  my ($s) = @_;
  return '' if !defined $s || $s eq '';
  return $s if $s =~ /^\d{4}-\d{2}-\d{2}$/;
  # terima juga format tanggal pemakai (mis. mm-dd-yy)
  my $num = $form->datetonum(\%myconfig, $s);
  return (substr($num, 0, 4) . "-" . substr($num, 4, 2) . "-" . substr($num, 6, 2))
    if $num =~ /^\d{8}$/;
  return '';
}

sub _display_date {
  my ($s) = @_;
  my $iso = _iso_date($s);
  return '' if !$iso;
  my $num = substr($iso, 0, 4) . substr($iso, 5, 2) . substr($iso, 8, 2);
  return $locale->date(\%myconfig, $num);
}

sub _accounts {
  my ($dbh) = @_;

  # Akun piutang AR: token link tepat "AR" (bukan AR_amount/AR_paid/AR_tax)
  my $ar = $dbh->selectall_arrayref(qq|
    SELECT id, accno, description, link
      FROM chart
     WHERE charttype = 'A'
       AND (link = 'AR' OR link LIKE 'AR:%' OR link LIKE '%:AR:%' OR link LIKE '%:AR')
     ORDER BY accno|, { Slice => {} });

  # Sumber dana: akun kas/bank yang terhubung sebagai akun pembayaran
  my $cash = $dbh->selectall_arrayref(qq|
    SELECT id, accno, description, link
      FROM chart
     WHERE charttype = 'A'
       AND category = 'A'
       AND (link = 'AR_paid' OR link LIKE 'AR_paid:%' OR link LIKE '%:AR_paid:%' OR link LIKE '%:AR_paid'
            OR link = 'AP_paid' OR link LIKE 'AP_paid:%' OR link LIKE '%:AP_paid:%' OR link LIKE '%:AP_paid')
     ORDER BY accno|, { Slice => {} });

  if (!$cash || !@$cash) {
    $cash = $dbh->selectall_arrayref(qq|
      SELECT id, accno, description, link
        FROM chart
       WHERE charttype = 'A'
         AND category = 'A'
         AND NOT (link = 'AR' OR link LIKE 'AR:%' OR link LIKE '%:AR:%' OR link LIKE '%:AR')
       ORDER BY accno|, { Slice => {} });
  }

  return ($ar, $cash);
}

sub _employees {
  my ($dbh) = @_;
  my $emp = eval {
    $dbh->selectall_arrayref(qq|
      SELECT id, name, employeenumber
        FROM employee
       WHERE enddate IS NULL OR enddate > current_date
       ORDER BY name|, { Slice => {} });
  };
  return $emp || [];
}

# Satu customer generik untuk semua kasbon agar transaksi terbaca di
# laporan AR (yang JOIN customer), tanpa membuat customer per karyawan.
# Nama karyawan dicatat di ar.employee_id dan tabel kasbon.
sub _kasbon_customer_id {
  my ($dbh, $curr) = @_;
  my ($cid) = $dbh->selectrow_array(
    "SELECT id FROM customer WHERE customernumber = 'KSB-EMP'");
  return $cid if $cid;
  my $sth = $dbh->prepare(qq|
    INSERT INTO customer (name, customernumber, curr, terms)
    VALUES ('Karyawan (Kasbon)', 'KSB-EMP', ?, 0)
    RETURNING id|);
  $sth->execute($curr);
  ($cid) = $sth->fetchrow_array;
  $sth->finish;
  return $cid;
}

sub add {

  $form->{title} = $locale->text('Kasbon');

  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);
  my ($ar_accounts, $cash_accounts) = _accounts($dbh);
  my $employees = _employees($dbh);
  $dbh->disconnect;

  my $default_ar = $form->{ar_account_id} || ($ar_accounts->[0]{id} || '');
  my $default_cash = $form->{cash_account_id} || ($cash_accounts->[0]{id} || '');
  my $employee_id = $form->{employee_id} || '';
  my $description = $form->{description} || 'Kasbon';
  my $notes = $form->{notes} || '';
  my $amount = $form->{amount} || '';
  my $transdate = _display_date($form->{transdate}) || $form->current_date(\%myconfig);
  my $duedate = _display_date($form->{duedate});
  my $reference = $form->{reference} || '';

  $employee_options = "";
  for my $e (@$employees) {
    my $sel = ($employee_id ne '' && $employee_id =~ /^\d+$/ && $employee_id == $e->{id}) ? ' selected' : '';
    my $label = $form->quote($e->{name} || '');
    $label .= $form->quote(" ($e->{employeenumber})") if $e->{employeenumber};
    $employee_options .= qq|<option value="$e->{id}"$sel>$label</option>\n|;
  }

  $ar_options = "";
  for my $a (@$ar_accounts) {
    my $sel = ($default_ar ne '' && $default_ar == $a->{id}) ? ' selected' : '';
    $ar_options .= qq|<option value="$a->{id}"$sel>| . $form->quote(($a->{accno} || '') . ' -- ' . ($a->{description} || '')) . qq|</option>\n|;
  }

  $cash_options = "";
  for my $a (@$cash_accounts) {
    my $sel = ($default_cash ne '' && $default_cash == $a->{id}) ? ' selected' : '';
    $cash_options .= qq|<option value="$a->{id}"$sel>| . $form->quote(($a->{accno} || '') . ' -- ' . ($a->{description} || '')) . qq|</option>\n|;
  }

  $form->helpref("kasbon", $myconfig{countrycode});

  $form->header;
  &calendar;

  print qq|
<body>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(path login));

  $message_row = "";
  if ($form->{error_message}) {
    $message_row = qq|  <tr><td><b>| . $form->quote($form->{error_message}) . qq|</b></td></tr>\n|;
  } elsif ($form->{message}) {
    $message_row = qq|  <tr><td><b>| . $form->quote($form->{message}) . qq|</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('Tanggal').qq|</th>
          <td nowrap><input name=transdate size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($transdate).qq|">|.&js_calendar("main", "transdate").qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Jatuh Tempo').qq|</th>
          <td nowrap><input name=duedate size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($duedate).qq|">|.&js_calendar("main", "duedate").qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('No. Referensi').qq|</th>
          <td><input name=reference size=15 value="|.$form->quote($reference).qq|"> |.$locale->text('(otomatis jika kosong)').qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Karyawan').qq|</th>
          <td><select name=employee_id>
            <option value="">-- |.$locale->text('pilih karyawan').qq| --</option>
            $employee_options
          </select></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Jumlah Pinjaman').qq|</th>
          <td><input name=amount size=15 class=inputright value="|.$form->quote($amount).qq|"></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Akun Piutang (AR)').qq|</th>
          <td><select name=ar_account_id>
            <option value="">-- |.$locale->text('pilih akun AR').qq| --</option>
            $ar_options
          </select></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Sumber Dana (Kas/Bank)').qq|</th>
          <td><select name=cash_account_id>
            <option value="">-- |.$locale->text('pilih akun kas/bank').qq| --</option>
            $cash_options
          </select></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Keterangan').qq|</th>
          <td><input name=description size=35 value="|.$form->quote($description).qq|"></td>
        </tr>
        <tr>
          <th align=right valign=top nowrap>|.$locale->text('Catatan').qq|</th>
          <td><textarea name=notes rows=3 cols=40 wrap=soft>|.$form->quote($notes).qq|</textarea></td>
        </tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>

<input type=hidden name=action value="kasbon_action">
<input class=submit type=submit name=kasbon_save value="|.$locale->text('Simpan Kasbon').qq|">
<input class=submit type=submit name=kasbon_list value="|.$locale->text('Daftar Kasbon').qq|">

</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;

}

sub kasbon_action {
  # Dispatcher tombol Simpan/Daftar seperti Print di Payroll Transactions
  if ($form->{kasbon_list}) {
    &list;
    return;
  }
  &post;
}

sub post {
  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my $transdate = _iso_date($form->{transdate});
  my $duedate = _iso_date($form->{duedate}) || $transdate;
  my $reference = $form->{reference} || '';
  $reference =~ s/^\s+|\s+$//g;
  my $employee_id = $form->{employee_id} || '';
  my $notes = $form->{notes} || '';
  my $description = $form->{description} || 'Kasbon';
  $description =~ s/^\s+|\s+$//g;
  $description = 'Kasbon' if $description eq '';
  my $amount = $form->parse_amount(\%myconfig, $form->{amount} || '');
  $amount = 0 if !defined $amount || $amount eq '';
  my $ar_account_id = $form->{ar_account_id} || '';
  my $cash_account_id = $form->{cash_account_id} || '';

  my @errors;
  push @errors, 'Tanggal wajib diisi dengan benar.' if !$transdate;
  push @errors, 'Jumlah pinjaman harus lebih dari 0.' if !($amount > 0);
  push @errors, 'Karyawan wajib dipilih.' if $employee_id !~ /^\d+$/;
  push @errors, 'Akun piutang (AR) wajib dipilih.' if !$ar_account_id;
  push @errors, 'Akun sumber dana (kas/bank) wajib dipilih.' if !$cash_account_id;
  push @errors, 'Akun AR dan akun sumber dana tidak boleh sama.'
    if $ar_account_id && $cash_account_id && $ar_account_id == $cash_account_id;

  my ($employee_name, $employeenumber);
  if ($employee_id =~ /^\d+$/) {
    ($employee_name, $employeenumber) = $dbh->selectrow_array(
      "SELECT name, employeenumber FROM employee WHERE id = ?", undef, $employee_id);
    push @errors, 'Karyawan tidak ditemukan.' if !$employee_name;
  }

  my $ar = $dbh->selectrow_hashref(
    "SELECT id, accno, description, link FROM chart WHERE id = ?", undef, $ar_account_id);
  my $cash = $dbh->selectrow_hashref(
    "SELECT id, accno, description, link FROM chart WHERE charttype = 'A' AND id = ?", undef, $cash_account_id);
  push @errors, 'Akun AR tidak ditemukan.' if !$ar;
  push @errors, 'Akun kas/bank tidak ditemukan.' if !$cash;
  if ($ar && (':' . ($ar->{link} || '') . ':') !~ /:AR:/) {
    push @errors, "Akun yang dipilih ($ar->{accno}) bukan akun AR (link AR).";
  }

  if (@errors) {
    $dbh->disconnect;
    $form->{error_message} = join(' ', @errors);
    &add;
    return;
  }

  my $curr = substr($form->get_currencies(\%myconfig, $dbh) || '', 0, 3) || 'IDR';
  my $desc_full = ($description =~ /^\s*Kasbon\s*$/i)
    ? "Kasbon - $employee_name"
    : $description;

  my $ok = eval {
    $dbh->{AutoCommit} = 0;

    my $customer_id = _kasbon_customer_id($dbh, $curr);
    die "Gagal membuat customer kasbon" if !$customer_id;

    if (!$reference) {
      my ($n) = $dbh->selectrow_array("SELECT COALESCE(MAX(id),0)+1 FROM kasbon");
      $reference = sprintf('KSB-%05d', $n || 1);
    }
    while ($dbh->selectrow_array("SELECT 1 FROM ar WHERE invnumber = ?", undef, $reference)) {
      my ($n) = $dbh->selectrow_array("SELECT COALESCE(MAX(id),0)+1 FROM kasbon");
      $reference = sprintf('KSB-%05d', $n || 1);
    }

    my $sth = $dbh->prepare(qq|
      INSERT INTO ar (invnumber, customer_id, transdate, duedate, amount, netamount,
                      paid, datepaid, invoice, approved, employee_id, notes,
                      description, curr, exchangerate, department_id)
      VALUES (?, ?, ?, ?, ?,  ?, 0, NULL, '1', '1', ?, ?, ?, ?, 1, 0)
      RETURNING id|);
    $sth->execute($reference, $customer_id, $transdate, $duedate, $amount, $amount,
                  $employee_id, $notes, $desc_full, $curr);
    my ($ar_id) = $sth->fetchrow_array;
    $sth->finish;
    die "Gagal membuat transaksi AR" if !$ar_id;

    # Jurnal pencairan: debit Piutang (negatif di acc_trans SL),
    # kredit Kas/Bank (positif) sehingga saldo kas/bank turun.
    my $sth2 = $dbh->prepare(qq|
      INSERT INTO acc_trans (trans_id, chart_id, amount, transdate, memo, approved, fx_transaction)
      VALUES (?, ?, ?, ?, ?, '1', '0')|);
    $sth2->execute($ar_id, $ar->{id}, ($amount * -1), $transdate, $desc_full);
    $sth2->execute($ar_id, $cash->{id}, $amount, $transdate, $desc_full);
    $sth2->finish;

    my $sth3 = $dbh->prepare(qq|
      INSERT INTO kasbon (ar_id, employee_id, employee_name, transdate, duedate, amount, description, notes)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      RETURNING id|);
    $sth3->execute($ar_id, $employee_id, $employee_name, $transdate, $duedate,
                   $amount, $desc_full, $notes);
    my ($kasbon_id) = $sth3->fetchrow_array;
    $sth3->finish;

    my %audittrail = ( tablename => 'ar',
                       reference => $reference,
                       formname => 'transaction',
                       action => 'posted',
                       id => $ar_id );
    $form->audittrail($dbh, "", \%audittrail);

    $dbh->commit;
    $form->{kasbon_id} = $kasbon_id;
    $form->{ar_id} = $ar_id;
    1;
  };

  if (!$ok) {
    my $err = $@ || 'Unknown error';
    $err =~ s/\s+/ /g;
    eval { $dbh->rollback; };
    $dbh->disconnect;
    $form->{error_message} = "Gagal menyimpan kasbon: $err";
    &add;
    return;
  }

  $dbh->disconnect;
  $form->{message} = "Kasbon berhasil disimpan (No. $reference). Tercatat di AR.";
  &list;
}

sub list {

  $form->{title} = $locale->text('Kasbon');

  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my %defaults = $form->get_defaults($dbh, \@{['precision']});
  $form->{precision} = $defaults{precision} || 2;

  my $q = $dbh->prepare(qq|
    SELECT k.id, k.ar_id, k.employee_id, k.employee_name, k.transdate, k.duedate,
           k.amount, k.description, k.notes,
           a.invnumber, a.paid, a.amount AS ar_amount
      FROM kasbon k
      LEFT JOIN ar a ON a.id = k.ar_id
     ORDER BY k.transdate DESC, k.id DESC
     LIMIT 500|);
  $q->execute;

  $form->helpref("kasbon", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(path login));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>| . $form->quote($form->{message}) . qq|</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
          <th align=left>|.$locale->text('Tanggal').qq|</th>
          <th align=left>|.$locale->text('No. Referensi').qq|</th>
          <th align=left>|.$locale->text('Karyawan').qq|</th>
          <th align=left>|.$locale->text('Keterangan').qq|</th>
          <th align=right>|.$locale->text('Jumlah').qq|</th>
          <th align=right>|.$locale->text('Dibayar').qq|</th>
          <th align=right>|.$locale->text('Sisa').qq|</th>
          <th align=left>|.$locale->text('Status').qq|</th>
        </tr>
|;

  $i = 0;
  $total = 0;
  $total_outstanding = 0;
  while (my $r = $q->fetchrow_hashref) {
    $i++;
    $j = $i % 2;
    my $amount = ($r->{ar_amount} || $r->{amount} || 0) + 0;
    my $paid = ($r->{paid} || 0) + 0;
    my $outstanding = $amount - $paid;
    $outstanding = 0 if $outstanding < 0.0001 && $outstanding > -0.0001;
    $total += $amount;
    $total_outstanding += $outstanding;
    my $status = ($outstanding <= 0.005) ? $locale->text('Lunas') : $locale->text('Belum lunas');
    my $name = $form->quote($r->{employee_name} || '');
    my $ref = $form->quote($r->{invnumber} || '');
    my $desc = $form->quote($r->{description} || '');
    my $date = $form->quote(_display_date($r->{transdate}));
    my $ar_id = $r->{ar_id} || '';
    my $ar_link = $ar_id
      ? qq|<a href="ar.pl?action=edit&id=$ar_id&path=$form->{path}&login=$form->{login}">$ref</a>|
      : $ref;
    my $amount_fmt = $form->format_amount(\%myconfig, $amount, $form->{precision});
    my $paid_fmt = $form->format_amount(\%myconfig, $paid, $form->{precision});
    my $outstanding_fmt = $form->format_amount(\%myconfig, $outstanding, $form->{precision});

    print qq|
        <tr class=listrow$j>
          <td nowrap>$date</td>
          <td nowrap>$ar_link</td>
          <td>$name</td>
          <td>$desc</td>
          <td align=right nowrap>$amount_fmt</td>
          <td align=right nowrap>$paid_fmt</td>
          <td align=right nowrap>$outstanding_fmt</td>
          <td>$status</td>
        </tr>
|;
  }
  $q->finish;

  if (!$i) {
    print qq|
        <tr class=listrow0>
          <td colspan=8>|.$locale->text('Belum ada data kasbon.').qq|</td>
        </tr>
|;
  }

  my $total_fmt = $form->format_amount(\%myconfig, $total, $form->{precision});
  my $total_paid_fmt = $form->format_amount(\%myconfig, $total - $total_outstanding, $form->{precision});
  my $total_outstanding_fmt = $form->format_amount(\%myconfig, $total_outstanding, $form->{precision});

  print qq|
        <tr class=listtotal>
          <th colspan=4 align=right>|.$locale->text('Total').qq|</th>
          <th align=right nowrap>$total_fmt</th>
          <th align=right nowrap>$total_paid_fmt</th>
          <th align=right nowrap>$total_outstanding_fmt</th>
          <th>&nbsp;</th>
        </tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>

<input type=hidden name=action value="add">
<input class=submit type=submit name=add value="|.$locale->text('Tambah Kasbon').qq|">

</form>
|;

  $dbh->disconnect;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;

}

sub kasbon_default {
  &list;
}
