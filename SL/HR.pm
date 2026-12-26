#=====================================================================
# SQL-Ledger ERP
# Copyright (C) 2006
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# backend code for human resources and payroll
#
#======================================================================

package HR;

use Encode ();


sub get_employee {
  my ($self, $myconfig, $form, $nolock) = @_;

  my $dbh = $form->dbconnect($myconfig);

  $form->remove_locks($myconfig, $dbh, 'hr') unless $nolock;

  my $query;
  my $sth;
  my $ref;
  my $notid = "";
  my $rne;

  my @df = qw(closedto revtrans company address tel fax businessnumber precision referenceurl lock_%);
  my %defaults = $form->get_defaults($dbh, \@df);
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  %defaults = $form->get_defaults($dbh, \@{['printer_%']});
  
  my $label;
  my $command;
  for (keys %defaults) {
    if ($_ =~ /printer_/) {
      ($label, $command) = split /=/, $defaults{$_};
      $form->{"${label}_printer"} = $command;
    }
  }

  if ($form->{id} *= 1) {
    $query = qq|SELECT e.*,
                ad.id AS addressid, ad.address1, ad.address2, ad.city,
		ad.state, ad.zipcode, ad.country,
		bk.name AS bankname, bk.iban, bk.bic,
                bk.membernumber, bk.clearingnumber,
		ad1.address1 AS bankaddress1,
		ad1.address2 AS bankaddress2,
		ad1.city AS bankcity,
		ad1.state AS bankstate,
		ad1.zipcode AS bankzipcode,
		ad1.country AS bankcountry,
		c1.accno AS ap, c1.description AS ap_description,
		tr1.description AS ap_translation,
		c2.accno AS payment, c2.description AS payment_description,
		tr2.description AS payment_translation,
		pm.description AS paymentmethod,
		r.description AS acsrole
                FROM employee e
		LEFT JOIN address ad ON (e.id = ad.trans_id)
		LEFT JOIN acsrole r ON (r.id = e.acsrole_id)
		LEFT JOIN bank bk ON (bk.id = e.id)
		LEFT JOIN address ad1 ON (bk.address_id = ad1.id)
		LEFT JOIN chart c1 ON (c1.id = e.apid)
		LEFT JOIN chart c2 ON (c2.id = e.paymentid)
		LEFT JOIN translation tr1 ON (tr1.trans_id = c1.id AND tr1.language_code = '$myconfig->{countrycode}')
		LEFT JOIN translation tr2 ON (tr2.trans_id = c2.id AND tr2.language_code = '$myconfig->{countrycode}')
		LEFT JOIN paymentmethod pm ON (pm.id = e.paymentmethod_id)
                WHERE e.id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    $ref->{employeelogin} = $ref->{login};
    for (qw(ap payment)) { $ref->{"${_}_description"} = $ref->{"${_}_translation"} if $ref->{"${_}_translation"} }
    for (qw(login ap_translation payment_translation)) { delete $ref->{$_} }
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  
    # check if employee can be deleted, orphaned
    $form->{status} = "";
    $query = qq|SELECT count(*) FROM ap
		WHERE vendor_id = $form->{id}|;
    if (! $dbh->selectrow_array($query)) {
      $form->{status} = "orphaned";
    }
		
    if (! $form->{status}) {
      $query = qq|SELECT count(*) FROM jcitems
		  WHERE employee_id = $form->{id}|;
      if (! $dbh->selectrow_array($query)) {
	$form->{status} = "orphaned";
      }
    }
   
    $query = qq|SELECT *
		FROM payrate
		WHERE trans_id = $form->{id}
		ORDER BY id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_payrate} }, $ref;
    }
    $sth->finish;
    
    # get wage links
    $query = qq|SELECT w.*, c.accno AS wage_accno
		FROM employeewage ew
		JOIN wage w ON (ew.wage_id = w.id)
		LEFT JOIN chart c ON (c.id = w.chart_id)
		WHERE ew.employee_id = $form->{id}
		ORDER BY ew.id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_employeewage} }, $ref;
    }
    $sth->finish;

    # get deductions
    $query = qq|SELECT d.id, d.description, ed.exempt, ed.maximum,
                ed.id AS edid
		FROM employeededuction ed
		JOIN deduction d ON (ed.deduction_id = d.id)
		WHERE ed.employee_id = $form->{id}
		ORDER BY ed.id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{all_employeededuction} }, $ref;
    }
    $sth->finish;

    $query = qq|SELECT d.id, da.trans_id, da.withholding, da.percent
		FROM deduct da
		JOIN deduction d ON (da.deduction_id = d.id)|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    my %deduct;
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      $ref->{percent} ||= 1;
      push @{ $form->{deduct}{$ref->{trans_id}} }, $ref;
      $deduct{$ref->{id}} = 1;
    }
    $sth->finish;

    # reorder to calculate dependencies
    for $ref (@{ $form->{all_employeededuction} }) {
      if ($deduct{$ref->{id}}) {
	push @{$deduct{a}}, $ref;
      } else {
	push @{$deduct{b}}, $ref;
      }
    }
    @{ $form->{all_employeededuction} } = ();
    push @{ $form->{all_employeededuction} }, @{$deduct{a}};
    push @{ $form->{all_employeededuction} }, @{$deduct{b}};

    $notid = qq|AND id != $form->{id}|;

    # retrieve totals
    my $cd;
    if ($form->{transdate}) {
      $cd = substr($form->datetonum($myconfig, $form->{transdate}),0,4);
    } else {
      $query = qq|SELECT to_char(current_date, 'YYYY')|;
      ($cd) = $dbh->selectrow_array($query);
    }

    %deduct = ();
    if ($form->{trans_id}) {
      $query = qq|SELECT *
                  FROM pay_trans
                  WHERE trans_id = $form->{trans_id}|;
      my $tth = $dbh->prepare($query);
      $tth->execute;
      while ($ref = $tth->fetchrow_hashref(NAME_lc)) {
        $deduct{$ref->{id}} = $ref->{amount};
      }
      $tth->finish;
    }
    
    $query = qq|SELECT SUM(pt.amount)
		FROM pay_trans pt
		JOIN ap a ON (a.id = pt.trans_id)
		WHERE a.vendor_id = $form->{id}
		AND a.transdate >= '${cd}0101'
		AND a.transdate <= '${cd}1231'
		AND pt.id = ?|;
    $sth = $dbh->prepare($query);

    for $ref (@{ $form->{all_employeededuction} }) {
      $sth->execute($ref->{id});
      ($form->{total}{$ref->{id}}) = $sth->fetchrow_array;
      $form->{total}{$ref->{id}} -= $deduct{$ref->{id}} if $deduct{$ref->{id}};
      $form->{total}{$ref->{id}} *= -1;
      $sth->finish;
    }
    
    $form->all_references($dbh);

    $form->create_lock($myconfig, $dbh, $form->{id}, 'hr') unless $nolock;
 
  } else {

    $form->{startdate} = $form->current_date($myconfig);
  
  }

  HR->isadmin($myconfig, $form, $dbh);
  
  # get wages
  $query = qq|SELECT *
              FROM wage
	      ORDER BY 2|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_wage} }, $ref;
  }
  $sth->finish;

 
  # get deductions
  $query = qq|SELECT *
              FROM deduction
	      ORDER BY 2|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_deduction} }, $ref;
    # for payroll
    $form->{payrolldeduction}{$ref->{id}} = $ref;
  }
  $sth->finish;
  
  # get deductionrates
  $query = qq|SELECT *
              FROM deductionrate
	      ORDER BY trans_id, rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_deductionrate} }, $ref;
  }
  $sth->finish;
  
  my %ae = ( ap => { category => 'L', link => qq| AND c.link = 'AP' | },
	payment => { category => 'A', link => qq| AND c.link LIKE '%AP_paid%' | } );
  for (qw(ap payment)) {
    $query = qq|SELECT c.accno, c.description,
		l.description AS translation
		FROM chart c
		LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
		WHERE c.charttype = 'A'
		AND c.category = '$ae{$_}{category}'
		$ae{$_}{link}
                AND c.closed = '0'
		ORDER BY c.accno|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      $ref->{description} = $ref->{translation} if $ref->{translation};
      push @{ $form->{"${_}_accounts"} }, $ref;
    }
    $sth->finish;
  }

  # get paymentmethod
  $query = qq|SELECT *
              FROM paymentmethod
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  @{ $form->{"all_paymentmethod"} } = ();
  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{"all_paymentmethod"} }, $ref;
  }
  $sth->finish;

  $dbh->disconnect;

}


sub isadmin {
  my ($self, $myconfig, $form, $dbh) = @_;

  my $disconnect = ($dbh) ? 0 : 1;;
  
  # connect to database
  $dbh = $form->dbconnect($myconfig) unless $dbh;

  $form->{id} *= 1;
  my $rne;

  my $query = qq|SELECT a.rn
		 FROM acsrole a
		 JOIN employee e ON (e.acsrole_id = a.id)
		 WHERE e.id = $form->{id}|;
  ($rne) = $dbh->selectrow_array($query);
   
  my $login = $form->{login};
  $login =~ s/\@.*//;
  $query = qq|SELECT a.rn
              FROM acsrole a
	      JOIN employee e ON (e.acsrole_id = a.id)
	      WHERE e.login = '$login'|;
  my ($rnl) = $dbh->selectrow_array($query);

  $rnl *= 1;
  if ($rnl) {
    $form->{admin} = ($rne) ? $rnl < $rne : 1;
  }
  $form->{admin} = 1 if $login eq 'admin';

  # get acsrole
  $query = qq|SELECT id, description
              FROM acsrole
	      WHERE rn > $rnl
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_acsrole} }, $ref;
  }
  $sth->finish;

  $dbh->disconnect if $disconnect;

}


sub acsrole {
  my ($self, $myconfig, $form) = @_;
  
  my $dbh = $form->dbconnect($myconfig);
  
  my $id;
  (undef, $id) = split /--/, $form->{acsrole};
  $id *= 1;
  
  my $query = qq|SELECT acs
	         FROM acsrole
	         WHERE id = $id|;
  ($_) = $dbh->selectrow_array($query);

  $dbh->disconnect;

  $_;

}

 
sub save_employee {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);
  my $query;
  my $sth;

  $form->remove_locks($myconfig, $dbh, 'hr');

  my $bank_address_id;
  my $employeelogin;
  my $sales;
  my $karyawan;
  my $acsrole_id;
  my $rn;
  my $current_deduction;

  for (qw(paymentmethod acsrole)) { (undef, $form->{"${_}_id"}) = split /--/, $form->{$_} }
  
  if ($form->{id} *= 1) {
    $query = qq|SELECT e.login, e.sales, e.karyawan, e.acsrole_id, a.rn,
                       e.commission_deduction
                FROM employee e
                LEFT JOIN acsrole a ON (e.acsrole_id = a.id)
                WHERE e.id = $form->{id}|;

    ($employeelogin, $sales, $karyawan, $acsrole_id, $rn, $current_deduction) = $dbh->selectrow_array($query);

    my $login = $form->{login};
    $login =~ s/@.*//;

    $query = qq|SELECT a.rn
                FROM acsrole a
                JOIN employee e ON (e.acsrole_id = a.id)
                WHERE e.login = '$login'|;
    my ($loginrn) = $dbh->selectrow_array($query);

    unless ($form->{admin}) {
      if ($rn <= $loginrn) {
        $form->{acsrole_id} *= 1;
        $form->{sales} = $sales;
        $form->{karyawan} = $karyawan;
        $form->{acsrole} = qq|--$acsrole_id|;
        $form->{nochange} = 1;
      }
    }

    if ($employeelogin) {
      $query = qq|UPDATE report SET
                  login = '$form->{employeelogin}'
		  WHERE login = '$employeelogin'|;
      $dbh->do($query) || $form->dberror($query);
    }
  
    $query = qq|SELECT address_id
                FROM bank
		WHERE id = $form->{id}|;
    ($bank_address_id) = $dbh->selectrow_array($query);

    $query = qq|DELETE FROM bank
                WHERE id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
    
    $bank_address_id *= 1;
    $query = qq|DELETE FROM address
                WHERE trans_id = $bank_address_id|;
    $dbh->do($query) || $form->dberror($query);

    $form->{addressid} *= 1;
    $query = qq|DELETE FROM address
	        WHERE id = $form->{addressid}|;
    $dbh->do($query) || $form->dberror($query);
    
    $query = qq|DELETE FROM payrate
                WHERE trans_id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
    
  } else {
    my $uid = localtime;
    $uid .= $$;

    $query = qq|INSERT INTO employee (name)
                VALUES ('$uid')|;
    $dbh->do($query) || $form->dberror($query);
    
    $query = qq|SELECT id FROM employee
                WHERE name = '$uid'|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    ($form->{id}) = $sth->fetchrow_array;
    $sth->finish;
  }

  $form->{employeenumber} = $form->update_defaults($myconfig, "employeenumber", $dbh) if ! $form->{employeenumber};

  for (qw(ap payment)) { ($form->{$_}) = split /--/, $form->{$_} }
  $form->{acsrole_id} ||= 'NULL';
  $form->{sales} *= 1;
  $form->{karyawan} *= 1;
  $form->{commission_amount} = $form->parse_amount($myconfig, $form->{commission_amount});

  if (!defined $form->{commission_deduction} || $form->{commission_deduction} eq '') {
    $form->{commission_deduction} = 0;
  } else {
    $form->{commission_deduction} = $form->parse_amount($myconfig, $form->{commission_deduction});
    $form->{commission_deduction} = 0
      unless $form->{commission_deduction} =~ /^\d+(\.\d+)?$/ && $form->{commission_deduction} >= 0 && $form->{commission_deduction} <= 100;
  }
  
  $employeelogin = ($form->{employeelogin}) ? $dbh->quote($form->{employeelogin}) : 'NULL';
	      
  $query = qq|UPDATE employee SET
              employeenumber = |.$dbh->quote($form->{employeenumber}).qq|,
	      name = |.$dbh->quote($form->{name}).qq|,
	      workphone = '$form->{workphone}',
	      workfax = '$form->{workfax}',
	      workmobile = '$form->{workmobile}',
	      homephone = '$form->{homephone}',
	      homemobile = '$form->{homemobile}',
	      startdate = |.$form->dbquote($form->{startdate}, SQL_DATE).qq|,
	      enddate = |.$form->dbquote($form->{enddate}, SQL_DATE).qq|,
	      notes = |.$dbh->quote($form->{notes}).qq|,
	      sales = '$form->{sales}',
	      karyawan = '$form->{karyawan}',
	      commission_amount = $form->{commission_amount},
	      commission_deduction = $form->{commission_deduction},
	      login = $employeelogin,
	      email = |.$dbh->quote($form->{email}).qq|,
	      ssn = '$form->{ssn}',
	      dob = |.$form->dbquote($form->{dob}, SQL_DATE).qq|,
	      payperiod = |.$form->dbquote($form->{payperiod}, SQL_INT).qq|,
	      apid = (SELECT id FROM chart WHERE accno = '$form->{ap}'),
	      paymentid = (SELECT id FROM chart WHERE accno = '$form->{payment}'),
	      paymentmethod_id = |.$dbh->quote($form->{paymentmethod_id}).qq|,
	      acsrole_id = $form->{acsrole_id},
	      acs = '$form->{acs}'
	      WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  # Commission deduction is prospective: future commission postings use the
  # employee's current deduction. Existing commission/GL history is unchanged.

  # add address
  my $id;
  my $var;

  if ($form->{addressid}) {
    $id = "id, ";
    $var = "$form->{addressid}, ";
  }

  $query = qq|INSERT INTO address ($id trans_id, address1, address2,
              city, state, zipcode, country) VALUES ($var
	      $form->{id},
	      |.$dbh->quote($form->{address1}).qq|,
	      |.$dbh->quote($form->{address2}).qq|,
	      |.$dbh->quote($form->{city}).qq|,
	      |.$dbh->quote($form->{state}).qq|,
	      |.$dbh->quote($form->{zipcode}).qq|,
	      |.$dbh->quote($form->{country}).qq|)|;
  $dbh->do($query) || $form->dberror($query);
  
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
  

  # insert wage, deduction and exempt for payroll
  $query = qq|DELETE FROM employeewage
              WHERE employee_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|INSERT INTO employeewage (employee_id, id, wage_id) VALUES
              ($form->{id},?,?)|;
  my $sth = $dbh->prepare($query) || $form->dberror($query);

  for ($i = 1; $i <= $form->{wage_rows}; $i++) {
    (undef, $wage_id) = split /--/, $form->{"wage_$i"};
    if ($wage_id) {
      $sth->execute($i,$wage_id) || $form->dberror($query);
    }
  }
  $sth->finish;

  $query = qq|DELETE FROM employeededuction
              WHERE employee_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|INSERT INTO employeededuction (employee_id, id, deduction_id,
              exempt, maximum) VALUES ($form->{id},?,?,?,?)|;
  my $sth = $dbh->prepare($query) || $form->dberror($query);

  for ($i = 1; $i <= $form->{deduction_rows}; $i++) {
    for (qw(exempt maximum)) { $form->{"${_}_$i"} = $form->parse_amount($myconfig, $form->{"${_}_$i"}) }
    (undef, $deduction_id) = split /--/, $form->{"deduction_$i"};
    if ($deduction_id) {
      $sth->execute($i, $deduction_id, $form->{"exempt_$i"}, $form->{"maximum_$i"}) || $form->dberror($query);
    }
  }
  $sth->finish;

  $query = qq|INSERT INTO payrate (trans_id, id, rate, above)
              VALUES ($form->{id},?,?,?)|;
  $sth = $dbh->prepare($query) || $form->dberror($query);
  
  for ($i = 1; $i <= $form->{payrate_rows}; $i++) {
    for (qw(rate above)) { $form->{"${_}_$i"} = $form->parse_amount($myconfig, $form->{"${_}_$i"}) }
    $form->{"above_$i"} = $form->parse_amount($myconfig, $form->{"above_$i"});
    if ($form->{"rate_$i"}) {
      $sth->execute($i, $form->{"rate_$i"}, $form->{"above_$i"}) || $form->dberror($query);
    }
  }
  $sth->finish;
  
  my %audittrail = ( tablename  => 'employee',
                     reference => $form->{name},
		     formname => '',
		     action     => 'saved',
		     id => $form->{id}
		   );
  
  $form->audittrail($dbh, "", \%audittrail);
 
  $form->save_reference($dbh, 'employee');
  
  my $rc = $dbh->commit;
  $dbh->disconnect;

  $rc;

}


sub delete_employee {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  my $query;

  for (qw(id db)) { $form->{$_} =~ s/;//g }
  
  $query = qq|SELECT address_id
              FROM bank
              WHERE id = $form->{id}|;
  my ($bank_address_id) = $dbh->selectrow_array($query);
  
  $bank_address_id *= 1;
  $query = qq|DELETE FROM address
              WHERE trans_id = $bank_address_id|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|SELECT login
              FROM employee
	      WHERE id = $form->{id}|;
  my ($login) = $dbh->selectrow_array($query);
  
  if ($login) {
    $query = qq|UPDATE report
                SET login = ''
		WHERE login = '$login'|;
    $dbh->do($query) || $form->dberror($query);
  }

  # delete employee
  $query = qq|DELETE FROM $form->{db}
              WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|DELETE FROM address
              WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $form->delete_references($dbh);
  
  $form->remove_locks($myconfig, $dbh, 'hr');

  my %audittrail = ( tablename  => 'employee',
                     reference => $login,
		     formname => '',
		     action     => 'deleted',
		     id => $form->{id}
		   );
  
  $form->audittrail($dbh, "", \%audittrail);
  
  my $rc = $dbh->commit;
  $dbh->disconnect;

  $rc;

}


sub employees {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['company', 'precision']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $where = "1 = 1";

  $form->{sort} ||= "name";
  
  my $var;
  
  for (qw(name employeenumber notes)) {
    if ($form->{$_} ne "") {
      $var = $form->like(lc $form->{$_});
      $where .= " AND lower(e.$_) LIKE '$var'";
    }
  }
  if ($form->{employeelogin} ne "") {
    $var = $form->like(lc $form->{employeelogin});
    $where .= " AND lower(e.login) LIKE '$var'";
  }
  if ($form->{startdatefrom}) {
    $where .= " AND e.startdate >= '$form->{startdatefrom}'";
  }
  if ($form->{startdateto}) {
    $where .= " AND e.startdate <= '$form->{startdateto}'";
  }
  if ($form->{status} eq 'sales') {
    $where .= " AND e.sales = '1'";
  }
  if ($form->{status} eq 'orphaned') {
    $where .= qq| AND e.login IS NULL
                  AND NOT e.id IN 
		          (SELECT DISTINCT employee_id
			   FROM jcitems)|;
  }
  if ($form->{status} eq 'active') {
    $where .= qq| AND e.enddate IS NULL|;
  }
  if ($form->{status} eq 'inactive') {
    $where .= qq| AND e.enddate <= current_date|;
  }
  if ($form->{acsrole}) {
    (undef, $var) = split /--/, $form->{acsrole};
    $where .= qq| AND r.id = $var|;
  }

  my $payrolljoin = qq|LEFT JOIN employeewage ew ON (e.id = ew.employee_id)|;

  if ($form->{status} eq 'payroll') {
    $payrolljoin = qq|JOIN employeewage ew ON (e.id = ew.employee_id)|;
  }

  $query = qq|SELECT DISTINCT e.*, 
              ad.address1, ad.address2, ad.city, ad.state,
              ad.zipcode, ad.country,
              bk.iban, bk.bic,
              r.description AS acsrole,
              ew.employee_id AS payroll
              FROM employee e
              LEFT JOIN address ad ON (ad.trans_id = e.id)
              LEFT JOIN bank bk ON (bk.id = e.id)
              LEFT JOIN acsrole r ON (r.id = e.acsrole_id)
              $payrolljoin
              WHERE $where|;

  my @sf = qw(name);
  my %ordinal = $form->ordinal_order($dbh, $query);
  $query .= qq| ORDER BY | .$form->sort_order(\@sf, \%ordinal);

  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{address} = "";
    for (qw(address1 address2 city state zipcode country)) { $ref->{address} .= "$ref->{$_} " }
    push @{ $form->{all_employee} }, $ref;
  }
  $sth->finish;
  
  $query = qq|SELECT c.accno, c.description, l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link = 'AP'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{all_ap} }, $ref;
  }
  $sth->finish;
 
  $query = qq|SELECT c.accno, c.description, l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link LIKE '%AP_paid%'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{all_payment} }, $ref;
  }
  $sth->finish;
  
  $query = qq|SELECT *
              FROM paymentmethod
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_paymentmethod} }, $ref;
  }
  $sth->finish;

  $form->get_peripherals($dbh);

  $form->all_languages($myconfig, $dbh);
  
  $form->all_projects($myconfig, $dbh);
  
  $form->all_departments($myconfig, $dbh, 'vendor');

  $dbh->disconnect;

}


sub attendance {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $attdate = $form->datetonum($myconfig, $form->{attdate});
  my $iso = ($attdate =~ /^\d{8}$/) ? substr($attdate, 0, 4)."-".substr($attdate, 4, 2)."-".substr($attdate, 6, 2) : undef;

  my $query = qq|SELECT e.id, e.name, e.employeenumber,
                        a.hadir, a.absen, a.keterangan, a.piket,
                        a.lembur, a.lainnya, a.keterangan_lembur
                 FROM employee e
                 LEFT JOIN employee_attendance a
                        ON (a.employee_id = e.id AND a.attdate = ?)
                 WHERE e.karyawan = true
                 ORDER BY e.name, e.id|;
  my $sth = $dbh->prepare($query);
  $sth->execute($iso) || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_employee} }, $ref;
  }
  $sth->finish;

  $dbh->disconnect;
}


sub save_attendance {
  my ($self, $myconfig, $form) = @_;

  my $attdate = $form->datetonum($myconfig, $form->{attdate});
  $form->error("Date missing!") unless $attdate =~ /^\d{8}$/;

  my $iso = substr($attdate, 0, 4)."-".substr($attdate, 4, 2)."-".substr($attdate, 6, 2);

  my $dbh = $form->dbconnect_noauto($myconfig);

  my $query = qq|SELECT id FROM employee WHERE karyawan = true|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  my @id;
  while (my ($id) = $sth->fetchrow_array) { push @id, $id }
  $sth->finish;

  # Baris yang sudah ada untuk tanggal ini tetap diperbarui, tapi karyawan
  # lain tanpa isian tidak dibuatkan baris (Hadir otomatis sudah dihitung
  # dari hari kerja berjalan).
  $sth = $dbh->prepare(qq|SELECT employee_id FROM employee_attendance WHERE attdate = ?|)
    || $form->dberror;
  $sth->execute($iso) || $form->dberror;
  my %has_row;
  while (my ($eid) = $sth->fetchrow_array) { $has_row{$eid} = 1 }
  $sth->finish;

  # Tanggal lampau: baris yang sudah tersimpan dikunci (koreksi lewat Rekap
  # Absensi), tapi karyawan yang belum punya data tetap boleh diinput.
  my $today = $form->datetonum($myconfig, $form->current_date($myconfig));
  my $past = ($attdate < $today) ? 1 : 0;

  # Satu halaman input untuk Hadir/Piket/Lembur/Absen: baris tanggal yang
  # sudah ada diperbarui (upsert), bukan ditolak, supaya salah input bisa
  # langsung dikoreksi dari halaman yang sama.
  my $upsert = $dbh->prepare(qq|INSERT INTO employee_attendance
                                (employee_id, attdate, hadir, absen, keterangan,
                                 piket, lembur, lainnya, keterangan_lembur, entered_by)
                                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                                ON CONFLICT (employee_id, attdate) DO UPDATE
                                SET hadir = EXCLUDED.hadir,
                                    absen = EXCLUDED.absen,
                                    keterangan = EXCLUDED.keterangan,
                                    piket = EXCLUDED.piket,
                                    lembur = EXCLUDED.lembur,
                                    lainnya = EXCLUDED.lainnya,
                                    keterangan_lembur = EXCLUDED.keterangan_lembur,
                                    entered_by = EXCLUDED.entered_by,
                                    updated_at = now()|)
    || $form->dberror;

  my $entered_by = $form->{login};

  # Kolom Hadir disembunyikan di halaman input: otomatis 1 untuk hari kerja
  # yang sudah berjalan (Senin-Sabtu s/d hari ini), lalu mengikuti aturan
  # Absen/Piket/Lembur di bawah.
  my ($dow) = $dbh->selectrow_array(qq|SELECT extract(dow FROM CAST(? AS date))|, undef, $iso);
  my $auto_hadir = ($attdate <= $today && $dow != 0) ? 1 : 0;

  for my $id (@id) {
    my $absen = ($form->{"absen_$id"}) ? 1 : 0;
    my $piket = ($form->{"piket_$id"}) ? 1 : 0;
    my $lembur = ($form->{"lembur_$id"}) ? 1 : 0;
    my $lainnya = ($form->{"lainnya_$id"}) ? 1 : 0;
    my $hadir = defined $form->{"hadir_$id"} ? (($form->{"hadir_$id"}) ? 1 : 0) : $auto_hadir;

    next if (!$has_row{$id} && !$absen && !$piket && !$lembur && !$lainnya && !defined $form->{"hadir_$id"});

    # Tanggal lampau: baris yang sudah tersimpan tidak boleh ditimpa.
    next if ($past && $has_row{$id});

    # Absen bukan Hadir/Piket/Lembur; Piket bukan Hadir/Lembur/Absen.
    # Hadir boleh Lembur (Lembur menyiratkan Hadir), tapi Hadir tidak boleh Piket.
    if ($absen) {
      $hadir = 0;
      $piket = 0;
      $lembur = 0;
    } elsif ($piket) {
      $hadir = 0;
      $lembur = 0;
    } else {
      $hadir = 1 if $lembur;
    }

    # Satu kolom keterangan di halaman input: isinya disimpan sesuai
    # checkbox yang dicentang (Absen/Piket atau Lembur, bisa keduanya).
    my $keterangan = $form->{"keterangan_$id"};
    $keterangan = "" unless defined $keterangan;

    my $keterangan_absen = ($absen || $piket || $lainnya) ? $keterangan : "";
    my $keterangan_lembur = ($lembur) ? $keterangan : "";

    $upsert->execute($id, $iso, $hadir, $absen, $keterangan_absen, $piket, $lembur, $lainnya, $keterangan_lembur, $entered_by)
      || $form->dberror;
  }

  $dbh->commit;
  $dbh->disconnect;
}


# Jadwal piket acak pada hari libur (Minggu dan hari libur nasional)
# untuk periode tertentu, hanya karyawan aktif yang ditandai karyawan.
sub piket_schedule {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $from = $form->datetonum($myconfig, $form->{transdatefrom});
  my $to   = $form->datetonum($myconfig, $form->{transdateto});

  $form->error("Tanggal periode belum diisi") unless ($from =~ /^\d{8}$/ && $to =~ /^\d{8}$/);
  $form->error("Tanggal awal setelah tanggal akhir") if ($from > $to);

  my $isofrom = substr($from, 0, 4)."-".substr($from, 4, 2)."-".substr($from, 6, 2);
  my $isoto   = substr($to, 0, 4)."-".substr($to, 4, 2)."-".substr($to, 6, 2);

  my $slots = ($form->{slots} =~ /^\d+$/ && $form->{slots} > 0) ? $form->{slots} : 1;

  # karyawan aktif saja
  my $query = qq|SELECT id, name
                 FROM employee
                 WHERE karyawan = true
                 AND (enddate IS NULL OR enddate >= ?)
                 ORDER BY name|;
  my $sth = $dbh->prepare($query);
  $sth->execute($isofrom) || $form->dberror($query);
  my @employee;
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    next if $form->{"exclude_$ref->{id}"};
    push @employee, $ref;
  }
  $sth->finish;

  $form->error("Tidak ada karyawan untuk dijadwalkan") unless @employee;

  # hari libur: Minggu + daftar hari libur nasional dalam periode
  $query = qq|SELECT to_char(d, 'YYYYMMDD'), COALESCE(h.description, '')
              FROM generate_series(CAST(? AS date), CAST(? AS date), interval '1 day') d
              LEFT JOIN holiday h ON (h.holidaydate = d::date)
              WHERE extract(dow FROM d) = 0
                 OR h.holidaydate IS NOT NULL
              ORDER BY d|;
  $sth = $dbh->prepare($query);
  $sth->execute($isofrom, $isoto) || $form->dberror($query);
  my @holiday;
  while (my ($d, $desc) = $sth->fetchrow_array) { push @holiday, { date => $d, description => _utf8_out($desc) } }
  $sth->finish;

  # jumlah piket yang sudah didapat tiap karyawan dari jadwal tersimpan,
  # supaya pembagian antar periode tetap adil
  my %total;
  $query = qq|SELECT employee_id, count(*)
              FROM piket_schedule_detail
              GROUP BY employee_id|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  while (my ($id, $cnt) = $sth->fetchrow_array) { next unless $id; $total{$id} = $cnt }
  $sth->finish;

  # Urutan master (checkbox master_order di form): daftar karyawan
  # tersimpan di defaults piket_master_order (id, urutan koma),
  # bergilir terus antar periode. Periode baru dimulai dari orang
  # setelah penerima piket terakhir pada jadwal tersimpan terakhir
  # (period_from terbesar), sehingga pemegang libur terakhir tidak
  # menjadi yang pertama lagi. Karyawan aktif di luar daftar master
  # (bila tidak dikecualikan) ditambahkan setelahnya menurut urutan
  # nama. Bawaan bila belum diedit: Ijal -> Dwi -> Rendi -> Rizki.
  my @master;
  my $master_idx = 0;
  if ($form->{master_order}) {
    my %by_id = map { $_->{id} => $_ } @employee;
    my %in_master;
    my %mdefs = $form->get_defaults($dbh, \@{['piket_master_order']});
    for my $mid (split /,/, ($mdefs{piket_master_order} || '')) {
      $mid =~ s/\D//g;
      next unless $mid && $by_id{$mid} && !$in_master{$mid};
      push @master, $by_id{$mid};
      $in_master{$mid} = 1;
    }
    if (!@master) {
      my %by_name = map { $_->{name} => $_ } @employee;
      for my $mname ('Fahrizal Aulia', 'Dwi Firmansyah', 'Rendi Suhaendi', 'Rizki Setiawan') {
        if ($by_name{$mname}) { push @master, $by_name{$mname}; $in_master{$by_name{$mname}{id}} = 1; }
      }
    }
    for my $e (@employee) { push @master, $e unless $in_master{$e->{id}}; }

    my ($last_name) = eval { $dbh->selectrow_array(qq|
      SELECT e.name
        FROM piket_schedule s
        JOIN piket_schedule_detail d ON d.schedule_id = s.id
        JOIN employee e ON e.id = d.employee_id
       WHERE d.employee_id IS NOT NULL
       ORDER BY s.period_from DESC, s.id DESC, d.piket_date DESC
       LIMIT 1|) };
    if (@master > 1 && $last_name) {
      for my $mi (0 .. $#master) {
        if ($master[$mi]{name} eq $last_name) { $master_idx = ($mi + 1) % @master; last; }
      }
    }
  }

  $dbh->disconnect;

  # siklus penuh: tiap karyawan kebagian sekali dulu sebelum diulang.
  # Urutan tiap siklus diacak, yang total piketnya lebih sedikit didahulukan,
  # dan orang terakhir tidak boleh langsung jadi yang pertama.
  my @cycle;
  my $last_id = 0;
  my $i = 0;
  for my $ref (@holiday) {
    for my $slot (1 .. $slots) {
      my $e;
      if (@master) {
        $e = $master[$master_idx];
        $master_idx = ($master_idx + 1) % @master;
      } else {
        if (!@cycle) {
          my %rnd = map { $_->{id} => rand } @employee;
          @cycle = sort { $total{$a->{id}} <=> $total{$b->{id}} || $rnd{$a->{id}} <=> $rnd{$b->{id}} } @employee;
          if (@cycle > 1 && $cycle[0]{id} == $last_id) {
            my $k = 1 + int(rand($#cycle));
            @cycle[0, $k] = @cycle[$k, 0];
          }
        }
        $e = shift @cycle;
      }
      $total{$e->{id}}++;
      $last_id = $e->{id};
      $i++;
      $form->{"piket_date_$i"} = $ref->{date};
      $form->{"piket_description_$i"} = $ref->{description};
      $form->{"piket_employee_id_$i"} = $e->{id};
      $form->{"piket_name_$i"} = $e->{name};
      push @{ $form->{piket_schedule} }, { date => $ref->{date}, description => $ref->{description}, employee_id => $e->{id}, name => $e->{name} };
    }
  }
  $form->{piket_rows} = $i;
}


# Karyawan aktif yang bisa dijadwalkan piket.
sub piket_employees {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $query = qq|SELECT id, name
                 FROM employee
                 WHERE karyawan = true
                 AND enddate IS NULL
                 ORDER BY name|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{piket_employee} }, $ref;
  }
  $sth->finish;

  $dbh->disconnect;
}


# Urutan master piket sebagai daftar karyawan {id, name}.
# Tersimpan sebagai id di defaults piket_master_order;
# bawaan Ijal -> Dwi -> Rendi -> Rizki bila belum pernah diedit.
sub piket_master_order {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defs = $form->get_defaults($dbh, \@{['piket_master_order']});

  my $sth = $dbh->prepare(qq|SELECT id, name
                               FROM employee
                              WHERE karyawan = true
                                AND enddate IS NULL
                              ORDER BY name|);
  $sth->execute || $form->dberror;
  my (%by_id, %by_name);
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    $by_id{$ref->{id}} = $ref;
    $by_name{lc $ref->{name}} = $ref;
  }
  $sth->finish;

  my @list;
  my %seen;
  for my $mid (split /,/, ($defs{piket_master_order} || '')) {
    $mid =~ s/\D//g;
    next unless $mid && $by_id{$mid} && !$seen{$mid};
    $seen{$mid} = 1;
    push @list, $by_id{$mid};
  }
  if (!@list) {
    for my $mname ('Fahrizal Aulia', 'Dwi Firmansyah', 'Rendi Suhaendi', 'Rizki Setiawan') {
      my $e = $by_name{lc $mname};
      push @list, $e if $e && !$seen{$e->{id}};
      $seen{$e->{id}} = 1 if $e;
    }
  }

  $form->{piket_master} = \@list;

  $dbh->disconnect;
}


# Nama-nama urutan master dipisahkan koma, untuk pratinjau di
# form Jadwal Piket.
sub piket_master_names {
  my ($self, $myconfig, $form) = @_;

  $self->piket_master_order($myconfig, $form);
  $form->{master_order_text} = join(', ', map { $_->{name} } @{ $form->{piket_master} || [] });
}


# Simpan urutan master dari dropdown master_employee_id_1..N
# di halaman Edit Urutan Master.
sub save_piket_master_order {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect_noauto($myconfig);

  my $sth = $dbh->prepare(qq|SELECT id, name
                               FROM employee
                              WHERE karyawan = true
                                AND enddate IS NULL
                              ORDER BY name|);
  $sth->execute || $form->dberror;
  my %by_id;
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    $by_id{$ref->{id}} = $ref;
  }
  $sth->finish;

  my @ids;
  my %seen;
  my @unknown;
  my @duplicates;
  for my $i (1 .. ($form->{master_rows} || 0)) {
    my $mid = $form->{"master_employee_id_$i"} || '';
    next if $mid eq '';
    my $e = ($mid =~ /^\d+$/) ? $by_id{$mid} : undef;
    if ($e) {
      if ($seen{$e->{id}}) {
        push @duplicates, $e->{name};
      } else {
        $seen{$e->{id}} = 1;
        push @ids, $e->{id};
      }
    } else {
      push @unknown, $mid;
    }
  }

  $form->error("Karyawan tidak dikenal: " . join(', ', @unknown)) if @unknown;
  $form->error("Karyawan dipilih lebih dari sekali: " . join(', ', @duplicates)) if @duplicates;
  $form->error("Urutan master kosong") unless @ids;

  my $value = join(',', @ids);
  $sth = $dbh->prepare(qq|UPDATE defaults SET fldvalue = ? WHERE fldname = 'piket_master_order'|);
  $sth->execute($value) || $form->dberror;
  if (!$sth->rows) {
    $sth = $dbh->prepare(qq|INSERT INTO defaults (fldname, fldvalue) VALUES ('piket_master_order', ?)|);
    $sth->execute($value) || $form->dberror;
  }
  $sth->finish;

  $dbh->commit;
  $dbh->disconnect;
}


# Simpan jadwal piket sebagai dokumen tersendiri (bukan mengubah absensi).
sub save_piket_schedule {
  my ($self, $myconfig, $form) = @_;

  my $from = $form->datetonum($myconfig, $form->{transdatefrom});
  my $to   = $form->datetonum($myconfig, $form->{transdateto});
  $form->error("Tanggal periode belum diisi") unless ($from =~ /^\d{8}$/ && $to =~ /^\d{8}$/);
  $form->error("Jadwal piket belum dibuat") unless (($form->{piket_rows} || '') =~ /^\d+$/ && $form->{piket_rows} > 0);

  my $isofrom = substr($from, 0, 4)."-".substr($from, 4, 2)."-".substr($from, 6, 2);
  my $isoto   = substr($to, 0, 4)."-".substr($to, 4, 2)."-".substr($to, 6, 2);

  my $dbh = $form->dbconnect_noauto($myconfig);

  my $sth = $dbh->prepare(qq|INSERT INTO piket_schedule (period_from, period_to, slots, created_by)
                             VALUES (?, ?, ?, ?) RETURNING id|) || $form->dberror;
  $sth->execute($isofrom, $isoto, ($form->{slots} || 1), $form->{login}) || $form->dberror;
  my ($schedule_id) = $sth->fetchrow_array;
  $sth->finish;

  my $dsth = $dbh->prepare(qq|INSERT INTO piket_schedule_detail (schedule_id, piket_date, employee_id, note)
                              VALUES (?, ?, ?, ?)|) || $form->dberror;

  my $count = 0;
  for my $i (1 .. $form->{piket_rows}) {
    my $date = $form->{"piket_date_$i"};
    next unless ($date =~ /^\d{8}$/);

    # Karyawan boleh kosong: baris tetap disimpan, statusnya dari
    # checkbox piket_masuk_$i / piket_libur_$i (tersimpan di note).
    my $id = $form->{"piket_employee_id_$i"} || '';
    $id = ($id =~ /^\d+$/) ? $id : undef;
    my $note = '';
    if (!$id) {
      $note = 'Masuk Semua' if $form->{"piket_masuk_$i"};
      $note = 'Libur Semua' if !$note && $form->{"piket_libur_$i"};
    }

    my $iso = substr($date, 0, 4)."-".substr($date, 4, 2)."-".substr($date, 6, 2);
    $dsth->execute($schedule_id, $iso, $id, $note) || $form->dberror;
    $count++;
  }

  $form->error("Jadwal piket kosong") unless $count;

  $dbh->commit;
  $dbh->disconnect;

  return ($schedule_id, $count);
}


# Daftar jadwal piket yang pernah disimpan.
sub piket_schedules {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $query = qq|SELECT s.id, to_char(s.period_from, 'YYYYMMDD') AS period_from,
                        to_char(s.period_to, 'YYYYMMDD') AS period_to,
                        s.slots, to_char(s.created_at, 'DD-MM-YYYY HH24:MI:SS') AS created_at, s.created_by,
                        (SELECT count(*) FROM piket_schedule_detail d WHERE d.schedule_id = s.id) AS rows
                 FROM piket_schedule s
                 ORDER BY s.id DESC|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_piket_schedule} }, $ref;
  }
  $sth->finish;

  # kop untuk cetakan
  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'tel']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  $dbh->disconnect;
}


# Isi satu jadwal piket tersimpan (untuk dicetak ulang).
sub piket_schedule_details {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $id = $form->{id} * 1;
  $form->error("Jadwal piket tidak dikenal") unless $id;

  my $query = qq|SELECT to_char(period_from, 'YYYYMMDD') AS period_from,
                        to_char(period_to, 'YYYYMMDD') AS period_to,
                        slots, to_char(created_at, 'DD-MM-YYYY HH24:MI:SS') AS created, created_by
                 FROM piket_schedule
                 WHERE id = ?|;
  my $sth = $dbh->prepare($query);
  $sth->execute($id) || $form->dberror($query);
  my $ref = $sth->fetchrow_hashref(NAME_lc);
  $sth->finish;

  $form->error("Jadwal piket tidak dikenal") unless $ref;
  $form->{transdatefrom} = $ref->{period_from};
  $form->{transdateto} = $ref->{period_to};
  $form->{slots} = $ref->{slots};
  $form->{schedule_created} = $ref->{created};

  $query = qq|SELECT to_char(d.piket_date, 'YYYYMMDD') AS piket_date, d.employee_id, d.note, e.name,
                     COALESCE(h.description, '') AS description
              FROM piket_schedule_detail d
              LEFT JOIN employee e ON e.id = d.employee_id
              LEFT JOIN holiday h ON (h.holidaydate = d.piket_date)
              WHERE d.schedule_id = ?
              ORDER BY d.piket_date, e.name|;
  $sth = $dbh->prepare($query);
  $sth->execute($id) || $form->dberror($query);
  while (my $d = $sth->fetchrow_hashref(NAME_lc)) {
    # Kolom Keterangan cetakan hanya nama libur. Isian keterangan
    # baris tampil di kolom Karyawan: setelah nama karyawan bila
    # ada, atau sebagai pengganti nama pada baris kosong (dengan
    # penjelasan kosong bawaan bila isian keterangan juga kosong).
    my $desc = $d->{description} || '';
    my $note = $d->{note} || '';
    my $name = $d->{name} || '';
    if ($name) {
      $name = "$name ($note)" if $note;
    } else {
      $name = $note || "Tidak ada yang piket (masuk semua / libur semua)";
    }
    my $status = ($note eq 'Masuk Semua') ? 'masuk' : ($note eq 'Libur Semua') ? 'libur' : '';
    push @{ $form->{piket_schedule} }, { date => $d->{piket_date}, employee_id => $d->{employee_id}, name => $name, note => $note, status => $status, description => $desc };
  }
  $sth->finish;

  # kop untuk cetakan
  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'tel']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  $dbh->disconnect;
}


# Hapus jadwal piket tersimpan (rinciannya ikut terhapus).
sub delete_piket_schedule {
  my ($self, $myconfig, $form) = @_;

  my $id = $form->{id} * 1;
  $form->error("Jadwal piket tidak dikenal") unless $id;

  my $dbh = $form->dbconnect($myconfig);

  my $sth = $dbh->prepare(qq|DELETE FROM piket_schedule WHERE id = ?|) || $form->dberror;
  $sth->execute($id) || $form->dberror;

  $dbh->disconnect;
}


# Teks dari DB bisa berupa karakter wide; encode ke UTF-8 untuk output HTML.
sub _utf8_out {
  my ($str) = @_;
  return (defined $str && utf8::is_utf8($str)) ? Encode::encode('UTF-8', $str) : $str;
}


# Daftar hari libur nasional untuk jadwal piket.
sub holidays {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $query = qq|SELECT id, to_char(holidaydate, 'YYYYMMDD') AS holidaydate, description
                 FROM holiday
                 ORDER BY holidaydate DESC|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = _utf8_out($ref->{description});
    push @{ $form->{all_holiday} }, $ref;
  }
  $sth->finish;

  # URL sumber update hari libur, ditampilkan di halaman supaya bisa diubah.
  my %defaults = $form->get_defaults($dbh, \@{['holiday_url']});
  $form->{holiday_url} = $defaults{holiday_url} || 'https://dayoffapi.vercel.app/api';

  $dbh->disconnect;
}


sub add_holiday {
  my ($self, $myconfig, $form) = @_;

  my $date = $form->datetonum($myconfig, $form->{holidaydate});
  $form->error("Tanggal hari libur belum diisi") unless $date =~ /^\d{8}$/;

  my $iso = substr($date, 0, 4)."-".substr($date, 4, 2)."-".substr($date, 6, 2);

  my $dbh = $form->dbconnect($myconfig);

  my $query = qq|INSERT INTO holiday (holidaydate, description)
                 VALUES (?, ?)
                 ON CONFLICT (holidaydate) DO UPDATE
                 SET description = EXCLUDED.description|;
  my $sth = $dbh->prepare($query) || $form->dberror($query);
  $sth->execute($iso, $form->{holiday_description}) || $form->dberror($query);

  $dbh->disconnect;
}


sub delete_holidays {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $sth = $dbh->prepare(qq|DELETE FROM holiday WHERE id = ?|) || $form->dberror;
  my $deleted = 0;
  for my $i (1 .. $form->{holiday_rows}) {
    next unless $form->{"holiday_delete_$i"};
    $sth->execute($form->{"holiday_id_$i"}) || $form->dberror;
    $deleted++;
  }

  $dbh->disconnect;

  return $deleted;
}


# Ambil hari libur dari API kalender di internet lalu simpan (upsert).
sub update_holidays {
  my ($self, $myconfig, $form) = @_;

  use HTTP::Tiny;
  use JSON::PP;
  use Encode ();

  my $year = ($form->{holiday_year} =~ /^\d{4}$/) ? $form->{holiday_year} : (localtime)[5] + 1900;

  my $dbh = $form->dbconnect($myconfig);
  my %defaults = $form->get_defaults($dbh, \@{['holiday_url']});

  my $url = $form->{holiday_url} || $defaults{holiday_url} || 'https://dayoffapi.vercel.app/api';
  $url =~ s/^\s+//;
  $url =~ s/\s+$//;

  # Simpan URL yang diubah dari halaman untuk update berikutnya.
  if ($url ne ($defaults{holiday_url} || '')) {
    my $sth = $dbh->prepare(qq|UPDATE defaults SET fldvalue = ? WHERE fldname = 'holiday_url'|);
    $sth->execute($url) || $form->dberror;
    if (!$sth->rows) {
      $sth = $dbh->prepare(qq|INSERT INTO defaults (fldname, fldvalue) VALUES ('holiday_url', ?)|);
      $sth->execute($url) || $form->dberror;
    }
  }
  $dbh->disconnect;

  # Ganti tahun di URL kalau sudah ada, supaya parameter tidak dobel.
  if ($url =~ /([?&])year=\d{4}/) {
    $url =~ s/([?&])year=\d{4}/$1year=$year/;
  } else {
    $url .= ($url =~ /\?/) ? "&year=$year" : "?year=$year";
  }

  # Pemuatan IO::Socket::SSL/Net::SSLeay di dalam HTTP::Tiny melakukan probe
  # yang memang dibungkus eval. Handler $SIG{__DIE__} global di hr.pl akan
  # mengubah probe itu menjadi halaman error, jadi matikan sementara.
  my ($res, $data);
  {
    local $SIG{__DIE__} = 'DEFAULT';
    $res = HTTP::Tiny->new(timeout => 15)->get($url);
    # JSON::PP menganggap input sudah karakter; dekode UTF-8 dulu.
    my $content = $res->{content};
    $content = Encode::decode('UTF-8', $content) unless utf8::is_utf8($content);
    $data = eval { JSON::PP->new->decode($content) };
  }
  if (!$res->{success}) {
    my $msg = (ref $data eq 'HASH' && $data->{message}) ? $data->{message} : $res->{status};
    $form->error("Tidak ada data hari libur $year di internet ($msg)");
  }
  # API bisa mengembalikan array langsung atau { data: [...] }.
  my $list = (ref $data eq 'ARRAY') ? $data
           : (ref $data eq 'HASH' && ref $data->{data} eq 'ARRAY') ? $data->{data}
           : undef;
  $form->error("Format data hari libur tidak dikenal") unless $list;

  $dbh = $form->dbconnect($myconfig);
  my $sth = $dbh->prepare(qq|INSERT INTO holiday (holidaydate, description)
                              VALUES (?, ?)
                              ON CONFLICT (holidaydate) DO UPDATE
                              SET description = EXCLUDED.description|) || $form->dberror;

  my $count = 0;
  for my $h (@$list) {
    my $date = $h->{tanggal} || $h->{date} || $h->{holiday_date};
    next unless defined $date;
    next if (exists $h->{is_national_holiday} && !$h->{is_national_holiday});

    my ($y, $m, $d) = $date =~ /^(\d{4})-(\d{1,2})-(\d{1,2})$/;
    next unless ($y && $m && $d && $y == $year);

    my $iso = sprintf("%04d-%02d-%02d", $y, $m, $d);
    my $desc = $h->{keterangan} || $h->{description} || $h->{holiday_name} || '';
    $desc .= " (cuti bersama)" if $h->{is_cuti};
    # DBD::Pg menyimpan string byte sebagai Latin-1; dekode dulu agar UTF-8 benar.
    $desc = Encode::decode('UTF-8', $desc) unless utf8::is_utf8($desc);

    $sth->execute($iso, $desc) || $form->dberror;
    $count++;
  }
  $sth->finish;
  $dbh->disconnect;

  $form->error("Tidak ada data hari libur $year di internet") unless $count;

  return $count;
}


sub update_attendance_detail {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect_noauto($myconfig);

  my $update = $dbh->prepare(qq|UPDATE employee_attendance
                                SET hadir = ?, absen = ?, keterangan = ?,
                                    piket = ?, lembur = ?, lainnya = ?, keterangan_lembur = ?,
                                    entered_by = ?, updated_at = now()
                                WHERE employee_id = ? AND attdate = ?|)
    || $form->dberror;

  my $entered_by = $form->{login};

  my $today = $form->datetonum($myconfig, $form->current_date($myconfig));
  my $iso_today = substr($today, 0, 4)."-".substr($today, 4, 2)."-".substr($today, 6, 2);

  my $i = 0;
  while (defined $form->{"rekap_emp_" . ($i + 1)}) {
    $i++;
    my $emp_id = $form->{"rekap_emp_$i"};
    my $attdate = $form->{"rekap_date_$i"};
    next unless $emp_id =~ /^\d+$/;
    if ($attdate !~ /^\d{4}-\d{2}-\d{2}$/) {
      my $num = $form->datetonum($myconfig, $attdate);
      next unless $num =~ /^\d{8}$/;
      $attdate = substr($num, 0, 4) . "-" . substr($num, 4, 2) . "-" . substr($num, 6, 2);
    }

    my $absen = ($form->{"rekap_absen_$i"}) ? 1 : 0;
    my $piket = ($form->{"rekap_piket_$i"}) ? 1 : 0;
    my $lembur = ($form->{"rekap_lembur_$i"}) ? 1 : 0;
    my $lainnya = ($form->{"rekap_lainnya_$i"}) ? 1 : 0;

    # Hadir otomatis (tidak diinput): hari kerja yang sudah berjalan,
    # lalu mengikuti aturan di bawah.
    my ($dow) = $dbh->selectrow_array(qq|SELECT extract(dow FROM CAST(? AS date))|, undef, $attdate);
    my $hadir = ($attdate le $iso_today && $dow != 0) ? 1 : 0;

    # Aturan sama dengan halaman Input Absensi.
    if ($absen) {
      $hadir = 0;
      $piket = 0;
      $lembur = 0;
    } elsif ($piket) {
      $hadir = 0;
      $lembur = 0;
    } else {
      $hadir = 1 if $lembur;
    }

    # Satu kolom keterangan di halaman rekap: isinya disimpan sesuai
    # checkbox yang dicentang (Absen/Piket atau Lembur, bisa keduanya).
    my $keterangan = $form->{"rekap_keterangan_$i"};
    $keterangan = "" unless defined $keterangan;

    my $keterangan_absen = ($absen || $piket || $lainnya) ? $keterangan : "";
    my $keterangan_lembur = ($lembur) ? $keterangan : "";

    $update->execute($hadir, $absen, $keterangan_absen, $piket, $lembur, $lainnya, $keterangan_lembur, $entered_by, $emp_id, $attdate)
      || $form->dberror;
  }

  $dbh->commit;
  $dbh->disconnect;
}


sub delete_attendance_detail {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect_noauto($myconfig);

  my $delete = $dbh->prepare(qq|DELETE FROM employee_attendance
                                 WHERE employee_id = ? AND attdate = ?|)
    || $form->dberror;

  my $deleted = 0;
  my $i = 0;
  while (defined $form->{"rekap_emp_" . ($i + 1)}) {
    $i++;
    next unless $form->{"rekap_delete_$i"};
    my $emp_id = $form->{"rekap_emp_$i"};
    next unless $emp_id =~ /^\d+$/;
    my $attdate = $form->{"rekap_date_$i"};
    if ($attdate !~ /^\d{4}-\d{2}-\d{2}$/) {
      my $num = $form->datetonum($myconfig, $attdate);
      next unless $num =~ /^\d{8}$/;
      $attdate = substr($num, 0, 4) . "-" . substr($num, 4, 2) . "-" . substr($num, 6, 2);
    }

    $delete->execute($emp_id, $attdate) || $form->dberror;
    $deleted += $delete->rows;
  }

  $dbh->commit;
  $dbh->disconnect;

  $deleted;
}


sub attendance_report {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  # daftar karyawan untuk filter
  my $query = qq|SELECT id, name, employeenumber
                 FROM employee
                 WHERE karyawan = true
                 ORDER BY name, id|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_employee} }, $ref;
  }
  $sth->finish;

  # isi rekap hanya saat laporan diminta
  if ($form->{report}) {

    my $datefrom = $form->datetonum($myconfig, $form->{transdatefrom});
    my $dateto   = $form->datetonum($myconfig, $form->{transdateto});

    my $isofrom = ($datefrom =~ /^\d{8}$/) ? substr($datefrom, 0, 4)."-".substr($datefrom, 4, 2)."-".substr($datefrom, 6, 2) : undef;
    my $isoteto = ($dateto =~ /^\d{8}$/) ? substr($dateto, 0, 4)."-".substr($dateto, 4, 2)."-".substr($dateto, 6, 2) : undef;

    if ($isofrom && $isoteto) {

      my @args = ($isofrom, $isoteto);
      my $where = "";
      my $empfilter;

      if ($form->{employee} && $form->{employee} =~ /--(\d+)$/) {
        $empfilter = $1;
        $where = "AND a.employee_id = ?";
        push @args, $empfilter;
      }

      my $order_by = "a.attdate, e.name, e.id";
      my $dir = (($form->{direction} || 'ASC') eq 'DESC') ? 'DESC' : 'ASC';
      if (($form->{sort} || '') eq 'name') {
        $order_by = "e.name $dir, a.attdate, e.id";
      } elsif (($form->{sort} || '') eq 'date') {
        $order_by = "a.attdate $dir, e.name, e.id";
      } elsif (($form->{sort} || '') eq 'hari') {
        $order_by = "extract(dow from a.attdate) $dir, a.attdate, e.name, e.id";
      }

      $query = qq|SELECT a.attdate,
                          CASE WHEN a.hadir THEN 1 ELSE 0 END AS hadir,
                          CASE WHEN a.absen THEN 1 ELSE 0 END AS absen,
                          CASE WHEN a.piket THEN 1 ELSE 0 END AS piket,
                          CASE WHEN a.lembur THEN 1 ELSE 0 END AS lembur,
                          CASE WHEN a.lainnya THEN 1 ELSE 0 END AS lainnya,
                          a.keterangan, a.keterangan_lembur, a.entered_by,
                          e.id AS employee_id, e.name, e.employeenumber
                   FROM employee_attendance a
                   JOIN employee e ON e.id = a.employee_id
                   WHERE a.attdate BETWEEN ? AND ?
                   AND e.karyawan = true
                   $where
                   ORDER BY $order_by|;
      $sth = $dbh->prepare($query);
      $sth->execute(@args) || $form->dberror($query);

      while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
        push @{ $form->{attendance} }, $ref;
        $form->{total_records}++;
        $form->{total_absen}++ if $ref->{absen};
        $form->{total_piket}++ if $ref->{piket};
        $form->{total_lembur}++ if $ref->{lembur};
        $form->{total_lainnya}++ if $ref->{lainnya};
        # Absen dan Lembur punya nilai terpisah dan tidak mengurangi
        # Hadir; Piket mengurangi Hadir.
        $form->{total_hadir}++ if (($ref->{hadir} || $ref->{absen}) && !$ref->{piket});
      }
      $sth->finish;
    }

    $self->attendance_summary($myconfig, $form);
  }

  $dbh->disconnect;
}


sub attendance_summary {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $datefrom = $form->datetonum($myconfig, $form->{transdatefrom});
  my $dateto   = $form->datetonum($myconfig, $form->{transdateto});

  my $isofrom = ($datefrom =~ /^\d{8}$/) ? substr($datefrom, 0, 4)."-".substr($datefrom, 4, 2)."-".substr($datefrom, 6, 2) : undef;
  my $isoteto = ($dateto =~ /^\d{8}$/) ? substr($dateto, 0, 4)."-".substr($dateto, 4, 2)."-".substr($dateto, 6, 2) : undef;

  if ($isofrom && $isoteto) {

    my $today = $form->datetonum($myconfig, $form->current_date($myconfig));
    my $iso_today = substr($today, 0, 4)."-".substr($today, 4, 2)."-".substr($today, 6, 2);

    # Hadir otomatis mengikuti hari berjalan: hanya hari kerja (Senin-Sabtu,
    # Minggu libur) yang sudah lewat dalam periode.
    my $iso_until = ($today < $dateto) ? $iso_today : $isoteto;
    my ($elapsed_days) = $dbh->selectrow_array(
      qq|SELECT count(*)
          FROM generate_series(CAST(? AS date), CAST(? AS date), interval '1 day') d
          WHERE extract(dow FROM d) <> 0|,
      undef, $isofrom, $iso_until);

    my @args = ($iso_today, $isofrom, $isoteto);
    my $where = "";

    if ($form->{employee} && $form->{employee} =~ /--(\d+)$/) {
      $where = "AND e.id = ?";
      push @args, $1;
    }

    # Format tanggal keterangan absensi mengikuti preferensi (mis. mm-dd-yy),
    # tetapi tahun selalu lengkap seperti tampilan periode absensi:
    # ubah pola dateformat menjadi pola to_char PostgreSQL.
    my $pg_dateformat = 'YYYY-MM-DD';
    if (($myconfig->{dateformat} || '') =~ /^(yy|mm|dd)/) {
      my $first = $1;
      my $spc = $myconfig->{dateformat};
      $spc =~ s/\w//g;
      $spc = substr($spc, 0, 1);
      $spc = '-' if ($spc ne '' && $spc !~ m{^[-\./]$});
      my @parts = ($first eq 'mm') ? ('MM', 'DD', 'YYYY')
                : ($first eq 'dd') ? ('DD', 'MM', 'YYYY')
                :                    ('YYYY', 'MM', 'DD');
      $pg_dateformat = join($spc, @parts);
    }

    # Keterangan per kategori dengan format sama: tanggal preferensi, koma,
    # nama hari, lalu keterangan persis dari input. Satu baris per hari.
    my $day_case = qq|CASE extract(dow FROM a.attdate) WHEN 0 THEN 'Minggu' WHEN 1 THEN 'Senin' WHEN 2 THEN 'Selasa' WHEN 3 THEN 'Rabu' WHEN 4 THEN 'Kamis' WHEN 5 THEN 'Jumat' ELSE 'Sabtu' END|;
    my $ket_agg = sub {
      my ($flag, $col) = @_;
      return qq|COALESCE(string_agg(CASE WHEN a.attdate IS NOT NULL AND a.$flag AND a.$col IS NOT NULL AND btrim(a.$col) <> '' THEN concat(to_char(a.attdate, '$pg_dateformat'), ', ', $day_case, ' ', a.$col) END, chr(10) ORDER BY a.attdate), '')|;
    };
    my $piket_ket   = $ket_agg->('piket', 'keterangan');
    my $lembur_ket  = $ket_agg->('lembur', 'keterangan_lembur');
    my $absen_ket   = $ket_agg->('absen', 'keterangan');
    my $lainnya_ket = $ket_agg->('lainnya', 'keterangan');

    # Hadir = hari kerja yang berjalan - hari bertanda Piket atau tidak
    # Hadir (selain Absen). Absen tidak mengurangi Hadir/hari kerja:
    # jumlah Absen ditampilkan terpisah dan potongannya dihitung di
    # Payroll. Lembur juga punya nilai terpisah dan tidak mengurangi Hadir.
    my $query = qq|SELECT e.id, e.name, e.employeenumber,
                          COALESCE(SUM(CASE WHEN a.attdate IS NOT NULL AND a.piket THEN 1 ELSE 0 END), 0) AS piket,
                          $piket_ket AS piket_keterangan,
                          COALESCE(SUM(CASE WHEN a.attdate IS NOT NULL AND a.lembur THEN 1 ELSE 0 END), 0) AS lembur,
                          $lembur_ket AS lembur_keterangan,
                          COALESCE(SUM(CASE WHEN a.attdate IS NOT NULL AND a.absen THEN 1 ELSE 0 END), 0) AS absen,
                          $absen_ket AS absen_keterangan,
                          COALESCE(SUM(CASE WHEN a.attdate IS NOT NULL AND a.lainnya THEN 1 ELSE 0 END), 0) AS lainnya,
                          $lainnya_ket AS lainnya_keterangan,
                          COALESCE(SUM(CASE WHEN a.attdate IS NOT NULL AND a.attdate <= CAST(? AS date)
                                             AND extract(dow FROM a.attdate) <> 0
                                             AND NOT a.absen
                                             AND (a.piket OR NOT a.hadir) THEN 1 ELSE 0 END), 0) AS tidak_hadir
                   FROM employee e
                   LEFT JOIN employee_attendance a
                          ON a.employee_id = e.id
                         AND a.attdate BETWEEN CAST(? AS date) AND CAST(? AS date)
                   WHERE e.karyawan = true
                   $where
                   GROUP BY e.id, e.name, e.employeenumber
                   ORDER BY e.name, e.id|;
    my $sth = $dbh->prepare($query);
    $sth->execute(@args) || $form->dberror($query);

    while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
      $ref->{hadir} = $elapsed_days - $ref->{tidak_hadir};
      $ref->{hadir} = 0 if $ref->{hadir} < 0;
      push @{ $form->{attendance_summary} }, $ref;
    }
    $sth->finish;
  }

  $dbh->disconnect;
}


sub payroll_links {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);
  
  $form->remove_locks($myconfig, $dbh) unless $form->{skiplock};
  
  my @var;

  my @df = qw(closedto revtrans company precision namesbynumber referenceurl);
  my %defaults = $form->get_defaults($dbh, \@df);
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
  
  my $sortorder = "name";
  $sortorder = "employeenumber" if $form->{namesbynumber};

  my $query = qq|SELECT *
                 FROM employee
                 WHERE id IN (SELECT employee_id FROM employeewage)
                 AND enddate IS NULL
		 ORDER BY $sortorder|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_employee} }, $ref;
  }
  $sth->finish;

  $form->{datepaid} = $form->{transdate} = $form->current_date($myconfig);

  if ($form->{id} *= 1) {
    $query = qq|SELECT a.*, e.name AS employee, e.payperiod,
                d.description AS department,
		c1.accno AS ap_accno, c1.description AS ap_accno_description,
		t1.description AS ap_accno_translation,
		c2.accno AS payment_accno, c2.description AS payment_accno_description,
		t2.description AS payment_accno_translation,
		pm.description AS paymentmethod, e.paymentmethod_id
                FROM ap a
		JOIN employee e ON (e.id = a.vendor_id)
		LEFT JOIN department d ON (d.id = a.department_id)
		LEFT JOIN chart c1 ON (c1.id = e.apid)
		LEFT JOIN translation t1 ON (t1.trans_id = c1.id AND t1.language_code = '$myconfig->{countrycode}')
		LEFT JOIN chart c2 ON (c2.id = e.paymentid)
		LEFT JOIN translation t2 ON (t2.trans_id = c2.id AND t2.language_code = '$myconfig->{countrycode}')
		LEFT JOIN paymentmethod pm ON (pm.id = e.paymentmethod_id)
		WHERE a.id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
    $ref = $sth->fetchrow_hashref(NAME_lc);
    delete $ref->{id};

    # projectnumber
    $query = qq~SELECT p.projectnumber || '--' || p.id
                FROM project p
                JOIN acc_trans a ON (a.project_id = p.id)
                WHERE a.trans_id = $form->{id}~;
    ($form->{project}) = $dbh->selectrow_array($query);

    for (qw(ap payment)) {
      $ref->{$_} = qq|$ref->{"${_}_accno"}--$ref->{"${_}_accno_description"}|;
      $ref->{$_} = qq|$ref->{"${_}_accno"}--$ref->{"${_}_accno_description"}| if $ref->{"${_}_accno_translation"};
    }
    
    for (qw(paymentmethod department)) {
      $ref->{$_} = qq|$ref->{$_}--$ref->{"${_}_id"}|;
    }
    
    $ref->{employee} = qq|$ref->{employee}--$ref->{vendor_id}|;
    
    for (keys %$ref) { $form->{$_} = $ref->{$_} }
    $sth->finish;
    
    # ap
    $query = qq|SELECT c.accno, c.description, t.description AS translation
                FROM acc_trans ac
		JOIN chart c ON (c.id = ac.chart_id)
		LEFT JOIN translation t ON (t.trans_id = c.id AND t.language_code = '$myconfig->{countrycode}')
		WHERE c.link = 'AP'
		AND ac.trans_id = $form->{id}|;
    (@var) = $dbh->selectrow_array($query);
    if (@var) {
      $form->{ap} = qq|$var[0]--$var[1]|;
      $form->{ap} = qq|$var[0]--$var[2]| if $var[2];
    }
    
    # payment
    $query = qq|SELECT ac.source, ac.memo, c.accno, c.description,
                t.description AS translation,
		pm.id AS pmid, pm.description AS paymentmethod
                FROM acc_trans ac
		JOIN chart c ON (c.id = ac.chart_id)
		LEFT JOIN translation t ON (t.trans_id = c.id AND t.language_code = '$myconfig->{countrycode}')
		JOIN payment p ON (p.trans_id = ac.trans_id and p.id = ac.id)
		LEFT JOIN paymentmethod pm ON (pm.id = p.paymentmethod_id)
		WHERE c.link LIKE '%AP_paid%'
		AND ac.trans_id = $form->{id}|;
    (@var) = $dbh->selectrow_array($query);
    if (@var) {
      $form->{source} = $var[0];
      $form->{memo} = $var[1];
      $form->{payment} = qq|$var[2]--$var[3]|;
      $form->{payment} = qq|$var[2]--$var[4]| if $var[4];
      $form->{paymentmethod} = qq|$var[6]--$var[5]|;
    }
    
    my %wage;
    
    # all wages for employee
    $query = qq|SELECT w.*
                FROM wage w
                JOIN employeewage ew ON (ew.wage_id = w.id)
		WHERE ew.employee_id = $form->{vendor_id}
		ORDER BY ew.id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    $i = 0;
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      $i++;
      $form->{"wage_$i"} = $ref->{description};
      $form->{"wage_id_$i"} = $ref->{id};
      $form->{"amount_$i"} = $ref->{amount};
      $wage{$ref->{id}} = $i;
    }
    $sth->finish;
    $form->{wage_rows} = $i;
    
    # wages and deductions
    $query = qq|SELECT pt.*, w.description AS wage, d.description AS deduction
                FROM pay_trans pt
		LEFT JOIN wage w ON (w.id = pt.id)
		LEFT JOIN deduction d ON (d.id = pt.id)
		WHERE pt.trans_id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    my $i = 0;
    my $j = 0;
    
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      if ($ref->{wage}) {
	for (qw(qty amount)) { $form->{"${_}_$wage{$ref->{id}}"} = $ref->{$_} }
      }
      if ($ref->{deduction}) {
	$j++;
	$form->{"deduction_$j"} = $ref->{deduction};
	$form->{"deduction_id_$j"} = $ref->{id};
      }
    }
    $sth->finish;
    $form->{deduction_rows} = $j;

    # payrates
    $query = qq|SELECT *
                FROM payrate
		WHERE trans_id = $form->{vendor_id}
		ORDER BY id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    $i = 0;
    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      $i++;
      for (qw(rate above)) { $form->{"${_}_$i"} = $ref->{$_} }
    }
    $sth->finish;
    $form->{payrate_rows} = $i;

    $form->all_references($dbh);

    $form->create_lock($myconfig, $dbh, $form->{id}, 'hr') unless $form->{skiplock};
    
  }
 
  $query = qq|SELECT c.accno, c.description, l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link = 'AP'
              AND c.closed = '0'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{all_ap} }, $ref;
  }
  $sth->finish;
 
  $query = qq|SELECT c.accno, c.description, l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.link LIKE '%AP_paid%'
              AND c.closed = '0'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{all_payment} }, $ref;
  }
  $sth->finish;
  
  $query = qq|SELECT *
              FROM paymentmethod
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_paymentmethod} }, $ref;
  }
  $sth->finish;

  $form->get_peripherals($dbh);

  $form->all_languages($myconfig, $dbh);
  
  $form->all_projects($myconfig, $dbh);
  
  $form->all_departments($myconfig, $dbh, 'vendor');

  $dbh->disconnect;

}


sub search_payroll {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect($myconfig);
  
  my %defaults = $form->get_defaults($dbh, \@{['namesbynumber']});
  
  my $sortorder = "name";
  if ($defaults{namesbynumber}) {
    $sortorder = "employeenumber";
  }

  my $query = qq|SELECT id, name, employeenumber
                 FROM employee
                 WHERE id IN (SELECT employee_id FROM employeewage)
		 ORDER BY $sortorder|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_employee} }, $ref;
  }
  $sth->finish;
  
  $query = qq|SELECT *
              FROM paymentmethod
	      ORDER BY rn|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_paymentmethod} }, $ref;
  }
  $sth->finish;

  $form->all_projects($myconfig, $dbh);
  
  $form->all_departments($myconfig, $dbh, 'vendor');

  $dbh->disconnect;

}



sub payroll_transactions {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['company', 'precision']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $where = "1 = 1";
  my $acwhere = "1 = 1";
  
  $form->{sort} ||= "employee";

  my $id;
 
  $form->report_level($myconfig, $dbh);
  
  if ($form->{employee}) {
    (undef, $id) = split /--/, $form->{employee};
    $where .= qq|
                AND v.id = $id|;
  }
  
  if ($form->{department}) {
    (undef, $id) = split /--/, $form->{department};
    $where .= qq|
                AND a.department_id = $id|;
  }
  if ($form->{paymentmethod}) {
    (undef, $id) = split /--/, $form->{paymentmethod};
    $where .= qq|
                AND a.paymentmethod_id = $id|;
  }

  unless ($form->{transdatefrom} || $form->{transdateto}) {
    ($form->{transdatefrom}, $form->{transdateto}) = $form->from_to($form->{year}, $form->{month}, $form->{interval}) if $form->{year} && $form->{month};
  }
  
  $where .= " AND a.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
  $where .= " AND a.transdate <= '$form->{transdateto}'" if $form->{transdateto};
  
  my $query = qq|SELECT DISTINCT v.name AS employee,
                 a.transdate, a.invnumber, a.vendor_id, a.id, a.amount, a.paid
                 FROM pay_trans pt
		 JOIN ap a ON (a.id = pt.trans_id)
		 JOIN vendor v ON (v.id = a.vendor_id)
		 WHERE $where|;

  my @sf = qw(employee);
  my %ordinal = $form->ordinal_order($dbh, $query);
  $query .= qq| ORDER BY | .$form->sort_order(\@sf, \%ordinal);

  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  # project ?
  (undef, $id) = split /--/, $form->{projectnumber};
  $query = qq|SELECT trans_id
	      FROM acc_trans
	      WHERE project_id = $id
	      AND trans_id = ?|;
  my $pth = $dbh->prepare($query);

  # gl
  $query = qq|SELECT reference
              FROM gl
	      WHERE id = ?|;
  my $gth = $dbh->prepare($query);
	      
  # wages / deductions
  $query = qq|SELECT *
              FROM pay_trans
	      WHERE trans_id = ?|;
  my $wth = $dbh->prepare($query);

  # Potongan absensi tidak disimpan di pay_trans, hanya baris AP-nya di
  # acc_trans dengan memo 'Absensi'/'Absen' (lihat post_transaction). Tanda
  # amount bisa debit (+) atau kredit (-) tergantung posting, jadi pakai
  # nilai absolut lalu tampilkan minus seperti kolom potongan lainnya.
  $query = qq|SELECT SUM(ABS(amount))
              FROM acc_trans
              WHERE trans_id = ? AND memo IN ('Absensi', 'Absen')|;
  my $ath = $dbh->prepare($query) || $form->dberror($query);

  my $ok;
  my $ref;

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ok = 0;
    $wth->execute($ref->{id});

    while ($dref = $wth->fetchrow_hashref(NAME_lc)) {
      $ref->{glid} = $dref->{glid};
      if ($ref->{$dref->{id}} = $form->round_amount($dref->{amount} * $dref->{qty}, $form->{precision})) {
	$form->{$dref->{id}} = 1;
	$ok = 1;
      }
    }
    $wth->finish;

    $ath->execute($ref->{id});
    my ($absensi) = $ath->fetchrow_array;
    if ($absensi) {
      $ref->{absensi} = $form->round_amount($absensi * -1, $form->{precision});
      $form->{absensi} = 1;
    }
    $ath->finish;
    
    if ($ref->{glid}) {
      $gth->execute($ref->{glid});
      ($ref->{reference}) = $gth->fetchrow_array;
      $gth->finish;
    }

    if ($form->{projectnumber}) {
      $pth->execute($ref->{id});
      $ok = $pth->fetchrow_array;
      $pth->finish;
    }
    
    push @{ $form->{transactions} }, $ref if $ok;
    
  }
  $sth->finish;

  for (qw(wage deduction)) {
    $query = qq|SELECT id, description
		FROM $_
		ORDER BY 2|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{"all_$_"} }, $ref if $form->{$ref->{id}};
    }
    $sth->finish;
  }

  # Absensi bukan baris tabel deduction, jadi kolomnya ditambahkan manual
  # bila ada transaksi yang memiliki potongan absensi.
  push @{ $form->{all_deduction} }, { id => 'absensi', description => 'Absen' } if $form->{absensi};

  # daftar printer untuk pilihan media cetak
  $form->get_peripherals($dbh);

  $dbh->disconnect;

}


# Rekap payslip: satu baris per transaksi payroll dengan qty dan nominal
# Hadir/Lembur/Piket dari baris upah, serta Absen dari potongan absensi.
sub payroll_recap {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'precision']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  # Mata uang bawaan dataset (baris pertama tabel curr), sama dengan yang
  # dipakai saat transaksi diposting.
  ($form->{currency}) = $dbh->selectrow_array(qq|SELECT curr FROM curr ORDER BY rn|);

  my $where = "1 = 1";
  my $id;

  if ($form->{employee}) {
    (undef, $id) = split /--/, $form->{employee};
    $where .= qq| AND v.id = $id|;
  }
  if ($form->{department}) {
    (undef, $id) = split /--/, $form->{department};
    $where .= qq| AND a.department_id = $id|;
  }
  if ($form->{paymentmethod}) {
    (undef, $id) = split /--/, $form->{paymentmethod};
    $where .= qq| AND a.paymentmethod_id = $id|;
  }

  unless ($form->{transdatefrom} || $form->{transdateto}) {
    ($form->{transdatefrom}, $form->{transdateto}) = $form->from_to($form->{year}, $form->{month}, $form->{interval}) if $form->{year} && $form->{month};
  }

  $where .= " AND a.transdate >= '$form->{transdatefrom}'" if $form->{transdatefrom};
  $where .= " AND a.transdate <= '$form->{transdateto}'" if $form->{transdateto};

  my $query = qq|SELECT a.id, a.transdate, a.invnumber, v.name AS employee
                 FROM ap a
                 JOIN vendor v ON (v.id = a.vendor_id)
                 WHERE $where
                   AND EXISTS (SELECT 1 FROM pay_trans pt WHERE pt.trans_id = a.id)
                 ORDER BY v.name, a.transdate, a.id|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  $query = qq|SELECT pt.qty, pt.amount,
                     w.description AS wage, d.description AS deduction
              FROM pay_trans pt
              LEFT JOIN wage w ON (w.id = pt.id)
              LEFT JOIN deduction d ON (d.id = pt.id)
              WHERE pt.trans_id = ?|;
  my $pth = $dbh->prepare($query) || $form->dberror($query);

  # Potongan absensi tidak disimpan di pay_trans, hanya baris AP-nya di
  # acc_trans dengan memo 'Absensi'/'Absen'. Tanda amount bisa debit (+)
  # atau kredit (-) tergantung posting, jadi pakai nilai absolut.
  $query = qq|SELECT SUM(ABS(amount))
              FROM acc_trans
              WHERE trans_id = ? AND memo IN ('Absensi', 'Absen')|;
  my $ath = $dbh->prepare($query) || $form->dberror($query);

  my %total;
  my %label;
  my $ref;

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    my %row = (employee => $ref->{employee},
               transdate => $ref->{transdate},
               invnumber => $ref->{invnumber});
    my $rate = 0;

    $pth->execute($ref->{id});
    while (my $dref = $pth->fetchrow_hashref(NAME_lc)) {
      my $description = $dref->{wage} || $dref->{deduction} || '';
      my $qty = $dref->{qty} || 0;
      my $amount = $dref->{amount} || 0;
      my $nominal = $form->round_amount($qty * $amount, $form->{precision});

      if ($description =~ /gaj(i|ih)\s*pokok/i) {
        $row{hadir_qty} += $qty;
        $row{hadir_amount} += $nominal;
        $rate = $amount if $amount;
        # Label kolom mengikuti nama wage, tanpa akhiran tarif (" - 100").
        my $name = $dref->{wage} || $description;
        $name =~ s/\s*-\s*[\d.,]+$//;
        $label{hadir} ||= $name;
      } elsif ($description =~ /lembur/i) {
        $row{lembur_qty} += $qty;
        $row{lembur_amount} += $nominal;
        $label{lembur} ||= $dref->{wage} || $description;
      } elsif ($description =~ /piket/i) {
        $row{piket_qty} += $qty;
        $row{piket_amount} += $nominal;
        $label{piket} ||= $dref->{wage} || $description;
      }
    }
    $pth->finish;

    $ath->execute($ref->{id});
    ($row{absen_amount}) = $ath->fetchrow_array;
    $ath->finish;
    $row{absen_amount} ||= 0;
    $rate ||= ($row{hadir_qty}) ? $row{hadir_amount} / $row{hadir_qty} : 0;
    $row{absen_qty} = $form->round_amount($row{absen_amount} / $rate, 0) if $rate;

    for (qw(hadir_qty lembur_qty piket_qty absen_qty hadir_amount lembur_amount piket_amount absen_amount)) {
      $row{$_} ||= 0;
      $total{$_} += $row{$_};
    }

    for (qw(hadir_qty lembur_qty piket_qty absen_qty)) {
      $row{$_} = $form->format_amount($myconfig, $row{$_}, '', '0');
    }
    for (qw(hadir_amount lembur_amount piket_amount)) {
      $row{$_} = $form->format_amount($myconfig, $row{$_}, 0, '0');
    }
    # Potongan absensi ditampilkan minus (mengurangi gaji), qty tetap positif.
    $row{absen_amount} = $form->format_amount($myconfig, $row{absen_amount} * -1, 0, '0');

    # Template engine iterates parallel arrays: satu penanda per baris di
    # @recap, nilai tiap kolom di @recap_<kolom> dengan index yang sama.
    push @{ $form->{recap} }, 1;
    for (qw(employee hadir_qty hadir_amount lembur_qty lembur_amount piket_qty piket_amount absen_qty absen_amount transdate)) {
      push @{ $form->{"recap_$_"} }, $row{$_};
    }
  }
  $sth->finish;

  my $h_hadir = $label{hadir} || 'Hadir';
  my $h_lembur = $label{lembur} || 'Lembur';
  my $h_piket = $label{piket} || 'Piket';
  my $h_absen = 'Absen';

  # Label menempel pada tiap baris karyawan (satu baris per karyawan). Di
  # dalam <%foreach%> template engine hanya membaca array sejajar dengan
  # @recap, jadi label disimpan per index; versi skalar dipakai baris Total.
  $form->{label_hadir} = $h_hadir;
  $form->{label_lembur} = $h_lembur;
  $form->{label_piket} = $h_piket;
  $form->{label_absen} = $h_absen;

  for my $i (0 .. $#{ $form->{recap} }) {
    $form->{h_hadir}[$i] = $h_hadir;
    $form->{h_lembur}[$i] = $h_lembur;
    $form->{h_piket}[$i] = $h_piket;
    $form->{h_absen}[$i] = $h_absen;
  }

  for (qw(hadir_qty lembur_qty piket_qty absen_qty)) {
    $form->{"total_$_"} = $form->format_amount($myconfig, $total{$_}, '', '0');
  }
  for (qw(hadir_amount lembur_amount piket_amount)) {
    $form->{"total_$_"} = $form->format_amount($myconfig, $total{$_}, 0, '0');
  }
  $form->{total_absen_amount} = $form->format_amount($myconfig, $total{absen_amount} * -1, 0, '0');

  $dbh->disconnect;

}


sub payslip_details {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my $query;
  my $sth;
  my $ref;
  my $id;
  
  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'tel', 'fax', 'companyemail', 'companywebsite', 'businessnumber', 'precision', 'referenceurl']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  %defaults = $form->get_defaults($dbh, \@{['printer_%']});
  
  # mata uang bawaan dataset untuk tampilan nominal
  ($form->{currency}) = $dbh->selectrow_array(qq|SELECT curr FROM curr ORDER BY rn|);
  
  (undef, $id) = split /--/, $form->{employee};

  if ($id *= 1) {
    $query = qq|SELECT e.*,
                ad.address1, ad.address2, ad.city,
                ad.state, ad.zipcode, ad.country,
		bk.name AS employeebankname, bk.iban AS employeebankiban,
                bk.bic AS employeebankbic,
                bk.membernumber AS employeebankmembernumber,
                bk.clearingnumber AS employeebankclearingnumber,
		ad1.address1 AS employeebankaddress1,
		ad1.address2 AS employeebankaddress2,
		ad1.city AS employeebankcity,
		ad1.state AS employeebankstate,
		ad1.zipcode AS employeebankzipcode,
		ad1.country AS employeebankcountry
                FROM employee e
		LEFT JOIN address ad ON (e.id = ad.trans_id)

		LEFT JOIN bank bk ON (bk.id = e.id)
		LEFT JOIN address ad1 ON (bk.address_id = ad1.id)

                WHERE e.id = $id|;

    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    $ref->{employeelogin} = $ref->{login};
    delete $ref->{login};
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  }

  (undef, $id) = split /--/, $form->{paymentmethod};
  if ($id *= 1) {
    $query = qq|SELECT fee, roundchange
                FROM paymentmethod
                WHERE id = $id|;

    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  }

  ($id) = split /--/, $form->{payment};

  if ($id *= 1) {
    $query = qq|SELECT
		c2.accno AS payment, c2.description AS payment_description,
		tr2.description AS payment_translation,
		bk.name AS bankname, bk.iban, bk.bic, bk.dcn, bk.rvc,
                bk.membernumber, bk.clearingnumber,
		ad1.address1 AS bankaddress1,
		ad1.address2 AS bankaddress2,
		ad1.city AS bankcity,
		ad1.state AS bankstate,
		ad1.zipcode AS bankzipcode,
		ad1.country AS bankcountry
                FROM chart c2
                LEFT JOIN bank bk ON (bk.id = c2.id)
		LEFT JOIN address ad1 ON (bk.id = ad1.trans_id)
		LEFT JOIN translation tr2 ON (tr2.trans_id = c2.id AND tr2.language_code = '$myconfig->{countrycode}')
                WHERE c2.accno = '$id'|;

    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  }


  ($id) = split /--/, $form->{ap};

  if ($id *= 1) {
    $query = qq|SELECT
		c1.accno AS ap, c1.description AS ap_description,
		tr1.description AS ap_translation
                FROM chart c1
		LEFT JOIN translation tr1 ON (tr1.trans_id = c1.id AND tr1.language_code = '$myconfig->{countrycode}')
                WHERE c1.accno = '$id'|;

    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  }

  $dbh->disconnect;

}


sub post_transaction {
  my ($self, $myconfig, $form) = @_;
  
  my $dbh = $form->dbconnect_noauto($myconfig);
  my $ap = new Form;
  my $gl = new Form;
  
  my %defaults = $form->get_defaults($dbh, \@{['expense_accno_id']});
  
  my $query;
  my $sth;
  my $ref;
  my $user_id;

  $query = qq|SELECT *
              FROM wage
	      WHERE id = ?|;
  my $wth = $dbh->prepare($query) || $form->dberror($query);

  $query = qq|SELECT *
              FROM deduction
	      WHERE id = ?|;
  my $dth = $dbh->prepare($query) || $form->dberror($query);

  $query = qq|INSERT INTO pay_trans (trans_id, id, qty, amount)
              VALUES (?,?,?,?)|;
  my $pth = $dbh->prepare($query) || $form->dberror($query);
	      
  $query = qq|SELECT curr
              FROM curr
	      ORDER BY rn|;
  ($ap->{currency}) = $dbh->selectrow_array($query);
  
  $query = qq|SELECT accno
              FROM chart
	      WHERE id = ?|;
  my $cth = $dbh->prepare($query) || $form->dberror($query);

  my ($employee, $employee_id) = split /--/, $form->{employee};

  $cth->execute($defaults{expense_accno_id});
  my ($expense_accno) = $cth->fetchrow_array;
  $cth->finish;
  
  $query = qq|SELECT id
              FROM vendor
	      WHERE id = $employee_id|;

  if (! $dbh->selectrow_array($query)) {
    $query = qq|SELECT *
                FROM employee
		WHERE id = $employee_id|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    $ref = $sth->fetchrow_hashref(NAME_lc);

    (undef, $user_id) = $form->get_employee($dbh);
    my $vendornumber = $form->update_defaults($myconfig, 'vendornumber');
    
    $query = qq|INSERT INTO vendor (id, name, phone,
                fax, email, notes,
		vendornumber, employee_id, curr,
		startdate, enddate, arap_accno_id,
		payment_accno_id, paymentmethod_id)
                VALUES (
                $employee_id, |
                .$dbh->quote($employee).qq|, '$ref->{workphone}',
		'$ref->{workfax}', '$ref->{email}', '$ref->{notes}', |
		.$dbh->quote($vendornumber).qq|, $user_id, '$ap->{currency}',|
		.$form->dbquote($ref->{startdate}, SQL_DATE).qq|, |
		.$form->dbquote($ref->{enddate}, SQL_DATE).qq|, |
		.$dbh->quote($ref->{apid}).qq|, |
		.$dbh->quote($ref->{paymentid}).qq|, |
		.$dbh->quote($ref->{paymentmethod_id}).qq|)|;
    $dbh->do($query) || $form->dberror($query);

    $query = qq|INSERT INTO contact (trans_id, typeofcontact,
                phone, fax, mobile, email)
                VALUES ($employee_id, 'person',
		'$ref->{workphone}', '$ref->{workfax}', '$ref->{workmobile}',
		'$ref->{email}')|;
    $dbh->do($query) || $form->dberror($query);

    $sth->finish;
  }
  
  if ($form->{id} *= 1) {
    $query = qq|SELECT pt.glid, g.reference
		FROM pay_trans pt
		JOIN ap a ON (a.id = pt.trans_id)
		JOIN gl g ON (g.id = pt.glid)
		WHERE pt.trans_id = $form->{id}|;
    ($gl->{id}, $gl->{reference}) = $dbh->selectrow_array($query);

    $query = qq|DELETE FROM pay_trans
                WHERE trans_id = $form->{id}|;
    $dbh->do($query) || $form->dberror($query);
  }

  delete $form->{invnumber} if $form->{postasnew};
  for (qw(login id invnumber department transdate description language_code)) { $ap->{$_} = $form->{$_} }

  $ap->{vendor_id} = $employee_id; 
  $ap->{defaultcurrency} = $ap->{currency};
  $ap->{vc} = 'vendor';
  $ap->{duedate} = $form->{transdate};
  $ap->{AP} = $form->{ap};
  
  my $i = 0;
  my $j;
  my $employerpays;
  my $amount;
  
  for $j (1 .. $form->{wage_rows}) {
    
    if ($form->{"wage_id_$j"}) {
      
      $wth->execute($form->{"wage_id_$j"});
      $ref = $wth->fetchrow_hashref(NAME_lc);
      
      # accno
      $cth->execute($ref->{chart_id});
      ($accno) = $cth->fetchrow_array;
      $cth->finish;

      if ($ref->{defer}) {
	# deferred wages
	$cth->execute($ref->{defer});
	($defer) = $cth->fetchrow_array;
	$cth->finish;
	
	if ($form->{"pay_$j"}) {
	  push @employerpays, { employeraccno => $defer, employeeaccno => $accno, description => $form->{"wage_$j"}, amount => $form->{"pay_$j"} };
	}
	
      } else {
	
	$i++;

	# acc_trans amount
	$ap->{"amount_$i"} = $form->{"pay_$j"};
	$ap->{"AP_amount_$i"} = $accno || $expense_accno;
	$ap->{"description_$i"} = $form->{"wage_$j"};
	$ap->{"projectnumber_$i"} = $form->{project};
      }
      $wth->finish;

    }
  }
  
  for $j (1 .. $form->{deduction_rows}) {
    # potongan absensi (bukan deduction tersimpan)
    if (($form->{"deduction_id_$j"} || '') eq 'absensi') {
      if ($form->{"deduct_$j"}) {
	$i++;
	$ap->{"amount_$i"} = $form->{"deduct_$j"};
	$ap->{"AP_amount_$i"} = $form->{absensi_accno} || $expense_accno;
	$ap->{"description_$i"} = $form->{"deduction_$j"};
	$ap->{"projectnumber_$i"} = $form->{project};
      }
      next;
    }

    $dth->execute($form->{"deduction_id_$j"});
    $ref = $dth->fetchrow_hashref(NAME_lc);

    # employee
    if ($ref->{employeepays}) {
      # accno
      $cth->execute($ref->{employee_accno_id});
      ($accno) = $cth->fetchrow_array;
      $cth->finish;
      
      $accno ||= $expense_accno;
      $i++;

      # acc_trans amount
      $ap->{"amount_$i"} = $form->{"deduct_$j"};
      $ap->{"AP_amount_$i"} = $accno;
      $ap->{"description_$i"} = $form->{"deduction_$j"};
      $ap->{"projectnumber_$i"} = $form->{project};
    }

    # employer
    if ($ref->{employerpays}) {
      $cth->execute($ref->{employer_accno_id});
      ($employeraccno) = $cth->fetchrow_array;
      $cth->finish;
      
      $employeraccno ||= $form->{ap};
      
      $amount = $form->parse_amount($myconfig, $form->{"deduct_$j"}) * $ref->{employerpays};

      if ($amount) {
	push @employerpays, { employeraccno => $employeraccno, employeeaccno => $accno, description => $form->{"deduction_$j"}, amount => $form->format_amount($myconfig, $amount, $form->{precision}) };
      }
      
    }
 
    $dth->finish;
  }
  $ap->{rowcount} = $i;
  
  # payment
  $ap->{paidaccounts} = 1;
  $ap->{"datepaid_1"} = $form->{datepaid};
  $ap->{"paid_1"} = $form->{paid};
  $ap->{"AP_paid_1"} = $form->{payment};
  $ap->{"source_1"} = $form->{source};
  $ap->{"memo_1"} = $form->{memo};
  $ap->{"paymentmethod_1"} = $form->{paymentmethod};

  for $i (1 .. $form->{reference_rows}) {
    for $item (qw(description id archive_id filename confidential)) {
      $ap->{"reference${item}_$i"} = $form->{"reference${item}_$i"};
      $gl->{"reference${item}_$i"} = $form->{"reference${item}_$i"};
    }
  }
  $ap->{reference_rows} = $form->{reference_rows};
  $gl->{reference_rows} = $form->{reference_rows};
  
  AA->post_transaction($myconfig, $ap, $dbh);
  
  # pay_trans entries
  for $j (1 .. $form->{wage_rows}) {
    for (qw(qty amount)) { $form->{"${_}_$j"} = $form->parse_amount($myconfig, $form->{"${_}_$j"}) }

    if ($form->round_amount($form->{"qty_$j"} * $form->{"amount_$j"}, 10)) {
      $pth->execute($ap->{id}, $form->{"wage_id_$j"}, $form->{"qty_$j"}, $form->{"amount_$j"});
      $pth->finish;
    }
  }

  for $j (1 .. $form->{deduction_rows}) {
    next if (($form->{"deduction_id_$j"} || '') eq 'absensi');
    if ($form->{"deduct_$j"} = $form->parse_amount($myconfig, $form->{"deduct_$j"})) {
      $pth->execute($ap->{id}, $form->{"deduction_id_$j"}, 1, $form->{"deduct_$j"});
      $pth->finish;
    }
  }

  $gl->{login} = $form->{login};
  
  # employer pays
  if (@employerpays) {
    $gl->{transdate} = $form->{transdate};
    $gl->{department} = $form->{department};
    $gl->{currency} = $ap->{currency};
    $gl->{defaultcurrency} = $ap->{currency};
    $gl->{description} = $employee;
    $gl->{notes} = qq|$form->{description}|;

    $i = 1;
    for (@employerpays) {

      $amount = $form->parse_amount($myconfig, $_->{amount});

      if ($amount) {
	$gl->{"accno_$i"} = $_->{employeeaccno} || $form->{expense};
	$gl->{"memo_$i"} = $_->{description};
	$gl->{"projectnumber_$i"} = $form->{projectnumber};

	if ($amount < 0) {
	  $gl->{"debit_$i"} = $form->format_amount($myconfig, $amount, $form->{precision});
	} else {
	  $gl->{"credit_$i"} = $form->format_amount($myconfig, $amount * -1, $form->{precision});
	}
	$i++;
	
	$gl->{"accno_$i"} = $_->{employeraccno} || $form->{ap};
	$gl->{"memo_$i"} = $_->{description};
	$gl->{"projectnumber_$i"} = $form->{projectnumber};

	if ($amount < 0) {
	  $gl->{"credit_$i"} = $form->format_amount($myconfig, $amount, $form->{precision});
	} else {
	  $gl->{"debit_$i"} = $form->format_amount($myconfig, $amount * -1, $form->{precision});
	}
	  
	$i++;
      }
    }
    $gl->{rowcount} = $i;

    GL->post_transaction($myconfig, $gl, $dbh);

    $query = qq|UPDATE pay_trans SET
                glid = $gl->{id}
		WHERE trans_id = $ap->{id}|;
    $dbh->do($query) || $form->dberror($query);

  }

  my $rc = $dbh->commit;
  
  $dbh->disconnect;
  
  $rc;
  
}


sub get_deduction {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);
  my $query;
  my $sth;
  my $ref;
  my $item;
  my $i;

  $form->remove_locks($myconfig, $dbh, 'hr');
  
  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  if ($form->{id} *= 1) {
    $query = qq|SELECT d.*,
		 c1.accno AS employee_accno,
		 c1.description AS employee_accno_description,
		 l1.description AS employee_accno_translation,
		 c2.accno AS employer_accno,
		 c2.description AS employer_accno_description,
		 l2.description AS employer_accno_translation,
		 b.description AS basedesc
                 FROM deduction d
		 LEFT JOIN chart c1 ON (c1.id = d.employee_accno_id)
		 LEFT JOIN translation l1 ON (l1.trans_id = c1.id AND l1.language_code = '$myconfig->{countrycode}')
		 LEFT JOIN chart c2 ON (c2.id = d.employer_accno_id)
		 LEFT JOIN translation l2 ON (l2.trans_id = c2.id AND l2.language_code = '$myconfig->{countrycode}')
		 LEFT JOIN deduction b ON (d.basedon = b.id)
                 WHERE d.id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);
  
    $ref = $sth->fetchrow_hashref(NAME_lc);
    for (qw(employee employer)) { $ref->{"${_}_accno_description"} = $ref->{"${_}_translation"} if $ref->{"${_}_translation"} }
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  
    # check if orphaned
    $form->{status} = "";
    $query = qq|SELECT count(*) FROM employeededuction
                WHERE deduction_id = $form->{id}|;
    if (! $dbh->selectrow_array($query)) {
      $form->{status} = 'orphaned';
    }

    # get the rates
    $query = qq|SELECT *
                FROM deductionrate
                WHERE trans_id = $form->{id}
		ORDER BY rn|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{deductionrate} }, $ref;
    }
    $sth->finish;

    $query = qq|SELECT d.id, d.description, da.withholding, da.percent
                FROM deduction d
		JOIN deduct da ON (da.deduction_id = d.id)
                WHERE da.trans_id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
      push @{ $form->{deduct} }, $ref;
    }
    $sth->finish;

    # build selection list for basedon
    $query = qq|SELECT id, description
                FROM deduction
	        WHERE id != $form->{id}
		ORDER BY 2|;
		
    $form->create_lock($myconfig, $dbh, $form->{id}, 'hr');

  } else {
    # build selection list for basedon
    $query = qq|SELECT id, description
		FROM deduction
		ORDER BY 2|;
  }
  
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_deduction} }, $ref;
  }
  $sth->finish;

  $query = qq|SELECT c.accno, c.description,
	      l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.charttype = 'A'
	      AND c.link LIKE '%AP_amount%'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{accounts} }, $ref;
  }
  $sth->finish;
  
  $dbh->disconnect;

}


sub deductions {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $query = qq|SELECT d.id, d.description, d.employeepays, d.employerpays,
                 b.description AS basedon,
                 c1.accno AS employee_accno,
                 c2.accno AS employer_accno,
                 dr.*
                 FROM deduction d
		 LEFT JOIN deduction b ON (b.id = d.basedon)
		 LEFT JOIN deductionrate dr ON (dr.trans_id = d.id)
		 LEFT JOIN chart c1 ON (d.employee_accno_id = c1.id)
		 LEFT JOIN chart c2 ON (d.employer_accno_id = c2.id)
                 ORDER BY 2, dr.rn|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_deduction} }, $ref;
  }
  
  $sth->finish;
  $dbh->disconnect;

}


sub save_deduction {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  $form->{id} *= 1;
  
  my $deduction_id;
  my $query;
  my $sth;

  (undef, $form->{basedon}) = split /--/, $form->{basedon};
  
  if (! $form->{id}) {
    my $uid = localtime;
    $uid .= $$;

    $query = qq|INSERT INTO deduction (description)
                VALUES ('$uid')|;
    $dbh->do($query) || $form->dberror($query);
    
    $query = qq|SELECT id FROM deduction
                WHERE description = '$uid'|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    ($form->{id}) = $sth->fetchrow_array;
    $sth->finish;
  }


  for (qw(employee employer)) {
    ($form->{"${_}_accno"}) = split /--/, $form->{"${_}_accno"};
    $form->{"${_}pays"} = $form->parse_amount($myconfig, $form->{"${_}pays"});
  }
  
  $query = qq|UPDATE deduction SET
	      description = |.$dbh->quote($form->{description}).qq|,
	      employee_accno_id =
	           (SELECT id FROM chart
	            WHERE accno = '$form->{employee_accno}'),
	      employer_accno_id =
	           (SELECT id FROM chart
	            WHERE accno = '$form->{employer_accno}'),
	      employerpays = '$form->{employerpays}',
	      employeepays = '$form->{employeepays}',
	      fromage = |.$form->dbquote($form->{fromage}, SQL_INT).qq|,
	      toage = |.$form->dbquote($form->{toage}, SQL_INT).qq|,
	      basedon = |.$dbh->quote($form->{basedon}).qq|,
	      agedob = |.$dbh->quote($form->{agedob}).qq|
	      WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);


  $query = qq|DELETE FROM deductionrate
              WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|INSERT INTO deductionrate
	      (rn, trans_id, rate, amount, above, below) VALUES (?,?,?,?,?,?)|;
  $sth = $dbh->prepare($query) || $form->dberror($query);
 
  for ($i = 1; $i <= $form->{rate_rows}; $i++) {
    for (qw(rate amount above below)) { $form->{"${_}_$i"} = $form->parse_amount($myconfig, $form->{"${_}_$i"}) }
    $form->{"rate_$i"} /= 100;

    if ($form->{"rate_$i"} + $form->{"amount_$i"} + $form->{"above_$i"} + $form->{"below_$i"}) {
      $sth->execute($i, $form->{id}, $form->{"rate_$i"}, $form->{"amount_$i"}, $form->{"above_$i"}, $form->{"below_$i"}) || $form->dberror($query);
    }
  }
  $sth->finish;

  $query = qq|DELETE FROM deduct
              WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|INSERT INTO deduct
              (trans_id, deduction_id, withholding, percent) VALUES (?,?,?,?)|;
  $sth = $dbh->prepare($query) || $form->dberror($query);

  for ($i = 1; $i <= $form->{deduct_rows}; $i++) {
    (undef, $deduction_id) = split /--/, $form->{"deduct_$i"};
    if ($deduction_id) {
      $form->{"percent_$i"} = $form->parse_amount($myconfig, $form->{"percent_$i"});
      $form->{"percent_$i"} /= 100;

      $sth->execute($form->{id}, $deduction_id, $form->{"withholding_$i"}, $form->{"percent_$i"}) || $form->dberror($query);
    }
  }
  $sth->finish;
  
  $form->remove_locks($myconfig, $dbh, 'hr');

  $dbh->commit;
  $dbh->disconnect;

}


sub delete_deduction {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  $form->{id} *= 1;
  
  # delete deduction
  my $query = qq|DELETE FROM deduction
	         WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|DELETE FROM deductionrate
	         WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
  
  $query = qq|DELETE FROM deduct
	         WHERE trans_id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $form->remove_locks($myconfig, $dbh, 'hr');

  $dbh->commit;
  $dbh->disconnect;

}


sub get_wage {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);
  my $query;
  my $sth;
  my $ref;

  $form->remove_locks($myconfig, $dbh, 'hr');

  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  if ($form->{id} *= 1) {
    $query = qq|SELECT w.*,
		 c.accno, c.description AS accno_description,
		 l.description AS accno_translation,
		 c1.accno AS defer, c1.description AS defer_description,
		 l1.description AS defer_translation
                 FROM wage w
		 LEFT JOIN chart c ON (c.id = w.chart_id)
		 LEFT JOIN chart c1 ON (c1.id = w.defer)
		 LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
		 LEFT JOIN translation l1 ON (l1.trans_id = c1.id AND l1.language_code = '$myconfig->{countrycode}')
                 WHERE w.id = $form->{id}|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    $ref = $sth->fetchrow_hashref(NAME_lc);
    $ref->{"accno_description"} = $ref->{"accno_translation"} if $ref->{"accno_translation"};
    $ref->{"defer_description"} = $ref->{"defer_translation"} if $ref->{"defer_translation"};
    for (keys %$ref) { $form->{$_} = $ref->{$_} }

    $sth->finish;
  
    # check if orphaned
    $form->{status} = "";
    $query = qq|SELECT count(*) FROM employeewage
                WHERE wage_id = $form->{id}|;
    if (! $dbh->selectrow_array($query)) {
      $form->{status} = 'orphaned';
    }

    $form->create_lock($myconfig, $dbh, $form->{id}, 'hr');

  }

  $query = qq|SELECT c.accno, c.description,
	      l.description AS translation
	      FROM chart c
	      LEFT JOIN translation l ON (l.trans_id = c.id AND l.language_code = '$myconfig->{countrycode}')
	      WHERE c.charttype = 'A'
	      AND c.link LIKE '%AP_amount%'
	      ORDER BY c.accno|;
  $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);

  while ($ref = $sth->fetchrow_hashref(NAME_lc)) {
    $ref->{description} = $ref->{translation} if $ref->{translation};
    push @{ $form->{accounts} }, $ref;
  }
  $sth->finish;
  
  $dbh->disconnect;

}


sub wages {
  my ($self, $myconfig, $form) = @_;

  my $dbh = $form->dbconnect($myconfig);

  my %defaults = $form->get_defaults($dbh, \@{['precision', 'company']});
  for (keys %defaults) { $form->{$_} = $defaults{$_} }

  my $query = qq|SELECT w.*,
                 c.accno, c1.accno AS defer
                 FROM wage w
		 JOIN chart c ON (w.chart_id = c.id)
		 LEFT JOIN chart c1 ON (c1.id = w.defer)
		 ORDER BY 2|;
  my $sth = $dbh->prepare($query);
  $sth->execute || $form->dberror($query);
  
  while (my $ref = $sth->fetchrow_hashref(NAME_lc)) {
    push @{ $form->{all_wage} }, $ref;
  }
  
  $sth->finish;
  $dbh->disconnect;

}


sub save_wage {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  my $query;
  my $sth;

  if (! $form->{id}) {
    my $uid = localtime;
    $uid .= $$;

    $query = qq|INSERT INTO wage (description)
                VALUES ('$uid')|;
    $dbh->do($query) || $form->dberror($query);
    
    $query = qq|SELECT id FROM wage
                WHERE description = '$uid'|;
    $sth = $dbh->prepare($query);
    $sth->execute || $form->dberror($query);

    ($form->{id}) = $sth->fetchrow_array;
    $sth->finish;
  }

  $form->{exempt} *= 1;
  $form->{amount} = $form->parse_amount($myconfig, $form->{amount});
  ($form->{accno}) = split /--/, $form->{accno};
  ($form->{defer}) = split /--/, $form->{defer};
  
  $query = qq|UPDATE wage SET
	      description = |.$dbh->quote($form->{description}).qq|,
	      defer =
	           (SELECT id FROM chart
	            WHERE accno = '$form->{defer}'),
	      exempt = '$form->{exempt}',
	      chart_id =
	           (SELECT id FROM chart
	            WHERE accno = '$form->{accno}'),
	      amount = $form->{amount}
	      WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);

  $form->remove_locks($myconfig, $dbh, 'hr');

  $dbh->commit;
  $dbh->disconnect;

}


sub delete_wage {
  my ($self, $myconfig, $form) = @_;

  # connect to database
  my $dbh = $form->dbconnect_noauto($myconfig);

  $form->{id} *= 1;
  
  # delete deduction
  my $query = qq|DELETE FROM wage
	         WHERE id = $form->{id}|;
  $dbh->do($query) || $form->dberror($query);
 
  $form->remove_locks($myconfig, $dbh, 'hr');

  $dbh->commit;
  $dbh->disconnect;

}


1;

