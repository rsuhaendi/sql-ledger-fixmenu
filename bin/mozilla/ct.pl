#=====================================================================
# SQL-Ledger
# Copyright (c) DWS Systems Inc.
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# customer/vendor module
#
#======================================================================

use SL::CT;

require "$form->{path}/cm.pl";
require "$form->{path}/js.pl";

1;
# end of main



sub add {

  $form->{title} = "Add";
  $form->{taxincluded} = 1 if $form->{db} eq 'customer';

  $form->{callback} = "$form->{script}?action=add&db=$form->{db}&typeofcontact=$form->{typeofcontact}&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  $form->helpref("$form->{db}", $myconfig{countrycode});
  &create_links;

  &display_form;

}


sub edit {

  $form->{title} = "Edit";

  $form->helpref("$form->{db}", $myconfig{countrycode});
  &create_links;

  &display_form;
  
}


sub create_links {

  if ($form->{db} eq 'customer') {
    $form->{ARAP} = 'AR';
  } else {
    $form->{ARAP} = 'AP';
  }

  CT->create_links(\%myconfig, \%$form);

  # customer/vendor master: don't default salesperson to the currently
  # logged-in employee; empty selection stays empty (no assignment)
  if (! $form->{id}) {
    $form->{employee} = '';
    $form->{employee_id} = '';
  }

  for (keys %$form) { $form->{$_} = $form->quote($form->{$_}) }

  for (qw(discount cashdiscount)) { $form->{$_} *= 100 }
  
  $form->{contactid} = $form->{all_contact}->[0]->{id};
  if ($form->{all_contact}->[0]->{typeofcontact}) {
    $form->{typeofcontact} = $form->{all_contact}->[0]->{typeofcontact};
  }
  $form->{typeofcontact} ||= ($form->{db} eq 'customer') ? "person" : "company";
  for (qw(email phone phone2 phone3 fax mobile salutation firstname lastname gender contacttitle ktp occupation)) { $form->{$_} = $form->{all_contact}->[0]->{$_} }
  $form->{gender} ||= 'M';
  
  if ($form->{currencies}) {
    # currencies
    for (split /:/, $form->{currencies}) { $form->{selectcurrency} .= "$_\n" }
  }

  # accounts
  foreach $item (qw(arap discount payment)) {
    if (@ { $form->{"${item}_accounts"} }) {
      $form->{"select$item"} = "\n";
      for (@{ $form->{"${item}_accounts"} }) { $form->{"select$item"} .= qq|$_->{accno}--$_->{description}\n| }

      $form->{"select$item"} = $form->escape($form->{"select$item"},1);
    }
  }
  
  if (@{ $form->{all_business} }) {
    $form->{selectbusiness} = qq|\n|;
    for (@{ $form->{all_business} }) { $form->{selectbusiness} .= qq|$_->{description}--$_->{id}\n| }
    $form->{selectbusiness} = $form->escape($form->{selectbusiness},1);
  }
  
  if (@{ $form->{all_paymentmethod} }) {
    $form->{selectpaymentmethod} = qq|\n|;
    for (@{ $form->{all_paymentmethod} }) { $form->{selectpaymentmethod} .= qq|$_->{description}--$_->{id}\n| }
    $form->{selectpaymentmethod} = $form->escape($form->{selectpaymentmethod},1);
  }

  if (@{ $form->{all_pricegroup} } && $form->{db} eq 'customer') {
    $form->{selectpricegroup} = qq|\n|;
    for (@{ $form->{all_pricegroup} }) { $form->{selectpricegroup} .= qq|$_->{pricegroup}--$_->{id}\n| }
    $form->{selectpricegroup} = $form->escape($form->{selectpricegroup},1);
  }

  if (@{ $form->{all_site} } && $form->{db} eq 'customer') {
    $form->{selectsite} = qq|\n|;
    for (@{ $form->{all_site} }) { $form->{selectsite} .= qq|$_->{site}\n| }
    $form->{selectsite} = $form->escape($form->{selectsite},1);
  }

  if (@{ $form->{all_package} } && $form->{db} eq 'customer') {
    $form->{selectpackage} = qq|\n|;
    $form->{package_data} = '';
    my $selected_package;
    for (@{ $form->{all_package} }) {
      my $label = $_->{description};
      $label .= " ($_->{partnumber})" if $_->{partnumber};
      my $price = $form->format_amount(\%myconfig, $_->{sellprice}, 2);
      $label .= " - $price";
      my $option = qq|$_->{id}--$label|;
      $form->{selectpackage} .= "$option\n";
      $form->{package_part_id_selected} = $_->{id} if $form->{package_part_id} && $_->{id} == $form->{package_part_id};
      my $bw = '';
      if ($_->{description} && $_->{description} =~ /(\d+(?:[.,]\d+)?)/) {
        $bw = $1; $bw =~ s/,/./g;
      }
      $form->{package_data} .= qq|<input type="hidden" id="pkgprice_$_->{id}" value="|.$form->quote($price).qq|">\n|;
      $form->{package_data} .= qq|<input type="hidden" id="pkgbw_$_->{id}" value="|.$form->quote($bw).qq|">\n|;
    }
    $form->{selectpackage} = $form->escape($form->{selectpackage},1);

    # Jika paket sudah dipilih, isi Biaya Bulanan & Bandwidth dari paket saat ini.
    if ($form->{package_part_id}) {
      $form->{package_part_id} =~ s/--.*//;
      $form->{package_part_id_selected} = $form->{package_part_id};
      for (@{ $form->{all_package} }) {
        if ($_->{id} == $form->{package_part_id}) {
          $form->{monthly_fee} = $form->format_amount(\%myconfig, $_->{sellprice}, 2);
          if ($_->{description} && $_->{description} =~ /(\d+(?:[.,]\d+)?)/) {
            my $n = $1; $n =~ s/,/./g;
            $form->{bandwidth} = $n;
          }
          last;
        }
      }
    }
  } elsif ($form->{db} eq 'customer' && $form->{package_part_id}) {
    # Saat update/postback (all_package tidak selalu ter-load), paksa dari DB.
    my $dbh = $form->dbconnect(\%myconfig);
    my ($pkg_price, $pkg_desc, $pkg_partnumber) = $dbh->selectrow_array(
      qq|SELECT sellprice, description, partnumber FROM parts WHERE id = ?|,
      undef, $form->{package_part_id});
    my $price = defined $pkg_price ? $form->format_amount(\%myconfig, $pkg_price, 2) : '';
    my $bw = '';
    if (defined $pkg_desc && $pkg_desc =~ /(\d+(?:[.,]\d+)?)/) {
      $bw = $1; $bw =~ s/,/./g;
    }
    $form->{monthly_fee} = $price if $price ne '';
    $form->{bandwidth} = $bw if $bw ne '';
    $form->{package_data} = qq|<input type="hidden" id="pkgprice_$form->{package_part_id}" value="|.$form->quote($price).qq|">\n|;
    $form->{package_data} .= qq|<input type="hidden" id="pkgbw_$form->{package_part_id}" value="|.$form->quote($bw).qq|">\n|;
    my $label = $pkg_desc || '';
    $label .= " ($pkg_partnumber)" if $pkg_partnumber;
    $label .= " - $price" if $price ne '';
    $form->{selectpackage} = $form->escape("\n$form->{package_part_id}--$label\n", 1);
    $form->{package_part_id_selected} = "$form->{package_part_id}--$label";
  }
  
  if (@{ $form->{all_language} }) {
    $form->{selectlanguage} = qq|\n|;
    for (@{ $form->{all_language} }) { $form->{selectlanguage} .= qq|$_->{code}--$_->{description}\n| }
    $form->{selectlanguage} = $form->escape($form->{selectlanguage},1);
  }

  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = qq|\n|;
    for (@{ $form->{all_employee} }) {
      $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n|;
    }
    $form->{selectemployee} = $form->escape($form->{selectemployee},1);
  }

  &all_references;

}

 
sub history {

# $locale->text('Customer History')
# $locale->text('Vendor History')

  $history = 1;
  $label = ucfirst $form->{db};
  $label .= " History";

  if ($form->{db} eq 'customer') {
    $form->helpref("customer_history", $myconfig{countrycode});
    
    $invlabel = $locale->text('Sales Invoices');
    $ordlabel = $locale->text('Sales Orders');
    $quolabel = $locale->text('Quotations');
  } else {
    $form->helpref("vendor_history", $myconfig{countrycode});
    
    $invlabel = $locale->text('Vendor Invoices');
    $ordlabel = $locale->text('Purchase Orders');
    $quolabel = $locale->text('Request for Quotations');
  }

  $form->all_years(\%myconfig);

  if (@{ $form->{all_years} }) {
    # accounting years
    $selectaccountingyear = "\n";
    for (@{ $form->{all_years} }) { $selectaccountingyear .= qq|$_\n| }
    $selectaccountingmonth = "\n";
    for (sort keys %{ $form->{all_month} }) { $selectaccountingmonth .= qq|$_--|.$locale->text($form->{all_month}{$_}).qq|\n| }

    $selectfrom = qq|
      <tr>
        <th align=right>|.$locale->text('Period').qq|</th>
        <td>
        <select name=month>|.$form->select_option($selectaccountingmonth, undef, 1, 1).qq|</select>
        <select name=year>|.$form->select_option($selectaccountingyear, undef, 1).qq|</select>
        <input name=interval class=radio type=radio value=0 checked>&nbsp;|.$locale->text('Current').qq|
        <input name=interval class=radio type=radio value=1>&nbsp;|.$locale->text('Month').qq|
        <input name=interval class=radio type=radio value=3>&nbsp;|.$locale->text('Quarter').qq|
        <input name=interval class=radio type=radio value=12>&nbsp;|.$locale->text('Year').qq|
      </td>
    </tr>
|;
  }
 

  $form->{title} = $locale->text($label);
  
  $form->{nextsub} = "list_history";

  $transactions = qq|
 	<tr>
	  <td></td>
	  <td>
	    <table>
	      <tr>
	        <td>
		  <table>
		    <tr>
		      <td><input name=type type=radio class=radio value=invoice checked> $invlabel</td>
		    </tr>
		    <tr>
		      <td><input name=type type=radio class=radio value=order> $ordlabel</td>
		    </tr>
		    <tr>
		      <td><input name="type" type=radio class=radio value=quotation> $quolabel</td>
		    </tr>
		  </table>
		</td>
		<td>
		  <table>
		    <tr>
		      <th>|.$locale->text('From').qq|</th>
		      <td><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}"> <b>|.&js_calendar("main", "transdatefrom").$locale->text('To').qq|</b> <input name=transdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdateto").qq|</td>
		    </tr>
                    $selectfrom
		    <tr>
		      <td></td>
		      <td colspan=3>
	              <input name="open" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Open').qq|
	              <input name="closed" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Closed').qq|
		      </td>
		    </tr>
		  </table>
		</td>
	      </tr>
 	    </table>
	  </td>
	</tr>
|;

  $include = qq|
	<tr>
	  <th align=right nowrap>|.$locale->text('Include in Report').qq|</th>
	  <td>
	    <table>
	      <tr>
		<td><input name=history type=radio class=radio value=summary checked> |.$locale->text('Summary').qq|</td>
		<td><input name=history type=radio class=radio value=detail> |.$locale->text('Detail').qq|
		</td>
	      </tr>
	      <tr>
		<td>
		<input name="l_partnumber" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Part Number').qq|
		</td>
		<td>
		<input name="l_description" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Description').qq|
		</td>
		<td>
		<input name="l_sellprice" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Sell Price').qq|
		</td>
		<td>
		<input name="l_curr" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Currency').qq|
		</td>
	      </tr>
	      <tr>
		<td>
		<input name="l_qty" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Qty').qq|
		</td>
		<td>
		<input name="l_unit" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Unit').qq|
		</td>
		<td>
		<input name="l_discount" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Discount').qq|
		</td>
	      <tr>
	      </tr>
		<td>
		<input name="l_deliverydate" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Delivery Date').qq|
		</td>
		<td>
		<input name="l_projectnumber" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Project Number').qq|
		</td>
		<td>
		<input name="l_serialnumber" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Serial Number').qq|
		</td>
	      </tr>
	    </table>
	  </td>
	</tr>
|;

  &search_name;

  %button = ('Continue' => { ndx => 1, key => 'C', value => $locale->text('Continue') }
  );
  
  $form->print_button(\%button);
  
  $form->hide_form(qw(ARAP db nextsub path login));

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
</form>

</body>
</html>
|;

}


sub transactions {

  if ($form->{db} eq 'customer') {
    $translabel = $locale->text('AR Transactions');
    $invlabel = $locale->text('Sales Invoices');
    $ordlabel = $locale->text('Sales Orders');
    $quolabel = $locale->text('Quotations');
  } else {
    $translabel = $locale->text('AP Transactions');
    $invlabel = $locale->text('Vendor Invoices');
    $ordlabel = $locale->text('Purchase Orders');
    $quolabel = $locale->text('Request for Quotations');
  }

  $form->all_years(\%myconfig);

  if (@{ $form->{all_years} }) {
    # accounting years
    $selectaccountingyear = "\n";
    for (@{ $form->{all_years} }) { $selectaccountingyear .= qq|$_\n| }
    $selectaccountingmonth = "\n";
    for (sort keys %{ $form->{all_month} }) { $selectaccountingmonth .= qq|$_--|.$locale->text($form->{all_month}{$_}).qq|\n| }

    $selectfrom = qq|
      <tr>
        <th align=right>|.$locale->text('Period').qq|</th>
        <td>
        <select name=month>|.$form->select_option($selectaccountingmonth, undef, 1, 1).qq|</select>
        <select name=year>|.$form->select_option($selectaccountingyear, undef, 1).qq|</select>
        <input name=interval class=radio type=radio value=0 checked>&nbsp;|.$locale->text('Current').qq|
        <input name=interval class=radio type=radio value=1>&nbsp;|.$locale->text('Month').qq|
        <input name=interval class=radio type=radio value=3>&nbsp;|.$locale->text('Quarter').qq|
        <input name=interval class=radio type=radio value=12>&nbsp;|.$locale->text('Year').qq|
      </td>
    </tr>
|;
  }
 
  $transactions = qq|
 	<tr>
	  <td></td>
	  <td>
	    <table>
	      <tr>
	        <td>
		  <table>
		    <tr>
		      <td><input name="l_transnumber" type=checkbox class=checkbox value=Y> $translabel</td>
		    </tr>
		    <tr>
		      <td><input name="l_invnumber" type=checkbox class=checkbox value=Y> $invlabel</td>
		    </tr>
		    <tr>
		      <td><input name="l_ordnumber" type=checkbox class=checkbox value=Y> $ordlabel</td>
		    </tr>
		    <tr>
		      <td><input name="l_quonumber" type=checkbox class=checkbox value=Y> $quolabel</td>
		    </tr>
		  </table>
		</td>
		<td>
		  <table>
		    <tr>
		      <th>|.$locale->text('From').qq|</th>
		      <td nowrap><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}"> <b>|.&js_calendar("main", "transdatefrom").$locale->text('To').qq|</b> <input name=transdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdateto").qq|</td>
		    </tr>
                    $selectfrom
		    <tr>
		      <td></td>
		      <td colspan=3>
	              <input name="open" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Open').qq|
	              <input name="closed" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Closed').qq|
		      </td>
		    </tr>
		    <tr>
		      <td></td>
		      <td colspan=3>
	              <input name="l_amount" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Amount').qq|
	              <input name="l_tax" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Tax').qq|
	              <input name="l_total" type=checkbox class=checkbox value=Y checked>&nbsp;|.$locale->text('Total').qq|
	              <input name="l_subtotal" type=checkbox class=checkbox value=Y>&nbsp;|.$locale->text('Subtotal').qq|
		      </td>
		    </tr>
		  </table>
		</td>
	      </tr>
 	    </table>
	  </td>
	</tr>
|;

}


sub include_in_report {
  
  if ($form->{db} eq 'customer') {
    $vcname = $locale->text('Customer');
    $vcnumber = $locale->text('Customer Number');
  } else {
    $vcname = $locale->text('Vendor');
    $vcnumber = $locale->text('Vendor Number');
  }

  @f = ();
  
  push @f, qq|<input name="l_ndx" type=checkbox class=checkbox value=Y> |.$locale->text('No.');
  push @f, qq|<input name="l_id" type=checkbox class=checkbox value=Y> |.$locale->text('ID');
  push @f, qq|<input name="l_typeofcontact" type=checkbox class=checkbox value=Y> |.$locale->text('Type');
  push @f, qq|<input name="l_name" type=checkbox class=checkbox value=Y $form->{l_name}> $vcname|;
  push @f, qq|<input name="l_$form->{db}number" type=checkbox class=checkbox value=Y> $vcnumber|;
  push @f, qq|<input name="l_address" type=checkbox class=checkbox value=Y $form->{l_address}> |.$locale->text('Address');
  push @f, qq|<input name="l_salutation" type=checkbox class=checkbox value=Y $form->{l_salutation}> |.$locale->text('Salutation');
  push @f, qq|<input name="l_contact" type=checkbox class=checkbox value=Y $form->{l_contact}> |.$locale->text('Contact');
  push @f, qq|<input name="l_gender" type=checkbox class=checkbox value=Y $form->{l_gender}> |.$locale->text('Gender');
  push @f, qq|<input name="l_occupation" type=checkbox class=checkbox value=Y $form->{l_occupation}> |.$locale->text('Occupation');
  push @f, qq|<input name="l_email" type=checkbox class=checkbox value=Y $form->{l_email}> |.$locale->text('E-mail');
  push @f, qq|<input name="l_cc" type=checkbox class=checkbox value=Y> |.$locale->text('Cc');
  push @f, qq|<input name="l_bcc" type=checkbox class=checkbox value=Y> |.$locale->text('Bcc');
  push @f, qq|<input name="l_city" type=checkbox class=checkbox value=Y> |.$locale->text('City');
  push @f, qq|<input name="l_state" type=checkbox class=checkbox value=Y> |.$locale->text('State/Province');
  push @f, qq|<input name="l_zipcode" type=checkbox class=checkbox value=Y> |.$locale->text('Zip/Postal Code');
  push @f, qq|<input name="l_country" type=checkbox class=checkbox value=Y> |.$locale->text('Country');
  push @f, qq|<input name="l_phone" type=checkbox class=checkbox value=Y $form->{l_phone}> |.$locale->text('Phone');
  push @f, qq|<input name="l_fax" type=checkbox class=checkbox value=Y> |.$locale->text('Fax');
  push @f, qq|<input name="l_notes" type=checkbox class=checkbox value=Y> |.$locale->text('Notes');
  push @f, qq|<input name="l_discount" type=checkbox class=checkbox value=Y> |.$locale->text('Discount');
  push @f, qq|<input name="l_threshold" type=checkbox class=checkbox value=Y> |.$locale->text('Threshold');
  push @f, qq|<input name="l_accounts" type=checkbox class=checkbox value=Y> |.$locale->text('Accounts');
  push @f, qq|<input name="l_paymentmethod" type=checkbox class=checkbox value=Y> |.$locale->text('Payment Method');
  push @f, qq|<input name="l_taxnumber" type=checkbox class=checkbox value=Y> |.$locale->text('Tax Number');
  
  if ($form->{db} eq 'customer') {
    push @f, qq|<input name="l_pricegroup" type=checkbox class=checkbox value=Y> |.$locale->text('Pricegroup');

  } else {
    push @f, qq|<input name="l_employee" type=checkbox class=checkbox value=Y> |.$locale->text('Employee');
    push @f, qq|<input name="l_gifi_accno" type=checkbox class=checkbox value=Y> |.$locale->text('GIFI');

  }

  push @f, qq|<input name="l_sic_code" type=checkbox class=checkbox value=Y> |.$locale->text('SIC');
  push @f, qq|<input name="l_bankname" type=checkbox class=checkbox value=Y> |.$locale->text('Bank');
  push @f, qq|<input name="l_bankaddress" type=checkbox class=checkbox value=Y> |.$locale->text('Address');
  push @f, qq|<input name="l_bankcity" type=checkbox class=checkbox value=Y> |.$locale->text('City');
  push @f, qq|<input name="l_bankstate" type=checkbox class=checkbox value=Y> |.$locale->text('State/Province');
  push @f, qq|<input name="l_bankzipcode" type=checkbox class=checkbox value=Y> |.$locale->text('Zip/Postal Code');
  push @f, qq|<input name="l_bankcountry" type=checkbox class=checkbox value=Y> |.$locale->text('Country');
 
  push @f, qq|<input name="l_iban" type=checkbox class=checkbox value=Y> |.$locale->text('IBAN');
  push @f, qq|<input name="l_bic" type=checkbox class=checkbox value=Y> |.$locale->text('BIC');
  push @f, qq|<input name="l_membernumber" type=checkbox class=checkbox value=Y> |.$locale->text('Member Number');
  push @f, qq|<input name="l_clearingnumber" type=checkbox class=checkbox value=Y> |.$locale->text('BC Number');
  push @f, qq|<input name="l_business" type=checkbox class=checkbox value=Y> |.$locale->text('Type of Business');
  push @f, qq|<input name="l_creditlimit" type=checkbox class=checkbox value=Y> |.$locale->text('Credit Limit');
  push @f, qq|<input name="l_outstanding" type=checkbox class=checkbox value=Y> |.$locale->text('Outstanding');
  push @f, qq|<input name="l_availablecredit" type=checkbox class=checkbox value=Y> |.$locale->text('Available Credit');
  push @f, qq|<input name="l_terms" type=checkbox class=checkbox value=Y> |.$locale->text('Terms');
  push @f, qq|<input name="l_language" type=checkbox class=checkbox value=Y> |.$locale->text('Language');
  push @f, qq|<input name="l_remittancevoucher" type=checkbox class=checkbox value=Y> |.$locale->text('Remittance Voucher');
  push @f, qq|<input name="l_startdate" type=checkbox class=checkbox value=Y $form->{l_startdate}> |.$locale->text(($form->{db} eq 'customer') ? 'Cron Startdate' : 'Startdate');
  push @f, qq|<input name="l_enddate" type=checkbox class=checkbox value=Y> |.$locale->text('Enddate');

  my @isp = ();
  if ($form->{db} eq 'customer') {
    push @isp, qq|<input type=checkbox class=checkbox name=l_isp_all value=Y onclick="CheckISP(this.checked)"> <span class="small isp-select-all">|.$locale->text('Pilih semua').qq|</span>|;
    push @isp, qq|<input name="l_billing_type" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_billing_type}> |.$locale->text('Jenis Pembayaran');
    push @isp, qq|<input name="l_employee" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_employee}> |.$locale->text('Salesperson');
    push @isp, qq|<input name="l_site" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_site}> |.$locale->text('Site');
    push @isp, qq|<input name="l_ktp" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_ktp}> |.$locale->text('No. KTP');
    push @isp, qq|<input name="l_latitude" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Latitude');
    push @isp, qq|<input name="l_longitude" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Longitude');
    push @isp, qq|<input name="l_odp_location" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Lokasi ODP');
    push @isp, qq|<input name="l_pon" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('PON');
    push @isp, qq|<input name="l_cable_length" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Panjang Kabel');
    push @isp, qq|<input name="l_signal_dbm" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Sinyal Redaman (dBm)');
    push @isp, qq|<input name="l_device_type" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('Jenis Perangkat');
    push @isp, qq|<input name="l_ip_address" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('IP address');
    push @isp, qq|<input name="l_pppoe_username" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('PPPoE username');
    push @isp, qq|<input name="l_pppoe_password" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()"> |.$locale->text('PPPoE password');
    push @isp, qq|<input name="l_bandwidth" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_bandwidth}> |.$locale->text('Bandwidth (Mbps)');
    push @isp, qq|<input name="l_registrationdate" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_registrationdate}> |.$locale->text('Tanggal Registrasi');
    push @isp, qq|<input name="l_registration_fee" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_registration_fee}> |.$locale->text('Biaya Registrasi');
    push @isp, qq|<input name="l_monthly_fee" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_monthly_fee}> |.$locale->text('Biaya Bulanan');
    push @isp, qq|<input name="l_billing_day" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_billing_day}> |.$locale->text('Tgl Tagihan');
    push @isp, qq|<input name="l_isp_status" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_isp_status}> |.$locale->text('Status');
    push @isp, qq|<input name="l_created_by" type=checkbox class="checkbox isp-check" value=Y onchange="SyncISPAll()" $form->{l_created_by}> |.$locale->text('Diinput oleh');
  }

  my $isp_js = '';
  if ($form->{db} eq 'customer') {
    $isp_js = qq~
<script language="javascript">
<!--
function CheckISP(checked) {
  var frm = document.forms['main'];
  if (!frm) return;
  var boxes = frm.querySelectorAll('input.isp-check');
  for (var i = 0; i < boxes.length; i++) boxes[i].checked = checked;
}

function SyncISPAll() {
  var frm = document.forms['main'];
  if (!frm) return;
  var boxes = frm.querySelectorAll('input.isp-check');
  var master = frm.elements['l_isp_all'];
  if (!master || !boxes.length) return;
  var all = true;
  for (var i = 0; i < boxes.length; i++) {
    if (!boxes[i].checked) { all = false; break; }
  }
  master.checked = all;
}

if (document.addEventListener) {
  document.addEventListener('DOMContentLoaded', SyncISPAll);
} else if (window.attachEvent) {
  window.attachEvent('onload', SyncISPAll);
}
//-->
</script>
~;
  }

  $include = $isp_js . qq|
	<tr>
	  <th align=right nowrap>|.$locale->text('Include in Report').qq|</th>
	  <td>
	    <table>
|;

  while (@f) {
    $include .= qq|<tr>\n|;
    for (1 .. 5) {
      $include .= qq|<td nowrap>|. shift @f;
      $include .= qq|</td>\n|;
    }
    $include .= qq|</tr>\n|;
  }

  $include .= qq|
	    </table>
	  </td>
	</tr>
|;

  if (@isp) {
    $include .= qq|
	<tr>
	  <th align=right nowrap>|.$locale->text('Data ISP').qq|</th>
	  <td>
	    <table>
|;

    while (@isp) {
      $include .= qq|<tr>\n|;
      for (1 .. 5) {
        $include .= qq|<td nowrap>|. shift @isp;
        $include .= qq|</td>\n|;
      }
      $include .= qq|</tr>\n|;
    }

    $include .= qq|
	    </table>
	  </td>
	</tr>
|;
  }

}


sub search {

# $locale->text('Customers')
# $locale->text('Vendors')


  $form->{title} = $locale->text('Search') unless $form->{title};

  for (qw(name contact phone email address)) { $form->{"l_$_"} = 'checked' }
  $form->{l_startdate} = 'checked' if $form->{db} ne 'customer';
  $form->{l_site} = 'checked' if $form->{db} eq 'customer';
  for (qw(billing_type employee bandwidth monthly_fee isp_status billing_day created_by)) { $form->{"l_$_"} = 'checked' if $form->{db} eq 'customer' }

  $form->{nextsub} = "list_names";

  %checked = ( all => 'checked' );
  
  $orphan = qq|
        <tr>
          <td></td>
	  <td><input name=status class=radio type=radio value=all $checked{all}>&nbsp;|.$locale->text('All').qq|
	  <input name=status class=radio type=radio value=active $checked{active}>&nbsp;|.$locale->text('Active').qq|
	  <input name=status class=radio type=radio value=inactive $checked{inactive}>&nbsp;|.$locale->text('Inactive').qq|
	  <input name=status class=radio type=radio value=orphaned $checked{orphaned}>&nbsp;|.$locale->text('Orphaned').qq|</td>
	</tr>
|;

  if ($form->{db} eq 'customer') {
    my $monthly_fee_search = $form->escape($form->{search_monthly_fee} || '');
    $orphan .= qq|
        <tr>
   <th align=right nowrap>|.$locale->text('Status ISP').qq|</th>
   <td><input name=isp_status_filter class=radio type=radio value=all checked>&nbsp;|.$locale->text('All').qq|
   &nbsp;<input name=isp_status_filter class=radio type=radio value=Aktif>&nbsp;Aktif
   &nbsp;<input name=isp_status_filter class=radio type=radio value=Suspend>&nbsp;Suspend</td>
 </tr>
        <tr>
   <th align=right nowrap>|.$locale->text('Jenis Pembayaran').qq|</th>
   <td><input name="billing_prabayar" type=checkbox class=checkbox value=Y checked>&nbsp;Prabayar
       &nbsp;<input name="billing_pascabayar" type=checkbox class=checkbox value=Y checked>&nbsp;Pascabayar</td>
 </tr>
        <tr>
   <th align=right nowrap>|.$locale->text('Tax').qq|</th>
   <td><input name="ppn_yes" type=checkbox class=checkbox value=Y checked>&nbsp;PPn 11%
       &nbsp;<input name="ppn_no" type=checkbox class=checkbox value=Y checked>&nbsp;Non PPn</td>
 </tr>
        <tr>
   <th align=right nowrap>|.$locale->text('Biaya Bulanan').qq|</th>
   <td><input name=search_monthly_fee size=20 value="$monthly_fee_search"></td>
 </tr>
|;
  }


  &transactions;
  &include_in_report;
  &search_name;

  %button = ('Continue' => { ndx => 1, key => 'C', value => $locale->text('Continue') }
  );
  
  $form->print_button(\%button);
  
  $form->hide_form(qw(ARAP db nextsub path login));

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
</form>

</body>
</html>
|;

}


sub search_name {

  my @now = localtime;
  my $today = sprintf '%04d-%02d-%02d', $now[5] + 1900, $now[4] + 1, $now[3];

  $form->all_employees(\%myconfig, undef, $today, 1);
  
  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = "\n";
    for (@{ $form->{all_employee} }) { $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n| }
  }

  if ($form->{db} eq 'customer') {
    $vcname = $locale->text('Customer');
    $vcnumber = $locale->text('Customer Number');
    $label = $locale->text('Salesperson');
    
    $form->{ARAP} = "AR";

  }
  if ($form->{db} eq 'vendor') {
    $vcname = $locale->text('Vendor');
    $vcnumber = $locale->text('Vendor Number');
    $label = $locale->text('Employee');
    
    $form->{ARAP} = "AP";
  }

  if ($form->{selectemployee}) {
    $employee = qq|
        <tr>
 	  <th align=right nowrap>$label</th>
	  <td><select name=employee>|
          .$form->select_option($form->{selectemployee}, undef, 1)
          .qq|
          </select>
          </td>
        </tr>
|;
  }

  $form->all_business(\%myconfig);

  if (@{ $form->{all_business} }) {
    $form->{selectbusiness} = "\n";
    for (@{ $form->{all_business} }) { $form->{selectbusiness} .= qq|$_->{description}--$_->{id}\n| }

    $typeofbusiness = qq|
          <tr>
            <th align=right nowrap>|.$locale->text('Type of Business').qq|</th>
            <td><select name=business>|
            .$form->select_option($form->{selectbusiness}, undef, 1)
            .qq|
            </select>
            </td>
          </tr>
|;
  }

  $form->all_countries(\%myconfig, $form->{db});

  if ($form->{all_countries}) {
    $form->{selectcountry} = "\n";
    for (@{ $form->{all_countries} }) { $form->{selectcountry} .= qq|$_->{country}\n| }

    $selectcountry = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Country').qq|</th>
		<td><select name=country>|
                .$form->select_option($form->{selectcountry})
                .qq|</select></td>
	      </tr>
|;
  }

  if (! $form->{helpref}) {
    $form->helpref("search_$form->{db}", $myconfig{countrycode});
  }

  my $site_filter = '';
  if ($form->{db} eq 'customer') {
    my $dbh_site = $form->dbconnect(\%myconfig);
    my $has_site_table = eval { $dbh_site->selectrow_array(qq|SELECT 1 FROM information_schema.tables WHERE table_name = 'site'|) };
    if ($has_site_table) {
      my $query_site = qq|SELECT site FROM site ORDER BY site|;
      my $sth_site = $dbh_site->prepare($query_site);
      $sth_site->execute || $form->dberror($query_site);
      $form->{selectsite_search} = "\n";
      while (my $ref_site = $sth_site->fetchrow_hashref(NAME_lc)) { $form->{selectsite_search} .= qq|$ref_site->{site}\n| }
      $sth_site->finish;
      if ($form->{selectsite_search} ne "\n") {
        $site_filter = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Site').qq|</th>
		<td><select name=search_site>|
                .$form->select_option($form->{selectsite_search}, undef, 1)
                .qq|</select></td>
	      </tr>
|;
      }
    }
    $dbh_site->disconnect;
  }

  my $registrationdate_filter = '';
  if ($form->{db} eq 'customer') {
    $registrationdate_filter = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Tanggal Registrasi').qq|</th>
		<td nowrap>|.$locale->text('From').qq| <input name=registrationdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "registrationdatefrom").$locale->text('To').qq| <input name=registrationdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "registrationdateto").qq|</td>
	      </tr>
|;
  }

  my $billing_day_filter = '';
  if ($form->{db} eq 'customer') {
    $billing_day_filter = qq|
	      <tr valign=top>
		<th align=right nowrap valign=top style="vertical-align:top;line-height:20px">|.$locale->text('Tanggal Hari Tagih').qq|</th>
		<td nowrap valign=top style="line-height:20px"><label style="line-height:20px"><input type=checkbox class=checkbox style="vertical-align:middle" name=billing_day_range id=billing_day_range_toggle value=Y onchange="ToggleBillingDayMode()"> |.$locale->text('Enable Value Range').qq|</label><br><span id=billing_day_single_wrap><input name=billing_day_single id=billing_day_single size=3 maxlength=2 title="1-31"></span><span id=billing_day_range_wrap style="display:none">|.$locale->text('From').qq| <input name=billing_day_from id=billing_day_from size=3 maxlength=2 title="1-31" disabled>|.$locale->text('To').qq| <input name=billing_day_to id=billing_day_to size=3 maxlength=2 title="1-31" disabled></span>
		<script>
		function ToggleBillingDayMode(){
		  var t=document.getElementById('billing_day_range_toggle');
		  var s=document.getElementById('billing_day_single_wrap');
		  var r=document.getElementById('billing_day_range_wrap');
		  var si=document.getElementById('billing_day_single');
		  var fi=document.getElementById('billing_day_from');
		  var ti=document.getElementById('billing_day_to');
		  if(!t) return;
		  if(!s) return;
		  if(!r) return;
		  if(t.checked){ s.style.display='none'; r.style.display=''; if(si) si.disabled=true; if(fi) fi.disabled=false; if(ti) ti.disabled=false; }
		  else { s.style.display=''; r.style.display='none'; if(si) si.disabled=false; if(fi) fi.disabled=true; if(ti) ti.disabled=true; }
		}
		</script>
		</td>
	      </tr>
|;
  }

  $focus = "name";

  $form->header;

  &calendar;
  
  print qq|
<body onLoad="main.${focus}.focus()" />

<form method="post" name="main" action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr valign=top>
    <td>
      <table>
	<tr valign=top>
	  <td>
	    <table>
	      <tr>
		<th align=right nowrap>$vcname</th>
		<td><input name=name size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Contact').qq|</th>
		<td><input name=contact size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('E-mail').qq|</th>
		<td><input name=email size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Phone').qq|</th>
		<td><input name=phone size=20></td>
	      </tr>
	      <tr>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Notes').qq|</th>
		<td colspan=3><textarea name=notes rows=3 cols=32></textarea></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('No. KTP').qq|</th>
		<td colspan=3><input name=ktp size=32></td>
	      </tr>
		$employee
                $typeofbusiness
	    </table>
	  </td>

	  <td>
	    <table>
	      <tr>
		<th align=right nowrap>$vcnumber</th>
		<td><input name=$form->{db}number size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Address').qq|</th>
		<td><input name=address size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('City').qq|</th>
		<td><input name=city size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('State/Province').qq|</th>
		<td><input name=state size=32></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Zip/Postal Code').qq|</th>
		<td><input name=zipcode size=10></td>
	      </tr>
              $selectcountry
	      $site_filter
	      <tr>
		<th align=right nowrap>|.$locale->text(($form->{db} eq 'customer') ? 'Cron Startdate' : 'Startdate').qq|</th>
		<td nowrap>|.$locale->text('From').qq| <input name=startdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "startdatefrom").$locale->text('To').qq| <input name=startdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "startdateto").qq|</td>
	      </tr>
	      $registrationdate_filter
	      $billing_day_filter
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>

  <tr>
    <td>
      <table>

	$orphan
	$transactions
	$include

      </table>
    </td>
  </tr>

  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
|;

}


sub list_names {

  CT->search(\%myconfig, \%$form);
  
  $href = "$form->{script}?action=list_names";
  for (qw(direction oldsort db ARAP path login status l_subtotal isp_status_filter search_monthly_fee)) { $href .= "&$_=$form->{$_}" }
  
  $form->sort_order();
  
  $callback = "$form->{script}?action=list_names";
  for (qw(direction oldsort db ARAP path login status l_subtotal isp_status_filter search_monthly_fee)) { $callback .= "&$_=$form->{$_}" }
  
  if ($form->{db} eq 'customer') {
    $vcname = $locale->text('Customer');
    $vcnumber = $locale->text('Customer Number');
  } else {
    $vcname = $locale->text('Vendor');
    $vcnumber = $locale->text('Vendor Number');
  }
  
  @columns = (id, name, typeofcontact, "$form->{db}number");
  
  if ($form->{l_address}) {
    for (address1, address2) {
      $form->{"l_$_"} = "Y";
      push @columns, $_;
    }
    $callback .= "&l_address=Y";
    $href .= "&l_address=Y";
  }
  
  push @columns, (city, state, zipcode, country, salutation);
  
  if ($form->{l_contact}) {
    for (firstname, lastname) {
      $form->{"l_$_"} = "Y";
      push @columns, $_;
    }
    $callback .= "&l_contact=Y";
    $href .= "&l_contact=Y";
  }
  
  push@ columns, (ktp, gender, occupation,
             phone, fax, email, cc, bcc, employee,
	     notes, discount, terms, creditlimit, outstanding, availablecredit);
  push @columns, 'site' if $form->{db} eq 'customer';
  push @columns, 'billing_type' if $form->{db} eq 'customer';
  push @columns, qw(latitude longitude odp_location pon cable_length signal_dbm
                    device_type ip_address pppoe_username pppoe_password
                    bandwidth registration_fee monthly_fee billing_day isp_status
                    created_by registrationdate) if $form->{db} eq 'customer';

  if ($form->{l_isp_all} eq 'Y') {
    for (qw(billing_type employee site ktp latitude longitude odp_location pon cable_length
            signal_dbm device_type ip_address pppoe_username pppoe_password
            bandwidth registration_fee monthly_fee billing_day isp_status created_by)) {
      $form->{"l_$_"} = 'Y';
    }
  }
  
  if ($form->{l_accounts}) {
    for (arap_accno, payment_accno, discount_accno, taxaccounts) {
      $form->{"l_$_"} = "Y";
      push @columns, $_;
    }
    $callback .= "&l_accounts=Y";
    $href .= "&l_accounts=Y";
  }

  push @columns, (paymentmethod, threshold, taxnumber, gifi_accno, sic_code,
             business, pricegroup, language, bankname);
  
  if ($form->{l_bankaddress}) {
    for (bankaddress1, bankaddress2) {
      $form->{"l_$_"} = "Y";
      push @columns, $_;
    }
    $callback .= "&l_bankaddress=Y";
    $href .= "&l_bankaddress=Y";
  }

  push @columns, qw(bankcity bankstate bankzipcode bankcountry iban bic remittancevoucher membernumber clearingnumber startdate enddate invnumber invamount invtax invtotal ordnumber ordamount ordtax ordtotal quonumber quoamount quotax quototal);
  @columns = $form->sort_columns(@columns);

  if ($form->{sort} eq 'contact') {
    grep { s/^(firstname|lastname|contact)$// } @columns;
    unshift @columns, (firstname, lastname);
  }
  unshift @columns, "ndx";

  $form->{l_invnumber} = "Y" if $form->{l_transnumber};
  foreach $item (qw(inv ord quo)) {
    if ($form->{"l_${item}number"}) {
      for (qw(amount tax total)) { $form->{"l_$item$_"} = $form->{"l_$_"} }
      $removeemployee = 1;
      $openclosed = 1;
    }
  }
  $form->{open} = $form->{closed} = "" if !$openclosed;


  for (@columns) {
    if ($form->{"l_$_"} eq "Y") {
      push @column_index, $_;
      # add column to href and callback
      $callback .= "&l_$_=Y";
      $href .= "&l_$_=Y";
    }
  }
  
  for (qw(amount tax total transnumber)) {
    if ($form->{"l_$_"} eq "Y") { 
      $callback .= "&l_$_=Y"; 
      $href .= "&l_$_=Y"; 
    }
  }


  if ($form->{status} eq 'all') {
    $option = $locale->text('All');
  }
  if ($form->{status} eq 'orphaned') {
    $option = $locale->text('Orphaned');
    unshift @column_index, "delete";
  }
  if ($form->{status} eq 'active') {
    $option = $locale->text('Active');
  }
  if ($form->{status} eq 'inactive') {
    $option = $locale->text('Inactive');
  }

  if ($form->{name}) {
    $callback .= "&name=".$form->escape($form->{name},1);
    $href .= "&name=".$form->escape($form->{name});
    $option .= "\n<br>$vcname : $form->{name}";
  }
  if ($form->{address}) {
    $callback .= "&address=".$form->escape($form->{address},1);
    $href .= "&address=".$form->escape($form->{address});
    $option .= "\n<br>".$locale->text('Address')." : $form->{address}";
  }
  if ($form->{city}) {
    $callback .= "&city=".$form->escape($form->{city},1);
    $href .= "&city=".$form->escape($form->{city});
    $option .= "\n<br>".$locale->text('City')." : $form->{city}";
  }
  if ($form->{state}) {
    $callback .= "&state=".$form->escape($form->{state},1);
    $href .= "&state=".$form->escape($form->{state});
    $option .= "\n<br>".$locale->text('State')." : $form->{state}";
  }
  if ($form->{zipcode}) {
    $callback .= "&zipcode=".$form->escape($form->{zipcode},1);
    $href .= "&zipcode=".$form->escape($form->{zipcode});
    $option .= "\n<br>".$locale->text('Zip/Postal Code')." : $form->{zipcode}";
  }
  if ($form->{country}) {
    $callback .= "&country=".$form->escape($form->{country},1);
    $href .= "&country=".$form->escape($form->{country});
    $option .= "\n<br>".$locale->text('Country')." : $form->{country}";
  }
  if ($form->{contact}) {
    $callback .= "&contact=".$form->escape($form->{contact},1);
    $href .= "&contact=".$form->escape($form->{contact});
    $option .= "\n<br>".$locale->text('Contact')." : $form->{contact}";
  }
  if ($form->{employee}) {
    $callback .= "&employee=".$form->escape($form->{employee},1);
    $href .= "&employee=".$form->escape($form->{employee});
    $option .= "\n<br>";
    if ($form->{db} eq 'customer') {
      $option .= $locale->text('Salesperson');
    }
    if ($form->{db} eq 'vendor') {
      $option .= $locale->text('Employee');
    }
    $var = $form->{employee};
    $var =~ s/--.*//;
    $option .= " : $var";
  }
  if ($form->{business}) {
    $callback .= "&business=".$form->escape($form->{business},1);
    $href .= "&business=".$form->escape($form->{business});
    $var = $form->{business};
    $var =~ s/--.*//;
    $option .= "\n<br>".$locale->text('Type of Business')." : $var";
  }

  $fromdate = "";
  $todate = "";
  if ($form->{startdatefrom}) {
    $callback .= "&startdatefrom=$form->{startdatefrom}";
    $href .= "&startdatefrom=$form->{startdatefrom}";
    $fromdate = $locale->date(\%myconfig, $form->datetonum(\%myconfig, $form->{startdatefrom}), 1);
  }
  if ($form->{startdateto}) {
    $callback .= "&startdateto=$form->{startdateto}";
    $href .= "&startdateto=$form->{startdateto}";
    $todate = $locale->date(\%myconfig, $form->datetonum(\%myconfig, $form->{startdateto}), 1);
  }
  if ($fromdate || $todate) {
    $option .= "\n<br>".$locale->text(($form->{db} eq 'customer') ? 'Cron Startdate' : 'Startdate')." $fromdate - $todate";
  }

  $regfromdate = "";
  $regtodate = "";
  if ($form->{registrationdatefrom}) {
    $callback .= "&registrationdatefrom=$form->{registrationdatefrom}";
    $href .= "&registrationdatefrom=$form->{registrationdatefrom}";
    $regfromdate = $locale->date(\%myconfig, $form->datetonum(\%myconfig, $form->{registrationdatefrom}), 1);
  }
  if ($form->{registrationdateto}) {
    $callback .= "&registrationdateto=$form->{registrationdateto}";
    $href .= "&registrationdateto=$form->{registrationdateto}";
    $regtodate = $locale->date(\%myconfig, $form->datetonum(\%myconfig, $form->{registrationdateto}), 1);
  }
  if ($regfromdate || $regtodate) {
    $option .= "\n<br>".$locale->text('Tanggal Registrasi')." $regfromdate - $regtodate";
  }

  $billingdayfrom = "";
  $billingdayto = "";
  $billingdaysingle = "";
  if ($form->{billing_day_range}) {
    $callback .= "&billing_day_range=Y";
    $href .= "&billing_day_range=Y";
    if (defined $form->{billing_day_from} && $form->{billing_day_from} =~ /^\s*(\d{1,2})\s*$/) {
      my $bd = int($1);
      if ($bd >= 1 && $bd <= 31) {
        $billingdayfrom = $bd;
        $callback .= "&billing_day_from=$billingdayfrom";
        $href .= "&billing_day_from=$billingdayfrom";
      }
    }
    if (defined $form->{billing_day_to} && $form->{billing_day_to} =~ /^\s*(\d{1,2})\s*$/) {
      my $bd = int($1);
      if ($bd >= 1 && $bd <= 31) {
        $billingdayto = $bd;
        $callback .= "&billing_day_to=$billingdayto";
        $href .= "&billing_day_to=$billingdayto";
      }
    }
    if ($billingdayfrom ne "" || $billingdayto ne "") {
      $option .= "\n<br>".$locale->text('Tanggal Hari Tagih')." $billingdayfrom - $billingdayto";
    }
  } elsif (defined $form->{billing_day_single} && $form->{billing_day_single} =~ /^\s*(\d{1,2})\s*$/) {
    my $bd = int($1);
    if ($bd >= 1 && $bd <= 31) {
      $billingdaysingle = $bd;
      $callback .= "&billing_day_single=$billingdaysingle";
      $href .= "&billing_day_single=$billingdaysingle";
      $option .= "\n<br>".$locale->text('Tanggal Hari Tagih')." : $billingdaysingle";
    }
  }

  if ($form->{search_site}) {
    $callback .= "&search_site=".$form->escape($form->{search_site},1);
    $href .= "&search_site=".$form->escape($form->{search_site});
    $option .= "\n<br>".$locale->text('Site')." : $form->{search_site}";
  }
  
  if ($form->{notes}) {
    $callback .= "&notes=".$form->escape($form->{notes},1);
    $href .= "&notes=".$form->escape($form->{notes});
    $option .= "\n<br>".$locale->text('Notes')." : $form->{notes}";
  }
  if ($form->{ktp}) {
    $callback .= "&ktp=".$form->escape($form->{ktp},1);
    $href .= "&ktp=".$form->escape($form->{ktp});
    $option .= "\n<br>".$locale->text('No. KTP')." : $form->{ktp}";
  }
  if ($form->{"$form->{db}number"}) {
    $callback .= qq|&$form->{db}number=|.$form->escape($form->{"$form->{db}number"},1);
    $href .= "&$form->{db}number=".$form->escape($form->{"$form->{db}number"});
    $option .= qq|\n<br>$vcnumber : $form->{"$form->{db}number"}|;
  }
  if ($form->{phone}) {
    $callback .= "&phone=".$form->escape($form->{phone},1);
    $href .= "&phone=".$form->escape($form->{phone});
    $option .= "\n<br>".$locale->text('Phone')." : $form->{phone}";
  }
  if ($form->{email}) {
    $callback .= "&email=".$form->escape($form->{email},1);
    $href .= "&email=".$form->escape($form->{email});
    $option .= "\n<br>".$locale->text('E-mail')." : $form->{email}";
  }
  if ($form->{db} eq 'customer') {
    if ($form->{billing_prabayar}) {
      $callback .= "&billing_prabayar=Y";
      $href .= "&billing_prabayar=Y";
      $option .= "\n<br>".$locale->text('Jenis Pembayaran')." : Prabayar";
    }
    if ($form->{billing_pascabayar}) {
      $callback .= "&billing_pascabayar=Y";
      $href .= "&billing_pascabayar=Y";
      $option .= "\n<br>".$locale->text('Jenis Pembayaran')." : Pascabayar";
    }
    if ($form->{search_monthly_fee} ne '') {
      $callback .= "&search_monthly_fee=".$form->escape($form->{search_monthly_fee},1);
      $href .= "&search_monthly_fee=".$form->escape($form->{search_monthly_fee});
      $option .= "\n<br>".$locale->text('Biaya Bulanan')." : $form->{search_monthly_fee}";
    }
  }
  if ($form->{transdatefrom}) {
    $callback .= "&transdatefrom=$form->{transdatefrom}";
    $href .= "&transdatefrom=$form->{transdatefrom}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('From')."&nbsp;".$locale->date(\%myconfig, $form->{transdatefrom}, 1);
  }
  if ($form->{transdateto}) {
    $callback .= "&transdateto=$form->{transdateto}";
    $href .= "&transdateto=$form->{transdateto}";
    if ($form->{transdatefrom}) {
      $option .= " ";
    } else {
      $option .= "\n<br>" if ($option);
    }
    $option .= $locale->text('To')."&nbsp;".$locale->date(\%myconfig, $form->{transdateto}, 1);
  }
  if ($form->{open}) {
    $callback .= "&open=$form->{open}";
    $href .= "&open=$form->{open}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Open');
  }
  if ($form->{closed}) {
    $callback .= "&closed=$form->{closed}";
    $href .= "&closed=$form->{closed}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Closed');
  }

  my $customer_summary_html = '';

  if ($form->{db} eq 'customer') {
    my %seen_customer;
    my %salesperson;
    my $total_customer = 0;
    my $active_customer = 0;
    my $suspended_customer = 0;

    for my $c (@{ $form->{CT} }) {
      next if $seen_customer{$c->{id}}++;

      my $isp_status = defined $c->{isp_status} && $c->{isp_status} ne ''
                     ? $c->{isp_status} : 'Aktif';
      my $is_active = $isp_status eq 'Aktif';
      my $is_suspended = $isp_status eq 'Suspend';
      my $salesperson_name = $c->{employee} || '(Tanpa salesperson)';

      $total_customer++;
      $active_customer++ if $is_active;
      $suspended_customer++ if $is_suspended;

      $salesperson{$salesperson_name}{total}++;
      $salesperson{$salesperson_name}{active}++ if $is_active;
      $salesperson{$salesperson_name}{suspended}++ if $is_suspended;
    }

    $option .= "\n<br>".$locale->text('Total Customer')." : $total_customer";
    $option .= "\n<br>".$locale->text('Aktif')." : $active_customer";
    $option .= "\n<br>".$locale->text('Suspend')." : $suspended_customer";

    my $escape = sub {
      my ($value) = @_;
      $value = '' unless defined $value;
      $value =~ s/&/&amp;/g;
      $value =~ s/</&lt;/g;
      $value =~ s/>/&gt;/g;
      $value =~ s/"/&quot;/g;
      return $value;
    };

    my $summary_rows = '';
    for my $salesperson_name (sort keys %salesperson) {
      my $counts = $salesperson{$salesperson_name};
      my $salesperson_html = $escape->($salesperson_name);
      my $active = $counts->{active} || 0;
      my $suspended = $counts->{suspended} || 0;
      my $total = $counts->{total} || 0;

      $summary_rows .= '<tr>'
        . '<td align=right>'.$salesperson_html.'</td>'
        . '<td align=right>'.$active.'</td>'
        . '<td align=right>'.$suspended.'</td>'
        . '<td align=right>'.$total.'</td>'
        . '</tr>';
    }

    my $salesperson_label = $escape->($locale->text('Salesperson'));
    my $active_label = $escape->($locale->text('Aktif'));
    my $suspended_label = $escape->($locale->text('Suspend'));
    my $total_label = $escape->($locale->text('Total'));

    $customer_summary_html = qq|
      <table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse">
        <colgroup>
          <col style="width:20%">
          <col style="width:0.5%">
          <col style="width:0.5%">
          <col style="width:0.5%">
        </colgroup>
        <tr><th colspan=4 align=right style="padding:4px 2px;border-bottom:1px solid #999">Customer per Salesperson</th></tr>
        <tr>
          <th align=right>$salesperson_label</th>
          <th align=right>$active_label</th>
          <th align=right>$suspended_label</th>
          <th align=right>$total_label</th>
        </tr>
        $summary_rows
        <tr>
          <td align=right><b>$total_label</b></td>
          <td align=right><b>$active_customer</b></td>
          <td align=right><b>$suspended_customer</b></td>
          <td align=right><b>$total_customer</b></td>
        </tr>
      </table>
    |;
  }

  $form->helpref("list_$form->{db}", $myconfig{countrycode});

  $form->{callback} = "$callback&sort=$form->{sort}";
  $callback = $form->escape($form->{callback});
  
  $column_header{delete} = qq|<th class=listheading width=1%><input name="allbox_delete" type=checkbox class=checkbox value="1" onChange="CheckAll();"></th>|;
  $column_header{ndx} = qq|<th class=listheading width=1%>&nbsp;</th>|;
  $column_header{id} = qq|<th class=listheading>|.$locale->text('ID').qq|</th>|;
  $column_header{typeofcontact} = qq|<th class=listheading>|.$locale->text('Type').qq|</th>|;
  $column_header{"$form->{db}number"} = qq|<th><a class=listheading href=$href&sort=$form->{db}number>$vcnumber</a></th>|;
  $column_header{name} = qq|<th><a class=listheading href=$href&sort=name>$vcname</a></th>|;
  $column_header{address1} = qq|<th class=listheading>|.$locale->text('Address').qq|</th>|;
  $column_header{address2} = qq|<th class=listheading>&nbsp;</th>|;
  $column_header{city} = qq|<th><a class=listheading href=$href&sort=city>|.$locale->text('City').qq|</a></th>|;
  $column_header{state} = qq|<th><a class=listheading href=$href&sort=state>|.$locale->text('State/Province').qq|</a></th>|;
  $column_header{zipcode} = qq|<th><a class=listheading href=$href&sort=zipcode>|.$locale->text('Zip/Postal Code').qq|</a></th>|;
  $column_header{country} = qq|<th><a class=listheading href=$href&sort=country>|.$locale->text('Country').qq|</a></th>|;
  $column_header{salutation} = qq|<th>|.$locale->text('Salutation').qq|</th>|;
  $column_header{firstname} = qq|<th><a class=listheading href=$href&sort=contact>|.$locale->text('Contact').qq|</a></th>|;
  $column_header{lastname} = qq|<th>&nbsp;</th>|;
  $column_header{ktp} = qq|<th><a class=listheading href=$href&sort=ktp>|.$locale->text('No. KTP').qq|</a></th>|;
  $column_header{latitude} = qq|<th class=listheading>|.$locale->text('Latitude').qq|</th>|;
  $column_header{longitude} = qq|<th class=listheading>|.$locale->text('Longitude').qq|</th>|;
  $column_header{odp_location} = qq|<th class=listheading>|.$locale->text('Lokasi ODP').qq|</th>|;
  $column_header{pon} = qq|<th class=listheading>|.$locale->text('PON').qq|</th>|;
  $column_header{cable_length} = qq|<th class=listheading>|.$locale->text('Panjang Kabel').qq|</th>|;
  $column_header{signal_dbm} = qq|<th class=listheading>|.$locale->text('Sinyal Redaman (dBm)').qq|</th>|;
  $column_header{device_type} = qq|<th class=listheading>|.$locale->text('Jenis Perangkat').qq|</th>|;
  $column_header{ip_address} = qq|<th class=listheading>|.$locale->text('IP address').qq|</th>|;
  $column_header{pppoe_username} = qq|<th class=listheading>|.$locale->text('PPPoE username').qq|</th>|;
  $column_header{pppoe_password} = qq|<th class=listheading>|.$locale->text('PPPoE password').qq|</th>|;
  $column_header{bandwidth} = qq|<th class=listheading>|.$locale->text('Bandwidth (Mbps)').qq|</th>|;
  $column_header{registration_fee} = qq|<th class=listheading>|.$locale->text('Biaya Registrasi').qq|</th>|;
  $column_header{monthly_fee} = qq|<th class=listheading>|.$locale->text('Biaya Bulanan').qq|</th>|;
  $column_header{isp_status} = qq|<th class=listheading>|.$locale->text('Status').qq|</th>|;
  $column_header{created_by} = qq|<th><a class=listheading href=$href&sort=created_by>|.$locale->text('Diinput oleh').qq|</a></th>|;
  $column_header{billing_day} = qq|<th><a class=listheading href=$href&sort=billing_day>|.$locale->text('Tgl Tagihan').qq|</a></th>|;
  $column_header{gender} = qq|<th>|.$locale->text('G').qq|</th>|;
  $column_header{occupation} = qq|<th><a class=listheading href=$href&sort=occupation>|.$locale->text('Occupation').qq|</a></th>|;
  $column_header{phone} = qq|<th><a class=listheading href=$href&sort=phone>|.$locale->text('Phone').qq|</a></th>|;
  $column_header{fax} = qq|<th><a class=listheading href=$href&sort=fax>|.$locale->text('Fax').qq|</a></th>|;
  $column_header{email} = qq|<th><a class=listheading href=$href&sort=email>|.$locale->text('E-mail').qq|</a></th>|;
  $column_header{cc} = qq|<th><a class=listheading href=$href&sort=cc>|.$locale->text('Cc').qq|</a></th>|;
  $column_header{bcc} = qq|<th><a class=listheading href=$href&sort=bcc>|.$locale->text('Bcc').qq|</a></th>|;
  $column_header{site} = qq|<th><a class=listheading href=$href&sort=site>|.$locale->text('Site').qq|</a></th>|;
  $column_header{billing_type} = qq|<th><a class=listheading href=$href&sort=billing_type>|.$locale->text('Jenis Pembayaran').qq|</a></th>|;
  $column_header{notes} = qq|<th><a class=listheading href=$href&sort=notes>|.$locale->text('Notes').qq|</a></th>|;
  $column_header{discount} = qq|<th class=listheading>%</th>|;
  $column_header{terms} = qq|<th class=listheading>|.$locale->text('Terms').qq|</th>|;
  $column_header{threshold} = qq|<th class=listheading>|.$locale->text('Threshold').qq|</th>|;
  $column_header{paymentmethod} = qq|<th><a class=listheading href=$href&sort=paymentmethod>|.$locale->text('Payment Method').qq|</a></th>|;
  $column_header{creditlimit} = qq|<th class=listheading>|.$locale->text('Credit Limit').qq|</th>|;
  $column_header{outstanding} = qq|<th class=listheading>|.$locale->text('Outstanding').qq|</th>|;
  $column_header{availablecredit} = qq|<th class=listheading>|.$locale->text('Available Credit').qq|</th>|;

# $locale->text('AR')
# $locale->text('AP')

  $column_header{arap_accno} = qq|<th class=listheading>|.$locale->text($form->{ARAP}).qq|</th>|;
  $column_header{payment_accno} = qq|<th class=listheading>|.$locale->text('Payment').qq|</th>|;
  $column_header{discount_accno} = qq|<th class=listheading>|.$locale->text('Cash Discount').qq|</th>|;
  $column_header{taxaccounts} = qq|<th class=listheading>|.$locale->text('Tax').qq|</th>|;

  $column_header{taxnumber} = qq|<th><a class=listheading href=$href&sort=taxnumber>|.$locale->text('Tax Number').qq|</a></th>|;
  $column_header{gifi_accno} = qq|<th><a class=listheading href=$href&sort=gifi_accno>|.$locale->text('GIFI').qq|</a></th>|;
  $column_header{sic_code} = qq|<th><a class=listheading href=$href&sort=sic_code>|.$locale->text('SIC').qq|</a></th>|;
  $column_header{business} = qq|<th><a class=listheading href=$href&sort=business>|.$locale->text('Type of Business').qq|</a></th>|;

  $column_header{bankname} = qq|<th class=listheading>|.$locale->text('Bank').qq|</th>|;
  $column_header{bankaddress1} = qq|<th class=listheading>|.$locale->text('Address').qq|</th>|;
  $column_header{bankaddress2} = qq|<th class=listheading>&nbsp;</th>|;
  $column_header{bankcity} = qq|<th class=listheading>|.$locale->text('City').qq|</th>|;
  $column_header{bankstate} = qq|<th class=listheading>|.$locale->text('State/Province').qq|</th>|;
  $column_header{bankzipcode} = qq|<th class=listheading>|.$locale->text('Zip/Postal Code').qq|</th>|;
  $column_header{bankcountry} = qq|<th class=listheading>|.$locale->text('Country').qq|</th>|;
  $column_header{iban} = qq|<th class=listheading>|.$locale->text('IBAN').qq|</th>|;
  $column_header{bic} = qq|<th class=listheading>|.$locale->text('BIC').qq|</th>|;
  $column_header{membernumber} = qq|<th class=listheading>|.$locale->text('Member Number').qq|</th>|;
  $column_header{clearingnumber} = qq|<th class=listheading>|.$locale->text('BC Number').qq|</th>|;
  $column_header{remittancevoucher} = qq|<th class=listheading>|.$locale->text('RV').qq|</th>|;
  $column_header{startdate} = qq|<th><a class=listheading href=$href&sort=startdate>|.$locale->text(($form->{db} eq 'customer') ? 'Cron Startdate' : 'Startdate').qq|</a></th>|;
  $column_header{registrationdate} = qq|<th><a class=listheading href=$href&sort=registrationdate>|.$locale->text('Tanggal Registrasi').qq|</a></th>|;
  $column_header{enddate} = qq|<th><a class=listheading href=$href&sort=enddate>|.$locale->text('Enddate').qq|</a></th>|;
  
  $column_header{invnumber} = qq|<th><a class=listheading href=$href&sort=invnumber>|.$locale->text('Invoice').qq|</a></th>|;
  $column_header{ordnumber} = qq|<th><a class=listheading href=$href&sort=ordnumber>|.$locale->text('Order').qq|</a></th>|;
  $column_header{quonumber} = qq|<th><a class=listheading href=$href&sort=quonumber>|.$locale->text('Quotation').qq|</a></th>|;

  if ($form->{db} eq 'customer') {
    $column_header{employee} = qq|<th><a class=listheading href=$href&sort=employee>|.$locale->text('Salesperson').qq|</a></th>|;
  } else {
    $column_header{employee} = qq|<th><a class=listheading href=$href&sort=employee>|.$locale->text('Employee').qq|</a></th>|;
  }

  $column_header{pricegroup} = qq|<th><a class=listheading href=$href&sort=pricegroup>|.$locale->text('Pricegroup').qq|</a></th>|;
  $column_header{language} = qq|<th><a class=listheading href=$href&sort=language>|.$locale->text('Language').qq|</a></th>|;
  

  $amount = $locale->text('Amount');
  $tax = $locale->text('Tax');
  $total = $locale->text('Total');
  
  $column_header{invamount} = qq|<th class=listheading>$amount</th>|;
  $column_header{ordamount} = qq|<th class=listheading>$amount</th>|;
  $column_header{quoamount} = qq|<th class=listheading>$amount</th>|;
  
  $column_header{invtax} = qq|<th class=listheading>$tax</th>|;
  $column_header{ordtax} = qq|<th class=listheading>$tax</th>|;
  $column_header{quotax} = qq|<th class=listheading>$tax</th>|;
  
  $column_header{invtotal} = qq|<th class=listheading>$total</th>|;
  $column_header{ordtotal} = qq|<th class=listheading>$total</th>|;
  $column_header{quototal} = qq|<th class=listheading>$total</th>|;
 

  if ($form->{status}) {
    $form->{title} = ($form->{db} eq 'customer') ? $locale->text('Customers') : $locale->text('Vendors');
  } else {
    $label = $vcname;
    $form->{title} = ($form->{db} eq 'customer') ? $locale->text('Customer Transactions') : $locale->text('Vendor Transactions');
  }

  $form->{title} .= " / $form->{company}";

  $form->header;

  &check_all(qw(allbox_delete id_));

  print qq|
<body>

<form method=post name="main" action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>$option</td>
  </tr>
  <tr><td>$customer_summary_html</td></tr>
  <tr>
    <td>
      <table width=100%>
	<tr class=listheading>
|;

  for (@column_index) { print "$column_header{$_}\n" }

  print qq|
        </tr>
|;

  $ordertype = ($form->{db} eq 'customer') ? 'sales_order' : 'purchase_order';
  $quotationtype = ($form->{db} eq 'customer') ? 'sales_quotation' : 'request_quotation';
  $subtotal = 0;
  my $monthly_fee_total = 0;

  $i = 0;
  foreach $ref (@{ $form->{CT} }) {

    if ($ref->{$form->{sort}} ne $sameitem && $form->{l_subtotal}) {
      # print subtotal
      if ($subtotal) {
	for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
	&list_subtotal;
      }
    }

    if ($ref->{id} eq $sameid) {
      for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
    } else {
    
      $i++;
      $monthly_fee_total += $ref->{monthly_fee} || 0;
      
      $ref->{notes} =~ s/\r?\n/<br>/g;
      for (@column_index) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }

      for (qw(registration_fee monthly_fee)) {
        $column_data{$_} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_}, $form->{precision}, "&nbsp;")."</td>";
      }

      if ($ref->{registrationdate}) {
        $column_data{registrationdate} = "<td nowrap>".$form->format_date($myconfig{dateformat}, $ref->{registrationdate})."&nbsp;</td>";
      }

      if (($form->{l_billing_day} || '') eq 'Y') {
        my $bd = $ref->{billing_day};
        $bd = $1 + 0 if ((!defined $bd || $bd eq '') && $ref->{startdate} && $ref->{startdate} =~ /^\d{4}-\d{2}-(\d{2})/);
        $column_data{billing_day} = "<td align=right>".(defined $bd && $bd ne '' ? int($bd) : '&nbsp;')."&nbsp;</td>";
      }

      if (($form->{l_isp_status} || '') eq 'Y') {
        my $st = $ref->{isp_status} || 'Aktif';
        my $color = ($st eq 'Suspend') ? '#ff0000' : '#060';
        $column_data{isp_status} = qq|<td><b style="color:$color">$st</b>&nbsp;</td>|;
      }

      $column_data{ndx} = "<td align=right>$i</td>";
      $column_data{delete} = qq|<td><input name="id_$i" class=checkbox type=checkbox value=$ref->{id}></td>|;
      
      if ($ref->{$form->{sort}} eq $sameitem) {
	$column_data{$form->{sort}} = "<td>&nbsp;</td>";
      }
	
      $column_data{name} = "<td><a href=$form->{script}?action=edit&id=$ref->{id}&db=$form->{db}&path=$form->{path}&login=$form->{login}&status=$form->{status}&callback=$callback>$ref->{name}&nbsp;</td>";

      $email = "";
      if ($form->{sort} =~ /(email|cc)/) {
	if ($ref->{$form->{sort}} ne $sameitem) {
	  $email = 1;
	}
      } else {
	$email = 1;
      }
      
      if ($email) {
	foreach $item (qw(email cc bcc)) {
	  if ($ref->{$item}) {
	    $email = $ref->{$item};
	    $email =~ s/</\&lt;/;
	    $email =~ s/>/\&gt;/;
	    
	    $column_data{$item} = qq|<td><a href="mailto:$ref->{$item}">$email</a></td>|;
	  }
	}
      }
    }
    
    if ($ref->{formtype} eq 'invoice') {
      $column_data{invnumber} = "<td><a href=$ref->{module}.pl?action=edit&id=$ref->{invid}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{invnumber}&nbsp;</td>";
      
      $column_data{invamount} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{invtax} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount} - $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{invtotal} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount}, $form->{precision}, "&nbsp;")."</td>";
      
      $column_data{employee} = "<td>$ref->{employee}&nbsp;</td>" if $ref->{employee} ne $sameemployee;

      $invamountsubtotal += $ref->{netamount};
      $invtaxsubtotal += ($ref->{amount} - $ref->{netamount});
      $invtotalsubtotal += $ref->{amount};
      $subtotal = 1;
    }
     
    if ($ref->{formtype} eq 'order') {
      $column_data{ordnumber} = "<td><a href=$ref->{module}.pl?action=edit&id=$ref->{invid}&type=$ordertype&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{ordnumber}&nbsp;</td>";
      
      $column_data{ordamount} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{ordtax} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount} - $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{ordtotal} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount}, $form->{precision}, "&nbsp;")."</td>";

      $column_data{employee} = "<td>$ref->{employee}&nbsp;</td>" if $ref->{employee} ne $sameemployee;
      
      $ordamountsubtotal += $ref->{netamount};
      $ordtaxsubtotal += ($ref->{amount} - $ref->{netamount});
      $ordtotalsubtotal += $ref->{amount};
      $subtotal = 1;
    }

    if ($ref->{formtype} eq 'quotation') {
      $column_data{quonumber} = "<td><a href=$ref->{module}.pl?action=edit&id=$ref->{invid}&type=$quotationtype&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{quonumber}&nbsp;</td>";
      
      $column_data{quoamount} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{quotax} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount} - $ref->{netamount}, $form->{precision}, "&nbsp;")."</td>";
      $column_data{quototal} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount}, $form->{precision}, "&nbsp;")."</td>";

      $column_data{employee} = "<td>$ref->{employee}&nbsp;</td>" if $ref->{employee} ne $sameemployee;
 
      $quoamountsubtotal += $ref->{netamount};
      $quotaxsubtotal += ($ref->{amount} - $ref->{netamount});
      $quototalsubtotal += $ref->{amount};
      $subtotal = 1;
    }
    
    if ($sameid ne "$ref->{id}") {
      if ($form->{l_discount}) {
	$column_data{discount} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{discount} * 100, undef, "&nbsp;")."</td>";
      }
      if ($form->{l_terms}) {
	@f = ();
	push @f, $form->format_amount(\%myconfig, $ref->{cashdiscount} * 100, undef) if $ref->{cashdiscount};
	push @f, $ref->{discountterms} if $ref->{discountterms};
	push @f, $ref->{terms} if $ref->{terms};
	
	$x = join '/', @f;
	$column_data{terms} = "<td>&nbsp;$x</td>";
      }
      if ($form->{l_threshold}) {
	$column_data{threshold} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{threshold}, 0, "&nbsp;")."</td>";
      }
      if ($form->{l_creditlimit}) {
	$column_data{creditlimit} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{creditlimit}, $form->{precision}, "&nbsp;")."</td>";
      }
      if ($form->{l_outstanding}) {
	$column_data{outstanding} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{outstanding}, $form->{precision}, "&nbsp;")."</td>";
      }
      if ($form->{l_availablecredit}) {
	$column_data{availablecredit} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{creditlimit} - $ref->{outstanding}, $form->{precision}, "&nbsp;")."</td>";
      }
      if ($form->{l_remittancevoucher}) {
	$column_data{remittancevoucher} = "<td align=center>". (($ref->{remittancevoucher}) ? "*" : "&nbsp;") . "</td>";
      }
    }
   
    $j++; $j %= 2;
    print "
        <tr class=listrow$j>
";

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;
    
    $sameitem = "$ref->{$form->{sort}}";
    $sameid = $ref->{id};
    $sameemployee = $ref->{employee};

  }

  if ($form->{l_monthly_fee} eq 'Y') {
    for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
    $column_data{monthly_fee} = "<td align=right><b>".$form->format_amount(\%myconfig, $monthly_fee_total, $form->{precision}, "&nbsp;")."</b></td>";
    $column_data{ndx} = "<td><b>Total</b></td>";
    print qq|        <tr class=listtotal>\n|;
    for (@column_index) { print "$column_data{$_}\n" }
    print qq|        </tr>\n|;
  }

  if ($form->{l_subtotal} && $subtotal) {
    for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
    &list_subtotal;
  }
  
  $form->{rowcount} = $i;

  $i = 1;
  if ($myconfig{acs} !~ /AR--AR/) {
    if ($form->{db} eq 'customer') {
      $button{'Customers--Add Customer'}{code} = qq|<input class=submit type=submit name=action value="|.$locale->text('Add Customer').qq|"> |;
      $button{'Customers--Add Customer'}{order} = $i++;
    }
  }
  if ($myconfig{acs} !~ /AP--AP/) {
    if ($form->{db} eq 'vendor') {
      $button{'Vendors--Add Vendor'}{code} = qq|<input class=submit type=submit name=action value="|.$locale->text('Add Vendor').qq|"> |;
      $button{'Vendors--Add Vendor'}{order} = $i++;
    }
  }

  if ($form->{status} eq 'orphaned') {
    if ($form->{db} eq 'customer') {
      $button{'Customer--Delete'}{code} = qq|<input class=submit type=submit name=action value="|.$locale->text('Delete Customers').qq|"> |;
      $button{'Customer--Delete'}{order} = $i++;
    } else {
      $button{'Vendor--Delete'}{code} = qq|<input class=submit type=submit name=action value="|.$locale->text('Delete Vendors').qq|"> |;
      $button{'Vendor--Delete'}{order} = $i++;
    }
  }
 
  foreach $item (split /;/, $myconfig{acs}) {
    delete $button{$item};
  }
  
  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
|;

  $form->hide_form(qw(rowcount callback db path login));
  
  if ($form->{status}) {
    foreach $item (sort { $a->{order} <=> $b->{order} } values %button) {
      print $item->{code};
    }
  }

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
  </form>

</body>
</html>
|;
 
}


sub list_subtotal {

	$column_data{invamount} = "<td align=right>".$form->format_amount(\%myconfig, $invamountsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{invtax} = "<td align=right>".$form->format_amount(\%myconfig, $invtaxsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{invtotal} = "<td align=right>".$form->format_amount(\%myconfig, $invtotalsubtotal, $form->{precision}, "&nbsp;")."</td>";

	$invamountsubtotal = 0;
	$invtaxsubtotal = 0;
	$invtotalsubtotal = 0;

	$column_data{ordamount} = "<td align=right>".$form->format_amount(\%myconfig, $ordamountsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{ordtax} = "<td align=right>".$form->format_amount(\%myconfig, $ordtaxsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{ordtotal} = "<td align=right>".$form->format_amount(\%myconfig, $ordtotalsubtotal, $form->{precision}, "&nbsp;")."</td>";

	$ordamountsubtotal = 0;
	$ordtaxsubtotal = 0;
	$ordtotalsubtotal = 0;

	$column_data{quoamount} = "<td align=right>".$form->format_amount(\%myconfig, $quoamountsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{quotax} = "<td align=right>".$form->format_amount(\%myconfig, $quotaxsubtotal, $form->{precision}, "&nbsp;")."</td>";
	$column_data{quototal} = "<td align=right>".$form->format_amount(\%myconfig, $quototalsubtotal, $form->{precision}, "&nbsp;")."</td>";

	$quoamountsubtotal = 0;
	$quotaxsubtotal = 0;
	$quototalsubtotal = 0;
	
	print "
        <tr class=listsubtotal>
";
	for (@column_index) { print "$column_data{$_}\n" }

	print qq|
        </tr>
|;
 

}


sub list_history {
  
  CT->get_history(\%myconfig, \%$form);
  
  $href = "$form->{script}?action=list_history";
  for (qw(oldsort db path login type transdatefrom transdateto history)) { $href .= "&$_=$form->{$_}" }
  
  $callback = $href;
  $href .= "&direction=$form->{direction}";

  $form->sort_order();
  
  $callback .= "&direction=$form->{direction}";
  
  $form->{l_fxsellprice} = $form->{l_curr};
  @columns = $form->sort_columns(qw(partnumber description qty unit sellprice fxsellprice total curr discount deliverydate projectnumber serialnumber));

  if ($form->{db} eq 'customer') {
    $vcname = $locale->text('Customer');
    $vcnumber = $locale->text('Customer Number');
  } else {
    $vcname = $locale->text('Vendor');
    $vcnumber = $locale->text('Vendor Number');
  }
  
  if ($form->{history} eq 'summary') {
    @columns = $form->sort_columns(qw(partnumber description qty unit sellprice total discount));
  }
  $form->{l_total} = "Y" if $form->{l_sellprice};

  foreach $item (@columns) {
    if ($form->{"l_$item"} eq "Y") {
      push @column_index, $item;

      # add column to href and callback
      $callback .= "&l_$item=Y";
      $href .= "&l_$item=Y";
    }
  }
  
  if ($form->{history} eq 'detail') {
    $option = $locale->text('Detail');
  }
  if ($form->{history} eq 'summary') {
    $option .= $locale->text('Summary');
  }
  if ($form->{name}) {
    $callback .= "&name=".$form->escape($form->{name},1);
    $href .= "&name=".$form->escape($form->{name});
    $option .= "\n<br>$vcname : $form->{name}";
  }
  if ($form->{contact}) {
    $callback .= "&contact=".$form->escape($form->{contact},1);
    $href .= "&contact=".$form->escape($form->{contact});
    $option .= "\n<br>".$locale->text('Contact')." : $form->{contact}";
  }
  if ($form->{"$form->{db}number"}) {
    $callback .= qq|&$form->{db}number=|.$form->escape($form->{"$form->{db}number"},1);
    $href .= "&$form->{db}number=".$form->escape($form->{"$form->{db}number"});
    $option .= qq|\n<br>$vcnumber : $form->{"$form->{db}number"}|;
  }
  if ($form->{email}) {
    $callback .= "&email=".$form->escape($form->{email},1);
    $href .= "&email=".$form->escape($form->{email});
    $option .= "\n<br>".$locale->text('E-mail')." : $form->{email}";
  }
  if ($form->{employee}) {
    $callback .= "&employee=".$form->escape($form->{employee},1);
    $href .= "&employee=".$form->escape($form->{employee});
    $option .= "\n<br>";
    if ($form->{db} eq 'customer') {
      $option .= $locale->text('Salesperson');
    }
    if ($form->{db} eq 'vendor') {
      $option .= $locale->text('Employee');
    }
    $var = $form->{employee};
    $var =~ s/--.*//;
    $option .= " : $var";
  }
  if ($form->{business}) {
    $callback .= "&business=".$form->escape($form->{business},1);
    $href .= "&business=".$form->escape($form->{business});
    $var = $form->{business};
    $var =~ s/--.*//;
    $option .= "\n<br>".$locale->text('Type of Business')." : $var";
  }
  if ($form->{transdatefrom}) {
    $callback .= "&transdatefrom=$form->{transdatefrom}";
    $href .= "&transdatefrom=$form->{transdatefrom}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('From')."&nbsp;".$locale->date(\%myconfig, $form->{transdatefrom}, 1);
  }
  if ($form->{transdateto}) {
    $callback .= "&transdateto=$form->{transdateto}";
    $href .= "&transdateto=$form->{transdateto}";
    if ($form->{transdatefrom}) {
      $option .= " ";
    } else {
      $option .= "\n<br>" if ($option);
    }
    $option .= $locale->text('To')."&nbsp;".$locale->date(\%myconfig, $form->{transdateto}, 1);
  }
  if ($form->{open}) {
    $callback .= "&open=$form->{open}";
    $href .= "&open=$form->{open}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Open');
  }
  if ($form->{closed}) {
    $callback .= "&closed=$form->{closed}";
    $href .= "&closed=$form->{closed}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Closed');
  }


  $form->{callback} = "$callback&sort=$form->{sort}";
  $callback = $form->escape($form->{callback});

  $column_header{partnumber} = qq|<th><a class=listheading href=$href&sort=partnumber>|.$locale->text('Part Number').qq|</a></th>|;
  $column_header{description} = qq|<th><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;

  $column_header{total} = qq|<th class=listheading>|.$locale->text('Total').qq|</th>|;
  $column_header{sellprice} = qq|<th class=listheading>|.$locale->text('Sell Price').qq|</th>|;
  $column_header{fxsellprice} = qq|<th>&nbsp;</th>|;
  
  $column_header{curr} = qq|<th class=listheading>|.$locale->text('Curr').qq|</th>|;
  $column_header{discount} = qq|<th class=listheading>|.$locale->text('Disc').qq|</th>|;
  $column_header{qty} = qq|<th class=listheading>|.$locale->text('Qty').qq|</th>|;
  $column_header{unit} = qq|<th class=listheading>|.$locale->text('Unit').qq|</th>|;
  $column_header{deliverydate} = qq|<th><a class=listheading href=$href&sort=deliverydate>|.$locale->text('Delivery Date').qq|</a></th>|;
  $column_header{projectnumber} = qq|<th><a class=listheading href=$href&sort=projectnumber>|.$locale->text('Project Number').qq|</a></th>|;
  $column_header{serialnumber} = qq|<th><a class=listheading href=$href&sort=serialnumber>|.$locale->text('Serial Number').qq|</a></th>|;
  

# $locale->text('Customer History')
# $locale->text('Vendor History')

  $label = ucfirst $form->{db};
  $form->{title} = $locale->text($label." History") . " / $form->{company}";

  $colspan = $#column_index + 1;

  $form->helpref("list_$form->{db}_history", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>$option</td>
  </tr>
  <tr>
    <td>
      <table width=100%>
	<tr class=listheading>
|;

  for (@column_index) { print "$column_header{$_}\n" }

  print qq|
        </tr>
|;


  $module = 'oe';
  if ($form->{db} eq 'customer') {
    $invlabel = $locale->text('Sales Invoice');
    $ordlabel = $locale->text('Sales Order');
    $quolabel = $locale->text('Quotation');
    
    $ordertype = 'sales_order';
    $quotationtype = 'sales_quotation';
    if ($form->{type} eq 'invoice') {
      $module = 'is';
    }
  } else {
    $invlabel = $locale->text('Vendor Invoice');
    $ordlabel = $locale->text('Purchase Order');
    $quolabel = $locale->text('RFQ');
    
    $ordertype = 'purchase_order';
    $quotationtype = 'request_quotation';
    if ($form->{type} eq 'invoice') {
      $module = 'ir';
    }
  }
    
  $ml = ($form->{db} eq 'vendor') ? -1 : 1;
  $lastndx = $#{$form->{CT}};
  $j = 0;
  $sellprice = 0;
  $discount = 0;
  $qty = 0;

  foreach $ref (@{ $form->{CT} }) {

    if ($ref->{id} ne $sameid) {
      # print the header
      print qq|
        <tr class=listheading>
	  <th colspan=$colspan align=left><a class=listheading href=$form->{script}?action=edit&id=$ref->{ctid}&db=$form->{db}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{name} $ref->{address}</a></th>
	</tr>
|;
    }

    $ref->{sellprice} = $ref->{sellprice} * (1 - $ref->{discount});
    $ref->{fxsellprice} = $ref->{sellprice};
    if ($form->{type} ne 'invoice') {
      $ref->{fxsellprice} = $ref->{sellprice};
    }
    $ref->{sellprice} *= $ref->{exchangerate};

    if ($form->{history} eq 'summary') {
      
      $sellprice += $ref->{sellprice} * $ref->{qty};
      $discount += $ref->{discount} * $ref->{qty};
      $qty += $ref->{qty};

      # check next item
      if ($j < $lastndx) {
	if ($ref->{id} eq $form->{CT}[$j+1]->{id}) {
	  if ($ref->{$form->{sort}} eq $form->{CT}[$j+1]->{$form->{sort}}) {
            $sameid = $ref->{id};
	    $j++;
	    next;
	  }
	}
      }
	
      if ($qty) {
	$ref->{sellprice} = $form->round_amount($sellprice/$qty, $form->{precision});
	$ref->{discount} = $discount/$qty;
	$ref->{qty} = $qty;
      }
      
      $sellprice = 0;
      $discount = 0;
      $qty = 0;
    }

    if ($form->{history} eq 'detail' and $ref->{invid} ne $sameinvid) {
      # print inv, ord, quo number
      $i++; $i %= 2;
      
      print qq|
	  <tr class=listrow$i>
|;

      if ($form->{type} eq 'invoice') {
	print qq|<th align=left colspan=$colspan><a href=${module}.pl?action=edit&id=$ref->{invid}&path=$form->{path}&login=$form->{login}&callback=$callback>$invlabel $ref->{invnumber} / $ref->{employee}</a></th>|;
      }
       
      if ($form->{type} eq 'order') {
	print qq|<th align=left colspan=$colspan><a href=${module}.pl?action=edit&id=$ref->{invid}&type=$ordertype&path=$form->{path}&login=$form->{login}&callback=$callback>$ordlabel $ref->{ordnumber} / $ref->{employee}</a></th>|;
      }

      if ($form->{type} eq 'quotation') {
	print qq|<th align=left colspan=$colspan><a href=${module}.pl?action=edit&id=$ref->{invid}&type=$quotationtype&path=$form->{path}&login=$form->{login}&callback=$callback>$quolabel $ref->{quonumber} / $ref->{employee}</a></th>|;
      }

      print qq|
          </tr>
|;
    }

    for (@column_index) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }

    if ($form->{l_curr}) {
      $column_data{fxsellprice} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{sellprice} / $ref->{exchangerate}, $form->{precision})."</td>";
    }
    $column_data{sellprice} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{sellprice}, $form->{precision})."</td>";
    $column_data{total} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{sellprice} * $ref->{qty}, $form->{precision})."</td>";
      
    $column_data{qty} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{qty} * $ml)."</td>";
    $column_data{discount} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{discount} * 100, 1, "&nbsp;")."</td>";
    $column_data{partnumber} = qq|<td><a href=ic.pl?action=edit&id=$ref->{pid}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{partnumber}</td>|;
    
   
    $i++; $i %= 2;
    print qq|
        <tr class=listrow$i>
|;

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;
    
    $total += $ref->{sellprice} * $ref->{qty} * $ml;

    # check next item for subtotal
    if ($j < $lastndx) {
      if ($ref->{id} ne $form->{CT}[$j+1]->{id}) {
	# print subtotal
	print qq|
	    <tr class=listtotal>
|;
	for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
	$column_data{total} = qq|<th align=right>|.$form->format_amount(\%myconfig, $total, $form->{precision})."</th>";
	for (@column_index) { print "\n$column_data{$_}" }
	$total = 0;
      }
    } else {
      # print subtotal
      print qq|
	    <tr class=listtotal>
|;
      for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
      $column_data{total} = qq|<th align=right>|.$form->format_amount(\%myconfig, $total, $form->{precision})."</th>";
      for (@column_index) { print "\n$column_data{$_}" }
    }
    
    $sameid = $ref->{id};
    $sameinvid = $ref->{invid};
   
    $j++;

  }

  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
  </form>

</body>
</html>
|;
 
}



sub form_header {

  # Info invoice terakhir customer (dimuat di SL/CT.pm create_links).
  my $inv_info = '-';
  if ($form->{last_invnumber}) {
    my $amt = $form->{last_invamount} || 0;
    my $paid = $form->{last_invpaid} || 0;
    my $st = ($amt > 0 && $paid >= $amt) ? '<b style="color:#0a7d12">Lunas</b>'
           : ($paid > 0) ? '<b style="color:#ff8c00">Sebagian</b>'
           : '<b style="color:#d00000">Belum</b>';
    $inv_info = $form->{last_invnumber}.' ('.$form->{last_invcycle}.') &nbsp; '
              . $form->format_amount(\%myconfig, $form->{last_invamount}, ($myconfig{precision} || 2))
              . ' &nbsp; '.$st;
  }

  # Pastikan data paket tersedia saat form di-render ulang (mis. tombol Update).
  if ($form->{db} eq 'customer') {
    $form->{package_part_id} =~ s/--.*// if $form->{package_part_id};
    $form->{package_part_id} *= 1 if $form->{package_part_id};
    if ($form->{package_part_id}) {
      my $dbh = $form->dbconnect(\%myconfig);
      my ($pkg_price, $pkg_desc, $pkg_partnumber) = $dbh->selectrow_array(
        qq|SELECT sellprice, description, partnumber FROM parts WHERE id = ?|,
        undef, $form->{package_part_id});
      my $price = defined $pkg_price ? $form->format_amount(\%myconfig, $pkg_price, 2) : '';
      my $bw = '';
      if (defined $pkg_desc && $pkg_desc =~ /(\d+(?:[.,]\d+)?)/) {
        $bw = $1; $bw =~ s/,/./g;
      }
      $form->{monthly_fee} = $price;
      $form->{bandwidth} = $bw;
      $form->{package_data} = qq|<input type="hidden" id="pkgprice_$form->{package_part_id}" value="|.$form->quote($price).qq|">\n|;
      $form->{package_data} .= qq|<input type="hidden" id="pkgbw_$form->{package_part_id}" value="|.$form->quote($bw).qq|">\n|;
      $form->{package_part_id_selected} = $form->{package_part_id};
      # Jika selectpackage tidak ada atau belum memuat paket terpilih, isi minimal.
      my $sel = $form->unescape($form->{selectpackage} || '');
      if ($sel !~ /\b$form->{package_part_id}--/) {
        my $label = $pkg_desc || '';
        $label .= " ($pkg_partnumber)" if $pkg_partnumber;
        $label .= " - $price" if $price ne '';
        $form->{selectpackage} = $form->escape("\n$form->{package_part_id}--$label\n", 1);
      }
      # Jika all_package ada, rebuild data penuh agar semua opsi punya hidden price/bw.
      if (@{ $form->{all_package} || [] }) {
        $form->{selectpackage} = qq|\n|;
        $form->{package_data} = '';
        for (@{ $form->{all_package} }) {
          my $label = $_->{description};
          $label .= " ($_->{partnumber})" if $_->{partnumber};
          my $p = $form->format_amount(\%myconfig, $_->{sellprice}, 2);
          $label .= " - $p";
          $form->{selectpackage} .= qq|$_->{id}--$label\n|;
          my $pbw = '';
          if ($_->{description} && $_->{description} =~ /(\d+(?:[.,]\d+)?)/) { $pbw = $1; $pbw =~ s/,/./g; }
          $form->{package_data} .= qq|<input type="hidden" id="pkgprice_$_->{id}" value="|.$form->quote($p).qq|">\n|;
          $form->{package_data} .= qq|<input type="hidden" id="pkgbw_$_->{id}" value="|.$form->quote($pbw).qq|">\n|;
        }
        $form->{selectpackage} = $form->escape($form->{selectpackage},1);
      }
    } else {
      $form->{bandwidth} = '' if !$form->{bandwidth} && !$form->{package_part_id};
      $form->{monthly_fee} = '' if !$form->{monthly_fee} && !$form->{package_part_id};
    }
  }

  for (qw(creditlimit threshold registration_fee monthly_fee)) { $form->{$_} = $form->format_amount(\%myconfig, $form->{$_}, $form->{precision}) }
  for (qw(discount cashdiscount)) { $form->{$_} = $form->format_amount(\%myconfig, $form->{$_}) }
 
  for (qw(terms discountterms)) { $form->{$_} = "" if ! $form->{$_} }

  if ($form->{selectcurrency}) {
    $currency = qq|
	  <th align=right>|.$locale->text('Currency').qq|</th>
	  <td><select name=curr>|
	  .$form->select_option($form->{selectcurrency}, $form->{curr})
	  .qq|</select></td>
|;
  }
 
  $taxable = "";
  for (split / /, $form->{taxaccounts}) {
    $form->{"tax_${_}_description"} =~ s/ /&nbsp;/g;
    if ($form->{"tax_$_"}) {
      $taxable .= qq| <input name="tax_$_" value=1 class=checkbox type=checkbox checked>&nbsp;<b>$form->{"tax_${_}_description"}</b>|;
    } else {
      $taxable .= qq| <input name="tax_$_" value=1 class=checkbox type=checkbox>&nbsp;<b>$form->{"tax_${_}_description"}</b>|;
    }
  }

  $form->{taxincluded} = ($form->{taxincluded}) ? "checked" : "";
 
  if ($taxable) {
    $tax = qq|
	  <tr>
	    <td>
	      <table>
	        <tr>
		  <td>$taxable</td>
		  <td><input name=taxincluded class=checkbox type=checkbox value=1 $form->{taxincluded}> <b>|.$locale->text('Tax Included').qq|</b></td>
		</tr>
	      </table>
	    </td>
	  </tr>
|;
  }


  # accounts
  if ($form->{selectarap}) {

    $arapaccount = qq|
        <tr>
 	  <th align=right>|.$locale->text($form->{ARAP}).qq|</th>
	  <td><select name="arap_accno">|
	  .$form->select_option($form->{selectarap}, $form->{arap_accno})
	  .qq|</select>
	  </td>
	  <th align=right>|.$locale->text('Credit Limit').qq|</th>
	  <td><input name=creditlimit class="inputright" size=11 value="$form->{creditlimit}">

 	  &nbsp;<b>|.$locale->text('Pre-Payment').qq|</b>
	  &nbsp;<select name="prepayment_accno">|
	  .$form->select_option($form->{selectarap}, $form->{prepayment_accno})
	  .qq|</select>
	  </td>
	</tr>
|;
 
  }
  
  my $prepaid_checked = (!$form->{billing_type} || $form->{billing_type} eq 'Prabayar') ? ' checked' : '';
  my $postpaid_checked = ($form->{billing_type} eq 'Pascabayar') ? ' checked' : '';
  my $billingclass = ($form->{db} eq 'customer') ? ' class=billing-type-label' : '';
  $billingtype = qq|
        <tr>
	  <th align=right$billingclass>|.$locale->text('Jenis Pembayaran').qq|</th>
	  <td><input type=radio name=billing_type value=Prabayar$prepaid_checked> Prabayar
	      &nbsp;<input type=radio name=billing_type value=Pascabayar$postpaid_checked> Pascabayar</td>
	</tr>
|;

  $discountaccount = qq|
        <tr>
	  <th align=right>|.$locale->text('Terms').qq|</th>
	  <td><b>|.$locale->text('Net').qq|</b> <input name=terms class="inputright" size=3 value="$form->{terms}"> <b>|.$locale->text('days').qq|</b></td>
	</tr>
|.$form->hide_form(qw(discount_accno cashdiscount discountterms));

  if ($form->{selectdiscount}) {

    $discountaccount = qq|
        <tr>
 	  <th align=right>|.$locale->text('Cash Discount').qq|</th>
	  <td><select name="discount_accno">|
	  .$form->select_option($form->{selectdiscount}, $form->{discount_accno})
	  .qq|</select>
	  </td>
	  <th align=right>|.$locale->text('Terms').qq|</th>
	  <td><input name=cashdiscount class="inputright" size=3 value=$form->{cashdiscount}>% / <input name=discountterms class="inputright" size=3 value=$form->{discountterms}> <b>|.$locale->text('Net').qq|</b> <input name=terms class="inputright" size=3 value="$form->{terms}"> <b>|.$locale->text('days').qq|</b></td>
	</tr>
|;
  }
  
  if ($form->{selectpaymentmethod}) {

    $paymentmethod = qq|
 	  &nbsp;<b>|.$locale->text('Method').qq|</b>
	  <select name=paymentmethod>|
	  .$form->select_option($form->{selectpaymentmethod}, $form->{paymentmethod}, 1)
	  .qq|</select>
|;

  }

  if ($form->{selectpayment}) {

    $paymentaccount = qq|
	<tr>
 	  <th align=right>|.$locale->text('Payment').qq|</th>
	  <td><select name="payment_accno">|
	  .$form->select_option($form->{selectpayment}, $form->{payment_accno})
	  .qq|</select>
	  </td>
	  <th align=right>|.$locale->text('Threshold').qq|</th>
	  <td><input name=threshold class="inputright" size=11 value="$form->{threshold}">
	  $paymentmethod
	  </td>
	</tr>
|;
  }
 
 
  $typeofbusiness = qq|
          <th></th>
	  <td></td>
|;

  if ($form->{selectbusiness}) {

    $typeofbusiness = qq|
 	  <th align=right>|.$locale->text('Type of Business').qq|</th>
	  <td><select name=business>|
	  .$form->select_option($form->{selectbusiness}, $form->{business}, 1)
	  .qq|</select>
	  </td>
|;

  }
  
  $pricegroup = qq|<th></th><td></td>|;

  if ($form->{selectpricegroup} && $form->{db} eq 'customer') {
    
    $pricegroup = qq|
 	  <th align=right>|.$locale->text('Pricegroup').qq|</th>
	  <td><select name=pricegroup>|
	  .$form->select_option($form->{selectpricegroup}, $form->{pricegroup}, 1)
	  .qq|</select>
	  </td>
|;
  }
  
  $lang = qq|
          <th></th>
	  <td></td>
|;

  if ($form->{selectlanguage}) {
    
    $lang = qq|
 	  <th align=right>|.$locale->text('Language').qq|</th>
	  <td><select name=language_code>|.$form->select_option($form->{selectlanguage}, $form->{language_code}, undef, 1).qq|</select></td>
|;
  }

  $employeelabel = $locale->text('Salesperson');
  $employeeclass = ' class=salesperson-label';
  $startdateclass = ($form->{db} eq 'customer') ? ' class=startdate-label' : '';
 
  if ($form->{db} eq 'vendor') {
    $gifi = qq|
    	  <th align=right>|.$locale->text('Sub-contract GIFI').qq|</th>
	  <td><input name=gifi_accno size=9 value="|.$form->quote($form->{gifi_accno}).qq|"></td>
|;
    $employeelabel = $locale->text('Employee');
    $employeeclass = '';
  }


  if ($form->{selectemployee}) {
    $employee = qq|
	        <th align=right$employeeclass>$employeelabel</th>
		<td><select name=employee>|
		.$form->select_option($form->{selectemployee}, $form->{employee}, 1)
		.qq|</select>
		</td>
|;
  }


# $locale->text('Add Customer')
# $locale->text('Add Vendor')
# $locale->text('Edit Customer')
# $locale->text('Edit Vendor')

  if ($form->{db} eq 'customer') {
    $vcname = $locale->text('Customer');
    $vcnumber = $locale->text('Customer Number');
    $form->{title} = $locale->text("$form->{title} Customer");
  } else {
    $vcname = $locale->text('Vendor');
    $vcnumber = $locale->text('Vendor Number');
    $form->{title} = $locale->text("$form->{title} Vendor");
  }

  $typeofcontact{company} = "checked" if $form->{typeofcontact} eq 'company';
  $typeofcontact{person} = "checked" if $form->{typeofcontact} eq 'person';
  
  $typeofcontact = qq|
              <input type=hidden name=action value="update">
	      <tr>
	        <td align=center><b>|.$locale->text('Type').qq|</b>
		<input name=typeofcontact type=radio value="company" $typeofcontact{company} onClick="javascript:main.submit()">|.$locale->text('Company').qq|
		<input name=typeofcontact type=radio value="person" $typeofcontact{person} onClick="javascript:main.submit()">|.$locale->text('Person').qq|
		</td>
	      </tr>
|;
   

  for (qw(M F)) { $gender{$_} = "checked" if $form->{gender} eq $_ }
  
  if ($form->{typeofcontact} eq 'person') {
      
    $name = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Salutation').qq|</th>
		<td><input name=salutation size=35 maxlength=32 value="|.$form->quote($form->{salutation}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('First Name').qq|</th>
		<td><input name=firstname size=35 maxlength=31 value="|.$form->quote($form->{firstname}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Last Name').qq|</th>
		<td><input name=lastname size=35 maxlength=32 value="|.$form->quote($form->{lastname}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Title').qq|</th>
		<td><input name=contacttitle size=35 maxlength=32 value="|.$form->quote($form->{contacttitle}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Occupation').qq|</th>
		<td><input name=occupation size=35 maxlength=32 value="|.$form->quote($form->{occupation}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right></th>
		<td><input name=gender type=radio value="M" $gender{M}>|.$locale->text('Male').qq|
		<input name=gender type=radio value="F" $gender{F}>|.$locale->text('Female').qq|
		</td>
	      </tr>
|;

  } else {

    $name = qq|
 	      <tr>
		<th align=right nowrap>$vcname <font color=red>*</font></th>
		<td><input name=name size=35 maxlength=64 value="|.$form->quote($form->{name}).qq|"></td>
	      </tr>
|;
    $contact = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Salutation').qq|</th>
		<td><input name=salutation size=35 maxlength=32 value="|.$form->quote($form->{salutation}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('First Name').qq|</th>
		<td><input name=firstname size=35 maxlength=31 value="|.$form->quote($form->{firstname}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Last Name').qq|</th>
		<td><input name=lastname size=35 maxlength=32 value="|.$form->quote($form->{lastname}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Title').qq|</th>
		<td><input name=contacttitle size=35 maxlength=32 value="|.$form->quote($form->{contacttitle}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Occupation').qq|</th>
		<td><input name=occupation size=35 maxlength=32 value="|.$form->quote($form->{occupation}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right></th>
		<td><input name=gender type=radio value="M" $gender{M}>|.$locale->text('Male').qq|
		<input name=gender type=radio value="F" $gender{F}>|.$locale->text('Female').qq|
		</td>
	      </tr>
|;

  } 

  if ($form->{id} && $form->{"lock_$form->{db}number"}) {
    $number = qq|
	      <tr>
		<th align=right nowrap>$vcnumber</th>
		<td>|.$form->quote($form->{"$form->{db}number"}).qq|</td>
	      </tr>|.$form->hide_form("lock_$form->{db}number")
              .$form->hide_form("$form->{db}number");
  } else {
    $number = qq|
	      <tr>
		<th align=right nowrap>$vcnumber</th>
		<td><input name="$form->{db}number" size=35 maxlength=32 value="|.$form->quote($form->{"$form->{db}number"}).qq|"></td>
	      </tr>|;
  }

  $form->{remittancevoucher} = ($form->{remittancevoucher}) ? "checked" : "";

  $reference_documents = &references;

  # Foto KTP yang sudah ter-upload tersimpan sebagai Reference
  # Document berketerangan "KTP ...". Tampilkan di tepat di bawah
  # dropdown Site (di atas isian No. KTP), bukan hanya di daftar
  # Reference Documents di bawah. Baris terakhir yang cocok dipakai,
  # jadi upload KTP baru menggantikan tampilan yang lama.
  my $ktp_display = "";
  for my $i (1 .. $form->{reference_rows}) {
    my $desc = $form->{"referencedescription_$i"} || "";
    next unless $desc =~ /^KTP(?:\s|$)/;
    my $arch = $form->{"referencearchive_id_$i"} || "";
    my $fname = $form->{"referencefilename_$i"} || "";
    $fname =~ s/[<>"]//g;
    if ($form->{"referencetmpfile_$i"}) {
      # picked but not archived yet (Add form, or after Update on a
      # new customer): preview the picked file itself, enlarged
      my $tmp = $form->{"referencetmpfile_$i"};
      $tmp =~ s/^.*[\\\/]//;
      my $src = qq|ct.pl?action=display_ktp_tmp&login=$form->{login}&path=$form->{path}&tmpfile=$tmp|;
      if ($fname =~ /\.(jpe?g|png|gif|webp|bmp)$/i) {
        $ktp_display = qq|<tr><th align=right nowrap>KTP</th><td><a href="$src" target=popup><img src="$src" style="width:480px;max-width:100%;height:auto;max-height:400px;object-fit:contain;border:1px solid #ccc" alt="KTP"></a><br><b>|.$form->quote($fname).qq|</b> <small>(baru dipilih, belum disimpan — klik Save)</small></td></tr>\n|;
      } else {
        $ktp_display = qq|<tr><th align=right nowrap>KTP</th><td><a href="$src" target=popup>|.$form->quote($fname).qq|</a> <small>(baru dipilih, belum disimpan — klik Save)</small></td></tr>\n|;
      }
    } elsif ($arch =~ /^\d+$/ && $arch > 0) {
      my $href = qq|rd.pl?action=display_documents&login=$form->{login}&path=$form->{path}&id=$arch|;
      if ($fname =~ /\.(jpe?g|png|gif|webp|bmp)$/i) {
        $ktp_display = qq|<tr><th align=right nowrap>KTP</th><td><a href="$href" target=popup><img src="$href" style="width:480px;max-width:100%;height:auto;max-height:400px;object-fit:contain;border:1px solid #ccc" alt="KTP"></a><br><a href="$href" target=popup>|.$form->quote($fname).qq|</a></td></tr>\n|;
      } else {
        $ktp_display = qq|<tr><th align=right nowrap>KTP</th><td><a href="$href" target=popup>|.$form->quote($fname).qq|</a></td></tr>\n|;
      }
    }
  }


  # Crop foto KTP sebelum file dikirim: setelah file dipilih, kotak
  # crop rasio kartu KTP muncul tepat di bawah baris Foto KTP. Kotak
  # bisa digeser dan sudutnya ditarik (rasio bisa dilepas). Terapkan
  # Crop mengganti isi input file dengan hasil crop (JPEG), jadi
  # Save/Update mengirim gambar yang sudah pas. Tanpa crop (atau
  # crop dibatalkan) foto asli yang dikirim seperti sebelumnya.
  $ktp_crop_js = <<'KTPJS';
<script type="text/javascript">
var ktpCrop = { orig: null, url: null, box: null, drag: null, inited: false };
function ktpCropStatus(t) { var el = document.getElementById('ktpCropStatus'); if (el) el.textContent = t; }
function ktpCropRender() {
  var boxEl = document.getElementById('ktpCropBox');
  if (!boxEl || !ktpCrop.box) return;
  boxEl.style.left = ktpCrop.box.x + 'px';
  boxEl.style.top = ktpCrop.box.y + 'px';
  boxEl.style.width = ktpCrop.box.w + 'px';
  boxEl.style.height = ktpCrop.box.h + 'px';
}
function ktpCropClamp(b) {
  var img = document.getElementById('ktpCropImg');
  var W = img.clientWidth, H = img.clientHeight;
  var lockEl = document.getElementById('ktpCropLock');
  var ratio = 1.586;
  if (b.w < 40) b.w = 40;
  if (b.h < 30) b.h = 30;
  if (b.x < 0) b.x = 0;
  if (b.y < 0) b.y = 0;
  if (b.x + b.w > W) b.w = W - b.x;
  if (b.y + b.h > H) b.h = H - b.y;
  if (lockEl && lockEl.checked) {
    b.h = Math.round(b.w / ratio);
    if (b.y + b.h > H) { b.h = H - b.y; b.w = Math.round(b.h * ratio); }
    if (b.x + b.w > W) { b.w = W - b.x; b.h = Math.round(b.w / ratio); }
    if (b.h < 30) { b.h = 30; b.w = Math.round(b.h * ratio); }
    if (b.x + b.w > W) b.w = W - b.x;
    if (b.y + b.h > H) b.h = H - b.y;
  }
  if (b.w < 40) b.w = 40;
  if (b.h < 30) b.h = 30;
  return b;
}
function ktpCropDefault() {
  var img = document.getElementById('ktpCropImg');
  var boxEl = document.getElementById('ktpCropBox');
  var W = img.clientWidth, H = img.clientHeight;
  if (!W || !H) return;
  var ratio = 1.586;
  var w = Math.round(W * 0.86), h = Math.round(w / ratio);
  if (h > H * 0.92) { h = Math.round(H * 0.92); w = Math.round(h * ratio); }
  ktpCrop.box = { x: Math.round((W - w) / 2), y: Math.round((H - h) / 2), w: w, h: h };
  boxEl.style.display = '';
  ktpCropRender();
}
function ktpCropDragStart(e, mode, dir) {
  if (!ktpCrop.box) return;
  e.preventDefault();
  ktpCrop.drag = { mode: mode, dir: dir, x0: e.clientX, y0: e.clientY,
    start: { x: ktpCrop.box.x, y: ktpCrop.box.y, w: ktpCrop.box.w, h: ktpCrop.box.h } };
}
function ktpCropDragMove(e) {
  if (!ktpCrop.drag) return;
  var d = ktpCrop.drag;
  var dx = e.clientX - d.x0, dy = e.clientY - d.y0;
  var b = { x: d.start.x, y: d.start.y, w: d.start.w, h: d.start.h };
  var lockEl = document.getElementById('ktpCropLock');
  var locked = !!(lockEl && lockEl.checked);
  var ratio = 1.586;
  var right = d.start.x + d.start.w, bottom = d.start.y + d.start.h;
  if (d.mode == 'move') {
    b.x = d.start.x + dx;
    b.y = d.start.y + dy;
  } else {
    if (d.dir.indexOf('e') >= 0) { b.w = d.start.w + dx; }
    if (d.dir.indexOf('w') >= 0) { b.w = d.start.w - dx; b.x = right - b.w; }
    if (d.dir.indexOf('s') >= 0) { b.h = d.start.h + dy; }
    if (d.dir.indexOf('n') >= 0) { b.h = d.start.h - dy; b.y = bottom - b.h; }
    if (locked) {
      b.h = Math.round(b.w / ratio);
      if (d.dir.indexOf('n') >= 0) b.y = bottom - b.h;
    }
  }
  ktpCrop.box = ktpCropClamp(b);
  ktpCropRender();
}
function ktpCropDragEnd() { ktpCrop.drag = null; }
function ktpCropInitDrag() {
  if (ktpCrop.inited) return;
  ktpCrop.inited = true;
  var boxEl = document.getElementById('ktpCropBox');
  boxEl.addEventListener('pointerdown', function (e) {
    var t = e.target;
    if (t && t.className && t.className.indexOf('ktpCropHandle') >= 0) return;
    ktpCropDragStart(e, 'move', '');
  });
  var handles = document.querySelectorAll('.ktpCropHandle');
  for (var i = 0; i < handles.length; i++) {
    (function (el) {
      el.addEventListener('pointerdown', function (e) {
        e.stopPropagation();
        ktpCropDragStart(e, 'resize', el.getAttribute('data-dir') || 'se');
      });
    })(handles[i]);
  }
  document.addEventListener('pointermove', ktpCropDragMove);
  document.addEventListener('pointerup', ktpCropDragEnd);
}
function ktpCropSelect(input) {
  var row = document.getElementById('ktp_crop_row');
  var img = document.getElementById('ktpCropImg');
  var file = input.files && input.files[0];
  if (!file || file.type.indexOf('image/') !== 0) {
    row.style.display = 'none';
    ktpCrop.orig = null;
    return;
  }
  ktpCrop.orig = file;
  ktpCropInitDrag();
  if (ktpCrop.url) URL.revokeObjectURL(ktpCrop.url);
  ktpCrop.url = URL.createObjectURL(file);
  img.onload = function () {
    ktpCropDefault();
    ktpCropStatus('Geser kotak / tarik sudutnya agar pas menutupi KTP, lalu klik Terapkan Crop.');
  };
  img.src = ktpCrop.url;
  row.style.display = '';
}
function ktpCropSetFile(f) {
  var input = document.getElementById('ktpimage');
  try {
    var dt = new DataTransfer();
    dt.items.add(f);
    input.files = dt.files;
    return true;
  } catch (e) {
    alert('Browser ini tidak mendukung crop otomatis. Foto asli yang akan dikirim.');
    return false;
  }
}
function ktpCropApply() {
  var img = document.getElementById('ktpCropImg');
  var boxEl = document.getElementById('ktpCropBox');
  if (!ktpCrop.orig || !ktpCrop.box || !img.naturalWidth) return;
  var sx = ktpCrop.box.x * img.naturalWidth / img.clientWidth;
  var sy = ktpCrop.box.y * img.naturalHeight / img.clientHeight;
  var sw = ktpCrop.box.w * img.naturalWidth / img.clientWidth;
  var sh = ktpCrop.box.h * img.naturalHeight / img.clientHeight;
  var canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(sw));
  canvas.height = Math.max(1, Math.round(sh));
  var ctx = canvas.getContext('2d');
  ctx.drawImage(img, sx, sy, sw, sh, 0, 0, canvas.width, canvas.height);
  if (!canvas.toBlob) { alert('Browser ini tidak mendukung crop. Foto asli yang akan dikirim.'); return; }
  canvas.toBlob(function (blob) {
    if (!blob) { ktpCropStatus('Crop gagal dibuat. Foto asli tetap dipakai bila disimpan.'); return; }
    var base = ktpCrop.orig.name.replace(/\.[^.]+$/, '') || 'ktp';
    var f = new File([blob], base + '.jpg', { type: 'image/jpeg' });
    if (!ktpCropSetFile(f)) return;
    boxEl.style.display = 'none';
    ktpCropStatus('Sudah di-crop: ' + base + '.jpg — klik Save/Update');
  }, 'image/jpeg', 0.92);
}
function ktpCropReset() {
  var boxEl = document.getElementById('ktpCropBox');
  if (!ktpCrop.orig) return;
  if (!ktpCropSetFile(ktpCrop.orig)) return;
  boxEl.style.display = '';
  if (ktpCrop.box) ktpCropRender();
  ktpCropStatus('Crop dibatalkan — foto asli dipakai. Atur kotak lagi lalu Terapkan Crop bila perlu.');
}
</script>
KTPJS

  $ktp_crop_row = qq|
	      <tr id="ktp_crop_row" style="display:none">
		<th align=right nowrap>Crop KTP</th>
		<td>
		  <div id="ktpCropWrap" style="position:relative;display:inline-block;line-height:0;max-width:480px">
		    <img id="ktpCropImg" style="width:480px;max-width:100%;height:auto;display:block;border:1px solid #ccc" draggable="false" alt="KTP">
		    <div id="ktpCropBox" style="position:absolute;border:2px solid red;box-shadow:0 0 0 9999px rgba(0,0,0,0.45);cursor:move;touch-action:none;display:none">
		      <div class="ktpCropHandle" data-dir="nw" style="position:absolute;width:16px;height:16px;background:red;border:2px solid white;left:-9px;top:-9px;cursor:nwse-resize;touch-action:none"></div>
		      <div class="ktpCropHandle" data-dir="ne" style="position:absolute;width:16px;height:16px;background:red;border:2px solid white;right:-9px;top:-9px;cursor:nesw-resize;touch-action:none"></div>
		      <div class="ktpCropHandle" data-dir="sw" style="position:absolute;width:16px;height:16px;background:red;border:2px solid white;left:-9px;bottom:-9px;cursor:nesw-resize;touch-action:none"></div>
		      <div class="ktpCropHandle" data-dir="se" style="position:absolute;width:16px;height:16px;background:red;border:2px solid white;right:-9px;bottom:-9px;cursor:nwse-resize;touch-action:none"></div>
		    </div>
		  </div>
		  <div style="line-height:normal;margin-top:4px">
		    <input type="button" value="Terapkan Crop" onclick="ktpCropApply()">
		    <input type="button" value="Pakai Foto Asli" onclick="ktpCropReset()">
		    <label><input type="checkbox" id="ktpCropLock" class="checkbox" checked> Kunci rasio KTP</label><br>
		    <small id="ktpCropStatus">Geser kotak / tarik sudutnya agar pas menutupi KTP, lalu Terapkan Crop.</small>
		  </div>
		  $ktp_crop_js
		</td>
	      </tr>
|;

  $form->{title} .= " / $form->{company}";

  $form->header;

  &calendar;

  print qq|

<form method="post" name="main" enctype="multipart/form-data" action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr>
    <td>
      <table width=100%>
	<tr class=listheading>
	  <th class=listheading colspan=2>|.$locale->text('Billing Address').qq|</th>
	</tr>
	      $typeofcontact
        <tr valign=top>
	  <td width=38%>
	    <table>

              $number


	      $name
	      
	      <tr>
		<th align=right nowrap>|.$locale->text('Address').qq|</th>
		<td><input name=address1 size=35 maxlength=32 value="|.$form->quote($form->{address1}).qq|"></td>
	      </tr>
	      <tr>
		<th></th>
		<td><input name=address2 size=35 maxlength=32 value="|.$form->quote($form->{address2}).qq|"></td>
	      </tr>
	      <tr>
		<th></th>
		<td><input name=address3 size=35 maxlength=32 value="|.$form->quote($form->{address3}).qq|"></td>
	      </tr>
	      <tr>
		<th></th>
		<td><input name=address4 size=35 maxlength=32 value="|.$form->quote($form->{address4}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('City').qq|</th>
		<td><input name=city size=35 maxlength=32 value="|.$form->quote($form->{city}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('State/Province').qq|</th>
		<td><input name=state size=35 maxlength=32 value="|.$form->quote($form->{state}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Zip/Postal Code').qq|</th>
		<td><input name=zipcode size=11 maxlength=10 value="|.$form->quote($form->{zipcode}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Country').qq|</th>
		<td><input name=country size=35 maxlength=32 value="|.$form->quote($form->{country}).qq|"></td>
	      </tr>
	    </table>
	  </td>

	  <td width=62%>
	    <table>
	      $contact
	      <tr>
		<th align=right nowrap>NoHP/WhatsApp1</th>
		<td><input name=phone size=22 maxlength=20 value="$form->{phone}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>NoHP/WhatsApp2</th>
		<td><input name=phone2 size=22 maxlength=20 value="$form->{phone2}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>NoHP/WhatsApp3</th>
		<td><input name=phone3 size=22 maxlength=20 value="$form->{phone3}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Fax').qq|</th>
		<td><input name=fax size=22 maxlength=20 value="$form->{fax}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Mobile').qq|</th>
		<td><input name=mobile size=22 maxlength=20 value="$form->{mobile}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('E-mail').qq|</th>
		<td><input name=email size=35 value="$form->{email}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Cc').qq|</th>
		<td><input name=cc size=35 value="$form->{cc}"></td>
	      </tr>
    	      <tr>
		<th align=right nowrap>|.$locale->text('Bcc').qq|</th>
		<td><input name=bcc size=35 value="$form->{bcc}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Site').qq|</th>
		<td><select name=site>|
		.$form->select_option($form->{selectsite}, $form->{site})
		.qq|</select></td>
	      </tr>
	      $ktp_display
	      <tr>
		<th align=right nowrap>Foto KTP</th>
		<td><input name=ktpimage id=ktpimage type=file size=40 onchange="ktpCropSelect(this)"> <small>upload foto/scan KTP, lalu Save</small></td>
	      </tr>
	      $ktp_crop_row
	      <tr>
		<th align=right nowrap>|.$locale->text('No. KTP').qq|</th>
		<td><input name=ktp size=35 maxlength=64 value="|.$form->quote($form->{ktp}).qq|"></td>
	      </tr>
	      <tr valign=top>
		<th align=right nowrap>|.$locale->text('Lokasi Terpasang/Patokan Rumah').qq|</th>
		<td><textarea name=lokasi_patokan_rumah rows=2 cols=35 wrap=soft style="width:auto;resize:both">|.$form->quote($form->{lokasi_patokan_rumah}).qq|</textarea></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Latitude').qq|</th>
		<td><input name=latitude size=35 value="$form->{latitude}" placeholder="-7.112233"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Longitude').qq|</th>
		<td><input name=longitude size=35 value="$form->{longitude}" placeholder="110.445566"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Lokasi ODP').qq|</th>
		<td><input name=odp_location size=35 value="$form->{odp_location}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('PON').qq|</th>
		<td><input name=pon size=20 value="$form->{pon}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Panjang Kabel').qq|</th>
		<td><input name=cable_length size=20 value="$form->{cable_length}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Sinyal Redaman (dBm)').qq|</th>
		<td><input name=signal_dbm size=20 value="$form->{signal_dbm}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Jenis Perangkat').qq|</th>
		<td><input name=device_type size=35 value="$form->{device_type}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('IP address').qq|</th>
		<td><input name=ip_address size=35 value="$form->{ip_address}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('PPPoE username').qq|</th>
		<td><input name=pppoe_username size=35 value="$form->{pppoe_username}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('PPPoE password').qq|</th>
		<td><input name=pppoe_password size=35 value="$form->{pppoe_password}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Paket Internet').qq|</th>
		<td><select name=package_part_id onchange="setPackagePrice(this)">|
		.$form->select_option($form->{selectpackage}, $form->{package_part_id_selected} || $form->{package_part_id}, undef, 1)
		.qq|</select>
		$form->{package_data}</td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Bandwidth (Mbps)').qq|</th>
		<td><input name=bandwidth id=bandwidth size=20 value="$form->{bandwidth}" readonly tabindex="-1" style="background-color:#eee;border:1px solid #ccc;color:#555;pointer-events:none"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Biaya Registrasi').qq|</th>
		<td><input name=registration_fee size=20 value="$form->{registration_fee}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Biaya Bulanan').qq|</th>
		<td><input name=monthly_fee id=monthly_fee size=20 value="$form->{monthly_fee}" readonly tabindex="-1" style="background-color:#eee;border:1px solid #ccc;color:#555;pointer-events:none"></td>
	      </tr>
	      <script>
	      function lockField(el,lock){
		if(!el) return;
		el.readOnly=lock; el.tabIndex=lock?-1:0;
		el.style.backgroundColor=lock?'#eee':'';
		el.style.border=lock?'1px solid #ccc':'';
		el.style.color=lock?'#555':'';
		el.style.pointerEvents=lock?'none':'';
	      }
	      function setPackagePrice(sel){
		var p=document.getElementById('pkgprice_'+sel.value);
		var b=document.getElementById('pkgbw_'+sel.value);
		var m=document.getElementById('monthly_fee');
		var bw=document.getElementById('bandwidth');
		if(p&&m){
		  m.value=p.value; lockField(m,true);
		  if(bw){bw.value=b?b.value:''; lockField(bw,true);}
		} else {
		  if(m){m.value=''; lockField(m,false);}
		  if(bw){bw.value=''; lockField(bw,false);}
		}
	      }
	      setPackagePrice(document.getElementsByName('package_part_id')[0]);
	      </script>
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
    $tax
  <tr>
    <td>
      <table>
        <tr valign=top>
	  <td>
	    <table>
	      $arapaccount
	      $paymentaccount
	      $billingtype
	      $discountaccount
	    </table>
	  </td>
	</tr>  
      </table>
    </td>
  </tr>

  <tr>
    <td>
      <table>
	|.($form->{db} eq 'customer' ? qq|<tr>
	  $currency
	  <th align=right>|.$locale->text('Tanggal Registrasi').qq|</th>
	  <td nowrap><input name=registrationdate size=11 class=date title="$myconfig{dateformat}" value="$form->{registrationdate}">|.&js_calendar("main", "registrationdate").qq|</td>
	</tr>
	<tr>
	  <td></td><td></td>
	  <th align=right$startdateclass>|.$locale->text('Cron Startdate').qq| <font color=red>*</font></th>
	  <td nowrap><input name=startdate size=11 class=date title="$myconfig{dateformat}" value=$form->{startdate}>|.&js_calendar("main", "startdate").qq|</td>
	</tr>| : qq|<tr>
	  $currency
	  <th align=right>|.$locale->text('Startdate').qq|</th>
	  <td nowrap><input name=startdate size=11 class=date title="$myconfig{dateformat}" value=$form->{startdate}>|.&js_calendar("main", "startdate").qq|</td>
	</tr>|).qq|
	<tr>
	  $pricegroup
	  <th align=right style="color:#999">|.$locale->text('Enddate').qq|</th>
	  <td nowrap><input name=enddate size=11 class=date title="$myconfig{dateformat}" value="$form->{enddate}" style="background-color:#eee;color:#999">|.&js_calendar("main", "enddate").qq|</td>
	</tr>
	|.($form->{db} eq 'customer' ? qq|
	      <tr valign=top><td></td><td></td>
		<th align=right nowrap valign=top>Resume Tagihan</th>
		<td valign=top><input name=billing_resume size=11 class=date title="$myconfig{dateformat}" value="$form->{billing_resume}" placeholder="$form->{resume_suggest}">|.&js_calendar("main", "billing_resume").qq|<br><span style="color:#555">kosong = siklus mengikuti startdate|.($form->{billing_resume} ? ' &middot; <span style="color:#888">cron baseline: '.$form->{resume_suggest}.'</span>' : ' (abu-abu = cron baseline)').qq|</span></td>
	      </tr>
	      <tr valign=top><td></td><td></td>
		<th align=right nowrap valign=top>Tanggal Hari Tagih</th>
		<td valign=top><input name=billing_day size=3 value="$form->{billing_day}"><br><span style="color:#555">tanggal invoice tiap bulan (1-31, kosong = tanggal startdate)</span></td>
	      </tr>
	      <tr><td></td><td></td>
		<th align=right nowrap>Invoice Terakhir</th>
		<td nowrap>|.$inv_info.qq|</td>
	      </tr>
	      <tr><td></td><td></td>
	 <th align=right nowrap>|.$locale->text('Status').qq|</th>
	 <td>
	   <select name=isp_status>
	     <option value="Aktif"|.(($form->{isp_status} || '') eq 'Suspend' ? '' : ' selected').qq|>Aktif</option>
	     <option value="Suspend"|.(($form->{isp_status} || '') eq 'Suspend' ? ' selected' : '').qq|>Suspend</option>
	   </select>
	   &nbsp;<b style="color:|.(($form->{isp_status} || '') eq 'Suspend' ? '#ff0000' : '#008000').qq|">|.(($form->{isp_status} || '') eq 'Suspend' ? '- - - - -| SUSPEND' : '- - - - -| AKTIF').qq|</b>
	 </td>
	      </tr>| : '').qq|
	<tr>
	  <th align=right>|.$locale->text('Discount').qq|</th>
	  <td><input name=discount class="inputright" size=4 value="$form->{discount}">
	  <b>%</b></td>

	  $lang
	</tr>
	<tr>
	  $typeofbusiness
	  $gifi
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Tax Number / SSN').qq|</th>
	  <td><input name=taxnumber size=20 value="|.$form->quote($form->{taxnumber}).qq|"></td>
	  <th align=right>|.$locale->text('SIC').qq|</th>
	  <td><input name=sic_code size=6 maxlength=6 value="|.$form->quote($form->{sic_code}).qq|"></td>
	</tr>
	<tr valign=top>
	  $employee
	  <td colspan=4>
	    <table width=100%>
	      <tr valign=top>
		<th width=1% align=left nowrap>|.$locale->text('Notes').qq|</th>
		<td><textarea name=notes rows=3 cols=40 wrap=soft>$form->{notes}</textarea></td>
	      </tr>
	    </table>
	  </td>
	</tr>
	<tr valign=top>
	  <td colspan=2>
	    <table>
	      <tr>
		<th align=right nowrap>|.$locale->text('Bank').qq|</th>
		<td><input name=bankname size=35 maxlength=64 value="|.$form->quote($form->{bankname}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Address').qq|</th>
		<td><input name=bankaddress1 size=35 maxlength=32 value="|.$form->quote($form->{bankaddress1}).qq|"></td>
	      </tr>
	      <tr>
		<th></th>
		<td><input name=bankaddress2 size=35 maxlength=32 value="|.$form->quote($form->{bankaddress2}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('City').qq|</th>
		<td><input name=bankcity size=35 maxlength=32 value="|.$form->quote($form->{bankcity}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('State/Province').qq|</th>
		<td><input name=bankstate size=35 maxlength=32 value="|.$form->quote($form->{bankstate}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Zip/Postal Code').qq|</th>
		<td><input name=bankzipcode size=11 maxlength=10 value="|.$form->quote($form->{bankzipcode}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Country').qq|</th>
		<td><input name=bankcountry size=35 maxlength=32 value="|.$form->quote($form->{bankcountry}).qq|"></td>
	      </tr>
	    </table>
	  </td>
	  <td colspan=4>
	    <table>
	      <tr>
		<th align=right>|.$locale->text('IBAN').qq|</th>
		<td><input name=iban size=35 maxlength=34 value="$form->{iban}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('BIC').qq|</th>
		<td><input name=bic size=11 maxlength=11 value="$form->{bic}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Member Number').qq|</th>
		<td><input name=membernumber size=20 value="$form->{membernumber}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('BC Number').qq|</th>
		<td><input name=clearingnumber size=20 value="$form->{clearingnumber}"></td>
	      </tr>
	      <tr>
		<td align=right><input name=remittancevoucher class=checkbox type=checkbox value=1 $form->{remittancevoucher}></td>
		<th align=left>|.$locale->text('Remittance Voucher').qq|</th>
	      </tr>
	    </table>
	  </td>
	</tr>
	<tr>
	  <td colspan=4>
	    $reference_documents
	  </td>
	</tr>
      </table>
    </td>
  </tr>
|.($form->{db} eq 'customer' ? qq|  <tr>
    <td><small><b style="color:#856404">Geser Hari Tagih (manual):</b> isi <b>Resume Tagihan</b> = siklus pertama anchor baru yang belum ditagih &gt;= invoice terakhir, lalu <b>Hari Tagih</b> baru (otomatis dinormalisasi ke hari tagih tsb; saat Aktif wajib tepat siklus berikutnya, tidak bisa lompat/mundur). Jangan ubah Cron Startdate. Cek hasil di AR &gt; Status Cron. Jeda tagih sementara pakai Status Suspend, bukan resume jauh.</small></td>
  </tr>| : '').qq|
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;


  $form->hide_form(map { "tax_${_}_description" } (split / /, $form->{taxaccounts})) if $form->{taxaccounts};
  $form->hide_form(map { "select$_" } qw(currency arap discount payment business pricegroup site package language employee paymentmethod));
  $form->hide_form(map { "shipto$_" } qw(name address1 address2 city state zipcode country contact phone fax email));

}



sub form_footer {

  %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
             'Save' => { ndx => 2, key => 'S', value => $locale->text('Save') },
             'Shipping Address' => { ndx => 3, key => 'H', value => $locale->text('Shipping Address') },
             'Save as new' => { ndx => 4, key => 'N', value => $locale->text('Save as new') },
	     'AR Transaction' => { ndx => 7, key => 'A', value => $locale->text('AR Transaction') },
	     'Credit Note' => { ndx => 8, key => 'E', value => $locale->text('Credit Note') },
	     'AP Transaction' => { ndx => 9, key => 'A', value => $locale->text('AP Transaction') },
	     'Debit Note' => { ndx => 10, key => 'E', value => $locale->text('Debit Note') },
	     'Sales Invoice' => { ndx => 11, key => 'I', value => $locale->text('Sales Invoice') },
	     'Credit Invoice' => { ndx => 12, key => 'R', value => $locale->text('Credit Invoice') },
	     'POS' => { ndx => 13, key => 'C', value => $locale->text('POS') },
	     'Sales Order' => { ndx => 14, key => 'O', value => $locale->text('Sales Order') },
	     'Quotation' => { ndx => 15, key => 'Q', value => $locale->text('Quotation') },
	     'Vendor Invoice' => { ndx => 16, key => 'I', value => $locale->text('Vendor Invoice') },
	     'Debit Invoice' => { ndx => 17, key => 'R', value => $locale->text('Debit Invoice') },
	     'Purchase Order' => { ndx => 18, key => 'O', value => $locale->text('Purchase Order') },
	     'RFQ' => { ndx => 19, key => 'Q', value => $locale->text('RFQ') },
	     'Pricelist' => { ndx => 20, key => 'P', value => $locale->text('Pricelist') },
	     'New Number' => { ndx => 21, key => 'M', value => $locale->text('New Number') },
	     'Delete' => { ndx => 22, key => 'D', value => $locale->text('Delete') },
	    );
  
  
  %f = ();
  
  if ($form->{db} eq 'customer') {
    if ($myconfig{acs} !~ /Customers--Add Customer/) {
      $f{'Save'} = 1;
      $f{'New Number'} = 1;
      $f{'Shipping Address'} = 1;
      $f{'Update'} = 1;

      if ($form->{id}) {
	$f{'Save as new'} = 1;
	if ($form->{status} eq 'orphaned') {
	  $f{'Delete'} = 1;
	}
      }
    }
    
    if ($myconfig{acs} !~ /AR--AR/) {
      if ($myconfig{acs} !~ /AR--Add Transaction/) {
	$f{'AR Transaction'} = 1;
      }
      if ($myconfig{acs} !~ /AR--Credit Note/) {
	$f{'Credit Note'} = 1;
      }
      if ($myconfig{acs} !~ /AR--Sales Invoice/) {
	$f{'Sales Invoice'} = 1;
      }
      if ($myconfig{acs} !~ /AR--Credit Invoice/) {
	$f{'Credit Invoice'} = 1;
      }
    }
    if ($myconfig{acs} !~ /POS--POS/) {
      if ($myconfig{acs} !~ /POS--Sale/) {
	$f{'POS'} = 1;
      }
    }
    if ($myconfig{acs} !~ /Order Entry--Order Entry/) {
      if ($myconfig{acs} !~ /Order Entry--Sales Order/) {
	$f{'Sales Order'} = 1;
      }
    }
    if ($myconfig{acs} !~ /Quotations--Quotations/) {
      if ($myconfig{acs} !~ /Quotations--Quotation/) {
	$f{'Quotation'} = 1;
      }
    }
  }
  
  if ($form->{db} eq 'vendor') {
    if ($myconfig{acs} !~ /Vendors--Add Vendor/) {
      $f{'Save'} = 1;
      $f{'New Number'} = 1;
      $f{'Shipping Address'} = 1;
      $f{'Update'} = 1;

      if ($form->{id}) {
	$f{'Save as new'} = 1;
	if ($form->{status} eq 'orphaned') {
	  $f{'Delete'} = 1;
	}
      }
    }
 
    if ($myconfig{acs} !~ /AP--AP/) {
      if ($myconfig{acs} !~ /AP--Add Transaction/) {
	$f{'AP Transaction'} = 1;
      }
      if ($myconfig{acs} !~ /AP--Debit Note/) {
	$f{'Debit Note'} = 1;
      }
      if ($myconfig{acs} !~ /AP--Vendor Invoice/) {
	$f{'Vendor Invoice'} = 1;
      }
      if ($myconfig{acs} !~ /AP--Debit Invoice/) {
	$f{'Debit Invoice'} = 1;
      }
    }
    if ($myconfig{acs} !~ /Order Entry--Order Entry/) {
      if ($myconfig{acs} !~ /Order Entry--Purchase Order/) {
	$f{'Purchase Order'} = 1;
      }
    }
    if ($myconfig{acs} !~ /Quotations--Quotations/) {
      if ($myconfig{acs} !~ /Quotations--RFQ/) {
	$f{'RFQ'} = 1;
      }
    }
  }
  
  if ($myconfig{acs} !~ /Goods & Services--Goods & Services/) {
    $myconfig{acs} =~ s/(Goods & Services--)Add (Service|Assembly).*;/$1--Add Part/g;
    if ($myconfig{acs} !~ /Goods & Services--Add Part/) {
      $f{'Pricelist'} = 1;
    }
  }

  $form->{update_contact} = 1;
  $form->hide_form(qw(id ARAP update_contact addressid contactid taxaccounts path login callback db status reference_rows referenceurl precision company));
  
  for (keys %button) { delete $button{$_} if ! $f{$_} }

  $form->print_button(\%button);
  
  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
 
  </form>

</body>
</html>
|;

}


sub shipping_address {

  $form->{title} = $locale->text('Shipping Address');
  $form->helpref("$form->{db}_shipping_address", $myconfig{countrycode});
  
  $form->{name} ||= "$form->{firstname} $form->{lastname}";

  CT->ship_to(\%myconfig, \%$form);

  %shipto = (
          address1 => { i => 2, label => $locale->text('Address') },
          address2 => { i => 3, label => '' },
          city => { i => 4, label => $locale->text('City') },
          state => { i => 5, label => $locale->text('State/Province') },
          zipcode => { i => 6, label => $locale->text('Zip/Postal Code') },
          country => { i => 7, label => $locale->text('Country') },
          contact => { i => 8, label => $locale->text('Contact') },
          phone => { i => 9, label => $locale->text('Phone') },
          fax => { i => 10, label => $locale->text('Fax') },
          email => { i => 11, label => $locale->text('E-mail') } );
  
  $form->header;

  $vcname = $locale->text('Name');
  
  print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
	<tr>
	  <th class=listheading colspan=3>$form->{name}</th>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$vcname</th>
	  <td><input name=shiptoname size=35 maxlength=64 value="|.$form->quote($form->{shiptoname}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{address1}{label}</th>
	  <td><input name=shiptoaddress1 size=35 maxlength=32 value="|.$form->quote($form->{shiptoaddress1}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <td></td>
	  <td><input name=shiptoaddress2 size=35 maxlength=32 value="|.$form->quote($form->{shiptoaddress2}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{city}{label}</th>
	  <td><input name=shiptocity size=35 maxlength=32 value="|.$form->quote($form->{shiptocity}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{state}{label}</th>
	  <td><input name=shiptostate size=35 maxlength=32 value="|.$form->quote($form->{shiptostate}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{zipcode}{label}</th>
	  <td><input name=shiptozipcode size=11 maxlength=10 value="|.$form->quote($form->{shiptozipcode}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{country}{label}</th>
	  <td><input name=shiptocountry size=35 maxlength=32 value="|.$form->quote($form->{shiptocountry}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{contact}{label}</th>
	  <td><input name=shiptocontact size=35 maxlength=64 value="|.$form->quote($form->{shiptocontact}).qq|"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{phone}{label}</th>
	  <td><input name=shiptophone size=22 maxlength=20 value="$form->{shiptophone}"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{fax}{label}</th>
	  <td><input name=shiptofax size=22 maxlength=20 value="$form->{shiptofax}"></td>
	</tr>
	<tr>
	  <td></td>
	  <th align=right nowrap>$shipto{email}{label}</th>
	  <td><input name=shiptoemail size=35 value="$form->{shiptoemail}"></td>
	</tr>
|;

  $select = $locale->text('Default');

  $i = 1;
  for $ref (@{ $form->{all_shipto} }) {

    print qq|
        <tr>
	  <td>$select</td>
	  <td><hr noshade></td>
	  <td><hr noshade></td>
        </tr>

	<tr>
	  <td><input name="ndx_$i" type=checkbox class=checkbox>
	  <th align=right nowrap>$vcname</th>
	  <td>$ref->{shiptoname}</td>
        </tr>
|;

    for (sort { $shipto{$a}{i} <=> $shipto{$b}{i} } keys %shipto) {
      print qq|
        <tr>
	  <td></td>
	  <th align=right nowrap>$shipto{$_}{label}</th>
	  <td>$ref->{"shipto$_"}</td>
        </tr>
|;
    }

    for (keys %$ref) { $form->{"${_}_$i"} = $ref->{$_} }
    $form->hide_form(map { "${_}_$i" } keys %$ref);

    $i++;
  }
  $form->{shipto_rows} = $i - 1;
	 
  print qq|
      </table>
    </td>
  </tr>
</table>
|;

  for (qw(name address1 address2 city state zipcode country contact phone fax email)) {
    delete $form->{"shipto$_"};
    $form->{flds} .= "$_ ";
  }
  chop $form->{flds};
  
  $form->{nextsub} = "shipto_selected";
  $form->{action} = $form->{nextsub};

  $form->hide_form;
  
  print qq|
<hr size=3 noshade>

<br>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">
</form>

</body>
</html>
|;  

}


sub shipto_selected {

  for $i (1 .. $form->{shipto_rows}) {
    if ($form->{"ndx_$i"}) {
      for (split / /, $form->{flds}) { $form->{"shipto$_"} = $form->{"shipto${_}_$i"} }
      last;
    }
  }

  &update;

}


sub pricelist {

  if ("$form->{name}$form->{lastname}$form->{firstname}" eq "") {
    $form->error($locale->text('Name missing!'));
  }

  delete $form->{update_contact};
  $form->{display_form} ||= "display_pricelist";

  CT->pricelist(\%myconfig, \%$form);

  $i = 0;
  foreach $ref (@{ $form->{"all_partspricelist"} }) {
    $i++;
    for (keys %$ref) { $form->{"${_}_$i"} = $ref->{$_} }
  }
  $form->{rowcount} = $i;

  # currencies
  $form->{selectcurrency} = "";
  for (split /:/, $form->{currencies}) { $form->{selectcurrency} .= "$_\n" }
  $form->{selectcurrency} = $form->escape($form->{selectcurrency},1);
  
  if (@ { $form->{all_partsgroup} }) {
    $form->{selectpartsgroup} = "\n";
    foreach $ref (@ { $form->{all_partsgroup} }) {
      $form->{selectpartsgroup} .= qq|$ref->{partsgroup}--$ref->{id}\n|;
    }
    $form->{selectpartsgroup} = $form->escape($form->{selectpartsgroup},1);
  }

  for (qw(currencies all_partsgroup all_partspricelist)) { delete $form->{$_} }

  foreach $i (1 .. $form->{rowcount}) {
    
    if ($form->{db} eq 'customer') {
      
      $form->{"pricebreak_$i"} = $form->format_amount(\%myconfig, $form->{"pricebreak_$i"});

      $form->{"sellprice_$i"} = $form->format_amount(\%myconfig, $form->{"sellprice_$i"});
      
    }
    
    if ($form->{db} eq 'vendor') {
      
      $form->{"leadtime_$i"} = $form->format_amount(\%myconfig, $form->{"leadtime_$i"});
      
      $form->{"lastcost_$i"} = $form->format_amount(\%myconfig, $form->{"lastcost_$i"});
      
    }
  }

  $form->{rowcount}++;
  &{ "$form->{db}_pricelist" };
 
}
  

sub customer_pricelist {

  @flds = qw(runningnumber id partnumber description sellprice unit partsgroup pricebreak curr validfrom validto);

  $form->{rowcount}--;
  
  # remove empty rows
  if ($form->{rowcount}) {

    foreach $i (1 .. $form->{rowcount}) {

      for (qw(pricebreak sellprice)) { $form->{"${_}_$i"} = $form->parse_amount(\%myconfig, $form->{"${_}_$i"}) }
      
      ($x, $y) = split /\./, $form->{"pricebreak_$i"};
      $x = length $x;
      $y = length $y;
      $whole = ($whole > $x) ? $whole : $x;
      $dec = ($dec > $y) ? $dec : $y;
    }
    $pad1 = '0' x $whole;
    $pad2 = '0' x $dec;

    foreach $i (1 .. $form->{rowcount}) {
      ($x, $y) = split /\./, $form->{"pricebreak_$i"};
      
      $x = substr("$pad1$x", -$whole);
      $y = substr("$y$pad2", 0, $dec);
      $ndx{qq|$form->{"partnumber_$i"}_$form->{"id_$i"}_$x$y|} = $i;
    }
    
    $i = 1;
    for (sort keys %ndx) { $form->{"runningnumber_$ndx{$_}"} = $i++ }
      
    foreach $i (1 .. $form->{rowcount}) {
      if ($form->{"partnumber_$i"} && $form->{"sellprice_$i"}) {
	if ($form->{"id_$i"} eq $sameid) {
	  $j = $i + 1;
	  next if ($form->{"id_$j"} eq $sameid && !$form->{"pricebreak_$i"});
	}
	
	push @f, {};
	$j = $#f;

	for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
	$count++;
      }
      $sameid = $form->{"id_$i"};
    }
   
    $form->redo_rows(\@flds, \@f, $count, $form->{rowcount});
    $form->{rowcount} = $count;

  }

  $form->{rowcount}++;

  if ($form->{display_form}) {
    &{ "$form->{display_form}" };
  }

}


sub vendor_pricelist {

  @flds = qw(runningnumber id sku partnumber description lastcost unit partsgroup curr leadtime);

  $form->{rowcount}--;
  
  # remove empty rows
  if ($form->{rowcount}) {

    foreach $i (1 .. $form->{rowcount}) {

      for (qw(leadtime lastcost)) { $form->{"${_}_$i"} = $form->parse_amount(\%myconfig, $form->{"${_}_$i"}) }
      $var = ($form->{"partnumber_$i"}) ? $form->{"sku_$i"} : qq|_$form->{"sku_$i"}|;
      $ndx{$var} = $i;
      
    }

    $i = 1;
    for (sort keys %ndx) { $form->{"runningnumber_$ndx{$_}"} = $i++ }

    foreach $i (1 .. $form->{rowcount}) {
      if ($form->{"sku_$i"}) {
	push @f, {};
	$j = $#f;

	for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
	$count++;
      }
    }
   
    $form->redo_rows(\@flds, \@f, $count, $form->{rowcount});
    $form->{rowcount} = $count;

  }

  $form->{rowcount}++;

  if ($form->{display_form}) {
    &{ "$form->{display_form}" };
  }

}


sub display_pricelist {
  
  &pricelist_header;
  delete $form->{action};
  $form->hide_form;
  &pricelist_footer;
  
}


sub pricelist_header {
  
  $form->{title} = ($form->{typeofcontact} ne 'company') ? "$form->{firstname} $form->{lastname}" : $form->{name};
 
  $form->helpref("pricelist", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
|;

  if ($form->{db} eq 'customer') {
    @column_index = qw(partnumber description);
    push @column_index, "partsgroup" if $form->{selectpartsgroup};
    push @column_index, qw(pricebreak sellprice curr validfrom validto);

    $column_header{pricebreak} = qq|<th class=listheading nowrap>|.$locale->text('Break').qq|</th>|;
    $column_header{sellprice} = qq|<th class=listheading nowrap>|.$locale->text('Sell Price').qq|</th>|;
    $column_header{validfrom} = qq|<th class=listheading nowrap>|.$locale->text('From').qq|</th>|;
    $column_header{validto} = qq|<th class=listheading nowrap>|.$locale->text('To').qq|</th>|;
  }

  if ($form->{db} eq 'vendor') {
    @column_index = qw(sku partnumber description);
    push @column_index, "partsgroup" if $form->{selectpartsgroup};
    push @column_index, qw(lastcost curr leadtime);


    $column_header{sku} = qq|<th class=listheading nowrap>|.$locale->text('SKU').qq|</th>|;
    $column_header{leadtime} = qq|<th class=listheading nowrap>|.$locale->text('Leadtime').qq|</th>|;
    $column_header{lastcost} = qq|<th class=listheading nowrap>|.$locale->text('Cost').qq|</th>|;
  }

  $column_header{partnumber} = qq|<th class=listheading nowrap>|.$locale->text('Number').qq|</th>|;
  $column_header{description} = qq|<th class=listheading nowrap width=80%>|.$locale->text('Description').qq|</th>|;
  $column_header{partsgroup} = qq|<th class=listheading nowrap>|.$locale->text('Group').qq|</th>|;
  $column_header{curr} = qq|<th class=listheading nowrap>|.$locale->text('Curr').qq|</th>|;

  print qq|
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "\n$column_header{$_}" }
  
  print qq|
       </tr>
|;

  $sameid = "";
  foreach $i (1 .. $form->{rowcount}) {
    
    if ($i < $form->{rowcount}) {
      $column_data{partsgroup} = qq|<td>$form->{"partsgroup_$i"}</td>| if $form->{selectpartsgroup};

      if ($form->{"id_$i"} eq $sameid) {
	for (qw(partnumber description partsgroup)) { $column_data{$_} = qq|<td>&nbsp;</td>| }
	$form->hide_form(map { "${_}_$i" } qw(id partnumber description partsgroup partsgroup_id));

      } else {
	
	$column_data{sku} = qq|<td><input name="sku_$i" value="|.$form->quote($form->{"sku_$i"}).qq|"></td>|;
	$column_data{partnumber} = qq|<td><input name="partnumber_$i" value="|.$form->quote($form->{"partnumber_$i"}).qq|"></td>|;

	$column_data{description} = qq|<td>$form->{"description_$i"}&nbsp;</td>|;
	$form->hide_form(map { "${_}_$i" } qw(id description partsgroup partsgroup_id));
      }

    } else {
   
      if ($form->{db} eq 'customer') {
	$column_data{partnumber} = qq|<td><input name="partnumber_$i"></td>|;
      } else {
	$column_data{partnumber} = qq|<td>&nbsp;</td>|;
      }

      $column_data{sku} = qq|<td><input name="sku_$i"></td>|;
      $column_data{description} = qq|<td><input name="description_$i"></td>|;

      if ($form->{selectpartsgroup}) {
	$column_data{partsgroup} = qq|<td><select name="partsgroup_$i">|
	.$form->select_option($form->{selectpartsgroup}, undef, 1)
	.qq|</select>
	</td>
|;
      }
    }


    if ($form->{db} eq 'customer') {
      
      $column_data{pricebreak} = qq|<td><input name="pricebreak_$i" class="inputright" size=5 value=|.$form->format_amount(\%myconfig, $form->{"pricebreak_$i"}).qq|></td>|;
      $column_data{sellprice} = qq|<td><input name="sellprice_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"sellprice_$i"}).qq|></td>|;
      
      $column_data{validfrom} = qq|<td nowrap><input name="validfrom_$i" size=11 value=$form->{"validfrom_$i"}></td>|;
      $column_data{validto} = qq|<td nowrap><input name="validto_$i" size=11 value=$form->{"validto_$i"}></td>|;
    }
    
    if ($form->{db} eq 'vendor') {
      $column_data{leadtime} = qq|<td><input name="leadtime_$i" class="inputright" size=5 value=|.$form->format_amount(\%myconfig, $form->{"leadtime_$i"}).qq|></td>|;
      $column_data{lastcost} = qq|<td><input name="lastcost_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"lastcost_$i"}).qq|></td>|;
    }
      

    $column_data{curr} = qq|<td><select name="curr_$i">|.$form->select_option($form->{selectcurrency}, $form->{"curr_$i"}).qq|</select></td>|;

    
    print qq|<tr valign=top>|;
    
    for (@column_index) { print "\n$column_data{$_}" }

    print qq|</tr>|;

    $sameid = $form->{"id_$i"};

  }
  
  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  # delete variables
  foreach $i (1 .. $form->{rowcount}) {
    for (@column_index, "id", "partsgroup_id") { delete $form->{"${_}_$i"} }
  }
  for (qw(title script none)) { delete $form->{$_} }

}


sub pricelist_footer {

  %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
             'Save Pricelist' => { ndx => 3, key => 'S', value => $locale->text('Save Pricelist') },
	    ); 
	     
  $form->print_button(\%button);
  
  print qq|
</form>

</body>
</html>
|;  

}


sub update {

  for (qw(creditlimit threshold discount cashdiscount)) { $form->{$_} = $form->parse_amount(\%myconfig, $form->{$_}) }
  for (qw(registration_fee monthly_fee)) { $form->{$_} = $form->parse_amount(\%myconfig, $form->{$_}) if $form->{db} eq 'customer' }
  if ($form->{db} eq 'customer' && $form->{package_part_id}) {
    $form->{package_part_id} =~ s/--.*//;
    $form->{package_part_id} *= 1;
  }
  
  if ($form->{update_contact}) {

    $form->{title} = ($form->{id}) ? 'Edit' : 'Add';

    # a KTP file picked above must survive this redraw (e.g.
    # clicking the Company/Person radio). For an existing
    # customer/vendor, archive it right away so pressing Update
    # shows the saved KTP image immediately; for a new one there
    # is no id to link to yet, so it stays a preview until Save.
    my $ktp_row = &assign_ktp_upload;
    if ($ktp_row && $form->{id} > 0) {
      $form->{userspath} = $userspath;
      my $dbh = $form->dbconnect_noauto(\%myconfig);
      $form->save_reference($dbh, $form->{db});
      $dbh->commit;
      $dbh->disconnect;
      $form->{"referencetmpfile_$ktp_row"} = "";
    }

    &display_form;
  
    return;
    
  }


  $i = $form->{rowcount};
  $additem = 0;

  if ($form->{db} eq 'customer') {
    $additem = 1 if ! (($form->{"partnumber_$i"} eq "") && ($form->{"description_$i"} eq "") && ($form->{"partsgroup_$i"} eq ""));
  }
  if ($form->{db} eq 'vendor') {
    if (! (($form->{"sku_$i"} eq "") && ($form->{"description_$i"} eq "") && ($form->{"partsgroup_$i"} eq ""))) {
      $additem = 1;
      $form->{"partnumber_$i"} = $form->{"sku_$i"};
    }
  }

  if ($additem) {

    CT->retrieve_item(\%myconfig, \%$form);

    $rows = scalar @{ $form->{item_list} };

    if ($rows > 0) {
      
      if ($rows > 1) {
	
	&select_item;
	exit;
	
      } else {
	
	$sellprice = $form->{"sellprice_$i"};
	$pricebreak = $form->{"pricebreak_$i"};
	$lastcost = $form->{"lastcost_$i"};
	
	for (qw(partnumber description)) { $form->{item_list}[0]{$_} = $form->quote($form->{item_list}[0]{$_}) }
	for (keys %{ $form->{item_list}[0] }) { $form->{"${_}_$i"} = $form->{item_list}[0]{$_} }

        if ($form->{db} eq 'customer') {
	  
	  if ($sellprice) {
	    $form->{"sellprice_$i"} = $sellprice;
	  }
	  
	  $form->{"sellprice_$i"} = $form->format_amount(\%myconfig, $form->{"sellprice_$i"});
	  
	  $form->{"pricebreak_$i"} = $pricebreak;
	  
	} else {

          foreach $j (1 .. $form->{rowcount} - 1) {
	    if ($form->{"sku_$j"} eq $form->{"partnumber_$i"}) {
	      $form->error($locale->text('Item already on pricelist!'));
	    }
	  }

	  $form->{"lastcost_$i"} ||= $lastcost;
	  $form->{"lastcost_$i"} = $form->format_amount(\%myconfig, $form->{"lastcost_$i"});

	  $form->{"sku_$i"} = $form->{"partnumber_$i"};
	  
	}

	$form->{rowcount}++;

      }
	
    } else {

      $form->error($locale->text('Item not on file!'));
      
    }
  }

  &{ "$form->{db}_pricelist" };
  
}



sub select_item {

  @column_index = qw(ndx partnumber description partsgroup unit sellprice lastcost);

  $column_data{ndx} = qq|<th class=listheading width=1%>&nbsp;</th>|;
  $column_data{partnumber} = qq|<th class=listheading>|.$locale->text('Number').qq|</th>|;
  $column_data{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_data{partsgroup} = qq|<th class=listheading>|.$locale->text('Group').qq|</th>|;
  $column_data{unit} = qq|<th class=listheading>|.$locale->text('Unit').qq|</th>|;
  $column_data{sellprice} = qq|<th class=listheading>|.$locale->text('Sell Price').qq|</th>|;
  $column_data{lastcost} = qq|<th class=listheading>|.$locale->text('Cost').qq|</th>|;
  
  $helpref = $form->{helpref};
  $form->helpref("select_item", $myconfig{countrycode});
  
  $form->header;
  
  $title = $locale->text('Select items');
  
  print qq|
<body>

<form method=post action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$title</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>$option</td>
  </tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>|;

  for (@column_index) { print "\n$column_data{$_}" }

  print qq|
        </tr>
|;

  my $i = 0;
  foreach $ref (@{ $form->{item_list} }) {
    $i++;

    for (qw(partnumber description unit)) { $ref->{$_} = $form->quote($ref->{$_}) }
   
    $column_data{ndx} = qq|<td><input name="ndx_$i" class=checkbox type=checkbox value=$i></td>|;

    for (qw(partnumber description partsgroup unit)) { $column_data{$_} = qq|<td>$ref->{$_}&nbsp;</td>| }

    $column_data{sellprice} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{sellprice}, undef, "&nbsp;").qq|</td>|;
    $column_data{lastcost} = qq|<td align=right>|.$form->format_amount(\%myconfig, $ref->{lastcost}, undef, "&nbsp;").qq|</td>|;

    $j++; $j %= 2;

    print qq|
        <tr class=listrow$j>|;

    for (@column_index) { print "\n$column_data{$_}" }

    print qq|
        </tr>
|;

    for (qw(partnumber description partsgroup partsgroup_id sellprice lastcost unit id)) {
      print qq|<input type=hidden name="new_${_}_$i" value="|.$form->quote($ref->{$_}).qq|">\n|;
    }
  }

  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<input name=lastndx type=hidden value=$i>

|;

  # delete action variable
  for (qw(nextsub item_list)) { delete $form->{$_} }
  
  $form->{helpref} = $helpref;
  $form->{action} = "item_selected";

  $form->hide_form;

  print qq|
<input type=hidden name=nextsub value=item_selected>

<br>
<input class=submit type=submit name=action value="|.$locale->text('Continue').qq|">
</form>

</body>
</html>
|;
}



sub item_selected {

  # add rows
  $i = $form->{rowcount};

  %id = ();
  for $i (1 .. $form->{rowcount} - 1) {
    $id{$form->{"id_$i"}} = 1;
  }
 
  for $j (1 .. $form->{lastndx}) {

    if ($form->{"ndx_$j"}) {

      if ($id{$form->{"new_id_$j"}}) {
	next if $form->{db} eq 'vendor';
      }
      
      for (qw(id partnumber description unit sellprice lastcost partsgroup partsgroup_id)) {
	$form->{"${_}_$i"} = $form->{"new_${_}_$j"};
      }
      
      $form->{"sku_$i"} = $form->{"new_partnumber_$j"};
 
      $i++;
     
    }
  }

  $form->{rowcount} = $i;
 
  # delete all the new_ variables
  for $i (1 .. $form->{lastndx}) {
    for (qw(id partnumber description unit sellprice lastcost partsgroup partsgroup_id)) { delete $form->{"new_${_}_$i"} }
    delete $form->{"ndx_$i"};
  }
  
  for (qw(ndx lastndx nextsub)) { delete $form->{$_} }

  &{ "$form->{db}_pricelist" };

}



    
sub save_pricelist {
 
  CT->save(\%myconfig, \%$form);

  $callback = $form->{callback};
  $form->{callback} = "$form->{script}?action=edit";
  for (qw(db id login path)) { $form->{callback} .= "&$_=$form->{$_}" }
  $form->{callback} .= "&callback=".$form->escape($callback,1);

  if (CT->save_pricelist(\%myconfig, \%$form)) {
    $form->redirect;
  } else {
    $form->error($locale->text('Could not save pricelist!'));
  }

}



sub add_transaction {
  
  if ("$form->{name}$form->{lastname}$form->{firstname}" eq "") {
    $form->error($locale->text("Name missing!"));
  }

  $form->{enddate} = "" if $form->{enddate};

  CT->save(\%myconfig, \%$form);
  
  $form->{callback} = $form->escape($form->{callback},1);
  $name = $form->escape($form->{name},1);

  $form->{callback} = "$form->{script}?login=$form->{login}&path=$form->{path}&action=add&vc=$form->{db}&$form->{db}_id=$form->{id}&$form->{db}=$name&type=$form->{type}&callback=$form->{callback}";

  $form->redirect;
  
}


sub ap_transaction {

  $form->{script} = "ap.pl";
  $form->{type} = "transaction";
  $form->{ARAP} = "AP";
  &add_transaction;

}


sub debit_note {

  $form->{script} = "ap.pl";
  $form->{type} = "debit_note";
  $form->{ARAP} = "AP";
  &add_transaction;

}


sub ar_transaction {

  $form->{script} = "ar.pl";
  $form->{type} = "transaction";
  $form->{ARAP} = "AR";
  &add_transaction;

}


sub credit_note {

  $form->{script} = "ar.pl";
  $form->{type} = "credit_note";
  $form->{ARAP} = "AR";
  &add_transaction;

}


sub sales_invoice {

  $form->{script} = "is.pl";
  $form->{type} = "invoice";
  &add_transaction;
  
}


sub credit_invoice {

  $form->{script} = "is.pl";
  $form->{type} = "credit_invoice";
  &add_transaction;
  
}


sub pos {
  
  $form->{script} = "ps.pl";
  $form->{type} = "pos_invoice";
  &add_transaction;

}


sub vendor_invoice {

  $form->{script} = "ir.pl";
  $form->{type} = "invoice";
  &add_transaction;
  
}


sub debit_invoice {

  $form->{script} = "ir.pl";
  $form->{type} = "debit_invoice";
  &add_transaction;
  
}


sub rfq {

  $form->{script} = "oe.pl";
  $form->{type} = "request_quotation";
  &add_transaction;

}


sub quotation {
  
  $form->{script} = "oe.pl";
  $form->{type} = "sales_quotation";
  &add_transaction;

}


sub sales_order {
  
  $form->{script} = "oe.pl";
  $form->{type} = "sales_order";
  &add_transaction;

}


sub purchase_order {

  $form->{script} = "oe.pl";
  $form->{type} = "purchase_order";
  &add_transaction;
  
}


sub save_as_new {
  
  for (qw(id contactid)) { delete $form->{$_} }

  if ($form->{"lock_$form->{db}number"}) {
    delete $form->{"$form->{db}number"};
  }

  &save;
  
}


sub assign_ktp_upload {

  # Turn the file picked in the "Foto KTP" field (right below the
  # Site dropdown, above the No. KTP row) into this customer's KTP
  # Reference Document. Form.pm's multipart parser has already
  # written the upload to users/<tmpfile> and set
  # $form->{filename}; with no file picked this is a no-op. The
  # row's tmpfile is consumed by Form::save_reference() during
  # CT->save(), archived, and linked to the customer id. An existing
  # KTP row is replaced by the new file; other reference rows are
  # left untouched.
  my $fn = $form->{filename} || "";
  my $tmp = $form->{tmpfile} || "";
  return unless $fn ne "" && $tmp ne "";

  $fn =~ s/^.*[\\\/]//;
  return unless $fn ne "";

  my $upath = $form->{userspath} || $userspath || "users";
  return unless -s "$upath/$tmp";

  $form->{reference_rows} ||= 1;

  my $ktp_no = $form->{ktp} || "";
  $ktp_no =~ s/^\s+|\s+$//g;

  my $target;
  for my $i (1 .. $form->{reference_rows}) {
    if (($form->{"referencedescription_$i"} || "") =~ /^KTP(?:\s|$)/) {
      $target = $i;
      last;
    }
  }
  if (! $target) {
    for my $i (1 .. $form->{reference_rows}) {
      my $arch = $form->{"referencearchive_id_$i"} || "";
      if (! $form->{"referencedescription_$i"} && ! $form->{"referencetmpfile_$i"} && $arch !~ /^\d+$/) {
        $target = $i;
        last;
      }
    }
  }
  if (! $target) {
    $target = $form->{reference_rows} + 1;
    $form->{reference_rows} = $target;
  }

  $form->{"referencedescription_$target"} = "KTP" . (($ktp_no ne "") ? " $ktp_no" : "");
  $form->{"referencetmpfile_$target"} = $tmp;
  $form->{"referencefilename_$target"} = $fn;
  $form->{"referencearchive_id_$target"} = "-";
  $form->{"referencefolder_$target"} ||= "";
  $form->{"referencecode_$target"} ||= "";

  # consumed: do not attach the same picked file again later in
  # this request (e.g. update -> redraw -> save)
  delete $form->{filename};
  delete $form->{tmpfile};
  delete $form->{ktpimage};

  return $target;

}


sub display_ktp_tmp {

  # Serve a just-picked KTP file (users/<tmpfile>, written by the
  # multipart parser) so the redrawn form can preview it before the
  # customer is saved. Only parser-style names are accepted.
  my $tmp = $form->{tmpfile} || "";
  $tmp =~ s/^.*[\\\/]//;
  $form->error("Invalid file!") unless $tmp =~ /^\d+\.(jpe?g|png|gif|webp|bmp|pdf)$/i;

  my $path = "$userspath/$tmp";
  $form->error("No data!") unless -s $path;

  my %contenttype = (jpg => "image/jpeg", jpeg => "image/jpeg",
		     png => "image/png", gif => "image/gif",
		     webp => "image/webp", bmp => "image/bmp",
		     pdf => "application/pdf");
  my ($ext) = $tmp =~ /\.(\w+)$/;
  my $type = $contenttype{lc $ext} || "application/octet-stream";

  print qq|Content-Type: $type\nContent-Disposition: inline; filename=$tmp;\n\n|;

  open(my $fh, "<", $path) or exit;
  binmode($fh);
  binmode(STDOUT);
  while (sysread($fh, my $chunk, 8192)) { print $chunk }
  close($fh);
  exit;

}


sub save {

# $locale->text('Customer saved!')
# $locale->text('Vendor saved!')

  $msg = ucfirst $form->{db};
  $msg .= " saved!";

  if ("$form->{name}$form->{lastname}$form->{firstname}" eq "") {
    $form->error($locale->text("Name missing!"));
  }

  &assign_ktp_upload;

  &references;
  
  $form->{userspath} = $userspath;

  CT->save(\%myconfig, \%$form);
  
  $form->redirect($locale->text($msg));
  
}


sub delete {

# $locale->text('Customer deleted!')
# $locale->text('Cannot delete customer!')
# $locale->text('Vendor deleted!')
# $locale->text('Cannot delete vendor!')

  # Tampilkan konfirmasi sebelum menghapus, agar tidak terhapus tanpa peringatan.
  $form->{title} = $locale->text('Confirm!');

  $form->header;

  print qq|
<body>

<form method="post" name="main" action=$form->{script}>

<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete this ').$locale->text(ucfirst $form->{db}).qq|?</h4>|;

  $form->{action} = "yes__delete";
  $form->{delete_mode} = 'single';

  $form->hide_form;

  print qq|
<p>
<input name=action class=submit type=submit value="|.$locale->text('Yes, delete').qq|">

</form>

</body>
</html>
|;
  
}


sub new_number {

  $form->{"$form->{db}number"} = $form->update_defaults(\%myconfig, "$form->{db}number");

  &assign_ktp_upload;

  &display_form;

}


sub display_form {

  &form_header;
  &form_footer;

}


sub continue { &{ $form->{nextsub} } };

sub add_customer { &add };
sub add_vendor { &add };


sub lookup_name {

  CT->search(\%myconfig, \%$form);

  @column_index = qw(name city);

  $form->{title} = $locale->text('Vendor');

  if ($form->{db} eq 'customer') {
    $form->{title} = $locale->text('Customer');
  }

  $form->header;

  &resize;

  &pickvalue;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{title}</th>
  </tr>
  <tr height="5"></tr>

  <tr>
    <td>
      <table width=100%>
|;

  foreach $ref (@{ $form->{CT} }) {

    for (@column_index) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }

    $column_data{name} = qq|<td><a href="#" onClick="pickvalue('$form->{pickvar}','$ref->{name}'); pickvalue('$form->{pickid}','$ref->{id}'); window.close();">$ref->{name}</a></td>|;

    $j++; $j %= 2;
    print "<tr class=listrow$j>";

    for (@column_index) { print "\n$column_data{$_}" }

    print qq|
  </tr>
|;

  }

  print qq|
      </table>
    </td>
  </tr>
  <tr><td><hr size=3 noshade></td></tr>
</table>

x <a href="javascript:window.close();">|.$locale->text('Close Window').qq|</a>
|;


}


sub delete_customers { &retrieve_names };
sub delete_vendors { &retrieve_names };


sub retrieve_names {
  
  CT->retrieve_names(\%myconfig, \%$form);

  $form->error($locale->text('Nothing selected!')) unless @{$form->{names}};

  $form->header;

  print qq|

<body>

<form method=post action=$form->{script}>
|;

  $form->hide_form;

  print qq|
<h2 class=confirm>|.$locale->text('Confirm!').qq|</h2>

<h4>|.$locale->text('Are you sure you want to delete').qq|</h4>
<p>
|;

  for (@{$form->{names}}) {
    print "$_<br>\n";
  }

  print qq|
<p>  
<input name=action class=submit type=submit value="|.$locale->text('Yes, delete').qq|">
</form>

</body>
</html>
|;

}

sub yes__delete {

  if (($form->{delete_mode} || '') eq 'single') {
    CT->delete(\%myconfig, \%$form);
    my $msg = ucfirst $form->{db};
    $msg .= " deleted!";
    $form->redirect($locale->text($msg));
  } else {
    CT->batch_delete(\%myconfig, \%$form);
    $form->redirect;
  }

}


