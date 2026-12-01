#!/usr/bin/env perl
#=====================================================================
# SQL-Ledger - Riwayat Perubahan Paket (Biaya Bulanan) Customer
#
# Menu: Customers -> Reports -> History Paket
#
# Mencatat setiap perubahan package_part_id / biaya bulanan customer.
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

sub fmt_date {
  my ($iso) = @_;
  return '' unless $iso;
  my $df = $myconfig{dateformat} || 'mm-dd-yy';
  $df =~ s/yy/yyyy/ unless $df =~ /yyyy/;
  my ($y, $m, $d) = split /-/, $iso;
  return $form->format_date($df, "$y$m$d");
}

sub fmt_amt {
  my ($v) = @_;
  return '' unless defined $v && $v ne '';
  return $form->format_amount(\%myconfig, $v, ($form->{precision} || 2), '&nbsp;');
}

sub search   { &report }
sub continue { &report }

sub report {

  my $submitted = ($form->{submitted} || '') eq '1' ? 1 : 0;

  my $from_sql = sql_date($form->datetonum(\%myconfig, $form->{fromdate}));
  my $to_sql   = sql_date($form->datetonum(\%myconfig, $form->{todate}));

  my @where;
  push @where, "h.changed_at >= date '$from_sql'" if $from_sql;
  push @where, "h.changed_at < (date '$to_sql' + interval '1 day')" if $to_sql;

  if ($form->{customer_search}) {
    my $c = sqlesc($form->{customer_search});
    push @where, "(c.name ILIKE '%$c%' OR c.customernumber ILIKE '%$c%')";
  }

  my $where = @where ? ('WHERE '.join(' AND ', @where)) : '';

  my $dbh = $form->dbconnect(\%myconfig);
  my $query = qq|
    SELECT h.id, h.customer_id, c.name, c.customernumber, c.site,
           concat_ws(', ', NULLIF(addr.address1, ''), NULLIF(addr.address2, ''),
                          NULLIF(addr.city, ''), NULLIF(addr.state, ''),
                          NULLIF(addr.zipcode, ''), NULLIF(addr.country, '')) AS address,
           emp.name AS salesperson,
           h.old_part_id, h.new_part_id,
           op.description AS old_part_desc, np.description AS new_part_desc,
           h.old_monthly_fee, h.new_monthly_fee, h.login,
           to_char(h.changed_at, 'YYYY-MM-DD') AS changed_date,
           to_char(h.changed_at, 'HH24:MI:SS') AS changed_time
      FROM customer_package_history h
      LEFT JOIN customer c ON (c.id = h.customer_id)
      LEFT JOIN address addr ON (addr.trans_id = c.id)
      LEFT JOIN employee emp ON (emp.id = c.employee_id)
      LEFT JOIN parts op ON (op.id = h.old_part_id)
      LEFT JOIN parts np ON (np.id = h.new_part_id)
      $where
     ORDER BY h.changed_at DESC, h.id DESC
  |;

  my $sth = $dbh->prepare($query) || die $dbh->errstr;
  $sth->execute || $form->dberror($query);

  my @rows;
  while (my $r = $sth->fetchrow_hashref) { push @rows, $r }
  $sth->finish;
  $dbh->disconnect;

  unless ($submitted) {
    my $today = $form->current_date(\%myconfig);
    $form->{fromdate} = $today unless $form->{fromdate};
    $form->{todate}   = $today unless $form->{todate};
  }

  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $hidden = '<input type=hidden name=path value="'.htmlescape($form->{path}).'">'
             . '<input type=hidden name=login value="'.htmlescape($form->{login}).'">'
             . '<input type=hidden name=submitted value="1">';

  my $rows_html = '';
  my $j = 0;
  for my $r (@rows) {
    $j++; $j %= 2;
    my $waktu = fmt_date($r->{changed_date}).' '.$r->{changed_time};
    my $customer = $r->{customer_id}
      ? '<a href="ct.pl?action=edit&db=customer&id='.$r->{customer_id}
        .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{name}).'</a>'
      : htmlescape($r->{name});
    $rows_html .= '<tr class=listrow'.$j.'>'
      . '<td nowrap>'.htmlescape($waktu).'</td>'
      . '<td>'.$customer.'</td>'
      . '<td>'.htmlescape($r->{address}).'</td>'
      . '<td>'.htmlescape($r->{site}).'</td>'
      . '<td>'.htmlescape($r->{salesperson}).'</td>'
      . '<td>'.htmlescape($r->{old_part_desc} || $r->{old_part_id} || '').'</td>'
      . '<td align=right>'.htmlescape(fmt_amt($r->{old_monthly_fee})).'</td>'
      . '<td>'.htmlescape($r->{new_part_desc} || $r->{new_part_id} || '').'</td>'
      . '<td align=right>'.htmlescape(fmt_amt($r->{new_monthly_fee})).'</td>'
      . '<td>'.htmlescape($r->{login}).'</td>'
      . '</tr>';
  }
  $rows_html = '<tr class=listrow1><td colspan=10>Belum ada riwayat perubahan paket.</td></tr>' unless @rows;

  $form->header;
  &calendar;

  print qq|
<body>
<form method=post name="main" action="$form->{script}">
$hidden
<table width=100%>
  <tr><th class=listtop>Customers - History Paket (Biaya Bulanan)</th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>Customer</th>
          <td colspan=3><input name=customer_search size=30 value="|.htmlescape($form->{customer_search}).qq|"></td>
        </tr>
        <tr>
          <th align=right nowrap>From</th>
          <td nowrap><input name=fromdate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{fromdate}).qq|">|.&js_calendar('main', 'fromdate').qq|<b>To</b> <input name=todate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{todate}).qq|">|.&js_calendar('main', 'todate').qq|</td>
        </tr>
      </table>
    </td>
  </tr>
  <tr><td><hr size=3 noshade></td></tr>
</table>

<input type=hidden name=action value=continue>
<input class=submit type=submit name=action value="Continue">
</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
<p style="margin:4pt 0">Riwayat mencatat setiap perubahan paket (package) customer, termasuk biaya bulanan lama dan baru.</p>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <tr class=listheading>
    <th class=listheading align=left>Waktu</th>
    <th class=listheading align=left>Customer</th>
    <th class=listheading align=left>Address</th>
    <th class=listheading align=left>Site</th>
    <th class=listheading align=left>Salesperson</th>
    <th class=listheading align=left>Paket Lama</th>
    <th class=listheading align=right>Biaya Lama</th>
    <th class=listheading align=left>Paket Baru</th>
    <th class=listheading align=right>Biaya Baru</th>
    <th class=listheading align=left>Petugas</th>
  </tr>
  $rows_html
</table>
</body>
</html>
|;
}
