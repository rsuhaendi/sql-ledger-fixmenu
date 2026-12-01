#!/usr/bin/env perl
#=====================================================================
# SQL-Ledger - Status Cron (Antrean Invoice ISP)
#
# Menu: AR -> Reports -> Status Cron
#
# Menampilkan siklus tagihan yang akan/ sudah dibuat oleh
# bin/generate-invoice-cron.pl. Gaya filter mengikuti halaman
# AR -> Reports -> Transactions.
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

sub search    { &report }
sub continue  { &report }

sub report {

  my $submitted = ($form->{submitted} || '') eq '1' ? 1 : 0;
  $form->{billed_status} = 'due' unless defined $form->{billed_status};
  $form->{isp_status}    = 'Aktif' unless defined $form->{isp_status};
  $form->{billing_type}  = 'all' unless defined $form->{billing_type};

  unless ($submitted) {
    my $today = $form->current_date(\%myconfig);
    $form->{fromdate} = $today unless $form->{fromdate};
    $form->{todate}   = $today unless $form->{todate};
  }

  my @column_index = qw(cycle name address site salesperson billing_type isp part amount status inv);
  my %column_label = (
    cycle       => 'Cycle',
    name        => 'Customer',
    address     => 'Address',
    site        => 'Site',
    salesperson => 'Salesperson',
    billing_type=> 'Jenis',
    isp         => 'Status ISP',
    part        => 'Paket',
    amount      => 'Amount',
    status      => 'Status Tagihan',
    inv         => 'Invoice',
  );
  my %column_align = (amount => 'right');

  for my $c (@column_index) {
    $form->{"l_$c"} = 'Y' unless $submitted;
  }
  my @selected = grep { $form->{"l_$_"} } @column_index;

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
    # Customer Suspend dan siklus sebelum billing_resume dilewati cron;
    # jangan masuk antrian "Belum ditagih".
    push @where, q{coalesce(s.isp_status, 'Aktif') != 'Suspend'};
    push @where, q{(s.billing_resume IS NULL OR s.cycle >= s.billing_resume)};
  } elsif (($form->{billed_status} || '') eq 'billed') {
    push @where, q{a.id IS NOT NULL};
  }

  if ($form->{customer_search}) {
    my $c = sqlesc($form->{customer_search});
    push @where, qq{(s.name ILIKE '%$c%' OR s.customernumber ILIKE '%$c%')};
  }
  if ($form->{part_description}) {
    my $v = sqlesc($form->{part_description});
    push @where, qq{s.part_description ILIKE '%$v%'};
  }
  if ($form->{invnumber}) {
    my $v = sqlesc($form->{invnumber});
    push @where, qq{a.invnumber ILIKE '%$v%'};
  }
  if ($form->{employee_id}) {
    push @where, q{s.employee_id = }.int($form->{employee_id});
  }

  my $where = @where ? ('WHERE '.join(' AND ', @where)) : '';

  # Sama seperti generate-invoice-cron.pl: cycle pertama = startdate untuk
  # Prabayar, startdate + 1 bulan untuk Pascabayar, lalu tiap bulan.
  # Setelah reaktivasi dari Suspend, siklus sebelum bulan aktif kembali dilewati.
  my $query = qq{
    WITH base AS (
      SELECT c.id AS customer_id, c.name, c.customernumber, c.site,
             c.startdate, c.enddate, c.billing_type, c.employee_id,
             c.isp_status, c.billing_resume,
             concat_ws(', ', NULLIF(addr.address1, ''), NULLIF(addr.address2, ''),
                            NULLIF(addr.city, ''), NULLIF(addr.state, ''),
                            NULLIF(addr.zipcode, ''), NULLIF(addr.country, '')) AS address,
             emp.name AS salesperson,
             p.id AS part_id, p.description AS part_description, p.sellprice,
             (c.startdate
               + (CASE WHEN lower(coalesce(c.billing_type, '')) = 'prabayar'
                       THEN 0 ELSE 1 END || ' months')::interval)::date AS base_cycle
        FROM customer c
        JOIN parts p ON (p.id = c.package_part_id)
        LEFT JOIN address addr ON (addr.trans_id = c.id)
        LEFT JOIN employee emp ON (emp.id = c.employee_id)
       WHERE c.startdate IS NOT NULL
    ), due AS (
      SELECT b.*, GREATEST(b.base_cycle, COALESCE(b.billing_resume, b.base_cycle)) AS first_cycle
        FROM base b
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
           s.salesperson, s.billing_type, s.isp_status,
           s.part_description, s.sellprice AS amount,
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
    # Customer Suspend dan siklus sebelum billing_resume dilewati cron;
    # jangan dihitung di total antrian.
    my $skipped = (lc($r->{isp_status} || '') eq 'suspend')
                  || ($r->{billing_resume} && $r->{cycle_iso} lt $r->{billing_resume});
    $total += $r->{amount} || 0 unless $skipped;
    push @rows, $r;
  }
  $sth->finish;
  $dbh->disconnect;

  my $sel = sub {
    my ($name, @opts) = @_;
    my $out = qq{<select name="$name">};
    for my $o (@opts) {
      my ($v, $label) = @$o;
      my $s = (($form->{$name} // '') eq $v) ? ' selected' : '';
      $out .= qq{<option value="$v"$s>}.htmlescape($label).qq{</option>};
    }
    return $out.qq{</select>};
  };

  my $employee_options = qq{<option value="">-- Semua --</option>};
  for my $e (@$employees) {
    my $s = ($form->{employee_id} && $form->{employee_id} == $e->{id}) ? ' selected' : '';
    $employee_options .= qq{<option value="$e->{id}"$s>}.htmlescape($e->{name}).qq{</option>};
  }

  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], ($form->{precision} || 2), '&nbsp;') };
  my $hidden = '<input type=hidden name=path value="'.htmlescape($form->{path}).'">'
             . '<input type=hidden name=login value="'.htmlescape($form->{login}).'">'
             . '<input type=hidden name=submitted value="1">';

  # Header tabel mengikuti kolom yang dicentang.
  my $headers = '';
  for my $c (@selected) {
    my $a = $column_align{$c} || 'left';
    $headers .= qq{<th class=listheading align=$a>}.htmlescape($column_label{$c}).qq{</th>};
  }

  # Baris data.
  my $rows_html = '';
  my $i = 0;
  for my $r (@rows) {
    $i++; $i %= 2;
    my $billed = $r->{ar_id} ? 1 : 0;
    my %cd = (
      cycle       => htmlescape(fmt_date($r->{cycle_iso})),
      name        => '<a href="ct.pl?action=edit&db=customer&id='.$r->{customer_id}
                     .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{name}).'</a>',
      address     => htmlescape($r->{address}),
      site        => htmlescape($r->{site}),
      salesperson => htmlescape($r->{salesperson}),
      billing_type=> htmlescape($r->{billing_type}),
      isp         => (lc($r->{isp_status} || '') eq 'suspend')
                     ? '<b style="color:#d00000">Suspend</b>'
                     : '<b style="color:#0a7d12">Aktif</b>',
      part        => htmlescape($r->{part_description}),
      amount      => &{$fmt}($r->{amount}),
      status      => $billed
                     ? '<b style="color:#0a7d12">Sudah</b>'
                     : ((lc($r->{isp_status} || '') eq 'suspend')
                        || ($r->{billing_resume} && $r->{cycle_iso} lt $r->{billing_resume}))
                       ? '<b style="color:#808080">Dilewati</b>'
                       : '<b style="color:#ff8c00">Belum</b>',
      inv         => $billed
                     ? '<a href="is.pl?action=edit&id='.$r->{ar_id}
                       .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{invnumber}).'</a>'
                     : '&nbsp;',
    );
    $rows_html .= qq{  <tr class=listrow$i>};
    for my $c (@selected) {
      my $a = $column_align{$c} || 'left';
      $rows_html .= qq{<td align=$a>}.($cd{$c} // '&nbsp;').qq{</td>};
    }
    $rows_html .= qq{</tr>};
  }
  $rows_html = qq{  <tr class=listrow1><td colspan=}.scalar(@selected).qq{>Tidak ada data.</td></tr>} unless @rows;

  # Baris total.
  my $total_html = '';
  if (grep { $_ eq 'amount' } @selected) {
    my $idx = 0;
    $idx++ while $selected[$idx] ne 'amount';
    my $before = $idx;
    my $after  = scalar(@selected) - $idx - 1;
    $total_html = qq{<tr class=listtotal>};
    $total_html .= qq{<td class=listtotal colspan=$before align=right><b>Total</b></td>} if $before;
    $total_html .= qq{<td class=listtotal align=right><b>}.&{$fmt}($total).qq{</b></td>};
    $total_html .= qq{<td class=listtotal colspan=$after>&nbsp;</td>} if $after;
    $total_html .= qq{</tr>};
  } else {
    $total_html = qq{<tr class=listtotal><td class=listtotal colspan=}.scalar(@selected)
                  .qq{ align=right><b>Total: }.htmlescape($fmt->($total)).qq{</b></td></tr>};
  }

  # Checkbox "Include in Report" ala AR Transactions.
  my @f;
  for my $c (@column_index) {
    my $checked = $form->{"l_$c"} ? ' checked' : '';
    push @f, qq{<input name="l_$c" class=checkbox type=checkbox value=Y$checked> $column_label{$c}};
  }
  my $checkbox_rows = '';
  while (@f) {
    $checkbox_rows .= qq{<tr>};
    for (1 .. 5) {
      my $x = shift @f // '';
      $checkbox_rows .= qq{<td nowrap>$x</td>};
    }
    $checkbox_rows .= qq{</tr>};
  }

  $form->header;
  &calendar;

  print qq|
<body>
<form method=post name="main" action="$form->{script}">
$hidden
<table width=100%>
  <tr><th class=listtop>AR - Status Cron - Antrean Tagih ISP</th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr valign=top>
          <td>
            <table>
              <tr>
                <th align=right nowrap>Customer</th>
                <td colspan=3><input name=customer_search size=30 value="|.htmlescape($form->{customer_search}).qq|"></td>
              </tr>
              <tr>
                <th align=right nowrap>From</th>
                <td colspan=3 nowrap><input name=fromdate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{fromdate}).qq|">|.&js_calendar('main', 'fromdate').qq|<b>To</b> <input name=todate size=11 class=date title="$myconfig{dateformat}" value="|.htmlescape($form->{todate}).qq|">|.&js_calendar('main', 'todate').qq|</td>
              </tr>
              <tr>
                <th align=right nowrap>Jenis Pembayaran</th>
                <td colspan=3>|
                .$sel->('billing_type',
                        ['all', 'Semua'], ['Prabayar', 'Prabayar'], ['Pascabayar', 'Pascabayar']).qq|</td>
              </tr>
              <tr>
                <th align=right nowrap>Status ISP</th>
                <td colspan=3>|
                .$sel->('isp_status',
                        ['Aktif', 'Aktif'], ['Suspend', 'Suspend'], ['all', 'Semua']).qq|</td>
              </tr>
              <tr>
                <th align=right nowrap>Tagihan</th>
                <td colspan=3>|
                .$sel->('billed_status',
                        ['due', 'Belum ditagih'], ['billed', 'Sudah ditagih'], ['all', 'Semua']).qq|</td>
              </tr>
            </table>
          </td>
          <td>
            <table>
              <tr>
                <th align=right nowrap>Salesperson</th>
                <td><select name=employee_id>$employee_options</select></td>
              </tr>
              <tr>
                <th align=right nowrap>Paket</th>
                <td><input name=part_description size=30 value="|.htmlescape($form->{part_description}).qq|"></td>
              </tr>
              <tr>
                <th align=right nowrap>Invoice Number</th>
                <td><input name=invnumber size=20 value="|.htmlescape($form->{invnumber}).qq|"></td>
              </tr>
            </table>
          </td>
        </tr>
      </table>
    </td>
  </tr>
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>Include in Report</th>
          <td>
            <table width=100%>
              $checkbox_rows
            </table>
          </td>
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
<p style="margin:4pt 0">Filter <b>From</b> dan <b>To</b> defaultnya hari ini, sama dengan batas yang dipakai cron. Kosongkan <b>From</b> untuk melihat semua siklus sampai <b>To</b>, atau kosongkan keduanya untuk melihat semua siklus. Filter <b>Status ISP</b> defaultnya <b>Aktif</b> (sesuai cron); pilih <b>Semua</b> untuk ikut melihat customer <b>Suspend</b>. Kolom <b>Status ISP</b> bisa dicentang di <i>Include in Report</i>. Tidak ada batas jumlah baris: semua hasil filter ditampilkan.</p>

<table width=100% border=0 cellpadding=2 style="table-layout:fixed">
  <tr class=listheading>
    $headers
  </tr>
  $rows_html
  $total_html
</table>
</body>
</html>
|;
}
