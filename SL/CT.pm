#=====================================================================
# SQL-Ledger ERP
# Copyright (C) 2006
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# backend code for customers and vendors
#
#======================================================================

package CT;

# Group item paket internet: diambil dari System Defaults, fallback ke nama
# group "Paket Internet" untuk database yang dibuat sebelum pengaturan ini ada.
sub package_partsgroup_id {
  my ($dbh) = @_;

  my ($id) = $dbh->selectrow_array(qq|
    SELECT NULLIF(fldvalue, '')::int
      FROM defaults
     WHERE fldname = 'isp_package_partsgroup_id'|);

  if ($id) {
    my ($exists) = $dbh->selectrow_array(qq|
      SELECT id FROM partsgroup WHERE id = ?|, undef, $id);
    $id = $exists;
  }

  if (! $id) {
    ($id) = $dbh->selectrow_array(qq|
      SELECT id FROM partsgroup
       WHERE lower(partsgroup) = 'paket internet'
       ORDER BY id LIMIT 1|);
    if ($id) {
      my ($has) = $dbh->selectrow_array(qq|
        SELECT 1 FROM defaults WHERE fldname = 'isp_package_partsgroup_id'|);
      if ($has) {
        $dbh->do(qq|UPDATE defaults SET fldvalue = ? WHERE fldname = 'isp_package_partsgroup_id'|,
          undef, $id);
      } else {
        $dbh->do(qq|INSERT INTO defaults (fldname, fldvalue) VALUES ('isp_package_partsgroup_id', ?)|,
          undef, $id);
      }
    }
  }

  $id || 0;
}


sub create_links {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['company', 'precision','lock_%']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
 
  my $query;
  my $sth;
  my $ref;
  my $arap = lc $form->{ARAP};
  my $accno;
  my $description;
  my $translation;

  $form->{db} =~ s/;//g;

  if ($form->{id} *= 1) {
    $query = qq|SELECT ct.*,
                ad.id AS addressid, ad.address1, ad.address2, ad.address3, ad.address4, ad.city,
		ad.state, ad.zipcode, ad.country,
		b.description AS business, b.id AS business_id, s.*,
                e.name AS employee, e.id AS employee_id,
		g.pricegroup, g.id AS pricegroup_id,
		m.description AS paymentmethod, m.id AS paymentmethod_id,
		bk.name AS bankname, bk.iban, bk.bic, bk.membernumber,
		bk.clearingnumber,
		ad1.address1 AS bankaddress1,
		ad1.address2 AS bankaddress2,
		ad1.city AS bankcity,
		ad1.state AS bankstate,
		ad1.zipcode AS bankzipcode,
		ad1.country AS bankcountry,
		ct.curr
                FROM $form->{db} ct
		JOIN address ad ON (ct.id = ad.trans_id)
		LEFT JOIN business b ON (ct.business_id = b.id)
		LEFT JOIN shipto s ON (ct.id = s.trans_id)
		LEFT JOIN employee e ON (ct.employee_id = e.id)
		LEFT JOIN pricegroup g ON (g.id = ct.pricegroup_id)
		LEFT JOIN paymentmethod m ON (m.id = ct.paymentmethod_id)
		LEFT JOIN bank bk ON (bk.id = ct.id)
		LEFT JOIN address ad1 ON (bk.address_id = ad1.id)
                WHERE ct.id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
    
    $ref = $sth->fetchrow_hashref(NAME_lc);
    for (qw(business employee pricegroup paymentmethod)) { $ref->{$_} .= qq|--$ref->{"${_}_id"}| }
    
    for (keys %$ref) { $form->{$_} = $ref->{$_} }
    $sth->finish;

    # Jika paket dipilih, Biaya Bulanan & Bandwidth mengikuti paket.
    if ($form->{db} eq 'customer' && $form->{package_part_id}) {
      my ($pkg_price, $pkg_desc) = $dbh->selectrow_array(
        qq|SELECT sellprice, description FROM parts WHERE id = ?|,
        undef, $form->{package_part_id});
      $form->{monthly_fee} = $pkg_price if defined $pkg_price;
      if (defined $pkg_desc && $pkg_desc =~ /(\d+(?:[.,]\d+)?)/) {
        my $n = $1; $n =~ s/,/./g;
        $form->{bandwidth} = $n;
      }
    }

    # Info invoice terakhir (nomor, tanggal siklus, amount, dibayar) untuk form.
    if ($form->{db} eq 'customer') {
      my ($invno, $invcycle, $invamount, $invpaid) = $dbh->selectrow_array(qq|
        SELECT a.invnumber, coalesce(a.billing_cycle, a.transdate), a.amount, a.paid
          FROM ar a
         WHERE a.customer_id = $form->{id}
           AND (a.billing_cycle IS NOT NULL OR a.invoice = true)
         ORDER BY coalesce(a.billing_cycle, a.transdate) DESC NULLS LAST, a.id DESC
         LIMIT 1|);
      $form->{last_invnumber} = $invno;
      $form->{last_invcycle}  = $invcycle;
      $form->{last_invamount} = $invamount;
      $form->{last_invpaid}   = $invpaid;

      # Usulan resume (acuan abu-abu di form): siklus aligned billing_day
      # bulan berjalan, minimal siklus aligned pertama setelah invoice
      # terakhir - rumus yang sama dengan halaman Reactivation. Siklus
      # harus aligned ke billing_day (bukan startdate + 1 bulan kalender
      # dari invoice terakhir): invoice terakhir di luar anchor (mis.
      # 2026-12-01 padahal billing_day 28) tidak boleh menggeser resume
      # ke bulan berikutnya (2027-01-01) sampai customer hilang dari
      # antrian cron sebulan penuh.
      my ($suggest) = $dbh->selectrow_array(qq|
        SELECT GREATEST(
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
                 END)
          FROM customer c
          CROSS JOIN (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                        FROM ar a
                       WHERE a.customer_id = $form->{id}
                         AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s
         WHERE c.id = $form->{id}|);
      $form->{resume_suggest} = $suggest;
    }
    
    $query = qq|SELECT * FROM contact
                WHERE trans_id = $form->{id}
		ORDER BY id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_contact} }, $ref;
    }
    $sth->finish;

    # check if it is orphaned
    $query = qq|SELECT a.id
              FROM $arap a
	      JOIN $form->{db} ct ON (a.$form->{db}_id = ct.id)
	      WHERE ct.id = $form->{id}
	    UNION
	      SELECT a.id
	      FROM oe a
	      JOIN $form->{db} ct ON (a.$form->{db}_id = ct.id)
	      WHERE ct.id = $form->{id}|;
    if (! $dbh->selectrow_array($query)) {
      $form->{status} = "orphaned";
    }

    if ($form->{status} eq "orphaned") {
      if ($form->{db} eq 'vendor') {
	$query = qq|SELECT *
	            FROM pay_trans
		    WHERE trans_id = $form->{id}|;
        if (! $dbh->selectrow_array($query)) {
	  $form->{status} = "orphaned";
	}
      }
    }

    # get taxes for customer/vendor
    $query = qq|SELECT c.accno
		FROM chart c
		JOIN $form->{db}tax t ON (t.chart_id = c.id)
		WHERE t.$form->{db}_id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      $form->{"tax_$ref->{accno}"} = 1;
    }
    $sth->finish;

    for (qw(arap payment discount prepayment)) {
      $form->{"${_}_accno_id"} *= 1;
      $query = qq|SELECT c.accno, c.description,
                  l.description AS translation
		  FROM chart c
		  LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
		  WHERE id = $form->{"${_}_accno_id"}|;
      ($accno, $description, $translation) = $dbh->selectrow_array($query);

      $description = $translation if $translation;
      $form->{"${_}_accno"} = "${accno}--$description";
    }

    $form->all_references($dbh);

  } else {

    $form->{startdate} = $form->current_date($myconfig);
    $form->{registrationdate} = $form->current_date($myconfig) if $form->{db} eq 'customer';

  }

  # ARAP, payment, prepayment and discount account
  $query = qq|SELECT c.accno, c.description, c.link,
              l.description AS translation
              FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link LIKE '%$form->{ARAP}%'
              AND c.closed = '0'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};

    if ($ref->{link} =~ /$form->{ARAP}_paid/) {
      push @{ $form->{payment_accounts} }, $ref;
    }
    if ($ref->{link} =~ /$form->{ARAP}_discount/) {
      push @{ $form->{discount_accounts} }, $ref;
    }
    if (($ref->{link} !~ /_/) && ($ref->{link} =~ /$form->{ARAP}/)) {
      push @{ $form->{arap_accounts} }, $ref;
    }
  }
  $sth->finish;
  
  # get tax labels
  $query = qq|SELECT DISTINCT c.accno, c.description,
              l.description AS translation, c.closed
              FROM chart c
	      JOIN tax t ON (t.chart_id = c.id)
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link LIKE '%$form->{ARAP}_tax%'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    $ok = 1;
    if ($ref->{closed}) {
      $ok = $form->{"tax_$ref->{accno}"}
    }
    if ($ok) {
      $form->{taxaccounts} .= "$ref->{accno} ";
      $form->{"tax_$ref->{accno}_description"} = $ref->{description};
    }
  }
  $sth->finish;
  chop $form->{taxaccounts};

    
  # get business types
  $form->all_business($myconfig, $dbh);

  # employees/salespersons
  my @now = localtime;
  my $today = sprintf '%04d-%02d-%02d', $now[5] + 1900, $now[4] + 1, $now[3];
  $form->all_employees($myconfig, $dbh, $today, 0);

  $form->all_languages($myconfig, $dbh);
 
  # get pricegroups
  $query = qq|SELECT *
              FROM pricegroup
	      ORDER BY 2|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  
  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_pricegroup} }, $ref;
  }
  $sth->finish;

  # get sites for customer dropdown
  if ($form->{db} eq 'customer') {
    $query = qq|SELECT site
                FROM site
		ORDER BY site|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_site} }, $ref;
    }
    $sth->finish;
  }

  # Paket internet: item-item dalam group paket (Goods & Services)
  if ($form->{db} eq 'customer') {
    my $package_group = package_partsgroup_id($dbh);
    if ($package_group) {
      $query = qq|SELECT id, partnumber, description, sellprice
                    FROM parts
                   WHERE partsgroup_id = $package_group
                   ORDER BY partnumber, id|;
      $sth = $dbh->prepare($query);
      $sth->execute || $form->dberror($query);

      while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
        push @{ $form->{all_package} }, $ref;
      }
      $sth->finish;
    }
  }

  # get paymentmethod
  $query = qq|SELECT *
              FROM paymentmethod
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  
  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_paymentmethod} }, $ref;
  }
  $sth->finish;
 
  # get currencies
  $form->{currencies} = $form->get_currencies($myconfig, $dbh);

  my %defaults = $form->get_defaults($dbh, \@{[qw(typeofcontact referenceurl)]});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
  
  $dbh->disconnect;

}


sub save {
  my ($self, $myconfig, $form, $dbh) = @_;

  my $disconnect;
  
  # connect to database
  if (! $dbh) {
    $disconnect = 1;
    $dbh = $form->dbconnect_noauto($myconfig);
  }

  my $query;
  my $sth;
  
  $form->{name} ||= "$form->{lastname} $form->{firstname}";
  $form->{contact} = "$form->{firstname} $form->{lastname}";
  $form->{name} =~ s/^\s+//;
  $form->{name} =~ s/\s+$//;

  # remove double spaces
  $form->{name} =~ s/  / /g;
  # remove double minus and minus at the end
  $form->{name} =~ s/--+/-/g;
  $form->{name} =~ s/-+$//;
  
  for (qw(discount cashdiscount)) {
    $form->{$_} = $form->parse_amount($myconfig, $form->{$_});
    $form->{$_} /= 100;
  }

  $form->{db} =~ s/;//g;

  # Reaktivasi Suspend -> Aktif: resume = awal siklus berikutnya setelah
  # invoice terakhir (minimal awal bulan berjalan), sama dengan halaman
  # Reactivation. Siklus selama layanan mati sengaja tidak di-backfill cron.
  my $resume_now = 0;
  my $status_changed = 0;
  my $new_status = $form->{isp_status} || 'Aktif';
  my $old_package_part_id = undef;
  my $old_monthly_fee = undef;
  my $old_resume = undef;
  my $applied_resume = '';
  if ($form->{db} eq 'customer') {
    my $cid = ($form->{id} || 0) * 1;
    if ($cid) {
      # billing_resume lama dinormalisasi ke ISO internal di sini: nilai
      # mentah dari DB berformat mm-dd-yyyy (DateStyle), sedangkan
      # $manual_iso dari form berformat YYYY-MM-DD - dibandingkan apa
      # adanya keduanya tidak pernah sama (manual_changed selalu true
      # pada Edit Customer tanpa perubahan resume). Tampilan form tidak
      # diubah: get() tetap menampilkan nilai DB apa adanya.
      my ($old_status, $oppid, $omf, $ores) = $dbh->selectrow_array(
        qq|SELECT coalesce(isp_status, 'Aktif'), package_part_id, monthly_fee, to_char(billing_resume, 'YYYY-MM-DD') FROM customer WHERE id = $cid|);
      $old_resume = $ores;
      $status_changed = 1 if (($old_status || '') ne $new_status);
      $resume_now = 1 if (($old_status || '') eq 'Suspend' && $new_status ne 'Suspend');
      $old_package_part_id = $oppid;
      $old_monthly_fee = $omf;
    }
    # Customer baru/import: jangan catat status awal, hanya perubahan nyata.
  }

  # Startdate adalah acuan siklus tagih otomatis, jadi wajib untuk customer.
  # Saat import, error ini ditangkap per baris sehingga baris tersebut dilewati.
  if ($form->{db} eq 'customer' && (! defined $form->{startdate} || $form->{startdate} !~ /\S/)) {
    $form->error('Startdate wajib diisi untuk customer.');
  }
  # Tanggal registrasi: pertama kali diisi dari startdate dan tidak boleh hilang.
  my $old_startdate = undef;
  my $startdate_changed = 0;
  if ($form->{db} eq 'customer') {
    if ($form->{id} * 1) {
      my ($existing_reg, $existing_start) = $dbh->selectrow_array(
        qq|SELECT registrationdate, startdate FROM customer WHERE id = ?|, undef, $form->{id} * 1);
      $old_startdate = $existing_start;
      if (! defined $form->{registrationdate} || $form->{registrationdate} !~ /\S/) {
        $form->{registrationdate} = $existing_reg || $form->{startdate};
      }
      my $new_start = $form->{startdate} || '';
      my $old_start = $existing_start || '';
      $startdate_changed = 1 if ($new_start ne $old_start);
    } else {
      if (! defined $form->{registrationdate} || $form->{registrationdate} !~ /\S/) {
        $form->{registrationdate} = $form->{startdate};
      }
      # Jangan catat history untuk customer baru (bukan perubahan startdate).
      $startdate_changed = 0;
    }
  }

  for (qw(id terms discountterms taxincluded addressid contactid remittancevoucher)) { $form->{$_} *= 1 }
  
  for (qw(creditlimit threshold)) { $form->{$_} = $form->parse_amount($myconfig, $form->{$_}) }
  for (qw(registration_fee monthly_fee)) { $form->{$_} = $form->parse_amount($myconfig, $form->{$_}) if $form->{db} eq 'customer' }
  $form->{package_part_id} *= 1 if $form->{db} eq 'customer';
 
  my $bank_address_id;
  
  if ($form->{id} *= 1) {
    # When an update does not specify a contact/address, reuse the existing
    # primary row instead of inserting a new one on every save/import.
    if (! $form->{contactid}) {
      $query = qq|SELECT id FROM contact
                  WHERE trans_id = $form->{id}
                  ORDER BY id ASC LIMIT 1|;
      ($form->{contactid}) = $dbh->selectrow_array($query);
      $form->{contactid} *= 1;
    }
    if (! $form->{addressid}) {
      $query = qq|SELECT id FROM address
                  WHERE trans_id = $form->{id}
                  ORDER BY id ASC LIMIT 1|;
      ($form->{addressid}) = $dbh->selectrow_array($query);
      $form->{addressid} *= 1;
    }

    $query = qq|DELETE FROM $form->{db}tax
                WHERE $form->{db}_id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);

    $query = qq|DELETE FROM shipto
                WHERE trans_id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
    
    $query = qq|DELETE FROM contact
                WHERE id = $form->{contactid}|;
    $dbh->do($query) || $form->dberror($query);
 
    $query = qq|SELECT address_id
                FROM bank
                WHERE id = $form->{id}|;
    ($bank_address_id) = $dbh->selectrow_array($query);
    
    $query = qq|DELETE FROM bank
                WHERE id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
   
    $query = qq|DELETE FROM address
                WHERE id = $form->{addressid}|;
    $dbh->do($query) || $form->dberror($query);
    
    $bank_address_id *= 1;
    $query = qq|DELETE FROM address
                WHERE trans_id = $bank_address_id|;
    $dbh->do($query) || $form->dberror($query);
		
    $query = qq|SELECT id FROM $form->{db}
                WHERE id = $form->{id}|;
    if (! $dbh->selectrow_array($query)) {
      $query = qq|INSERT INTO $form->{db} (id)
                  VALUES ($form->{id})|;
      $dbh->do($query) || $form->dberror($query);
    }
    
    # retrieve enddate
    if ($form->{type} && $form->{enddate}) {
      my $now;
      $query = qq|SELECT enddate, current_date AS now FROM $form->{db}|;
      ($form->{enddate}, $now) = $dbh->selectrow_array($query);
      $form->{enddate} = $now if $form->{enddate} lt $now;
    }

  } else {
    my $uid = localtime;
    $uid .= $$;
    
    $query = qq|INSERT INTO $form->{db} (name)
                VALUES ('$uid')|;
    $dbh->do($query) || $form->dberror($query);
   
    $query = qq|SELECT id FROM $form->{db}
                WHERE name = '$uid'|;
    ($form->{id}) = $dbh->selectrow_array($query);

    # Catat admin (login) yang membuat customer untuk laporan pelanggan baru.
    if ($form->{db} eq 'customer' && $form->{login}) {
      $query = qq|UPDATE customer SET created_by = |
               .$dbh->quote($form->{login}).qq| WHERE id = $form->{id}|;
      $dbh->do($query) || $form->dberror($query);
    }

    delete $form->{addressid};

  }

  my $ok;

  for (qw(iban bic membernumber clearingnumber)) {
    if ($form->{$_}) {
      $ok = 1;
      last;
    }
  }

  if (!$ok) {
    for (qw(name address1 address2 city state zipcode country)) {
      if ($form->{"bank$_"}) {
	$ok = 1;
	last;
      }
    }
  }

  # bank
  if ($ok) {
    if ($bank_address_id) {
      $query = qq|INSERT INTO bank (id, name, iban, bic, membernumber,
                  clearingnumber, address_id)
		  VALUES ($form->{id}, |
		  .$dbh->quote(uc $form->{bankname}).qq|,|
		  .$dbh->quote($form->{iban}).qq|,|
		  .$dbh->quote($form->{bic}).qq|,|
		  .$dbh->quote($form->{membernumber}).qq|,|
		  .$dbh->quote($form->{clearingnumber}).qq|,
		  $bank_address_id
		  )|;
    } else {
      $query = qq|INSERT INTO bank (id, name, iban, bic, membernumber,
                  clearingnumber)
		  VALUES ($form->{id}, |
		  .$dbh->quote(uc $form->{bankname}).qq|,|
		  .$dbh->quote($form->{iban}).qq|,|
		  .$dbh->quote($form->{bic}).qq|,|
		  .$dbh->quote($form->{membernumber}).qq|,|
		  .$dbh->quote($form->{clearingnumber}).qq|
		  )|;
    }
    $dbh->do($query) || $form->dberror($query);

    $query = qq|SELECT address_id
                FROM bank
                WHERE id = $form->{id}|;
    ($bank_address_id) = $dbh->selectrow_array($query);

  }
  
  $ok = 0;
  for (qw(address1 address2 city state zipcode country)) {
    if ($form->{"bank$_"}) {
      $ok = 1;
      last;
    }
  }

  # bank's address
  if ($ok) {
    if ($bank_address_id) {
      $query = qq|INSERT INTO address (id, trans_id, address1, address2,
		  city, state, zipcode, country) VALUES (
		  $bank_address_id, $bank_address_id,
		  |.$dbh->quote(uc $form->{bankaddress1}).qq|,
		  |.$dbh->quote(uc $form->{bankaddress2}).qq|,
		  |.$dbh->quote(uc $form->{bankcity}).qq|,
		  |.$dbh->quote(uc $form->{bankstate}).qq|,
		  |.$dbh->quote(uc $form->{bankzipcode}).qq|,
		  |.$dbh->quote(uc $form->{bankcountry}).qq|)|;
      $dbh->do($query) || $form->dberror($query);

    } else {
      $query = qq|INSERT INTO bank (id, name)
		  VALUES ($form->{id},
		  |.$dbh->quote(uc $form->{bankname}).qq|)|;
      $dbh->do($query) || $form->dberror($query);
      
      $query = qq|SELECT address_id
		  FROM bank
		  WHERE id = $form->{id}|;
      ($bank_address_id) = $dbh->selectrow_array($query);

      $query = qq|INSERT INTO address (id, trans_id, address1, address2,
		  city, state, zipcode, country) VALUES (
		  $bank_address_id, $bank_address_id,
		  |.$dbh->quote(uc $form->{bankaddress1}).qq|,
		  |.$dbh->quote(uc $form->{bankaddress2}).qq|,
		  |.$dbh->quote(uc $form->{bankcity}).qq|,
		  |.$dbh->quote(uc $form->{bankstate}).qq|,
		  |.$dbh->quote(uc $form->{bankzipcode}).qq|,
		  |.$dbh->quote(uc $form->{bankcountry}).qq|)|;
      $dbh->do($query) || $form->dberror($query);
    }
  }
    
 
  $form->{"$form->{db}number"} = $form->update_defaults($myconfig, "$form->{db}number", $dbh) if ! $form->{"$form->{db}number"};
 
  my %rec;
  for (qw(pricegroup business paymentmethod)) {
    (undef, $rec{"${_}_id"}) = split /--/, $form->{$_};
    $rec{"${_}_id"} *= 1;
  }

  # salesperson/employee for customer/vendor master: an empty selection means
  # no salesperson assigned (NULL); never default to the currently logged-in
  # employee.
  my $employee_value = defined $form->{employee} ? $form->{employee} : '';
  my (undef, $employee_id) = split /--/, $employee_value;
  $employee_id =~ s/[^0-9].*$// if defined $employee_id;
  if (defined $employee_id && $employee_id ne '' && $employee_id =~ /^\d+$/ && $employee_id > 0) {
    $rec{employee_id} = $employee_id;
    $rec{employee_id_sql} = $employee_id;
  } else {
    $rec{employee_id} = 0;
    $rec{employee_id_sql} = 'NULL';
  }
  
  for (qw(arap payment discount prepayment)) {
    ($rec{"${_}_accno"}) = split /--/, $form->{"${_}_accno"};
  }

    
  my $gifi;
  $gifi = qq|
	      gifi_accno = '$form->{gifi_accno}',| if $form->{db} eq 'vendor';

  my $network_fields = '';
  if ($form->{db} eq 'vendor') {
    # Vendor juga memakai pilihan Prabayar/Pascabayar pada form.
    $network_fields = "              billing_type = ".$dbh->quote($form->{billing_type}).qq|,\n|;
  }
  if ($form->{db} eq 'customer') {
    # Normalize latitude/longitude: accept degree symbol, comma decimal, spaces
    for my $coord (qw(latitude longitude)) {
      my $v = defined $form->{$coord} ? $form->{$coord} : '';
      $v =~ s/^\s+|\s+$//g;
      my $orig = $v;
      my $sign = ($orig =~ /[SWsw]/) ? -1 : 1;
      my @nums = ($orig =~ /(-?\d+(?:[.,]\d+)?)/g);
      if ($orig =~ /[NSEWnsew°º'"\x{00B0}\x{00BA}\x{2032}\x{2033}]/ && @nums >= 2) {
        for (@nums) { s/,/./g; }
        my $deg = abs($nums[0] || 0);
        my $min = abs($nums[1] || 0);
        my $sec = abs($nums[2] || 0);
        my $dec = $deg + ($min / 60) + ($sec / 3600);
        $dec *= -1 if $sign < 0 || ($nums[0] && $nums[0] < 0);
        $v = sprintf('%.8f', $dec);
        $v =~ s/\.?0+$//;
      } else {
        $v =~ s/,/./g;
        $v =~ s/[^0-9.+-]//g;
        if ($v =~ /(-?\d+(?:\.\d+)?)/) { $v = $1; } else { $v = ''; }
      }
      $form->{$coord} = $v;
    }
    # If lat/long provided, keep coordinate string in sync for compatibility
    if ($form->{latitude} ne '' || $form->{longitude} ne '') {
      $form->{coordinate} = join(', ', grep { $_ ne '' } ($form->{latitude}, $form->{longitude}));
    } elsif (defined $form->{coordinate} && $form->{coordinate} ne '') {
      my $c = $form->{coordinate};
      $c =~ s/[°º]/ /g;
      my @parts = split /[ ,]+/, $c;
      @parts = grep { $_ ne '' } @parts;
      if (@parts >= 2 && $parts[0] =~ /^-?\d+(?:\.\d+)?$/ && $parts[1] =~ /^-?\d+(?:\.\d+)?$/) {
        $form->{latitude} = $parts[0] if $form->{latitude} eq '';
        $form->{longitude} = $parts[1] if $form->{longitude} eq '';
      }
    }

    # Jika paket dipilih, Biaya Bulanan & Bandwidth selalu mengikuti paket.
    # Jika paket kosong, biarkan field lain normal seperti SQL-Ledger bawaan.
    if ($form->{package_part_id}) {
      $form->{package_part_id} =~ s/--.*//;
      $form->{package_part_id} *= 1;
      my ($pkg_price, $pkg_desc) = $dbh->selectrow_array(
        qq|SELECT sellprice, description FROM parts WHERE id = ?|,
        undef, $form->{package_part_id});
      $form->{monthly_fee} = $pkg_price if defined $pkg_price;
      if (defined $pkg_desc && $pkg_desc =~ /(\d+(?:[.,]\d+)?)/) {
        my $n = $1; $n =~ s/,/./g;
        $form->{bandwidth} = $n;
      }
    } else {
      $form->{package_part_id} = '';
    }

    for my $f (qw(site coordinate latitude longitude odp_location lokasi_patokan_rumah pon cable_length signal_dbm
                  device_type ip_address pppoe_username pppoe_password
                  bandwidth registration_fee monthly_fee billing_type isp_status
                  package_part_id)) {
      my $val = $form->{$f};
      if ($f eq 'package_part_id') {
        $network_fields .= "              $f = ".($val ? $val : 'NULL').qq|,\n|;
      } elsif ($f eq 'latitude' || $f eq 'longitude') {
        $network_fields .= "              $f = ".(($val eq '') ? 'NULL' : $dbh->quote($val)).qq|,\n|;
      } else {
        $network_fields .= "              $f = ".$dbh->quote($val).qq|,\n|;
      }
    }
    # Resume tagihan:
    # - Nilai form yang diubah dari nilai lama: dinormalisasi ke siklus
    #   aligned billing_day pertama >= tanggal tsb (hari tagih TIDAK
    #   ikut berubah; tanggal resume hanya memilih siklus pertamanya)
    #   dan divalidasi tidak sebelum siklus berikutnya yang belum
    #   ditagih. Tanggal bebas (mis. 2026-12-01 padahal billing_day 28)
    #   tidak lagi disimpan mentah: dulu jadi anchor siklus 2026-12-01
    #   dan dobel dengan siklus 2026-11-28.
    # - Suspend -> Aktif dengan field resume kosong/tidak diubah:
    #   usulan aligned dihitung ulang (sama Reactivation), bukan resume
    #   lama dipakai lagi. Resume lama dari masa Suspend akan membuat
    #   antrian cron me-backfill siklus selama suspend.
    # - Edit biasa tanpa mengubah resume: nilai lama tidak disentuh.
    my $cid2 = ($form->{id} || 0) * 1;
    my $manual_iso = '';
    if ($form->{billing_resume} =~ /\S/) {
      my $num = $form->datetonum($myconfig, $form->{billing_resume});
      my $iso = ($num =~ /^\d{8}$/)
        ? substr($num, 0, 4).'-'.substr($num, 4, 2).'-'.substr($num, 6, 2)
        : '';
      $form->error("Resume tagihan tidak valid: $form->{billing_resume}") unless $iso;
      my $valid = eval { $dbh->selectrow_array("SELECT date '$iso'") };
      $form->error("Resume tagihan tidak valid: $form->{billing_resume}") unless $valid;
      $manual_iso = $iso;
    }
    my $manual_changed = ($manual_iso && $manual_iso ne ($old_resume || ''));
    my $form_bday = 0;
    my $bday_changed = 0;
    if ($cid2 && defined $form->{billing_day} && $form->{billing_day} =~ /\d+/) {
      $form_bday = int($form->{billing_day});
      $form_bday = 1 if $form_bday < 1;
      $form_bday = 31 if $form_bday > 31;
      my ($db_bday0) = $dbh->selectrow_array(qq|
        SELECT coalesce(billing_day, date_part('day', startdate)::int, 1)
          FROM customer WHERE id = $cid2|);
      $bday_changed = 1 if $db_bday0 && $form_bday != $db_bday0;
    }
    if ($manual_changed && $cid2) {
      my ($db_bday) = $dbh->selectrow_array(qq|
        SELECT coalesce(billing_day, date_part('day', startdate)::int, 1)
          FROM customer WHERE id = $cid2|);
      my $bday = $db_bday || 1;
      if (defined $form->{billing_day} && $form->{billing_day} =~ /\d+/) {
        $bday = int($form->{billing_day});
        $bday = 1 if $bday < 1;
        $bday = 31 if $bday > 31;
      }
      # Tanggal wajib ISO YYYY-MM-DD via to_char, bukan ::text/date polos:
      # keduanya dikembalikan DBD::Pg sebagai mm-dd-yyyy mengikuti
      # DateStyle POSTGRES, US, sehingga lt/ne di Perl salah urutan
      # lintas bulan/tahun (mis. '01-18-2027' lt '12-18-2026'): kasus
      # Teh Nia saat reaktivasi via Edit Customer. ISO: urutan string =
      # kronologis, dan tetap valid untuk date '...' di hilir.
      my ($norm, $next_cycle, $floor_cycle) = $dbh->selectrow_array(qq|
        SELECT to_char((CASE WHEN billing_cycle_date(date '$manual_iso', 0, $bday) >= date '$manual_iso'
                    THEN billing_cycle_date(date '$manual_iso', 0, $bday)
                    ELSE billing_cycle_date(date '$manual_iso', 1, $bday) END)::date, 'YYYY-MM-DD'),
               CASE WHEN s.last_cycle IS NULL THEN NULL
                    WHEN billing_cycle_date(s.last_cycle, 0, $bday) > s.last_cycle
                    THEN to_char(billing_cycle_date(s.last_cycle, 0, $bday)::date, 'YYYY-MM-DD')
                    ELSE to_char(billing_cycle_date(s.last_cycle, 1, $bday)::date, 'YYYY-MM-DD') END,
               to_char(billing_cycle_date(current_date, 0, $bday)::date, 'YYYY-MM-DD')
          FROM (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                  FROM ar a
                 WHERE a.customer_id = $cid2
                   AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s|);
      # Pesan error mengikuti Preferences (bawaan mm-dd-yy) persis,
      # bukan ISO internal ($norm/$next_cycle/$floor_cycle/$manual_iso
      # tetap ISO untuk lt/ne dan untuk date '...' ke SQL).
      my $dateformat = $myconfig->{dateformat} || 'mm-dd-yy';
      my $manual_disp = $form->format_date($dateformat, $manual_iso);
      my $next_disp   = $next_cycle    ? $form->format_date($dateformat, $next_cycle)    : '';
      my $floor_disp  = $floor_cycle   ? $form->format_date($dateformat, $floor_cycle)   : '';
      if ($next_cycle && $norm lt $next_cycle) {
        $form->error("Resume tagihan ($manual_disp) tidak boleh sebelum siklus berikutnya yang belum ditagih ($next_disp, hari tagih $bday).");
      }
      # Tanpa reaktivasi (customer aktif, termasuk geser hari tagih):
      # resume manual harus tepat siklus berikutnya yang belum ditagih.
      # Melewatkannya satu bulan akan meninggalkan celah tagihan yang
      # tidak pernah tertagih. Berhenti menagih sementara pakai Suspend
      # (siklus selama Suspend memang sengaja dilewati saat reaktivasi).
      # Celah ke periode sebelumnya tertutup: next_cycle selalu >
      # siklus terakhir yang sudah ditagih, jadi tanggal siklus tidak
      # pernah mundur. Geser hari tagih hanya mengubah tanggal siklus
      # berikutnya ke depan, tidak pernah ke periode sebelumnya.
      if (!$resume_now && $next_cycle && $norm ne $next_cycle) {
        $form->error("Resume tagihan ($manual_disp) harus tepat siklus berikutnya yang belum ditagih ($next_disp, hari tagih $bday) agar tidak ada celah tagihan. Untuk berhenti menagih sementara, gunakan Status Suspend.");
      }
      # Reaktivasi: resume manual tidak boleh mundur ke bulan-bulan
      # selama Suspend (lantai = siklus aligned bulan berjalan), agar
      # masa Suspend tidak tertagih susulan. Kosongkan field untuk
      # usulan otomatis.
      if ($resume_now && $floor_cycle && $norm lt $floor_cycle) {
        $form->error("Resume tagihan ($manual_disp) tidak boleh sebelum siklus bulan berjalan ($floor_disp, hari tagih $bday) agar masa Suspend tidak tertagih susulan. Kosongkan kolom Resume untuk usulan otomatis.");
      }
      $applied_resume = $norm;
    } elsif ($manual_changed) {
      $applied_resume = $manual_iso;
    } elsif (!$resume_now && $bday_changed && $cid2 && $form_bday) {
      # Hari tagih digeser tanpa menyentuh resume: resume lama (aligned
      # anchor lama) bisa mengganjal siklus bulan transisi sampai
      # terlewat sebulan. Hitung ulang resume ke siklus berikutnya
      # pada anchor baru agar rantainya tidak putus.
      ($applied_resume) = $dbh->selectrow_array(qq|
        SELECT to_char((CASE WHEN s.last_cycle IS NULL THEN
                      CASE WHEN billing_cycle_date(bc.base_cycle, 0, $form_bday) >= bc.base_cycle
                           THEN billing_cycle_date(bc.base_cycle, 0, $form_bday)
                           ELSE billing_cycle_date(bc.base_cycle, 1, $form_bday) END
                    WHEN billing_cycle_date(s.last_cycle, 0, $form_bday) > s.last_cycle
                    THEN billing_cycle_date(s.last_cycle, 0, $form_bday)
                    ELSE billing_cycle_date(s.last_cycle, 1, $form_bday) END)::date, 'YYYY-MM-DD')
          FROM (SELECT (startdate
                         + (CASE WHEN lower(coalesce(billing_type, '')) = 'prabayar'
                                 THEN interval '0 months' ELSE interval '1 month' END))::date AS base_cycle
                  FROM customer WHERE id = $cid2) bc
          CROSS JOIN (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                        FROM ar a
                       WHERE a.customer_id = $cid2
                         AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s|);
    } elsif ($resume_now && $cid2) {
      my ($db_bday) = $dbh->selectrow_array(qq|
        SELECT coalesce(billing_day, date_part('day', startdate)::int, 1)
          FROM customer WHERE id = $cid2|);
      my $bday = $db_bday || 1;
      if (defined $form->{billing_day} && $form->{billing_day} =~ /\d+/) {
        $bday = int($form->{billing_day});
        $bday = 1 if $bday < 1;
        $bday = 31 if $bday > 31;
      }
      ($applied_resume) = $dbh->selectrow_array(qq|
        SELECT to_char(GREATEST(
                 billing_cycle_date(current_date, 0, $bday),
                 CASE WHEN s.last_cycle IS NULL THEN billing_cycle_date(current_date, 0, $bday)
                      WHEN billing_cycle_date(s.last_cycle, 0, $bday) > s.last_cycle
                      THEN billing_cycle_date(s.last_cycle, 0, $bday)
                      ELSE billing_cycle_date(s.last_cycle, 1, $bday) END)::date, 'YYYY-MM-DD')
          FROM (SELECT max(coalesce(a.billing_cycle, a.transdate)) AS last_cycle
                  FROM ar a
                 WHERE a.customer_id = $cid2
                   AND (a.billing_cycle IS NOT NULL OR a.invoice = true)) s|);
    }
    $network_fields .= "              billing_resume = date ".$dbh->quote($applied_resume).",\n" if $applied_resume;

    # Hari tagih: tanggal invoice tiap bulan (1-31). Kosong = tidak diubah.
    if (defined $form->{billing_day} && $form->{billing_day} =~ /\d+/) {
      my $bd = int($form->{billing_day});
      $bd = 1 if $bd < 1;
      $bd = 31 if $bd > 31;
      $network_fields .= "              billing_day = $bd,\n";
    }
  }

  my $extra_phone_fields = '';
  if ($form->{db} eq 'customer') {
    $extra_phone_fields = qq|,
	      phone2 = '$form->{phone2}',
	      phone3 = '$form->{phone3}'|;
  } else {
    my ($has_phone2) = $dbh->selectrow_array(qq|
      SELECT 1 FROM information_schema.columns
       WHERE table_name = |.$dbh->quote($form->{db}).qq|
         AND column_name = 'phone2'|);
    my ($has_phone3) = $dbh->selectrow_array(qq|
      SELECT 1 FROM information_schema.columns
       WHERE table_name = |.$dbh->quote($form->{db}).qq|
         AND column_name = 'phone3'|);
    $extra_phone_fields .= qq|,
	      phone2 = '$form->{phone2}'| if $has_phone2;
    $extra_phone_fields .= qq|,
	      phone3 = '$form->{phone3}'| if $has_phone3;
  }

  $query = qq|UPDATE $form->{db} SET
              $form->{db}number = |.$dbh->quote($form->{"$form->{db}number"}).qq|,
	      name = |.$dbh->quote($form->{name}).qq|,
	      contact = |.$dbh->quote($form->{contact}).qq|,
	      phone = '$form->{phone}'$extra_phone_fields,
	      fax = '$form->{fax}',
	      email = '$form->{email}',
	      cc = '$form->{cc}',
	      bcc = '$form->{bcc}',
$network_fields	      notes = |.$dbh->quote($form->{notes}).qq|,
	      terms = $form->{terms},
	      discount = $form->{discount},
	      creditlimit = $form->{creditlimit},
	      taxincluded = '$form->{taxincluded}',
	      $gifi
	      business_id = $rec{business_id},
	      taxnumber = |.$dbh->quote($form->{taxnumber}).qq|,
	      sic_code = '$form->{sic_code}',
	      employee_id = $rec{employee_id_sql},
	      language_code = '$form->{language_code}',
	      pricegroup_id = $rec{pricegroup_id},
	      curr = '$form->{curr}',
	      startdate = |.$form->dbquote($form->{startdate}, SQL_DATE).qq|,
	      |.($form->{db} eq 'customer' ? "registrationdate = ".$form->dbquote($form->{registrationdate}, SQL_DATE).qq|,| : '').qq|
	      enddate = |.$form->dbquote($form->{enddate}, SQL_DATE).qq|,
	      arap_accno_id = (SELECT id FROM chart WHERE accno = '$rec{arap_accno}'),
	      payment_accno_id = (SELECT id FROM chart WHERE accno = '$rec{payment_accno}'),
	      discount_accno_id = (SELECT id FROM chart WHERE accno = '$rec{discount_accno}'),
              prepayment_accno_id = (SELECT id FROM chart WHERE accno = '$rec{prepayment_accno}'),
	      cashdiscount = $form->{cashdiscount},
	      threshold = $form->{threshold},
	      discountterms = $form->{discountterms},
	      paymentmethod_id = $rec{paymentmethod_id},
	      remittancevoucher = '$form->{remittancevoucher}'
	      WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  # Hari tagih kosong di form: ikuti tanggal startdate (customer baru/import).
  if ($form->{db} eq 'customer' && $form->{id}
      && !(defined $form->{billing_day} && $form->{billing_day} =~ /\d/)) {
    $dbh->do(qq|UPDATE customer
                   SET billing_day = EXTRACT(day FROM startdate)::int
                 WHERE id = $form->{id} AND startdate IS NOT NULL|)
      || $form->dberror('billing_day');
  }

  # save taxes
  foreach $item (split / /, $form->{taxaccounts}) {
    if ($form->{"tax_$item"}) {
      $query = qq|INSERT INTO $form->{db}tax ($form->{db}_id, chart_id)
		  VALUES ($form->{id}, (SELECT id
				        FROM chart
				        WHERE accno = '$item'))|;
      $dbh->do($query) || $form->dberror($query);
    }
  }

  # add address
  my $id;
  my $var;
  
  if ($form->{addressid}) {
    $id = "id, ";
    $var = "$form->{addressid}, ";
  }
  
  $query = qq|INSERT INTO address ($id trans_id, address1, address2, address3, address4,
              city, state, zipcode, country) VALUES ($var
	      $form->{id},
	      |.$dbh->quote($form->{address1}).qq|,
	      |.$dbh->quote($form->{address2}).qq|,
	      |.$dbh->quote($form->{address3}).qq|,
	      |.$dbh->quote($form->{address4}).qq|,
	      |.$dbh->quote($form->{city}).qq|,
	      |.$dbh->quote($form->{state}).qq|,
	      |.$dbh->quote($form->{zipcode}).qq|,
	      |.$dbh->quote($form->{country}).qq|)|;
  $dbh->do($query) || $form->dberror($query);

  $id = "";
  $var = "";
  
  if ($form->{contactid}) {
    $id = "id, ";
    $var = "$form->{contactid}, ";
  }

  $query = qq|INSERT INTO contact ($id trans_id, firstname, lastname,
              salutation, contacttitle, ktp, occupation, phone, phone2, phone3, fax, mobile,
	      typeofcontact, email, gender) VALUES ($var
	      $form->{id},
	      |.$dbh->quote($form->{firstname}).qq|,
	      |.$dbh->quote($form->{lastname}).qq|,
	      |.$dbh->quote($form->{salutation}).qq|,
	      |.$dbh->quote($form->{contacttitle}).qq|,
	      |.$dbh->quote($form->{ktp}).qq|,
	      |.$dbh->quote($form->{occupation}).qq|,
	      |.$dbh->quote($form->{phone}).qq|,
	      |.$dbh->quote($form->{phone2}).qq|,
	      |.$dbh->quote($form->{phone3}).qq|,
	      |.$dbh->quote($form->{fax}).qq|,
	      |.$dbh->quote($form->{mobile}).qq|,
	      |.$dbh->quote($form->{typeofcontact}).qq|,
	      |.$dbh->quote($form->{email}).qq|,
	      |.$dbh->quote($form->{gender}).qq|)|;
  $dbh->do($query) || $form->dberror($query);
 
  # add shipto
  $form->add_shipto($dbh, $form->{id});

  $form->save_reference($dbh, $form->{db});

  # Catat riwayat Status ISP (waktu Suspend / Aktif kembali) untuk report.
  if ($status_changed && $form->{db} eq 'customer' && $form->{id}) {
    my $resume_sql = ($resume_now && $applied_resume) ? $dbh->quote($applied_resume) : 'NULL';
    my $query_hist = qq|
      INSERT INTO customer_isp_status_history
              (customer_id, status, changed_at, login, resume_date)
      VALUES ($form->{id}, |.$dbh->quote($new_status).qq|, now(),
              |.$dbh->quote($form->{login} // '').qq|, $resume_sql)|;
    $dbh->do($query_hist) || $form->dberror($query_hist);
  }

  # Catat riwayat perubahan paket (monthly_fee) untuk customer.
  if ($form->{db} eq 'customer' && $form->{id} && defined $old_package_part_id) {
    my $new_ppid = $form->{package_part_id} || 0;
    my $old_ppid = $old_package_part_id || 0;
    if ($new_ppid != $old_ppid) {
      my $old_mf = (defined $old_monthly_fee && $old_monthly_fee ne '') ? $old_monthly_fee : 'NULL';
      my $new_mf = (defined $form->{monthly_fee} && $form->{monthly_fee} ne '') ? $form->{monthly_fee} : 'NULL';
      my $query_pkg = qq|
        INSERT INTO customer_package_history
                (customer_id, changed_at, old_part_id, new_part_id,
                 old_monthly_fee, new_monthly_fee, login)
        VALUES ($form->{id}, now(),
                |.($old_ppid ? $old_ppid : 'NULL').qq|,
                |.($new_ppid ? $new_ppid : 'NULL').qq|,
                $old_mf, $new_mf,
                |.$dbh->quote($form->{login} // '').qq|)|;
      $dbh->do($query_pkg) || $form->dberror($query_pkg);
    }
  }

  # Catat riwayat perubahan startdate customer.
  if ($startdate_changed && $form->{db} eq 'customer' && $form->{id}) {
    my $query_sd = qq|
      INSERT INTO customer_startdate_history
              (customer_id, old_startdate, new_startdate, changed_at, login)
      VALUES ($form->{id},
              |.$form->dbquote($old_startdate, SQL_DATE).qq|,
              |.$form->dbquote($form->{startdate}, SQL_DATE).qq|,
              now(),
              |.$dbh->quote($form->{login} // '').qq|)|;
    $dbh->do($query_sd) || $form->dberror($query_sd);
  }

  my $rc = $dbh->commit;
  
  $dbh->disconnect if $disconnect;

  $rc;

}



sub delete {
  my ($self, $myconfig, $form, $dbh) = @_;

  my $disconnect = ($dbh) ? 0 : 1;

  # connect to database
  $dbh = $form->dbconnect_noauto($myconfig) unless $dbh;

  $form->{id} *= 1;
  $form->{db} =~ s/;//g;

  # delete customer/vendor
  my $query = qq|DELETE FROM $form->{db}
              WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|DELETE FROM $form->{db}tax WHERE $form->{db}_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|DELETE FROM parts$form->{db} WHERE $form->{db}_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  for (qw(shipto contact)) {
    $query = qq|DELETE FROM $_ WHERE trans_id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
  }

  if ($form->{db} eq 'vendor') {
    $query = qq|SELECT id FROM employee
                WHERE id = $form->{id}|;
    if ($dbh->selectrow_array($query)) {
      $dbh->commit;
      $dbh->disconnect if $disconnect;
      return;
    }
  }
  
  $query = qq|SELECT address_id FROM bank
              WHERE id = $form->{id}|;
  my ($address_id) = $dbh->selectrow_array($query);
  
  if ($address_id) {
    $query = qq|DELETE FROM address WHERE id = $address_id|;
    $dbh->do($query) || $form->dberror($query);
  }
  
  $query = qq|DELETE FROM address WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|DELETE FROM bank WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $form->delete_references($dbh);

  my %audittrail = ( tablename  => $form->{db},
                     reference  => $form->{name},
		     formname   => '',
		     action     => 'deleted',
		     id         => $form->{id} );

  $form->audittrail($dbh, "", \%audittrail);
  
  $dbh->commit;
  $dbh->disconnect if $disconnect;

}


sub search {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
    
  my $where = "1 = 1";
  $form->{sort} = ($form->{sort}) ? $form->{sort} : "name";

  my $ref;
  my $var;
  my $item;

  $form->{db} =~ s/;//g;

  @sf = ("$form->{db}number");
  push @sf, qw(name contact notes phone email);

  if ($form->{employee}) {
    (undef, $var) = split /--/, $form->{employee};
    $where .= " AND e.id = $var";
  }
  
  if ($form->{business}) {
    (undef, $var) = split /--/, $form->{business};
    $where .= " AND b.id = $var";
  }
 
  foreach $item (@sf) {
    if ($form->{$item} ne "") {
      $var = $form->like(lc $form->{$item});
      $where .= " AND lower(c.$item) LIKE '$var'";
    }
  }

  if ($form->{ktp} ne "") {
    $var = $form->like(lc $form->{ktp});
    $where .= " AND lower(ct.ktp) LIKE '$var'";
  }

  @sf = qw(city state zipcode);
  foreach $item (@sf) {
    if ($form->{$item} ne "") {
      $var = $form->like(lc $form->{$item});
      $where .= " AND lower(ad.$item) LIKE '$var'";
    }
  }

  if ($form->{address} ne "") {
    $var = $form->like(lc $form->{address});
    $where .= " AND (lower(ad.address1) LIKE '$var' OR lower(ad.address2) LIKE '$var')";
  }

  if ($form->{country} ne "") {
    $where .= " AND (ad.country) LIKE '$form->{country}'";
  }

  # date range filters (accepts compact input, e.g. 121426 -> 12-14-2026)
  for my $range (['startdatefrom', 'startdate', '>='], ['startdateto', 'startdate', '<='],
                 ['registrationdatefrom', 'registrationdate', '>='],
                 ['registrationdateto', 'registrationdate', '<=']) {
    my ($field, $column, $op) = @$range;
    next unless $form->{$field};
    next if $column eq 'registrationdate' && $form->{db} ne 'customer';
    my $num = $form->datetonum($myconfig, $form->{$field});
    next unless $num && length($num) == 8;
    my ($yy, $mm, $dd) = (substr($num, 0, 4), substr($num, 4, 2), substr($num, 6, 2));
    next unless $mm >= 1 && $mm <= 12 && $dd >= 1 && $dd <= 31;
    $where .= " AND c.$column $op date '$yy-$mm-$dd'";
  }

  if ($form->{status} eq 'active') {
    $where .= " AND c.enddate IS NULL";
  }
  if ($form->{status} eq 'inactive') {
    $where .= " AND c.enddate <= current_date";
  }

  if ($form->{status} eq 'orphaned') {
    $where .= qq| AND c.id NOT IN (SELECT o.$form->{db}_id
                                    FROM oe o, $form->{db} vc
		 	            WHERE vc.id = o.$form->{db}_id)|;
    if ($form->{db} eq 'customer') {
      $where .= qq| AND c.id NOT IN (SELECT a.customer_id
                                      FROM ar a, customer vc
				      WHERE vc.id = a.customer_id)|;
    }
    if ($form->{db} eq 'vendor') {
      $where .= qq| AND c.id NOT IN (SELECT a.vendor_id
                                      FROM ap a, vendor vc
				      WHERE vc.id = a.vendor_id)|;
    }
    $form->{l_invnumber} = $form->{l_ordnumber} = $form->{l_quonumber} = "";
  }

  if ($form->{db} eq 'customer') {
    my @billing;
    push @billing, $dbh->quote('Prabayar') if $form->{billing_prabayar};
    push @billing, $dbh->quote('Pascabayar') if $form->{billing_pascabayar};
    if (@billing == 1) {
      $where .= " AND c.billing_type = $billing[0]";
    }

    # Filter isp_status: Aktif / Suspend / all
    if ($form->{isp_status_filter} && $form->{isp_status_filter} ne 'all') {
      if ($form->{isp_status_filter} eq 'Suspend') {
        $where .= " AND c.isp_status = 'Suspend'";
      } else {
        # 'Aktif': tampilkan yang statusnya Aktif atau NULL (default)
        $where .= " AND (c.isp_status = 'Aktif' OR c.isp_status IS NULL)";
      }
    }

    my @ppn;
    push @ppn, 1 if $form->{ppn_yes};
    push @ppn, 0 if $form->{ppn_no};
    if (@ppn == 1) {
      my $exists = qq|EXISTS (SELECT 1 FROM customertax ctx
                       JOIN chart ch ON (ch.id = ctx.chart_id)
                       WHERE ctx.customer_id = c.id AND ch.accno = '2310')|;
      $where .= $ppn[0] ? " AND $exists" : " AND NOT $exists";
    }

    if (defined $form->{search_monthly_fee} && $form->{search_monthly_fee} ne '') {
      my $mf = $form->{search_monthly_fee};
      $mf =~ s/[,\s]//g;
      $mf =~ s/\.0+$//;
      $where .= " AND c.monthly_fee = ".$dbh->quote($mf) if $mf ne '';
    }

    # Filter site (dropdown Search Customer): nama site persis.
    if (defined $form->{search_site} && $form->{search_site} ne '') {
      my $site_value = $form->{search_site};
      $site_value =~ s/^\s+|\s+$//g;
      $where .= " AND btrim(c.site) = ".$dbh->quote($site_value) if $site_value ne '';
    }

    # Filter tanggal hari tagih (billing_day 1-31): billing_day kosong
    # mengikuti hari dari startdate, sama seperti kolom Tgl Tagihan.
    # Default satu kotak (billing_day_single): hari tagih persis sama.
    # Mode rentang (billing_day_range=Y): billing_day_from s/d billing_day_to.
    my $billing_day_expr = q|COALESCE(c.billing_day, EXTRACT(DAY FROM c.startdate)::int)|;
    if ($form->{billing_day_range}) {
      for my $range (['billing_day_from', '>='], ['billing_day_to', '<=']) {
        my ($field, $op) = @$range;
        next unless defined $form->{$field} && $form->{$field} =~ /^\s*(\d{1,2})\s*$/;
        my $bd = int($1);
        next unless $bd >= 1 && $bd <= 31;
        $where .= " AND $billing_day_expr $op $bd";
      }
    } elsif (defined $form->{billing_day_single} && $form->{billing_day_single} =~ /^\s*(\d{1,2})\s*$/) {
      my $bd = int($1);
      $where .= " AND $billing_day_expr = $bd" if $bd >= 1 && $bd <= 31;
    }
  }
  
  ($form->{transdatefrom}, $form->{transdateto}) = $form->from_to($form->{year}, $form->{month}, $form->{interval}) if $form->{year} && $form->{month};

  my $ppn_select = '';
  if ($form->{db} eq 'customer') {
    $ppn_select = qq|,
		 CASE WHEN EXISTS (
		   SELECT 1 FROM customertax ctx
		   JOIN chart ch ON (ch.id = ctx.chart_id)
		   WHERE ctx.customer_id = c.id AND ch.accno = '2310'
		 ) THEN 1 ELSE 0 END AS ppn_11|;
  }

  my $query = qq|SELECT c.*, b.description AS business,
                 e.name AS employee, g.pricegroup, l.description AS language,
		 ad.address1, ad.address2, ad.city, ad.state, ad.zipcode,
		 ad.country,
		 pm.description AS paymentmethod,
		 ct.salutation, ct.firstname, ct.lastname, ct.ktp,
		 ct.occupation, ct.mobile, ct.gender, ct.typeofcontact$ppn_select
                 FROM $form->{db} c
	      JOIN contact ct ON (ct.trans_id = c.id)
	      JOIN address ad ON (ad.trans_id = c.id)
	      LEFT JOIN business b ON (c.business_id = b.id)
	      LEFT JOIN employee e ON (c.employee_id = e.id)
	      LEFT JOIN pricegroup g ON (c.pricegroup_id = g.id)
	      LEFT JOIN language l ON (l.code = c.language_code)
	      LEFT JOIN paymentmethod pm ON (pm.id = c.paymentmethod_id)
                 WHERE $where|;

  # redo for invoices, orders and quotations
  if ($form->{l_transnumber} || $form->{l_invnumber} || $form->{l_ordnumber} || $form->{l_quonumber}) {

    my ($ar, $union, $module);
    $query = "";
    my $transwhere;
    my $openarap = "";
    my $openoe = "";
   
    if ($form->{open} || $form->{closed}) {
      unless ($form->{open} && $form->{closed}) {
	$openarap = " AND a.amount != a.paid" if $form->{open};
	$openarap = " AND a.amount = a.paid" if $form->{closed};
	$openoe = " AND o.closed = '0'" if $form->{open};
	$openoe = " AND o.closed = '1'" if $form->{closed};
      }
    }
      
    if ($form->{l_transnumber}) {
      $ar = ($form->{db} eq 'customer') ? 'ar' : 'ap';
      $module = $ar;

      $transwhere = "";
      $transwhere .= " AND a.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
      $transwhere .= " AND a.transdate <= '$form->{transdateto}'" if $form->{transdateto};
      
   
      $query = qq|SELECT c.*, b.description AS business,
                  g.pricegroup, l.description AS language,
                  a.invnumber, a.ordnumber, a.quonumber, a.id AS invid,
		  '$ar' AS module, 'invoice' AS formtype,
		  (a.amount = a.paid) AS closed, a.amount, a.netamount,
		  e.name AS employee,
		  ad.address1, ad.address2, ad.city, ad.state, ad.zipcode,
		  ad.country,
		  pm.description AS paymentmethod,
		  ct.salutation, ct.firstname, ct.lastname, ct.ktp,
		  ct.occupation, ct.mobile, ct.gender, ct.typeofcontact
		  FROM $form->{db} c
		JOIN contact ct ON (ct.trans_id = c.id)
		JOIN address ad ON (ad.trans_id = c.id)
		JOIN $ar a ON (a.$form->{db}_id = c.id)
	        LEFT JOIN business b ON (c.business_id = b.id)
		LEFT JOIN employee e ON (a.employee_id = e.id)
 	        LEFT JOIN pricegroup g ON (c.pricegroup_id = g.id)
	        LEFT JOIN language l ON (l.code = c.language_code)
		LEFT JOIN paymentmethod pm ON (pm.id = c.paymentmethod_id)
		  WHERE $where
		  AND a.invoice = '0'
		  $transwhere
		  $openarap
		  |;
  
      $union = qq|
              UNION|;
      
    }

    if ($form->{l_invnumber}) {
      $ar = ($form->{db} eq 'customer') ? 'ar' : 'ap';
      $module = ($ar eq 'ar') ? 'is' : 'ir';

      $transwhere = "";
      $transwhere .= " AND a.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
      $transwhere .= " AND a.transdate <= '$form->{transdateto}'" if $form->{transdateto};
    
      $query .= qq|$union
                  SELECT c.*, b.description AS business,
                  g.pricegroup, l.description AS language,
                  a.invnumber, a.ordnumber, a.quonumber, a.id AS invid,
		  '$module' AS module, 'invoice' AS formtype,
		  (a.amount = a.paid) AS closed, a.amount, a.netamount,
		  e.name AS employee,
		  ad.address1, ad.address2, ad.city, ad.state, ad.zipcode,
		  ad.country,
		  pm.description AS paymentmethod,
		  ct.salutation, ct.firstname, ct.lastname, ct.ktp,
		  ct.occupation, ct.mobile, ct.gender, ct.typeofcontact
		  FROM $form->{db} c
		JOIN contact ct ON (ct.trans_id = c.id)
		JOIN address ad ON (ad.trans_id = c.id)
		JOIN $ar a ON (a.$form->{db}_id = c.id)
	        LEFT JOIN business b ON (c.business_id = b.id)
		LEFT JOIN employee e ON (a.employee_id = e.id)
 	        LEFT JOIN pricegroup g ON (c.pricegroup_id = g.id)
	        LEFT JOIN language l ON (l.code = c.language_code)
		LEFT JOIN paymentmethod pm ON (pm.id = c.paymentmethod_id)
		  WHERE $where
		  AND a.invoice = '1'
		  $transwhere
		  $openarap
		  |;
  
      $union = qq|
              UNION|;
      
    }
    
    if ($form->{l_ordnumber}) {
      
      $transwhere = "";
      $transwhere .= " AND o.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
      $transwhere .= " AND o.transdate <= '$form->{transdateto}'" if $form->{transdateto};
      $query .= qq|$union
                  SELECT c.*, b.description AS business,
                  g.pricegroup, l.description AS language,
		  ' ' AS invnumber, o.ordnumber, o.quonumber, o.id AS invid,
		  'oe' AS module, 'order' AS formtype,
		  o.closed, o.amount, o.netamount,
		  e.name AS employee,
		  ad.address1, ad.address2, ad.city, ad.state, ad.zipcode,
		  ad.country,
		  pm.description AS paymentmethod,
		  ct.salutation, ct.firstname, ct.lastname, ct.ktp,
		  ct.occupation, ct.mobile, ct.gender, ct.typeofcontact
		  FROM $form->{db} c
		JOIN contact ct ON (ct.trans_id = c.id)
		JOIN address ad ON (ad.trans_id = c.id)
		JOIN oe o ON (o.$form->{db}_id = c.id)
	        LEFT JOIN business b ON (c.business_id = b.id)
		LEFT JOIN employee e ON (o.employee_id = e.id)
 	        LEFT JOIN pricegroup g ON (c.pricegroup_id = g.id)
	        LEFT JOIN language l ON (l.code = c.language_code)
		LEFT JOIN paymentmethod pm ON (pm.id = c.paymentmethod_id)
		  WHERE $where
		  AND o.quotation = '0'
		  $transwhere
		  $openoe
		  |;
  
      $union = qq|
              UNION|;

    }

    if ($form->{l_quonumber}) {

      $transwhere = "";
      $transwhere .= " AND o.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
      $transwhere .= " AND o.transdate <= '$form->{transdateto}'" if $form->{transdateto};
      $query .= qq|$union
                  SELECT c.*, b.description AS business,
                  g.pricegroup, l.description AS language,
		  ' ' AS invnumber, o.ordnumber, o.quonumber, o.id AS invid,
		  'oe' AS module, 'quotation' AS formtype,
		  o.closed, o.amount, o.netamount,
		  e.name AS employee,
		  ad.address1, ad.address2, ad.city, ad.state, ad.zipcode,
		  ad.country,
		  pm.description AS paymentmethod,
		  ct.salutation, ct.firstname, ct.lastname, ct.ktp,
		  ct.occupation, ct.mobile, ct.gender, ct.typeofcontact
		  FROM $form->{db} c
		JOIN contact ct ON (ct.trans_id = c.id)
		JOIN address ad ON (ad.trans_id = c.id)
		JOIN oe o ON (o.$form->{db}_id = c.id)
	        LEFT JOIN business b ON (c.business_id = b.id)
		LEFT JOIN employee e ON (o.employee_id = e.id)
 	        LEFT JOIN pricegroup g ON (c.pricegroup_id = g.id)
	        LEFT JOIN language l ON (l.code = c.language_code)
		LEFT JOIN paymentmethod pm ON (pm.id = c.paymentmethod_id)
		  WHERE $where
		  AND o.quotation = '1'
		  $transwhere
		  $openoe
		  |;

    }
  }

  my @sf = qw(name);
  my %ordinal = $form->ordinal_order($dbh, $query);
  my $sortorder = $form->sort_order(\@sf, \%ordinal);
  if ($sortorder) {
    $sortorder .= ", $ordinal{invid}" if $ordinal{invid};
  }

  $query .= qq| ORDER BY $sortorder|;

  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  # outstanding
  $query = qq|SELECT SUM(amount) - SUM(paid)
              FROM $form->{ARAP}
	      WHERE amount != paid
	      AND $form->{db}_id = ?|;
  my $oth = $dbh->prepare($query);
  
  # accounts
  my %accno;
  $query = qq|SELECT id, accno FROM chart
              WHERE link LIKE '%$form->{ARAP}%'|;
  my $tth = $dbh->prepare($query);
  $tth->execute || $form->dberror($query);
  while ($ref = $tth->fetchrow_hashref(NAME_lc)) {
    $accno{$ref->{id}} = $ref->{accno};
  }
  $tth->finish;

  $query = qq|SELECT c.accno
              FROM chart c
	      JOIN $form->{db}tax t ON (t.chart_id = c.id)
	      WHERE t.$form->{db}_id = ?|;
  $tth = $dbh->prepare($query) || $form->dberror($query);
  
  # bank
  my $bref;
  $query = qq|SELECT b.*, a.*
              FROM bank b
	      LEFT JOIN address a ON (a.trans_id = b.address_id)
	      WHERE b.id = ?|;
  $bth = $dbh->prepare($query) || $form->dberror($query);
  
  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {

    $bth->execute($ref->{id});
    $bref = $bth->fetchrow_hashref(NAME_lc);
    for (qw(iban bic membernumber clearingnumber)) {
      $ref->{$_} = $bref->{$_};
    }
    for (qw(name address1 address2 city state zipcode country)) {
      $ref->{"bank$_"} = $bref->{$_};
    }
    $bth->finish;
    
    $tth->execute($ref->{id});
    while (($item) = $tth->fetchrow_array) {
      $ref->{taxaccounts} .= "$item ";
    }
    $tth->finish;
    chop $ref->{taxaccount};
    
    if ($form->{l_outstanding} || $form->{l_availablecredit}) {
      $oth->execute($ref->{id});
      $ref->{outstanding} = $oth->fetchrow_array;
      $oth->finish;
    }
  
    for (qw(arap payment discount)) { $ref->{"${_}_accno"} = $accno{$ref->{"${_}_accno_id"}} }
    
    $ref->{address} = "";
    for (qw(address1 address2 city state zipcode country)) { $ref->{address} .= "$ref->{$_} " }
    push @{ $form->{CT} }, $ref;
  }

  $sth->finish;
  $dbh->disconnect;

}


sub get_history {
  my ($self, $myconfig, $form) = @_;
  
  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  my $query;
  my $where = "1 = 1";
  $form->{sort} = "partnumber" unless $form->{sort};
  my $var;
  my $table;

  $form->{db} =~ s/;//g;

  # setup ASC or DESC
  $form->sort_order();
  
  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  if ($form->{"$form->{db}number"} ne "") {
    $var = $form->like(lc $form->{"$form->{db}number"});
    $where .= " AND lower(ct.$form->{db}number) LIKE '$var'";
  }
  if ($form->{address} ne "") {
    $var = $form->like(lc $form->{address});
    $where .= " AND lower(ad.address1) LIKE '$var'";
  }
  for (qw(name contact email phone notes)) {
    if ($form->{$_} ne "") {
      $var = $form->like(lc $form->{$_});
      $where .= " AND lower(ct.$_) LIKE '$var'";
    }
  }
  for (qw(city state zipcode)) {
    if ($form->{$_} ne "") {
      $var = $form->like(lc $form->{$_});
      $where .= " AND lower(ad.$_) LIKE '$var'";
    }
  }

  if ($form->{country} ne "") {
    $where .= " AND (ad.country) LIKE '$form->{country}'";
  }

  if ($form->{employee}) {
    (undef, $var) = split /--/, $form->{employee};
    $where .= " AND e.id = $var";
  }
  
  if ($form->{business}) {
    (undef, $var) = split /--/, $form->{business};
    $where .= " AND b.id = $var";
  }
 
  ($form->{transdatefrom}, $form->{transdateto}) = $form->from_to($form->{year}, $form->{month}, $form->{interval}) if $form->{year} && $form->{month};

  $where .= " AND a.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
  $where .= " AND a.transdate <= '$form->{transdateto}'" if $form->{transdateto};

  if ($form->{open} || $form->{closed}) {
    unless ($form->{open} && $form->{closed}) {
      if ($form->{type} eq 'invoice') {
	$where .= " AND a.amount != a.paid" if $form->{open};
	$where .= " AND a.amount = a.paid" if $form->{closed};
      } else {
	$where .= " AND a.closed = '0'" if $form->{open};
	$where .= " AND a.closed = '1'" if $form->{closed};
      }
    }
  }
  
  my $invnumber = 'invnumber';
  my $deldate = 'deliverydate';
  my $sellprice = "sellprice";
  my $description = "i.description";
  
  $description = "p.description" if $form->{history} eq 'summary';

  if ($form->{db} eq 'customer') {
    if ($form->{type} eq 'invoice') {
      $where .= qq| AND a.invoice = '1' AND i.assemblyitem = '0'|;
      $table = 'ar';
      $sellprice = "fxsellprice";
    } else {
      $table = 'oe';
      if ($form->{type} eq 'order') {
	$invnumber = 'ordnumber';
	$where .= qq| AND a.quotation = '0'|;
      } else {
	$invnumber = 'quonumber';
	$where .= qq| AND a.quotation = '1'|;
      }
      $deldate = 'reqdate';
    }
  }
  if ($form->{db} eq 'vendor') {
    if ($form->{type} eq 'invoice') {
      $where .= qq| AND a.invoice = '1' AND i.assemblyitem = '0'|;
      $table = 'ap';
      $sellprice = "fxsellprice";
    } else {
      $table = 'oe';
      if ($form->{type} eq 'order') {
	$invnumber = 'ordnumber';
	$where .= qq| AND a.quotation = '0'|;
      } else {
	$invnumber = 'quonumber';
	$where .= qq| AND a.quotation = '1'|;
      } 
      $deldate = 'reqdate';
    }
  }
 
  my $invjoin = qq|
		 JOIN invoice i ON (i.trans_id = a.id)|;

  if ($form->{type} eq 'order') {
    $invjoin = qq|
		 JOIN orderitems i ON (i.trans_id = a.id)|;
  }
  if ($form->{type} eq 'quotation') {
    $invjoin = qq|
		 JOIN orderitems i ON (i.trans_id = a.id)|;
    $where .= qq| AND a.quotation = '1'|;
  }

  $query = qq|SELECT ct.id AS ctid, ct.name, ad.address1,
	      ad.address2, ad.city, ad.state,
	      p.id AS pid, p.partnumber, a.id AS invid,
	      a.$invnumber, a.curr, $description,
	      i.qty, i.$sellprice AS sellprice, i.discount,
	      i.$deldate, i.serialnumber, pr.projectnumber,
	      e.name AS employee, ad.zipcode, ad.country, i.unit,
              (SELECT exchangerate FROM exchangerate ex
		    WHERE a.curr = ex.curr
		    AND a.transdate = ex.transdate) AS exchangerate
	      FROM $form->{db} ct
	      JOIN address ad ON (ad.trans_id = ct.id)
	      JOIN $table a ON (a.$form->{db}_id = ct.id)
	      $invjoin
	      JOIN parts p ON (p.id = i.parts_id)
	      LEFT JOIN project pr ON (pr.id = i.project_id)
	      LEFT JOIN employee e ON (e.id = a.employee_id)
              LEFT JOIN business b ON (b.id = ct.business_id)
	      WHERE $where|;

  my %ordinal = $form->ordinal_order($dbh, $query);
  $sortorder = "2 $form->{direction}, 1, $ordinal{$form->{sort}} $form->{direction}";

  $query .= qq| ORDER BY $sortorder|;

  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{address} = "";
    $ref->{exchangerate} ||= 1;
    for (qw(address1 address2 city state zipcode country)) { $ref->{address} .= "$ref->{$_} " }
    $ref->{id} = $ref->{ctid};
    push @{ $form->{CT} }, $ref;
  }

  $sth->finish;
  $dbh->disconnect;

}


sub pricelist {
  my ($self, $myconfig, $form) = @_;
  
  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  my $query;
  my $sth;
  my $ref;

  for (qw(id db)) { $form->{$_} =~ s/;//g }

  if ($form->{db} eq 'customer') {
    $query = qq|SELECT DISTINCT pg.id, pg.partsgroup
		FROM parts p
		JOIN partsgroup pg ON (pg.id = p.partsgroup_id)
		WHERE p.partsgroup_id > 0
		ORDER BY pg.partsgroup|;

    $sth = $dbh->prepare($query);
    $sth->execute || $self->dberror($query);

    $form->{all_partsgroup} = ();
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_partsgroup} }, $ref;
    }
    $sth->finish;
 
    $query = qq|SELECT p.id, p.partnumber, p.description,
                p.sellprice, pg.partsgroup, p.partsgroup_id,
                m.pricebreak, m.sellprice,
		m.validfrom, m.validto, m.curr
                FROM partscustomer m
		JOIN parts p ON (p.id = m.parts_id)
		LEFT JOIN partsgroup pg ON (pg.id = p.partsgroup_id)
		WHERE m.customer_id = $form->{id}
		ORDER BY p.partnumber|;
  }
  if ($form->{db} eq 'vendor') {
    $query = qq|SELECT DISTINCT pg.id, pg.partsgroup
		FROM parts p
		JOIN partsgroup pg ON (pg.id = p.partsgroup_id)
		WHERE p.partsgroup_id > 0
		AND p.assembly = '0'
		ORDER BY pg.partsgroup|;

    $sth = $dbh->prepare($query);
    $sth->execute || $self->dberror($query);

    $form->{all_partsgroup} = ();
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_partsgroup} }, $ref;
    }
    $sth->finish;
   
    $query = qq|SELECT p.id, p.partnumber AS sku, p.description,
                pg.partsgroup, p.partsgroup_id,
		m.partnumber, m.leadtime, m.lastcost, m.curr
		FROM partsvendor m
		JOIN parts p ON (p.id = m.parts_id)
		LEFT JOIN partsgroup pg ON (pg.id = p.partsgroup_id)
		WHERE m.vendor_id = $form->{id}
		ORDER BY p.partnumber|;
  }

  if ($form->{id}) {
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_partspricelist} }, $ref;
    }
    $sth->finish;
  }

  $form->{currencies} = $form->get_currencies($myconfig, $dbh);
 
  $dbh->disconnect;

}


sub save_pricelist {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect_noauto($myconfig);
  
  for (qw(id db)) { $form->{$_} =~ s/;//g }

  my $query = qq|DELETE FROM parts$form->{db}
                 WHERE $form->{db}_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  foreach $i (1 .. $form->{rowcount}) {

    if ($form->{"id_$i"}) {

      if ($form->{db} eq 'customer') {
	for (qw(pricebreak sellprice)) { $form->{"${_}_$i"} = $form->parse_amount($myconfig, $form->{"${_}_$i"}) }
	
	$query = qq|INSERT INTO parts$form->{db} (parts_id, customer_id,
		    pricebreak, sellprice, validfrom, validto, curr)
		    VALUES ($form->{"id_$i"}, $form->{id},
		    $form->{"pricebreak_$i"}, $form->{"sellprice_$i"},|
		    .$form->dbquote($form->{"validfrom_$i"}, SQL_DATE) .qq|,|
		    .$form->dbquote($form->{"validto_$i"}, SQL_DATE) .qq|,
		    '$form->{"curr_$i"}')|;
      } else {
	for (qw(leadtime lastcost)) { $form->{"${_}_$i"} = $form->parse_amount($myconfig, $form->{"${_}_$i"}) }
	
	$query = qq|INSERT INTO parts$form->{db} (parts_id, vendor_id,
		    partnumber, lastcost, leadtime, curr)
		    VALUES ($form->{"id_$i"}, $form->{id},
		    '$form->{"partnumber_$i"}', $form->{"lastcost_$i"},
		    $form->{"leadtime_$i"}, '$form->{"curr_$i"}')|;

      }
      $dbh->do($query) || $form->dberror($query);
    }

  }

  $_ = $dbh->commit;
  $dbh->disconnect;

}



sub retrieve_item {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  my $i = $form->{rowcount};
  my $var;

  my $where = "WHERE p.obsolete = '0'";

  if ($form->{db} eq 'vendor') {
    # parts, services, labor
    $where .= " AND p.assembly = '0'";
  }
  if ($form->{db} eq 'customer') {
    # parts, assemblies, services
    $where .= " AND p.income_accno_id > 0";
  }

  if ($form->{"partnumber_$i"} ne "") {
    $var = $form->like(lc $form->{"partnumber_$i"});
    $where .= " AND lower(p.partnumber) LIKE '$var'";
  }
  if ($form->{"description_$i"} ne "") {
    $var = $form->like(lc $form->{"description_$i"});
    $where .= " AND lower(p.description) LIKE '$var'";
  }

  if ($form->{"partsgroup_$i"} ne "") {
    (undef, $var) = split /--/, $form->{"partsgroup_$i"};
    $var *= 1;
    $where .= qq| AND p.partsgroup_id = $var|;
  }
  
  
  my $query = qq|SELECT p.id, p.partnumber, p.description, p.sellprice,
                 p.lastcost, p.unit, pg.partsgroup, p.partsgroup_id
		 FROM parts p
		 LEFT JOIN partsgroup pg ON (pg.id = p.partsgroup_id)
		 $where
		 ORDER BY p.partnumber|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  my $ref;
  $form->{item_list} = ();
  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{item_list} }, $ref;
  }
  $sth->finish;
  $dbh->disconnect;

}


sub ship_to {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);
  
  my $query;
  
  my $table = ($form->{db} eq 'customer') ? 'ar' : 'ap';

  for (qw(id db)) { $form->{$_} =~ s/;//g }

  if ($form->{id} *= 1) {
    $query = qq|SELECT s.*
	        FROM shipto s
		JOIN oe o ON (o.id = s.trans_id)
		WHERE o.$form->{db}_id = $form->{id}
                AND s.shiptorecurring
		UNION
		SELECT s.*
		FROM shipto s
		JOIN $table a ON (a.id = s.trans_id)
	        WHERE a.$form->{db}_id = $form->{id}
                AND s.shiptorecurring
		EXCEPT
		SELECT s.*
		FROM shipto s
		WHERE s.trans_id = '$form->{id}'
                AND s.shiptorecurring|;
	 
    my $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_shipto} }, $ref;
    }
    $sth->finish;

  }
  
  $dbh->disconnect;

}


sub retrieve_names {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  $form->{db} =~ s/;//g;

  my $query = qq|SELECT name
                 FROM $form->{db}
                 WHERE id = ?|;
  my $sth = $dbh->prepare($query) || $form->dberror($query);

  my $name;

  for (1 .. $form->{rowcount}) {
    if ($form->{"id_$_"}) {
      $sth->execute($form->{"id_$_"});
      ($name) = $sth->fetchrow_array;
      $sth->finish;
      push @{$form->{names}}, $name;
    }
  }

  $dbh->disconnect;

}


sub batch_delete {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  for (1 .. $form->{rowcount}) {
    if ($form->{"id_$_"}) {
      $form->{id} = $form->{"id_$_"};
      &delete("", $myconfig, $form, $dbh);
    }
  }

  $dbh->disconnect;

}


1;

