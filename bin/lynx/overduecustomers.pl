# OverDue - invoice jatuh tempo yang belum lunas.
require "$form->{path}/js.pl";

1;

sub htmlescape {
  my ($s) = @_;
  $s = '' unless defined $s;
  $s =~ s/&/&amp;/g;
  $s =~ s/</&lt;/g;
  $s =~ s/>/&gt;/g;
  $s =~ s/"/&quot;/g;
  return $s;
}

sub fmt_date {
  my ($iso) = @_;
  return '' unless $iso;
  my $df = $myconfig{dateformat} || 'mm-dd-yy';
  $df =~ s/yy/yyyy/ unless $df =~ /yyyy/;
  my ($y,$m,$d) = split /-/, $iso;
  return $form->format_date($df, "$y$m$d");
}

sub search   { &report }
sub continue { &report }

sub report {
  my $dbh = $form->dbconnect(\%myconfig);
  my $query = qq|
    SELECT c.id, c.customernumber, c.name, c.contact, c.phone, c.terms,
           c.billing_type, c.isp_status, c.enddate, c.monthly_fee, c.package_part_id,
           e.name AS salesperson,
           concat_ws(', ', NULLIF(addr.address1,''), NULLIF(addr.address2,''),
                          NULLIF(addr.city,''), NULLIF(addr.state,''),
                          NULLIF(addr.zipcode,''), NULLIF(addr.country,'')) AS address,
           COUNT(*) FILTER (WHERE a.duedate < current_date) AS overdue_invoices,
           COUNT(*) AS open_invoices,
           COALESCE(SUM(a.amount - a.paid),0) AS outstanding,
           COALESCE(SUM(CASE WHEN a.duedate < current_date
                             THEN a.amount - a.paid ELSE 0 END),0) AS overdue_amount,
           to_char(MIN(a.duedate) FILTER (WHERE a.duedate < current_date), 'YYYY-MM-DD') AS oldest_due,
           COALESCE(MAX(GREATEST(0, current_date - a.duedate)),0) AS max_days_late
      FROM ar a
      JOIN customer c ON (c.id = a.customer_id)
      LEFT JOIN employee e ON (e.id = c.employee_id)
      LEFT JOIN address addr ON (addr.trans_id = c.id)
     WHERE a.approved = '1'
       AND a.paid != a.amount
       AND coalesce(c.isp_status, 'Aktif') != 'Suspend'
     GROUP BY c.id, c.customernumber, c.name, c.contact, c.phone, c.terms,
              c.billing_type, c.isp_status, c.enddate, c.monthly_fee, c.package_part_id,
              e.name, addr.address1, addr.address2, addr.city, addr.state,
              addr.zipcode, addr.country
    HAVING COUNT(*) FILTER (WHERE a.duedate < current_date) > 0
     ORDER BY max_days_late DESC, overdue_amount DESC, c.name
  |;
  my $sth = $dbh->prepare($query) || die $dbh->errstr;
  $sth->execute || $form->dberror($query);
  my @rows;
  while (my $r = $sth->fetchrow_hashref) { push @rows, $r }
  $sth->finish;
  $dbh->disconnect;

  my $fmt = sub { $form->format_amount(\%myconfig, $_[0] || 0, 2, '0') };
  my $p  = $form->escape($form->{path},1);
  my $lg = $form->escape($form->{login},1);
  my $rows_html = '';
  my $j = 0;
  my ($total_outstanding, $total_overdue, $overdue_invoice_count) = (0,0,0);

  for my $r (@rows) {
    $j++; $j %= 2;
    $total_outstanding += $r->{outstanding};
    $total_overdue += $r->{overdue_amount};
    $overdue_invoice_count += $r->{overdue_invoices};
    my $status = (lc($r->{isp_status} || 'Aktif') eq 'suspend')
      ? '<b style="color:#d00000">Suspend</b>'
      : htmlescape($r->{isp_status} || 'Aktif');
    my $customer = '<a href="ct.pl?action=edit&db=customer&id='.$r->{id}
      .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{name}).'</a>';
    $rows_html .= '<tr class=listrow'.$j.'>'
      . '<td>'.$customer.'</td>'
      . '<td>'.htmlescape($r->{contact}).'</td>'
      . '<td>'.htmlescape($r->{phone}).'</td>'
      . '<td>'.htmlescape($r->{address}).'</td>'
      . '<td>'.htmlescape($r->{salesperson}).'</td>'
      . '<td>'.htmlescape($r->{billing_type}).'</td>'
      . '<td align=right>'.($r->{terms} || 0).'</td>'
      . '<td align=right>'.$r->{overdue_invoices}.'</td>'
      . '<td nowrap>'.fmt_date($r->{oldest_due}).'</td>'
      . '<td align=right>'.$r->{max_days_late}.'</td>'
      . '<td>'.$status.'</td>'
      . '<td align=center><input type=checkbox name="suspend_'.$r->{id}.'" value=1></td>'
      . '<td align=right>'.$fmt->($r->{overdue_amount}).'</td>'
      . '<td align=right>'.$fmt->($r->{outstanding}).'</td></tr>';
  }
  $rows_html = '<tr class=listrow1><td colspan=14>Tidak ada pelanggan telat bayar.</td></tr>' unless @rows;

  my $done = '';
  if ($form->{suspend_done}) {
    $done = '<p><b>'.$form->{suspend_done}.' customer di-set Suspend.</b></p>';
  }
  my $num_rows = scalar @rows;
  my $total_html = '';
  if (@rows) {
    $total_html = '<tr class=listtotal>'
      . '<th class=listtotal align=right colspan=5>Total</th>'
      . '<td class=listtotal></td><td class=listtotal></td>'
      . '<th class=listtotal align=right>'.$overdue_invoice_count.'</th>'
      . '<td class=listtotal></td><td class=listtotal></td><td class=listtotal></td>'
      . '<td class=listtotal></td>'
      . '<th class=listtotal align=right>'.$fmt->($total_overdue).'</th>'
      . '<th class=listtotal align=right>'.$fmt->($total_outstanding).'</th>'
      . '</tr>';
  }
  my $summary = '<b>'.$num_rows.' customer telat bayar</b> '
    . $overdue_invoice_count.' invoice jatuh tempo '
    . $fmt->($total_overdue).' overdue '
    . $fmt->($total_outstanding).' total outstanding';
  my $path_esc = htmlescape($form->{path});
  my $login_esc = htmlescape($form->{login});
  my $script_esc = htmlescape($form->{script});

  $form->{title} = 'OverDue';
  $form->header;
  print qq|
<body>
<form method=post name="main" action="$script_esc">
<input type=hidden name=path value="$path_esc">
<input type=hidden name=login value="$login_esc">
<table width=100%>
  <tr><th class=listtop>OverDue</th></tr>
  <tr height="5"></tr>
  <tr><td align=left>$summary</td></tr>
</table>
$done
<table width=100% border=0 cellpadding=2 style="table-layout:auto">
  <tr class=listheading>
    <th class=listheading align=left>Customer</th>
    <th class=listheading align=left>Contact</th>
    <th class=listheading align=left>Phone</th>
    <th class=listheading align=left>Address</th>
    <th class=listheading align=left>Salesperson</th>
    <th class=listheading align=left>Jenis Pembayaran</th>
    <th class=listheading align=right>Terms</th>
    <th class=listheading align=right>Inv overdue</th>
    <th class=listheading align=left>Due Date</th>
    <th class=listheading align=right>Hari telat</th>
    <th class=listheading align=left>Status</th>
    <th class=listheading>Suspend</th>
    <th class=listheading align=right>Overdue</th>
    <th class=listheading align=right>Outstanding</th>
  </tr>
  $rows_html
  $total_html
</table>
<hr size=3 noshade>
<p><input class=submit type=submit name=action value="Suspend"> customer dicentang</p>
</form>
</body>
</html>
|;
}

sub suspend {
  my %ids;
  for my $k (keys %$form) {
    if ($k =~ /^suspend_(\d+)$/ && $form->{$k}) { $ids{$1}=1 }
  }
  if (!keys %ids) {
    $form->error('Centang minimal satu customer untuk di-set Suspend.');
  }

  my $dbh = $form->dbconnect_noauto(\%myconfig);

  if (!$form->{suspend_confirmed}) {
    my $id_list = join ',', sort { $a <=> $b } keys %ids;
    my @selected;
    if ($id_list) {
      @selected = @{ $dbh->selectall_arrayref(qq|
        SELECT id, customernumber, name, isp_status
          FROM customer
         WHERE id IN ($id_list)
         ORDER BY name|, { Slice => {} }) };
    }
    my $count = scalar keys %ids;
    my $names = '';
    for my $c (@selected) {
      my $cn = $c->{customernumber} || '';
      my $nm = $c->{name} || '';
      my $label = $cn ? "$nm ($cn)" : $nm;
      $names .= '<li>'.htmlescape($label).'</li>';
    }
    my $path_esc = htmlescape($form->{path});
    my $login_esc = htmlescape($form->{login});
    my $script_esc = htmlescape($form->{script});

    $form->{title} = 'Confirm!';
    $form->header;
    print qq|
<body>
<form method="post" name="main" action="$script_esc">
<h2 class=confirm>Confirm!</h2>
<h4><b>$count customer akan di-set Suspend.</b></h4>
<p>Tagihan cron baru tidak dibuat; invoice belum lunas tetap ada. Bisa diaktifkan kembali nanti. Lanjutkan?</p>
<p>$names</p>
|;
    $form->hide_form;
    print qq|
<input type=hidden name=path value="$path_esc">
<input type=hidden name=login value="$login_esc">
<input type=hidden name=suspend_confirmed value="1">
<input type=hidden name=action value="suspend">
<input type=submit class=submit value="Yes">
</form>
</body>
</html>
|;
    $dbh->disconnect;
    return;
  }

  my $login = $form->{login} || '';
  my $done = 0;
  for my $id (sort { $a <=> $b } keys %ids) {
    my $rv = $dbh->do(qq|
      UPDATE customer
         SET isp_status = 'Suspend'
       WHERE id = $id
         AND coalesce(isp_status, 'Aktif') != 'Suspend'|);
    $rv = 0 unless defined $rv;
    if ($rv == 1) {
      $dbh->do(qq|
        INSERT INTO customer_isp_status_history
                (customer_id, status, changed_at, login, resume_date)
        VALUES ($id, 'Suspend', now(), |.$dbh->quote($login).qq|, NULL)|);
      $done++;
    }
  }
  $dbh->commit;
  $dbh->disconnect;
  $form->{suspend_done} = $done;
  &report;
}

