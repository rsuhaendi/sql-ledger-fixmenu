#=====================================================================
# SQL-Ledger ERP
# Copyright (C) 2006
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# Overpayment function
# used in AR, AP, IS, IR, OE, CP
#
#======================================================================

package OP;

sub overpayment {
  my ($self, $myconfig, $form, $dbh, $amount, $ml) = @_;
 
  my $fxamount = $form->round_amount($amount * $form->{exchangerate}, $form->{precision});
  my ($paymentaccno) = split /--/, $form->{"$form->{ARAP}_paid"};

  my $department_id;
  (undef, $department_id) = split /--/, $form->{department};
  $department_id *= 1;

  my $action = 'posted';
  
  my $approved = ($form->{pending}) ? '0' : '1';
  my $batchid ||= $form->{batchid};

  if (!$approved) {
    $action = 'saved';
  }
  
  my $uid = localtime;
  $uid .= $$;

  $form->{vc} =~ s/;//g;

  # add AR/AP header transaction with a payment
  # Deposit kasbon karyawan (Cash > Receipt): catat ke karyawan kasbon
  # yang dipilih, bukan operator yang menginput.
  my $dep_employee_id = (($form->{vc} || '') eq 'customer' && ($form->{loan_employee_id} || '') =~ /^\d+$/ && $form->{loan_employee_id} > 0)
    ? ($form->{loan_employee_id} * 1) : undef;
  # Untuk customer generik Employee Loan (kasbon), atribusi wajib dari
  # karyawan yang dipilih (loan_employee_id di atas): kebanyakan
  # karyawan kasbon tidak punya login (mis. Ginanjar), jadi fallback
  # ke login operator tidak dipakai di sini -- tanpa pilihan karyawan
  # deposit dibiarkan tanpa atribusi (NULL) agar terlihat sebagai
  # Employee Loan dan operator memilih Kasbon - Nama dengan benar.
  # Login hanya dipakai untuk deposit customer biasa (bawaan SL:
  # salesperson = operator). Login form berformat user@dataset,
  # sedangkan employee.login hanya user-nya saja, jadi @dataset
  # dipotong dulu agar pencocokan tidak selalu gagal.
  my $is_kasbon_customer = 0;
  if (!$dep_employee_id && ($form->{vc} || '') eq 'customer' && ($form->{customer_id} || '') =~ /^\d+$/ && $form->{customer_id} > 0) {
    my ($cnum) = eval { $dbh->selectrow_array("SELECT customernumber FROM customer WHERE id = ?", undef, $form->{customer_id} * 1) };
    $is_kasbon_customer = (($cnum || '') eq 'KSB-EMP');
  }
  my $op_login = $form->{login} || '';
  $op_login =~ s/@.*//s;
  $op_login =~ s/'/''/g;
  my $emp_expr = $dep_employee_id
    ? $dep_employee_id
    : $is_kasbon_customer
      ? 'NULL'
      : qq|(SELECT id FROM employee WHERE login = '$op_login')|;
  $query = qq|INSERT INTO $form->{arap} (invnumber, employee_id, approved)
	      VALUES ('$uid', $emp_expr, '$approved')|;
  $dbh->do($query) || $form->dberror($query);

  $query = qq|SELECT id FROM $form->{arap}
	    WHERE invnumber = '$uid'|;
  ($uid) = $dbh->selectrow_array($query);
  
  my $voucherid = 'NULL';

  if ($form->{batch}) {
    $form->{vouchernumber} = $form->update_defaults($myconfig, 'vouchernumber', $dbh) unless $form->{vouchernumber};

    if (!($voucherid = $form->{voucherid})) {
      $query = qq|SELECT nextval('id')|;
      ($voucherid) = $dbh->selectrow_array($query);
    }
  }

  my $invnumber = $form->{invnumber};
  $invnumber = $form->update_defaults($myconfig, ($form->{arap} eq 'ar') ? "sinumber" : "vinumber", $dbh) unless $invnumber;

  $query = qq|UPDATE $form->{arap} set
	      invnumber = |.$dbh->quote($invnumber).qq|,
	      $form->{vc}_id = $form->{"$form->{vc}_id"},
	      transdate = '$form->{datepaid}',
	      datepaid = '$form->{datepaid}',
	      duedate = '$form->{datepaid}',
	      netamount = 0,
	      amount = 0,
	      paid = $fxamount,
	      curr = '$form->{currency}',
	      exchangerate = |.($form->{exchangerate} || 1).qq|,
	      department_id = $department_id,
	      bank_id = (SELECT id FROM chart WHERE accno = '$paymentaccno')
	      WHERE id = $uid|;
  $dbh->do($query) || $form->dberror($query);

  # add AR/AP
  my ($accno) = split /--/, $form->{$form->{ARAP}};
  my ($arap_chart_id) = $dbh->selectrow_array(
    qq|SELECT id FROM chart WHERE accno = '$accno'|);
  if (! $arap_chart_id) {
    ($arap_chart_id) = $dbh->selectrow_array(
      qq|SELECT id FROM chart WHERE link = '$form->{ARAP}' ORDER BY id LIMIT 1|);
  }

  $query = qq|INSERT INTO acc_trans (trans_id, chart_id, transdate, amount,
              approved, vr_id)
	      VALUES ($uid, $arap_chart_id,
	      '$form->{datepaid}', $fxamount * $ml, '$approved', $voucherid)|;
  $dbh->do($query) || $form->dberror($query);

  # add payment
  $query = qq|INSERT INTO acc_trans (trans_id, chart_id, transdate,
	      amount, source, memo, approved, vr_id)
	      VALUES ($uid, (SELECT id FROM chart
			     WHERE accno = '$paymentaccno'),
		'$form->{datepaid}', $amount * $ml * -1, |
		.$dbh->quote($form->{source}).qq|, |
		.$dbh->quote($form->{memo}).qq|, '$approved', $voucherid)|;
  $dbh->do($query) || $form->dberror($query);

  # add exchangerate difference
  if ($fxamount != $amount) {
    $query = qq|INSERT INTO acc_trans (trans_id, chart_id, transdate,
		amount, cleared, fx_transaction, source, approved, vr_id)
		VALUES ($uid, (SELECT id FROM chart
			       WHERE accno = '$paymentaccno'),
	        '$form->{datepaid}', ($fxamount - $amount) * $ml * -1,
	        '$form->{datepaid}', '1', |
		.$dbh->quote($form->{source}).qq|, '$approved', $voucherid)|;
    $dbh->do($query) || $form->dberror($query);
  }

  # add voucher
  if ($form->{batch}) {
    $query = qq|INSERT INTO vr (br_id, trans_id, id, vouchernumber)
                VALUES ($batchid, $uid, $voucherid, |
		.$dbh->quote($form->{vouchernumber}).qq|)|;
    $dbh->do($query) || $form->dberror($query);

    # update batch
    $form->update_balance($dbh,
                          'br',
			  'amount',
			  qq|id = $batchid|,
			  $fxamount);

  }
  
  my %audittrail = ( tablename  => $form->{arap},
                     reference  => $invnumber,
		     formname   => ($form->{arap} eq 'ar') ? 'deposit' : 'pre-payment',
		     action     => $action,
		     id         => $uid );
 
  $form->audittrail($dbh, "", \%audittrail);
  
}


1;

