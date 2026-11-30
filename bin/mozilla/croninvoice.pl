#!/usr/bin/env perl
#=====================================================================
# SQL-Ledger - Antrean Cron Invoice ISP
#
# Menu: AR -> Reports -> Transactions Cron Invoice
#
# Menampilkan siklus tagihan yang akan/ sudah dibuat oleh
# bin/generate-invoice-cron.pl, lengkap dengan filter periode, customer,
# jenis pembayaran, status ISP, status tagihan, dan salesperson.
#=====================================================================

require "$form->{path}/js.pl";

1;
# end of main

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
  return substr($num, 0, 4).'-'.substr($num, 4, 2).'-'.substr($num, 6, 2);
}

# Urutan/pemisah mengikuti Preferences, tahun selalu 4 digit seperti
# halaman lain dan CashFlow.
sub fmt_date {
  my ($iso) = @_;
  return '' unless $iso;
  my $df = $myconfig{dateformat} || 'mm-dd-yy';
  $df =~ s/yy/yyyy/ unless $df =~ /yyyy/;
  my ($y, $m, $d) = split /-/, $iso;
  return $form->format_date($df, "$y$m$d");
}

sub search { &report }

sub report {

  my $submitted = ($form->{submitted} || '') eq '1' ? 1 : 0;
  $form->{billed_status} = 'due' unless defined $form->{billed_status};
  $form->{isp_status}    = 'Aktif' unless defined $form->{isp_status};
  $form->{billing_type}  = 'all' unless defined $form->{billing_type};

  unless ($submitted) {
    $form->{todate} = $form->current_date(\%myconfig) unless $form->{todate};
  }

  my $from_sql = sql_date($form->datetonum(\%myconfig, $form->{fromdate}));
  my $to_sql   = sql_date($form->datetonum(\%myconfig, $form->{todate}));

  my $dbh = $form->dbconnect(\%myconfig);

  # Daftar salesperson untuk filter.
  my $employees = [];
  my $emp_sth = $dbh->prepare(q{
    SELECT id, name FROM employee
     WHERE sales = true AND (enddate IS NULL OR enddate >= current_date)
     ORDER BY name
  });
  if ($emp_sth && $emp_sth->execute) {
    while (my $e = $emp_sth->fetchrow_hashref) { push @$employees, $e }
  }
  $emp_sth->finish if $emp_sth;

  my @where;
  push @where, qq{s.cycle >= date '$from_sql'} if $from_sql;
  push @where, qq{s.cycle <= date '$to_sql'}   if $to_sql;

  if (($form->{isp_status} || '') eq 'Aktif') {
    push @where, qq{coalesce(s.isp_status, 'Aktif') != 'Suspend'};
  } elsif (($form->{isp_status} || '') eq 'Suspend') {
    push @where, qq{coalesce(s.isp_status, 'Aktif') = 'Suspend'};
  }

  if (($form->{billing_type} || '') ne 'all') {
    push @where, "lower(coalesce(s.billing_type, '')) = ".$dbh->quote(lc($form->{billing_type}));
  }

  if (($form->{billed_status} || '') eq 'due') {
    push @where, q{a.id IS NULL};
  } elsif (($form->{billed_status} || '') eq 'billed') {
    push @where, q{a.id IS NOT NULL};
  }

  if ($form->{customer_search}) {
    my $c = sqlesc($form->{customer_search});
    push @where, qq{(s.name ILIKE '%$c%' OR s.customernumber ILIKE '%$c%')};
  }

  if ($form->{employee_id}) {
    push @where, q{s.employee_id = }.int($form->{employee_id});
  }

  my $where = @where ? ('WHERE '.join(' AND ', @where)) : '';

  # Sama seperti generate-invoice-cron.pl: cycle pertama = startdate untuk
  # Prabayar, startdate + 1 bulan untuk Pascabayar, lalu tiap bulan.
  my $query = qq{
    WITH due AS (
      SELECT c.id AS customer_id, c.name, c.customernumber, c.site,
             c.startdate, c.enddate, c.billing_type, c.employee_id,
             c.isp_status,
             concat_ws(', ', NULLIF(addr.address1, ''), NULLIF(addr.address2, ''),
                            NULLIF(addr.city, ''), NULLIF(addr.state, ''),
                            NULLIF(addr.zipcode, ''), NULLIF(addr.country, '')) AS address,
             emp.name AS salesperson,
             p.id AS part_id, p.description AS part_description, p.sellprice,
             (c.startdate
               + (CASE WHEN lower(coalesce(c.billing_type, '')) = 'prabayar'
                       THEN 0 ELSE 1 END || ' months')::interval)::date AS first_cycle
        FROM customer c
        JOIN parts p ON (p.id = c.package_part_id)
        LEFT JOIN address addr ON (addr.trans_id = c.id)
        LEFT JOIN employee emp ON (emp.id = c.employee_id)
       WHERE c.startdate IS NOT NULL
    ), cycles AS (
      SELECT d.*,
             (d.first_cycle + (g.n || ' months')::interval)::date AS cycle
        FROM due d
        CROSS JOIN LATERAL generate_series(
          0,
          GREATEST(0, (date_part('year', age(current_date, d.first_cycle)) * 12
                     + date_part('month', age(current_date, d.first_cycle)))::int)
        ) AS g(n)
    )
    SELECT s.customer_id, s.name, s.customernumber, s.address, s.site,
           s.salesperson, s.billing_type, s.part_description, s.sellprice AS amount,
           to_char(s.cycle, 'YYYY-MM-DD') AS cycle_iso,
           a.id AS ar_id, a.invnumber
      FROM cycles s
      LEFT JOIN ar a
             ON (a.customer_id = s.customer_id AND a.billing_cycle = s.cycle)
      $where
     ORDER BY s.cycle DESC, s.name, s.customer_id
  };

  my $sth = $dbh->prepare($query) || die $dbh->errstr;
  $sth->execute || $form->dberror($query);

  my @rows;
  my $total = 0;
  while (my $r = $sth->fetchrow_hashref) {
    $total += $r->{amount} || 0;
    push @rows, $r;
  }
  $sth->finish;

  my $employee_options = qq{<option value="">-- Semua --</option>\n};
  for my $e (@$employees) {
    my $sel = ($form->{employee_id} && $form->{employee_id} == $e->{id}) ? ' selected' : '';
    $employee_options .= qq{<option value="$e->{id}"$sel>}.htmlescape($e->{name}).qq{</option>\n};
  }

  my $sel = sub {
    my ($name, $value, @opts) = @_;
    my $out = qq{<select name="$name">};
    for my $o (@opts) {
      my ($v, $label) = @$o;
      my $s = (($form->{$name} // '') eq $v) ? ' selected' : '';
      $out .= qq{<option value="$v"$s>}.htmlescape($label).qq{</option>};
    }
    return $out.qq{</select>};
  };

  $form->header;
  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }
  &calendar;

  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], ($form->{precision} || 2), '&nbsp;') };
  my $hidden = '<input type=hidden name=path value="'.htmlescape($form->{path}).'">'
             . '<input type=hidden name=login value="'.htmlescape($form->{login}).'">';

  my $rows_html = '';
  my $i = 0;
  for my $r (@rows) {
    $i++; $i %= 2;
    my $cycle = fmt_date($r->{cycle_iso});
    my $billed = $r->{ar_id} ? 1 : 0;
    my $status = $billed
      ? qq{<b style="color:#0a7d12">Sudah</b>}
      : qq{<b style="color:#ff8c00">Belum</b>};
    my $inv = $billed
      ? qq{<a href="is.pl?action=edit&id=$r->{ar_id}&path=$p&login=$lg">}.htmlescape($r->{invnumber}).qq{</a>}
      : '&nbsp;';
    $rows_html .= qq|
  <tr class=listrow$i>
    <td nowrap>|.htmlescape($cycle).qq|</td>
    <td><a href="ct.pl?action=edit&db=customer&id=$r->{customer_id}&path=$p&login=$lg">|.htmlescape($r->{name}).qq|</a></td>
    <td>|.htmlescape($r->{address}).qq|</td>
    <td>|.htmlescape($r->{site}).qq|</td>
    <td>|.htmlescape($r->{salesperson}).qq|</td>
    <td>|.htmlescape($r->{billing_type}).qq|</td>
    <td>|.htmlescape($r->{part_description}).qq|</td>
    <td align=right>|.&{$fmt}($r->{amount}).qq|</td>
    <td>$status</td>
    <td>$inv</td>
  </tr>|;
  }
  $rows_html = qq{  <tr class=listrow1><td colspan=10>Tidak ada data.</td></tr>} unless @rows;

  print qq|
<body>
<form method=post name=main action="$form->{script}">
<input type=hidden name=action value="report">
<input type=hidden name=submitted value="1">
$hidden
<table width=100%>
  <tr><th class=listtop>AR - Transactions Cron Invoice - Antrean Tagih ISP</th></tr>
  <tr height="5"></tr>
</table>

<table width=100% border=0 cellpadding=2>
  <tr>
    <td nowrap><b>Dari</b><br><input name=fromdate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{fromdate}).qq|">|.&js_calendar('main', 'fromdate').qq|</td>
    <td nowrap><b>Sampai</b><br><input name=todate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{todate}).qq|">|.&js_calendar('main', 'todate').qq|</td>
    <td nowrap><b>Customer</b><br><input name=customer_search size=18 value="|.htmlescape($form->{customer_search}).qq|"></td>
    <td nowrap><b>Jenis Pembayaran</b><br>|
    .$sel->('billing_type', $form->{billing_type},
            ['all', 'Semua'], ['Prabayar', 'Prabayar'], ['Pascabayar', 'Pascabayar']).qq|</td>
    <td nowrap><b>Status ISP</b><br>|
    .$sel->('isp_status', $form->{isp_status},
            ['Aktif', 'Aktif'], ['Suspend', 'Suspend'], ['all', 'Semua']).qq|</td>
    <td nowrap><b>Tagihan</b><br>|
    .$sel->('billed_status', $form->{billed_status},
            ['due', 'Belum ditagih'], ['billed', 'Sudah ditagih'], ['all', 'Semua']).qq|</td>
    <td nowrap><b>Salesperson</b><br><select name=employee_id>$employee_options</select></td>
    <td nowrap>&nbsp;<br><input class=submit type=submit value="Tampilkan"></td>
  </tr>
</table>

<p style="margin:4pt 0">Filter <b>Sampai</b> defaultnya hari ini, sama dengan batas yang dipakai cron. Kosongkan untuk melihat semua siklus.</p>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <colgroup>
    <col style="width:9%"><col style="width:13%"><col style="width:19%"><col style="width:9%">
    <col style="width:12%"><col style="width:8%"><col style="width:12%"><col style="width:8%">
    <col style="width:6%"><col style="width:4%">
  </colgroup>
  <tr class=listheading>
    <th class=listheading align=left>Cycle</th>
    <th class=listheading align=left>Customer</th>
    <th class=listheading align=left>Address</th>
    <th class=listheading align=left>Site</th>
    <th class=listheading align=left>Salesperson</th>
    <th class=listheading align=left>Jenis</th>
    <th class=listheading align=left>Paket</th>
    <th class=listheading align=right>Amount</th>
    <th class=listheading align=left>Status</th>
    <th class=listheading align=left>Invoice</th>
  </tr>
  $rows_html
|;

  print qq|
  <tr class=listtotal>
    <td class=listtotal colspan=7 align=right><b>TOTAL</b></td>
    <td class=listtotal align=right><b>|.&{$fmt}($total).qq|</b></td>
    <td class=listtotal colspan=2>&nbsp;</td>
  </tr>
</table>

<p>
<a href="$form->{script}?action=search&path=$p&login=$lg"><input class=submit type=button value="Reset Filter"></a>
</form>
</body>
</html>
|;

  $dbh->disconnect;
}
