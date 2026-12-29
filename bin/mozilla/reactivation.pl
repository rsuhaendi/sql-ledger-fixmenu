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

# Tanggal untuk PESAN (error/konfirmasi): mengikuti Preferences persis
# apa adanya (bawaan mm-dd-yy), BUKAN ISO dan bukan format tabel.
# Tiga representasi tanggal yang harus dibedakan:
#  - internal/banding/SQL : ISO YYYY-MM-DD (urutan string = kronologis)
#  - kolom Resume di tabel: fmt_date di atas (Preferences, yy -> yyyy)
#  - pesan error/konfirmasi: fmt_pref ini (Preferences apa adanya)
# datetonum menerima ketiganya (ISO, yyyy, yy) di bawah Preferences mana pun.
sub fmt_pref {
  my ($iso) = @_;
  return '' unless $iso && $iso =~ /\d/;
  return $form->format_date($myconfig{dateformat} || 'mm-dd-yy', $iso);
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
           -- Usulan resume aligned ke billing_day: GREATEST(siklus bulan
           -- berjalan, siklus aligned pertama setelah invoice terakhir).
           -- Jangan pakai invoice terakhir + 1 bulan kalender: invoice
           -- terakhir di luar anchor (mis. 2026-12-01, billing_day 28)
           -- akan menggeser usulan ke 2027-01-01 dan customer hilang
           -- dari antrian cron sampai siklus Januari.
           to_char(GREATEST(
             billing_cycle_date(current_date, 0,
               coalesce(c.billing_day, date_part('day', c.startdate)::int, 1)),
             CASE WHEN li.cycle_date IS NULL
                  THEN billing_cycle_date(current_date, 0,
                         coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
                  WHEN billing_cycle_date(li.cycle_date, 0,
                         coalesce(c.billing_day, date_part('day', c.startdate)::int, 1)) > li.cycle_date
                  THEN billing_cycle_date(li.cycle_date, 0,
                         coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
                  ELSE billing_cycle_date(li.cycle_date, 1,
                         coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
             END)::date, 'YYYY-MM-DD') AS resume_suggest,
           e.name AS salesperson,
           concat_ws(', ', NULLIF(addr.address1,''), NULLIF(addr.address2,''),
                          NULLIF(addr.city,''), NULLIF(addr.state,''),
                          NULLIF(addr.zipcode,''), NULLIF(addr.country,'')) AS address,
           ls.last_suspend_disp,
           ls.last_suspend_at,
           li.invnumber AS last_invnumber,
           to_char(li.cycle_date::date, 'YYYY-MM-DD') AS last_invcycle,
           li.amount AS last_invamount,
           li.paid AS last_invpaid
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
      LEFT JOIN LATERAL (
        SELECT a.invnumber, coalesce(a.billing_cycle, a.transdate) AS cycle_date,
               a.amount, a.paid
          FROM ar a
         WHERE a.customer_id = c.id
           AND (a.billing_cycle IS NOT NULL OR a.invoice = true)
         ORDER BY coalesce(a.billing_cycle, a.transdate) DESC NULLS LAST, a.id DESC
         LIMIT 1
      ) li ON true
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
    my $paid_txt = '-';
    if ($r->{last_invnumber}) {
      my $amt = $r->{last_invamount} || 0;
      my $paid = $r->{last_invpaid} || 0;
      if ($amt > 0 && $paid >= $amt) { $paid_txt = '<b style="color:#0a7d12">Lunas</b>' }
      elsif ($paid > 0)             { $paid_txt = '<b style="color:#ff8c00">Sebagian</b>' }
      else                          { $paid_txt = '<b style="color:#d00000">Belum</b>' }
    }
    my $customer = '<a href="ct.pl?action=edit&db=customer&id='.$r->{id}
      .'&path='.$p.'&login='.$lg.'">'.htmlescape($r->{name}).'</a>';
    my $last_suspend = $r->{last_suspend_disp} || '';
    $rows_html .= '<tr class=listrow'.$j.'>'
      . '<td align=center><input type=checkbox name="reactivate_'.$r->{id}.'" value=1></td>'
      . '<td>'.$customer.'</td>'
      . '<td>'.htmlescape($r->{contact}).'</td>'
      . '<td>'.htmlescape($r->{address}).'</td>'
      . '<td>'.htmlescape($r->{salesperson}).'</td>'
      . '<td>'.htmlescape($r->{billing_type}).'</td>'
      . ($r->{last_invnumber}
          ? '<td nowrap>'.htmlescape($r->{last_invnumber}).' ('.fmt_date($r->{last_invcycle}).')</td>'
            .'<td align=right>'.$form->format_amount(\%myconfig, $r->{last_invamount}, ($myconfig{precision} || 2)).'</td>'
          : '<td nowrap>-</td><td align=right>-</td>')
      . '<td align=center>'.$paid_txt.'</td>'
      . '<td align=center>'.($r->{terms} || 0).'</td>'
      . '<td nowrap>'.htmlescape($last_suspend).'</td>'
      . '<td nowrap><input name="resume_'.$r->{id}.'" size=11 value="'.htmlescape(fmt_date($r->{resume_suggest})).'" title="'.htmlescape($myconfig{dateformat}).'"></td></tr>';
  }
  $rows_html = '<tr class=listrow1><td colspan=12>Tidak ada customer Suspend.</td></tr>' unless @rows;

  my $num_rows = scalar @rows;
  my $done = '';
  if ($form->{reactivation_done}) {
    $done = '<p><b>'.$form->{reactivation_done}.' customer diaktifkan kembali.</b>';
    $done .= ' Resume: '.htmlescape($form->{reactivation_detail}) if $form->{reactivation_detail};
    $done .= '</p>';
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
<table width=100%>
  <tr><th class=listtop>Reactivation</th></tr>
  <tr height="5"></tr>
  <tr><td align=left><b>$num_rows customer Suspend</b></td></tr>
</table>
$done
<table border=0 cellpadding=2 style="width:1%; table-layout:auto">
  <tr>
    <th align=left nowrap style="background-color: transparent; color: inherit">Customer Name</th>
    <td align=left nowrap>
      <input name=customername value="$customername_esc" size=35>
      <input class=submit type=submit name=action value="Continue">
    </td>
  </tr>
</table>
<table width=100% border=0 cellpadding=1 style="table-layout:auto">
  <tr>
    <th class=listheading colspan=12>Reactivation customers</th>
  </tr>
  <tr>
    <th><input name="allbox" type=checkbox class=checkbox value="1" onChange="CheckAll();"></th>
    <th>Customer</th>
    <th>Contact</th>
    <th>Address</th>
    <th>Salesperson</th>
    <th>Jenis Pembayaran</th>
    <th>Invoice Terakhir</th>
    <th>Amount</th>
    <th>Lunas</th>
    <th>Terms</th>
    <th>Last Suspend</th>
    <th>Resume</th>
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

  my %names;
  my $id_list = join ',', sort { $a <=> $b } keys %ids;
  my $sth = $dbh->prepare("SELECT id, name FROM customer WHERE id IN ($id_list)");
  $sth->execute;
  while (my ($cid, $cname) = $sth->fetchrow_array) { $names{$cid} = $cname }
  $sth->finish;

  # Resume manual dari kolom Resume (format tanggal Preferences atau ISO).
  # Divalidasi semua dulu supaya tidak ada reaktivasi setengah jalan.
  # Tanggal bebas dinormalisasi ke siklus aligned billing_day pertama
  # >= tanggal yang diketik (mis. 2026-12-01 dengan billing_day 28
  # menjadi 2026-12-28; ketik 2026-12-30 menjadi 2027-01-28). Hari
  # tagih TIDAK ikut tanggal yang diketik - resume hanya memilih
  # siklus pertamanya. Menyimpan tanggal mentah pernah membuat siklus
  # 2026-12-01 yang dobel dengan siklus 2026-11-28. Normalisasi juga
  # harus >= siklus aligned berikutnya yang belum ditagih.
  my %resume_manual;
  for my $id (sort { $a <=> $b } keys %ids) {
    my $v = $form->{"resume_$id"} || '';
    next unless $v =~ /\S/;
    my $num = $form->datetonum(\%myconfig, $v);
    my $iso = ($num =~ /^\d{8}$/)
      ? substr($num, 0, 4).'-'.substr($num, 4, 2).'-'.substr($num, 6, 2)
      : '';
    my $err = '';
    my $norm = '';
    if (!$iso) {
      $err = 'format tanggal tidak dikenali';
    } elsif (!eval { $dbh->selectrow_array("SELECT date '$iso'") }) {
      $err = 'tanggal tidak valid';
    } else {
      my ($bday) = $dbh->selectrow_array(qq|
        SELECT coalesce(billing_day, date_part('day', startdate)::int, 1)
          FROM customer WHERE id = $id|);
      $bday ||= 1;
      my ($next_cycle, $floor_cycle);
      # Tanggal wajib ISO YYYY-MM-DD via to_char, bukan ::text: DateStyle
      # aplikasi (POSTGRES, US) membuat ::text berformat mm-dd-yyyy,
      # sehingga perbandingan string Perl (lt) salah urutan lintas
      # bulan/tahun - mis. '01-18-2027' lt '12-18-2026' dianggap true
      # (kasus Teh Nia: usulan Jan-2027 ditolak sebagai "sebelum
      # siklus bulan berjalan" Des-2026). ISO: urutan string = kronologis.
      ($norm, $next_cycle, $floor_cycle) = $dbh->selectrow_array(qq|
        SELECT to_char((CASE WHEN billing_cycle_date(date '$iso', 0, $bday) >= date '$iso'
                     THEN billing_cycle_date(date '$iso', 0, $bday)
                     ELSE billing_cycle_date(date '$iso', 1, $bday) END)::date, 'YYYY-MM-DD'),
               CASE WHEN s.last_cycle IS NULL THEN NULL
                    WHEN billing_cycle_date(s.last_cycle, 0, $bday) > s.last_cycle
                    THEN to_char(billing_cycle_date(s.last_cycle, 0, $bday)::date, 'YYYY-MM-DD')
                    ELSE to_char(billing_cycle_date(s.last_cycle, 1, $bday)::date, 'YYYY-MM-DD') END,
               to_char(billing_cycle_date(current_date, 0, $bday)::date, 'YYYY-MM-DD')
          FROM (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                  FROM ar a
                 WHERE a.customer_id = $id
                   AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s|);
      if ($next_cycle && $norm lt $next_cycle) {
        $err = "tidak boleh sebelum siklus berikutnya yang belum ditagih (".fmt_pref($next_cycle).")";
      } elsif ($floor_cycle && $norm lt $floor_cycle) {
        $err = "tidak boleh sebelum siklus bulan berjalan (".fmt_pref($floor_cycle).") agar masa Suspend tidak tertagih susulan; kosongkan kolom Resume untuk usulan otomatis";
      }
    }
    if ($err) {
      $dbh->rollback;
      $dbh->disconnect;
      $form->error("Resume $names{$id} ($id): $err - '$v'");
    }
    $resume_manual{$id} = $norm || $iso;
  }

  my @applied;
  for my $id (sort { $a <=> $b } keys %ids) {
    # Resume: kolom Resume kalau diisi (sudah dinormalisasi aligned),
    # kalau tidak usulan aligned yang sama dengan laporan di atas:
    # siklus billing_day bulan berjalan, minimal siklus aligned pertama
    # setelah invoice terakhir. Masa Suspend tidak ditagih.
    my $resume = $resume_manual{$id};
    unless ($resume) {
      ($resume) = $dbh->selectrow_array(qq|
        SELECT to_char(GREATEST(
                 billing_cycle_date(current_date, 0,
                   coalesce(c.billing_day, date_part('day', c.startdate)::int, 1)),
                 CASE WHEN s.last_cycle IS NULL
                      THEN billing_cycle_date(current_date, 0,
                             coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
                      WHEN billing_cycle_date(s.last_cycle, 0,
                             coalesce(c.billing_day, date_part('day', c.startdate)::int, 1)) > s.last_cycle
                      THEN billing_cycle_date(s.last_cycle, 0,
                             coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
                      ELSE billing_cycle_date(s.last_cycle, 1,
                             coalesce(c.billing_day, date_part('day', c.startdate)::int, 1))
                 END)::date, 'YYYY-MM-DD')
          FROM customer c
          CROSS JOIN (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                        FROM ar a
                       WHERE a.customer_id = $id
                         AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s
         WHERE c.id = $id|);
    }
    my $quoted = $dbh->quote($resume);

    my $rv = $dbh->do(qq|
      UPDATE customer
         SET isp_status = 'Aktif',
             billing_resume = date $quoted
       WHERE id = $id
         AND isp_status = 'Suspend'|);
    $rv = 0 unless defined $rv;
    if ($rv == 1) {
      $dbh->do(qq|
        INSERT INTO customer_isp_status_history
                (customer_id, status, changed_at, login, resume_date)
        VALUES ($id, 'Aktif', now(), |.$dbh->quote($login).qq|, date $quoted)|);
      $done++;
      push @applied, "$names{$id}=".fmt_pref($resume);
    }
  }

  $dbh->commit;
  $dbh->disconnect;
  $form->{reactivation_done} = $done;
  $form->{reactivation_detail} = join(', ', @applied);
  &report;
}
