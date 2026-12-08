# Reactivation - aktifkan kembali customer Suspend.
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

  my $customername_where = '';
  if ($form->{customername}) {
    my $name = $form->like(lc $form->{customername});
    $customername_where = qq|AND lower(c.name) LIKE '$name'|;
  }

  my $query = qq|
    SELECT c.id, c.customernumber, c.name, c.contact, c.phone, c.terms,
           c.billing_type, c.isp_status, c.startdate, c.registrationdate,
           e.name AS salesperson,
           concat_ws(', ', NULLIF(addr.address1,''), NULLIF(addr.address2,''),
                          NULLIF(addr.city,''), NULLIF(addr.state,''),
                          NULLIF(addr.zipcode,''), NULLIF(addr.country,'')) AS address,
           ls.last_suspend_disp,
           ls.last_suspend_at
      FROM customer c
      LEFT JOIN employee e ON (e.id = c.employee_id)
      LEFT JOIN address addr ON (addr.trans_id = c.id)
      LEFT JOIN LATERAL (
        SELECT max(h.changed_at) AS last_suspend_at,
               to_char(max(h.changed_at), 'YYYY-MM-DD HH24:MI') AS last_suspend_disp
          FROM customer_isp_status_history h
         WHERE h.customer_id = c.id
           AND h.status = 'Suspend'
      ) ls ON true
     WHERE c.isp_status = 'Suspend'
       $customername_where
     ORDER BY ls.last_suspend_at DESC NULLS LAST, c.name
  |;
  my $sth = $dbh->prepare($query) || die $dbh->errstr;
  $sth->execute || $form->dberror($query);
  my @rows;
  while (my $r = $sth->fetchrow_hashref) { push @rows, $r }
  $sth->finish;
  $dbh->disconnect;

  my $p  = $form->escape($form->{path},1);
  my $lg = $form->escape($form->{login},1);
  my $rows_html = '';
  my $j = 0;
  for my $r (@rows) {
    $j++; $j %= 2;
    my $customer = '<a href="ct.pl?action=edit&db=customer&id='.$r->{id}
      .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{name}).'</a>';
    my $last_suspend = $r->{last_suspend_disp} || '';
    $rows_html .= '<tr class=listrow'.$j.'>'
      . '<td align=center><input type=checkbox name="reactivate_'.$r->{id}.'" value=1></td>'
      . '<td>'.$customer.'</td>'
      . '<td>'.htmlescape($r->{contact}).'</td>'
      . '<td>'.htmlescape($r->{address}).'</td>'
      . '<td>'.htmlescape($r->{salesperson}).'</td>'
      . '<td nowrap>'.fmt_date($r->{startdate}).'</td>'
      . '<td align=right>'.($r->{terms} || 0).'</td>'
      . '<td>'.htmlescape($r->{billing_type}).'</td>'
      . '<td nowrap>'.htmlescape($last_suspend).'</td></tr>';
  }
  $rows_html = '<tr class=listrow1><td colspan=9>Tidak ada customer Suspend.</td></tr>' unless @rows;

  my $num_rows = scalar @rows;
  my $done = '';
  if ($form->{reactivation_done}) {
    $done = '<p><b>'.$form->{reactivation_done}.' customer diaktifkan kembali.</b></p>';
  }
  my $path_esc = htmlescape($form->{path});
  my $login_esc = htmlescape($form->{login});
  my $script_esc = htmlescape($form->{script});
  my $customername_esc = htmlescape($form->{customername});

  $form->{title} = 'Reactivation';
  $form->header;
  &check_all(qw(allbox reactivate_));
  print qq|
<body>
<form method=post name="main" action="$script_esc">
<input type=hidden name=path value="$path_esc">
<input type=hidden name=login value="$login_esc">
<input type=hidden name=action value="Continue">
<table width=100%>
  <tr><th class=listtop>Reactivation</th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100% border=0 cellpadding=2>
        <tr>
          <th class=listheading align=right nowrap>Customer Name</th>
          <td><input name=customername value="$customername_esc" size=35 onChange="javascript:document.main.submit()"></td>
        </tr>
      </table>
    </td>
  </tr>
  <tr><td align=left><b>$num_rows customer Suspend</b></td></tr>
</table>
$done
<table width=100% border=0 cellpadding=2 style="table-layout:auto">
  <tr class=listheading>
    <th class=listheading><input name="allbox" type=checkbox class=checkbox value="1" onChange="CheckAll();"></th>
    <th class=listheading align=left>Customer</th>
    <th class=listheading align=left>Contact</th>
    <th class=listheading align=left>Address</th>
    <th class=listheading align=left>Salesperson</th>
    <th class=listheading align=left>Startdate</th>
    <th class=listheading align=right>Terms</th>
    <th class=listheading align=left>Jenis Pembayaran</th>
    <th class=listheading align=left>Last Suspend</th>
  </tr>
  $rows_html
</table>
<hr size=3 noshade>
<p><input class=submit type=submit name=action value="Reactivation"> customer dicentang</p>
</form>
</body>
</html>
|;
}

sub reactivation {
  my %ids;
  for my $k (keys %$form) {
    if ($k =~ /^reactivate_(\d+)$/ && $form->{$k}) { $ids{$1}=1 }
  }
  if (!keys %ids) {
    $form->error('Centang minimal satu customer untuk diaktifkan kembali.');
  }

  my $dbh = $form->dbconnect_noauto(\%myconfig);
  my $login = $form->{login} || '';
  my $done = 0;

  for my $id (sort { $a <=> $b } keys %ids) {
    my $rv = $dbh->do(qq|
      UPDATE customer
         SET isp_status = 'Aktif',
             billing_resume = date_trunc('month', current_date)::date
       WHERE id = $id
         AND isp_status = 'Suspend'|);
    $rv = 0 unless defined $rv;
    if ($rv == 1) {
      $dbh->do(qq|
        INSERT INTO customer_isp_status_history
                (customer_id, status, changed_at, login, resume_date)
        VALUES ($id, 'Aktif', now(), |.$dbh->quote($login).qq|,
                date_trunc('month', current_date)::date)|);
      $done++;
    }
  }

  $dbh->commit;
  $dbh->disconnect;
  $form->{reactivation_done} = $done;
  &report;
}
