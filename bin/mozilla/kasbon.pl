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

# Satu customer generik "Employee Loan" untuk semua kasbon agar
# transaksi terbaca di laporan AR (yang JOIN customer), tanpa membuat
# customer per karyawan. Siapa karyawannya terlihat dari deskripsi
# transaksi ("Kasbon - <nama>", kolom Description) dan dari
# ar.employee_id (kolom Salesperson) di Cash Receipt.
sub _kasbon_customer_id {
  my ($dbh, $curr) = @_;
  my ($cid, $cname) = $dbh->selectrow_array(
    "SELECT id, name FROM customer WHERE customernumber = 'KSB-EMP'");
  if (!$cid) {
    my $sth = $dbh->prepare(qq|
      INSERT INTO customer (name, customernumber, curr, terms)
      VALUES ('Employee Loan', 'KSB-EMP', ?, 0)
      RETURNING id|);
    $sth->execute($curr);
    ($cid) = $sth->fetchrow_array;
    $sth->finish;
  } elsif (($cname || '') ne 'Employee Loan') {
    $dbh->do("UPDATE customer SET name = 'Employee Loan' WHERE id = ?", undef, $cid);
  }
  # Cash Receipt hanya menampilkan customer yang punya baris address
  # (JOIN address di CP::get_openvc), jadi pastikan address-nya ada.
  my ($has_address) = $dbh->selectrow_array(
    "SELECT 1 FROM address WHERE trans_id = ?", undef, $cid);
  if (!$has_address) {
    $dbh->do("INSERT INTO address (trans_id, address1) VALUES (?, '')", undef, $cid);
  }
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
  my $employeename = $form->{employeename} || '';

  # Enter di kotak Search: pilih hasil yang cocok supaya dropdown
  # benar-benar hanya berisi employee sesuai kata kunci (pola sama
  # seperti search customer di Cash Receipt/cp.pl).
  if (($form->{employee_search} || '') eq '1' && $employeename) {
    my $nf = lc $employeename;
    my @keep = grep { index(lc($_->{name} || ''), $nf) >= 0 || index(lc($_->{employeenumber} || ''), $nf) >= 0 } @$employees;
    if (@keep) {
      my ($pick) = grep { lc($_->{name} || '') eq $nf } @keep;
      $pick ||= $keep[0];
      $employee_id = $pick->{id};
    }
  }
  # Flag pencarian hanya berlaku untuk satu submit.
  delete $form->{employee_search};

  my $description = $form->{description} || 'Kasbon';
  # Keterangan di baris paling atas bersifat otomatis (tidak bisa
  # diketik): bila masih pola default "Kasbon[- ...]", tampilkan
  # nama employee terpilih agar langsung terbaca sebelum di-Post.
  if ($employee_id =~ /^\d+$/ && $description =~ /^\s*Kasbon(\s*-.*)?\s*$/i) {
    for my $e (@$employees) {
      if ($employee_id == $e->{id} && $e->{name}) {
        $description = "Kasbon - $e->{name}";
        last;
      }
    }
  }
  my $notes = $form->{notes} || '';
  my $amount = $form->{amount} || '';
  my $transdate = _display_date($form->{transdate}) || $form->current_date(\%myconfig);
  my $duedate = _display_date($form->{duedate});
  my $reference = $form->{reference} || '';
  my $editing_kasbon = ($form->{kasbon_id} || '') =~ /^\d+$/ ? $form->{kasbon_id} : '';

  $kasbon_id_hidden = $editing_kasbon ? qq|<input type=hidden name=kasbon_id value="$editing_kasbon">\n| : '';

  $employee_options = "";
  my @employee_list = @$employees;
  if ($employeename) {
    # Saring dropdown sesuai isian Search employee (pola cp.pl).
    my $nf = lc $employeename;
    @employee_list = grep { index(lc($_->{name} || ''), $nf) >= 0 || index(lc($_->{employeenumber} || ''), $nf) >= 0 } @employee_list;
    # Pilihan aktif tetap ditampilkan walaupun tidak cocok dengan filter,
    # agar nama dan data yang dimuat tidak tertukar.
    if ($employee_id =~ /^\d+$/ && !grep { $_->{id} == $employee_id } @employee_list) {
      my ($current) = grep { $_->{id} == $employee_id } @$employees;
      unshift @employee_list, $current if $current;
    }
  }
  for my $e (@employee_list) {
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
          <th align=right nowrap>|.$locale->text('Description Emp*').qq|</th>
          <td><input name=description size=35 readonly style="background-color:#e8e8e8;color:#555555" value="|.$form->quote($description).qq|"></td>
        </tr>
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
          <th align=right nowrap>|.$locale->text('Employee').qq|</th>
          <td><input type=hidden name=employee_search value=0><input name=employeename size=30 value="|.$form->quote($employeename).qq|" onChange="document.main.employee_search.value=1;document.main.submit()" onkeydown="if(event.keyCode==13){event.preventDefault();document.main.employee_search.value=1;document.main.submit();}"></td>
        </tr>
        <tr>
          <th align=right nowrap>&nbsp;</th>
          <td><select name=employee_id onChange="javascript:document.main.submit()">
            <option value="">-- |.$locale->text('pilih employee').qq| --</option>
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
          <th align=right valign=top nowrap>|.$locale->text('Keterangan').qq|</th>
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
$kasbon_id_hidden
|;

  # Tombol standar seperti Transaksi AR (is.pl) / Cash Receipt (cp.pl):
  # Update hanya mengecek/menampilkan ulang isian, Post yang menyimpan.
  %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
             'Post'   => { ndx => 2, key => 'O', value => $locale->text('Post') });
  $form->print_button(\%button);

  print qq|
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
  # Dispatcher tombol Daftar/Tambah di daftar kasbon. Tombol Update/Post
  # di dalam form kasbon memakai action standar update/post (sub update/post).
  if ($form->{kasbon_list}) {
    &list;
    return;
  }
  if ($form->{kasbon_add}) {
    &add;
    return;
  }
  # Submit dari kotak Search/dropdown Employee (pola Cash Receipt):
  # tampilkan ulang form dengan saringan/pilihan baru, jangan Post.
  if (exists $form->{employee_search}) {
    &add;
    return;
  }
  &post;
}

sub _kasbon_input {
  my ($dbh) = @_;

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

  my %in = (transdate => $transdate, duedate => $duedate, reference => $reference,
            employee_id => $employee_id, employee_name => $employee_name,
            notes => $notes, description => $description, amount => $amount,
            ar => $ar, cash => $cash);
  return (\@errors, \%in);
}

sub post {
  # Post = tombol simpan standar: tanpa kasbon_id buat kasbon baru,
  # dengan kasbon_id simpan perubahan ke transaksi AR terkait.
  if (($form->{kasbon_id} || '') =~ /^\d+$/) {
    &_save_update;
    return;
  }

  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my ($errors, $in) = _kasbon_input($dbh);
  if (@$errors) {
    $dbh->disconnect;
    $form->{error_message} = join(' ', @$errors);
    &add;
    return;
  }
  my $transdate = $in->{transdate};
  my $duedate = $in->{duedate};
  my $reference = $in->{reference};
  my $employee_id = $in->{employee_id};
  my $employee_name = $in->{employee_name};
  my $notes = $in->{notes};
  my $description = $in->{description};
  my $amount = $in->{amount};
  my $ar = $in->{ar};
  my $cash = $in->{cash};

  my $curr = substr($form->get_currencies(\%myconfig, $dbh) || '', 0, 3) || 'IDR';
  my $desc_full = ($description =~ /^\s*Kasbon(\s*-.*)?\s*$/i)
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

    # Deposit karyawan yang sudah ada otomatis terpakai untuk kasbon ini:
    # sisa deposit (paid melebihi amount pada invoice Employee Loan milik
    # karyawan ini, urut tertua) dipindahkan ke kasbon baru -- deposit
    # berkurang dan kasbon tercatat dibayar dari deposit, disertai jurnal
    # berpasangan di bawah agar paid versi jurnal (Outstanding) konsisten.
    # Jurnal pencairan tetap penuh; kas keluar keseluruhan tetap penuh.
    my $dep_rows = $dbh->selectall_arrayref(qq|
      SELECT a.id, a.paid, a.amount
        FROM ar a
        JOIN customer c ON c.id = a.customer_id
        LEFT JOIN kasbon k ON k.ar_id = a.id
       WHERE c.id = ? AND c.customernumber = 'KSB-EMP' AND a.approved = '1'
         AND coalesce(k.employee_id, a.employee_id, 0) = ?
         AND a.paid - a.amount > 0.005
       ORDER BY a.transdate, a.id
       FOR UPDATE OF a|, { Slice => {} }, $customer_id, $employee_id);
    my $applied = 0;
    my @dep_takes;
    for my $d (@$dep_rows) {
      last if $applied >= $amount;
      my $excess = $d->{paid} - $d->{amount};
      my $take = ($excess < ($amount - $applied)) ? $excess : ($amount - $applied);
      next if $take <= 0;
      $dbh->do("UPDATE ar SET paid = paid - ? WHERE id = ?", undef, $take, $d->{id});
      push @dep_takes, { id => $d->{id}, take => $take };
      $applied += $take;
    }

    my $sth = $dbh->prepare(qq|
      INSERT INTO ar (invnumber, customer_id, transdate, duedate, amount, netamount,
                      paid, datepaid, invoice, approved, employee_id, notes,
                      description, curr, exchangerate, department_id)
      VALUES (?, ?, ?, ?, ?,  ?, ?, ?, '1', '1', ?, ?, ?, ?, 1, 0)
      RETURNING id|);
    $sth->execute($reference, $customer_id, $transdate, $duedate, $amount, $amount,
                  $applied, ($applied > 0 ? $transdate : undef),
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

    # Jurnal penerimaan kasbon dari deposit (berpasangan, tetap balance):
    # kasbon dilunasi dari deposit (kredit Piutang pada kasbon, debit
    # kas/bank) dan deposit dikembalikan (debit Piutang deposit, kredit
    # kas/bank) -- kas keluar keseluruhan tetap sejumlah kasbon.
    if ($applied > 0) {
      my $asth = $dbh->prepare(qq|
        INSERT INTO acc_trans (trans_id, chart_id, amount, transdate, memo, approved, fx_transaction)
        VALUES (?, ?, ?, ?, ?, '1', '0')|);
      for my $dt (@dep_takes) {
        $asth->execute($ar_id, $ar->{id}, $dt->{take}, $transdate, $desc_full);
        $asth->execute($ar_id, $cash->{id}, ($dt->{take} * -1), $transdate, $desc_full);
        $asth->execute($dt->{id}, $ar->{id}, ($dt->{take} * -1), $transdate, $desc_full);
        $asth->execute($dt->{id}, $cash->{id}, $dt->{take}, $transdate, $desc_full);
      }
      $asth->finish;
    }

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

sub edit {
  my $kid = $form->{kasbon_id} || '';
  $form->error($locale->text('Data kasbon tidak ditemukan.')) if $kid !~ /^\d+$/;

  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my %defaults = $form->get_defaults($dbh, \@{['precision']});
  $form->{precision} = $defaults{precision} || 2;

  my $r = $dbh->selectrow_hashref(qq|
    SELECT k.*, a.invnumber, a.description AS ar_description, a.notes AS ar_notes, a.amount AS ar_amount
      FROM kasbon k
      JOIN ar a ON a.id = k.ar_id
     WHERE k.id = ?|, undef, $kid);
  $form->error($locale->text('Data kasbon tidak ditemukan.')) if !$r;

  my ($ar_account_id) = $dbh->selectrow_array(qq|
    SELECT at.chart_id
      FROM acc_trans at
      JOIN chart c ON c.id = at.chart_id
     WHERE at.trans_id = ?
       AND at.amount < 0
       AND (c.link = 'AR' OR c.link LIKE 'AR:%' OR c.link LIKE '%:AR:%' OR c.link LIKE '%:AR')
     ORDER BY at.ctid
     LIMIT 1|, undef, $r->{ar_id});
  my ($cash_account_id) = $dbh->selectrow_array(qq|
    SELECT at.chart_id
      FROM acc_trans at
     WHERE at.trans_id = ?
       AND at.amount = ?
       AND at.chart_id <> ?
     ORDER BY at.ctid
     LIMIT 1|, undef, $r->{ar_id}, ($r->{ar_amount} || $r->{amount}), ($ar_account_id || 0));
  $dbh->disconnect;

  $form->{transdate} = $r->{transdate};
  $form->{duedate} = $r->{duedate};
  $form->{reference} = $r->{invnumber};
  $form->{employee_id} = $r->{employee_id};
  $form->{amount} = $form->format_amount(\%myconfig, ($r->{ar_amount} || $r->{amount}), $form->{precision});
  $form->{ar_account_id} = $ar_account_id || '';
  $form->{cash_account_id} = $cash_account_id || '';
  $form->{description} = $r->{ar_description} || $r->{description} || 'Kasbon';
  # Keterangan otomatis "Kasbon - <nama>" dikembalikan ke default agar
  # nama pada keterangan ikut berubah bila karyawan diganti saat edit.
  $form->{description} = 'Kasbon' if $form->{description} =~ /^Kasbon\s*-\s*/i;
  $form->{notes} = $r->{ar_notes} || $r->{notes} || '';

  &add;
}

sub update {
  # Update seperti di Transaksi AR/Cash Receipt: hanya mengecek dan
  # menampilkan ulang isian, tidak menyimpan apa pun ke database.
  # Tanggal dan jumlah dirapikan, keterangan otomatis ditampilkan,
  # dan isian yang belum benar ditandai lewat pesan kesalahan.
  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my %defaults = $form->get_defaults($dbh, \@{['precision']});
  $form->{precision} = $defaults{precision} || 2;

  my ($errors, $in) = _kasbon_input($dbh);
  $dbh->disconnect;

  if ($in->{amount} > 0) {
    $form->{amount} = $form->format_amount(\%myconfig, $in->{amount}, $form->{precision});
  }
  if ($in->{transdate} && !$form->{duedate}) {
    $form->{duedate} = $in->{transdate};
  }
  if ($in->{employee_name}
      && ((($form->{description} || '') eq '')
          || (($form->{description} || '') =~ /^\s*Kasbon(\s*-.*)?\s*$/i))) {
    $form->{description} = "Kasbon - $in->{employee_name}";
  }

  if (@$errors) {
    $form->{error_message} = join(' ', @$errors);
  }

  &add;
}

sub _save_update {
  my $kid = $form->{kasbon_id} || '';
  $form->error($locale->text('Data kasbon tidak ditemukan.')) if $kid !~ /^\d+$/;

  my $dbh = $form->dbconnect(\%myconfig);
  _ensure_table($dbh);

  my ($errors, $in) = _kasbon_input($dbh);
  if (@$errors) {
    $dbh->disconnect;
    $form->{error_message} = join(' ', @$errors);
    &add;
    return;
  }
  my $transdate = $in->{transdate};
  my $duedate = $in->{duedate};
  my $reference = $in->{reference};
  my $employee_id = $in->{employee_id};
  my $employee_name = $in->{employee_name};
  my $notes = $in->{notes};
  my $description = $in->{description};
  my $amount = $in->{amount};
  my $ar = $in->{ar};
  my $cash = $in->{cash};

  my $old = $dbh->selectrow_hashref(qq|
    SELECT k.*, a.invnumber AS old_invnumber, a.paid AS ar_paid, a.amount AS ar_amount
      FROM kasbon k
      JOIN ar a ON a.id = k.ar_id
     WHERE k.id = ?|, undef, $kid);
  $form->error($locale->text('Data kasbon tidak ditemukan.')) if !$old;

  if ($amount < ($old->{ar_paid} || 0)) {
    $dbh->disconnect;
    $form->{error_message} = $locale->text('Jumlah pinjaman tidak boleh kurang dari jumlah yang sudah dibayar.');
    &add;
    return;
  }

  $reference = $old->{old_invnumber} if !$reference;
  my $desc_full = ($description =~ /^\s*Kasbon(\s*-.*)?\s*$/i)
    ? "Kasbon - $employee_name"
    : $description;

  # Baris jurnal pencairan awal: debit Piutang dan kredit Kas/Bank.
  # acc_trans.id bernilai NULL untuk baris ini, jadi baris dikenali dari
  # akun dan nominal jurnal awalnya. Baris pembayaran/pelunasan
  # sesudahnya tidak ikut diubah.
  my $old_ar_row = $dbh->selectrow_hashref(qq|
    SELECT at.ctid::text AS ctid, at.chart_id
      FROM acc_trans at
      JOIN chart c ON c.id = at.chart_id
     WHERE at.trans_id = ?
       AND at.amount < 0
       AND (c.link = 'AR' OR c.link LIKE 'AR:%' OR c.link LIKE '%:AR:%' OR c.link LIKE '%:AR')
     ORDER BY at.ctid
     LIMIT 1|, undef, $old->{ar_id});
  my ($old_cash_row) = $dbh->selectrow_hashref(qq|
    SELECT at.ctid::text AS ctid, at.chart_id
      FROM acc_trans at
     WHERE at.trans_id = ?
       AND at.amount = ?
       AND at.chart_id <> ?
     ORDER BY at.ctid
     LIMIT 1|, undef, $old->{ar_id}, ($old->{ar_amount} || $old->{amount}),
                         ($old_ar_row ? $old_ar_row->{chart_id} : 0));
  my $old_ar_chart = $old_ar_row ? $old_ar_row->{chart_id} : undef;

  my @update_errors;
  push @update_errors, 'Nomor referensi sudah dipakai transaksi AR lain.'
    if $dbh->selectrow_array("SELECT 1 FROM ar WHERE invnumber = ? AND id <> ?", undef, $reference, $old->{ar_id});
  push @update_errors, 'Jurnal pencairan kasbon tidak ditemukan.'
    if !$old_ar_row || !$old_cash_row;
  if (@update_errors) {
    $dbh->disconnect;
    $form->{error_message} = join(' ', @update_errors);
    &add;
    return;
  }

  my $ok = eval {
    $dbh->{AutoCommit} = 0;

    # Target baris jurnal pencairan memakai ctid yang terdeteksi di atas,
    # bukan akun+nominal, agar baris pembayaran/pelunasan tidak berubah.
    my $sth = $dbh->prepare(qq|
      UPDATE acc_trans SET chart_id = ?, amount = ?, transdate = ?, memo = ?
       WHERE ctid = CAST(? AS tid)|);
    $sth->execute($ar->{id}, ($amount * -1), $transdate, $desc_full, $old_ar_row->{ctid});
    die "Baris jurnal piutang kasbon tidak ditemukan." if !$sth->rows;
    $sth->execute($cash->{id}, $amount, $transdate, $desc_full, $old_cash_row->{ctid});
    die "Baris jurnal kas/bank kasbon tidak ditemukan." if !$sth->rows;
    $sth->finish;

    $sth = $dbh->prepare(qq|
      UPDATE ar SET invnumber = ?, transdate = ?, duedate = ?, amount = ?, netamount = ?,
                    employee_id = ?, notes = ?, description = ?
       WHERE id = ?|);
    $sth->execute($reference, $transdate, $duedate, $amount, $amount,
                  $employee_id, $notes, $desc_full, $old->{ar_id});
    $sth->finish;

    $sth = $dbh->prepare(qq|
      UPDATE kasbon SET employee_id = ?, employee_name = ?, transdate = ?, duedate = ?,
                        amount = ?, description = ?, notes = ?
       WHERE id = ?|);
    $sth->execute($employee_id, $employee_name, $transdate, $duedate,
                  $amount, $desc_full, $notes, $kid);
    $sth->finish;

    my %audittrail = ( tablename => 'ar',
                       reference => $reference,
                       formname => 'transaction',
                       action => 'updated',
                       id => $old->{ar_id} );
    $form->audittrail($dbh, "", \%audittrail);

    $dbh->commit;
    1;
  };

  if (!$ok) {
    my $err = $@ || 'Unknown error';
    $err =~ s/\s+/ /g;
    eval { $dbh->rollback; };
    $dbh->disconnect;
    $form->{error_message} = "Gagal memperbarui kasbon: $err";
    &add;
    return;
  }

  $dbh->disconnect;
  $form->{message} = "Kasbon berhasil diperbarui (No. $reference).";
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
    # Status dibedakan warna tegas: Lunas hijau, belum lunas merah.
    my $status_html = ($outstanding <= 0.005)
      ? qq|<b style="color:green">$status</b>|
      : qq|<b style="color:red">$status</b>|;
    my $name = $form->quote($r->{employee_name} || '');
    my $ref = $form->quote($r->{invnumber} || '');
    my $desc = $form->quote($r->{description} || '');
    my $date = $form->quote(_display_date($r->{transdate}));
    # No. Referensi membuka transaksi AR kasbon ini di ar.pl (untuk
    # melihat transaksi dan pembayarannya). Pelunasan juga dapat
    # dilakukan lewat Cash Receipt atas transaksi yang sama.
    my $ar_link = $r->{ar_id}
      ? qq|<a href="ar.pl?action=edit&id=$r->{ar_id}&path=$form->{path}&login=$form->{login}">$ref</a>|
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
          <td>$status_html</td>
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

<input type=hidden name=action value="kasbon_action">
<input class=submit type=submit name=kasbon_add value="|.$locale->text('Tambah Kasbon').qq|">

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
