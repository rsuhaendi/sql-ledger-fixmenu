#!/usr/bin/env perl
#=====================================================================
# SQL-Ledger - Status Cron (Antrean Invoice ISP)
#
# Menu: AR -> Status Cron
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

# Batas bawah siklus tagih dari config/billing-start (YYYY-MM-DD).
# Siklus sebelumnya tidak ditampilkan/ditagih karena saldo customer sudah aktual.
sub billing_start {
  open(my $fh, '<', 'config/billing-start') or return '';
  my $start = '';
  while (my $line = <$fh>) {
    $line =~ s/#.*//;
    $line =~ s/^\s+|\s+$//g;
    next unless $line;
    $start = $1 if $line =~ /^(\d{4}-\d{2}-\d{2})$/;
    last;
  }
  close $fh;
  return $start;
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

sub generate {

  require 'SL/IS.pm';
  use SL::User;

  my $login = $form->{login} || 'admin@ledger';
  my $root = '.';
  my $billing_start = billing_start();
  my $conf = "$root/users/$login.conf";
  unless (-f $conf) {
    $form->{gen_log} = 'Config tidak ditemukan: '.htmlescape($conf);
    &report; return;
  }
  require $conf;

  my $user = new User "$root/users/members", $login;
  unless ($user && $user->{dbconnect}) {
    $form->{gen_log} = 'Login tidak ditemukan di users/members';
    &report; return;
  }
  for my $key (qw(dbconnect dbdriver dbhost dbname dboptions dbport dbuser)) {
    $myconfig{$key} = $user->{$key} if defined $user->{$key} && $user->{$key} ne '';
  }
  $myconfig{dbpasswd} = unpack 'u', $user->{dbpasswd} if $user->{dbpasswd};

  my $dbh = $form->dbconnect_noauto(\%myconfig);

  my ($ar_accno) = $dbh->selectrow_array(q|
    SELECT accno FROM chart WHERE link = 'AR' AND closed = '0' ORDER BY accno LIMIT 1|);
  my ($paid_accno) = $dbh->selectrow_array(q|
    SELECT accno FROM chart WHERE link LIKE 'AR_paid%' AND closed = '0' ORDER BY accno LIMIT 1|);
  unless ($ar_accno) {
    eval { $dbh->disconnect };
    $form->{gen_log} = 'Akun Piutang (AR) belum ada';
    &report; return;
  }

  # Kumpulkan item terpilih: sel_<customer_id>_<cycle_iso>
  my @selected;
  for my $k (keys %$form) {
    next unless $k =~ /^sel_(\d+)_(\d{4}-\d{2}-\d{2})$/;
    push @selected, { customer_id => $1+0, cycle => $2 } if $form->{$k};
  }
  unless (@selected) {
    eval { $dbh->disconnect };
    $form->{gen_log} = 'Tidak ada antrian yang dipilih.';
    &report; return;
  }
  my $ahead = int($form->{ahead_months} || 1);
  $ahead = 1 if $ahead < 1;
  $ahead = 60 if $ahead > 60;


  my $tax_sth = $dbh->prepare(q|
    SELECT c.accno, t.rate, c.description
      FROM partstax pt
      JOIN chart c ON (c.id = pt.chart_id)
      LEFT JOIN tax t ON (t.chart_id = c.id)
     WHERE pt.parts_id = ?|);

  my @logs;
  my $created = 0;
  my $failed  = 0;

  for my $sel (sort { $a->{customer_id} <=> $b->{customer_id} || $a->{cycle} cmp $b->{cycle} } @selected) {
    my $cid = $sel->{customer_id};
    my $base_cycle = $sel->{cycle};

    my $base = $dbh->selectrow_hashref(qq{
      SELECT c.id AS customer_id, c.name, c.curr, c.employee_id, c.billing_type, c.taxincluded,
             c.terms, c.isp_status, to_char(c.billing_resume, 'YYYY-MM-DD') AS billing_resume,
             coalesce(c.billing_day, date_part('day', c.startdate)::int) AS billing_day,
             p.id AS part_id, p.description AS part_description, p.sellprice
        FROM customer c
        JOIN parts p ON (p.id = c.package_part_id)
       WHERE c.id = $cid}, undef);

    unless ($base) {
      push @logs, "FAIL $cid $base_cycle: customer/paket tidak ditemukan";
      $failed++; next;
    }

    my $bday = $base->{billing_day} || substr($base_cycle, 8, 2);
    for my $j (0 .. $ahead - 1) {
      my ($cycle) = $dbh->selectrow_array(
        qq|SELECT to_char(billing_cycle_date(date '$base_cycle', $j, $bday), 'YYYY-MM-DD')|);

      my ($ar_id) = $dbh->selectrow_array(
        qq|SELECT id FROM ar WHERE customer_id = $cid AND billing_cycle = date '$cycle' LIMIT 1|);
      if ($ar_id) {
        push @logs, "SKIP $base->{name} $cycle: sudah ada invoice";
        next;
      }
      if ($billing_start && $cycle lt $billing_start) {
        push @logs, "SKIP $base->{name} $cycle: sebelum batas tagih $billing_start";
        next;
      }
      if (lc($base->{isp_status} || '') eq 'suspend' || ($base->{billing_resume} && $cycle lt $base->{billing_resume})) {
        push @logs, "SKIP $base->{name} $cycle: dilewati (Suspend/billing_resume)";
        next;
      }

      my $one = bless {
        action        => '',
        script        => 'is.pl',
        path          => ($form->{path} || 'bin/mozilla'),
        login         => $login,
        db            => $myconfig{dbname},
        vc            => 'customer',
        type          => 'invoice',
        rowcount      => 1,
        dateformat    => $myconfig{dateformat},
        numberformat  => $myconfig{numberformat},
        precision     => $myconfig{precision} || 2,
        language_code => '',
      }, 'Form';

      $one->{customer_id}   = $base->{customer_id};
      $one->{customer}      = $base->{name};
      $one->{transdate}     = $cycle;
      $one->{terms}         = $base->{terms} || 0;
      $one->{duedate}       = $one->{terms}
        ? $one->add_date(\%myconfig, $cycle, $one->{terms}, 'days')
        : $cycle;
      $one->{billing_cycle} = $cycle;
      $one->{currency}      = $base->{curr} || 'IDR';
      $one->{exchangerate}  = 1;
      $one->{taxincluded}   = $base->{taxincluded} ? 1 : 0;

      $one->{AR}             = $ar_accno;
      $one->{AR_paid_1}      = $paid_accno || '';
      $one->{paidaccounts}   = 1;
      $one->{paid_1}         = 0;
      $one->{datepaid_1}     = '';
      $one->{paymentmethod_1}= '';

      $one->{employee} = '';
      if ($base->{employee_id}) {
        my ($sales_name) = $dbh->selectrow_array(q|SELECT name FROM employee WHERE id = | . int($base->{employee_id}) . q| LIMIT 1|);
        $one->{employee} = "$sales_name--$base->{employee_id}" if $sales_name;
      }
      $one->{import_no_employee_default} = 1 unless $one->{employee};

      my $cycle_start = $cycle;
      my $cycle_end = $one->add_date(\%myconfig, $one->add_date(\%myconfig, $cycle_start, 1, 'month'), -1, 'day');
      my $prev_start = $one->add_date(\%myconfig, $cycle_start, -1, 'month');
      my $prev_end = $one->add_date(\%myconfig, $cycle_start, -1, 'day');
      my $period = (lc($base->{billing_type} || '') eq 'pascabayar')
        ? "$prev_start s/d $prev_end"
        : "$cycle_start s/d $cycle_end";
      $one->{period} = $period;
      $one->{notes} = "";
      $one->{intnotes} = "Dibuat manual/otomatis dari Antrian Cron oleh $login";
      $one->{description} = $base->{part_description};

      $one->{id_1}          = $base->{part_id};
      $one->{qty_1}         = 1;
      $one->{sellprice_1}   = $base->{sellprice};
      $one->{cost_1}        = 0;
      $one->{discount_1}    = 0;
      $one->{description_1} = $base->{part_description};
      $one->{taxaccounts_1} = '';

      $tax_sth->execute($base->{part_id});
      my @taxes;
      while (my $t = $tax_sth->fetchrow_hashref) {
        push @taxes, $t->{accno};
        $one->{ $t->{accno}.'_rate' }        = $t->{rate} || 0;
        $one->{ $t->{accno}.'_description' } = $t->{description} || '';
        $one->{ $t->{accno}.'_taxnumber' }   = '';
      }
      $tax_sth->finish;
      $one->{taxaccounts} = join ' ', @taxes;

      # Guard: jangan dobel untuk customer+cycle yang sama, termasuk invoice
      # lama yang billing_cycle-nya kosong tetapi transdate-nya = siklus.
      my ($exists_now) = $dbh->selectrow_array(
        qq|SELECT id FROM ar
            WHERE customer_id = $cid
              AND (billing_cycle = date '$cycle'
                   OR (billing_cycle IS NULL AND invoice = true
                       AND transdate = date '$cycle'))
            LIMIT 1|);
      if ($exists_now) {
        push @logs, "SKIP $base->{name} $cycle: sudah ada invoice";
        next;
      }

      my $ok = eval { IS->post_invoice(\%myconfig, $one, $dbh) };
      if ($ok && !$@) {
        $created++;
        push @logs, "OK $base->{name} $cycle $one->{invnumber}";
      } else {
        my $err = $@ || 'post_invoice gagal';
        $err =~ s/\s+$//;
        eval { $dbh->rollback };
        if ($err =~ /ar_billing_cycle_key|duplicate key value/i) {
          push @logs, "SKIP $base->{name} $cycle: sudah ada invoice (duplikat dicegah)";
        } else {
          $failed++;
          push @logs, "FAIL $base->{name} $cycle: $err";
        }
      }
    }
  }

  $tax_sth->finish;
  eval { $dbh->disconnect };

  my $ok_inv = join(', ', map { (split / /, $_)[-1] } grep { /^OK / } @logs);
  $form->{gen_log} = "Berhasil digenerate $created invoice (ahead=$ahead bulan)" . ($ok_inv ? ": $ok_inv" : "");
  $form->{gen_log} .= " | $failed gagal" if $failed;
  $form->{gen_log_detail} = join("\n", @logs);
  &report;
}

sub report {

  my $submitted = ($form->{submitted} || '') eq '1' ? 1 : 0;
  $form->{billed_status} = 'due' unless defined $form->{billed_status};
  $form->{billing_type}  = 'all' unless defined $form->{billing_type};

  unless ($submitted) {
    my $today = $form->current_date(\%myconfig);
    $form->{fromdate} = $today unless $form->{fromdate};
    $form->{todate}   = $today unless $form->{todate};
  }

  my @column_index = qw(cycle name address site salesperson billing_type isp part amount status inv);
  my %column_label = (
    cycle        => 'Cycle',
    name         => 'Customer',
    address      => 'Address',
    site         => 'Site',
    salesperson  => 'Salesperson',
    billing_type => 'Jenis',
    isp          => 'Status ISP',
    part         => 'Paket',
    amount       => 'Amount',
    status       => 'Status Tagihan',
    inv          => 'Invoice',
  );
  my %column_align = (amount => 'right');

  my @selected = @column_index;

  my $from_sql = sql_date($form->datetonum(\%myconfig, $form->{fromdate}));
  my $to_sql   = sql_date($form->datetonum(\%myconfig, $form->{todate}));

  my $dbh = $form->dbconnect(\%myconfig);

  my $billing_start = billing_start();
  my @where;
  push @where, qq{s.cycle >= date '$billing_start'} if $billing_start;
  push @where, qq{s.cycle >= date '$from_sql'} if $from_sql;
  push @where, qq{s.cycle <= date '$to_sql'}   if $to_sql;

  if (($form->{billing_type} || '') ne 'all') {
    push @where, "lower(coalesce(s.billing_type, '')) = ".$dbh->quote(lc($form->{billing_type}));
  }

  # Hanya tampilkan siklus yang sudah jatuh tempo (<= hari ini)
  push @where, q{s.cycle <= current_date};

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
  if ($form->{invnumber}) {
    my $v = sqlesc($form->{invnumber});
    push @where, qq{a.invnumber ILIKE '%$v%'};
  }
  my $where = @where ? ('WHERE '.join(' AND ', @where)) : '';

  # Sama seperti generate-invoice-cron.pl: cycle pertama = startdate untuk
  # Prabayar, startdate + 1 bulan untuk Pascabayar, lalu tiap bulan.
  # Setelah reaktivasi dari Suspend, siklus sebelum bulan aktif kembali dilewati.
  my $query = qq{
    WITH base AS (
      SELECT c.id AS customer_id, c.name, c.customernumber, c.site,
             c.startdate, c.enddate, c.billing_type, c.employee_id,
             c.isp_status, c.billing_resume, c.terms, c.curr, c.taxincluded,
             coalesce(c.billing_day, date_part('day', c.startdate)::int) AS billing_day,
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
    ), due0 AS (
      SELECT b.*, GREATEST(b.base_cycle, COALESCE(b.billing_resume, b.base_cycle)) AS fc0
        FROM base b
    ), due AS (
      -- Siklus pertama harus aligned >= fc0 (snap-up): tanpa ini cycle
      -- pertama bisa mendahului base_cycle/resume (backfill sebulan
      -- sebelum langganan mulai bila hari tagih < hari startdate).
      SELECT d0.*,
             CASE WHEN billing_cycle_date(d0.fc0, 0, d0.billing_day) >= d0.fc0
                  THEN billing_cycle_date(d0.fc0, 0, d0.billing_day)
                  ELSE billing_cycle_date(d0.fc0, 1, d0.billing_day) END AS first_cycle
        FROM due0 d0
    ), cycles AS (
      SELECT d.*,
             billing_cycle_date(d.first_cycle, g.n, d.billing_day) AS cycle
        FROM due d
        CROSS JOIN LATERAL generate_series(
          0,
          GREATEST(0, (date_part('year', current_date)::int * 12
                     + date_part('month', current_date)::int)
                    - (date_part('year', d.first_cycle)::int * 12
                     + date_part('month', d.first_cycle)::int))
        ) AS g(n)
    )
    SELECT s.customer_id, s.name, s.customernumber, s.address, s.site,
           s.salesperson, s.billing_type, s.isp_status, to_char(s.billing_resume, 'YYYY-MM-DD') AS billing_resume,
           s.employee_id, s.part_id, s.terms, s.curr, s.taxincluded,
           s.part_description, s.sellprice AS amount,
           to_char(s.cycle, 'YYYY-MM-DD') AS cycle_iso,
           a.id AS ar_id, a.invnumber
      FROM cycles s
      LEFT JOIN LATERAL (
        SELECT a2.id, a2.invnumber
          FROM ar a2
         WHERE a2.customer_id = s.customer_id
           AND (a2.billing_cycle = s.cycle
                -- Invoice lama kadang tanpa billing_cycle; transdate = siklus
                -- tetap dianggap sudah ditagih supaya tidak dobel.
                OR (a2.billing_cycle IS NULL AND a2.invoice = true
                    AND a2.transdate = s.cycle))
         ORDER BY (a2.billing_cycle = s.cycle) DESC, a2.id
         LIMIT 1
      ) a ON true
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

  my $p  = $form->escape($form->{path}, 1);
  my $lg = $form->escape($form->{login}, 1);
  my $fmt = sub { $form->format_amount(\%myconfig, $_[0], ($form->{precision} || 2), '&nbsp;') };
  my $hidden = '<input type=hidden name=path value="'.htmlescape($form->{path}).'">'
             . '<input type=hidden name=login value="'.htmlescape($form->{login}).'">'
             . '<input type=hidden name=submitted value="1">';

  # Header tabel mengikuti kolom yang dicentang.
  my $headers = qq{<th class=listheading width=1% align=center style="background-color:white;color:black;text-align:center"><input type=checkbox onclick="var c=this.form.querySelectorAll('input.selgen');for(var i=0;i<c.length;i++){c[i].checked=this.checked}"></th>};
  for my $c (@selected) {
    my $a = $column_align{$c} || 'left';
    $headers .= qq{<th class=listheading align=center style="background-color:white;color:black;text-align:center">}.htmlescape($column_label{$c}).qq{</th>};
  }

  # Baris data.
  my $rows_html = '';
  my $queue_count = 0;
  my $i = 0;
  for my $r (@rows) {
    $i++; $i %= 2;
    my $billed = $r->{ar_id} ? 1 : 0;
    my $skipped = (lc($r->{isp_status} || '') eq 'suspend')
                  || ($r->{billing_resume} && $r->{cycle_iso} lt $r->{billing_resume});
    my $selectable = (!$billed && !$skipped);
    $queue_count++ if $selectable;
    my $selbox = $selectable
      ? qq{<input type=checkbox class=selgen name="sel_$r->{customer_id}_$r->{cycle_iso}" value="1">}
      : '&nbsp;';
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
                     : $skipped
                       ? '<b style="color:#808080">Dilewati</b>'
                       : '<b style="color:#ff8c00">Belum</b>',
      inv         => $billed
                     ? '<a href="is.pl?action=edit&id='.$r->{ar_id}
                       .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{invnumber}).'</a>'
                     : '&nbsp;',
    );
    $rows_html .= qq{  <tr class=listrow$i><td align=center>$selbox</td>};
    for my $c (@selected) {
      my $a = $column_align{$c} || 'left';
      $rows_html .= qq{<td align=$a>}.($cd{$c} // '&nbsp;').qq{</td>};
    }
    $rows_html .= qq{</tr>};
  }
  my $colspan = scalar(@selected) + 1;
  $rows_html = qq{  <tr class=listrow1><td colspan=$colspan>Tidak ada data.</td></tr>} unless @rows;

  # Baris total.
  my $total_html = '';
  if (grep { $_ eq 'amount' } @selected) {
    my $idx = 0;
    $idx++ while $selected[$idx] ne 'amount';
    my $before = $idx + 1; # +1 untuk kolom checkbox
    my $after  = scalar(@selected) - $idx - 1;
    $total_html = qq{<tr class=listtotal>};
    $total_html .= qq{<td class=listtotal colspan=$before align=right><b>Total</b></td>} if $before;
    $total_html .= qq{<td class=listtotal align=right><b>}.&{$fmt}($total).qq{</b></td>};
    $total_html .= qq{<td class=listtotal colspan=$after>&nbsp;</td>} if $after;
    $total_html .= qq{</tr>};
  } else {
    $total_html = qq{<tr class=listtotal><td class=listtotal colspan=$colspan align=right><b>Total: }.htmlescape($fmt->($total)).qq{</b></td></tr>};
  }

  # Jumlah antrian yang benar-benar menunggu (belum ditagih dan tidak dilewati).
  my $queue_html = qq{<div style="margin:4pt 0"><b>Jumlah antrian: $queue_count</b></div>};

  $form->header;
  &calendar;

  my $cutoff_note = $billing_start
    ? qq|  <tr><td style="padding:2px 4px;color:#555">Siklus sebelum <b>$billing_start</b> tidak ditagih (batas migrasi).</td></tr>|
    : '';

  print qq|
<body>
<form method=post name="main" action="$form->{script}">
$hidden
<table width=100%>
  <tr><th class=listtop>AR - Status Cron - Antrean Tagih ISP</th></tr>
  <tr height="5"></tr>
$cutoff_note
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
        <tr>
          <th align=right nowrap>Jenis Pembayaran</th>
          <td colspan=3>|
          .$sel->('billing_type',
                  ['all', 'Semua'], ['Prabayar', 'Prabayar'], ['Pascabayar', 'Pascabayar']).qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>Tagihan</th>
          <td colspan=3>|
          .$sel->('billed_status',
                  ['due', 'Belum ditagih'], ['billed', 'Sudah ditagih'], ['all', 'Semua']).qq| <input type=hidden name=action value=continue><input class=submit type=submit value="Terapkan Filter"></td>
        </tr>
      </table>
    </td>
  </tr>
</table>

</form>
|;

  # Hidden filter untuk form generate agar kembali ke view yang sama.
  my $filter_hidden = '';
  for my $k (qw(customer_search fromdate todate billing_type billed_status invnumber ahead_months submitted)) {
    my $v = defined $form->{$k} ? $form->{$k} : '';
    $filter_hidden .= '<input type=hidden name="'.htmlescape($k).'" value="'.htmlescape($v).'">';
  }

  my $gen_log_html = '';
  if ($form->{gen_log}) {
    my $detail = htmlescape($form->{gen_log_detail} || '');
    $detail =~ s/\n/<br>/g;
    $gen_log_html = qq|<div style="display:inline-block;margin-left:10px;vertical-align:middle;font-size:11px;color:#333">|
                  . qq|<b>|.htmlescape($form->{gen_log}).qq|</b>|
                  . ($detail ? qq|<br><span style="color:#555">$detail</span>| : '')
                  . qq|</div>|;
  }

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
<form method=post name="genform" action="$form->{script}">
<input type=hidden name=path value="|.htmlescape($form->{path}).qq|">
<input type=hidden name=login value="|.htmlescape($form->{login}).qq|">
<input type=hidden name=action value=generate>
$filter_hidden
$queue_html
<table width=100%>
  <tr>
    <th class=listtop colspan=$colspan style="background-color:#336666;color:white">Antrean Tagih ISP</th>
  </tr>
  <tr height="5"></tr>
  <tr class=listheading>
    $headers
  </tr>
  $rows_html
  $total_html
</table>

<hr size=3 noshade>
<input name=ahead_months size=3 value="|.htmlescape($form->{ahead_months} || 1).qq|" style="margin-right:4px"><input class=submit type=submit value="Generate">
$gen_log_html
</form>
</body>
</html>
|;
}
