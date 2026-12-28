#=====================================================================
# SQL-Ledger
# Copyright (c) DWS Systems Inc.
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# payroll module
#
#======================================================================

use SL::HR;
use SL::User;
use SL::AA;
use SL::GL;

require "$form->{path}/arap.pl";
require "$form->{path}/arapprn.pl";

1;
# end of main



sub add {

# $locale->text('Add Employee')
# $locale->text('Add Deduction')
# $locale->text('Add Payroll')

  $label = "Add ".ucfirst $form->{db};
  $form->{title} = $locale->text($label);

  $form->{callback} = "$form->{script}?action=add&db=$form->{db}&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &{ "prepare_$form->{db}" };
  
  &display_form;
  
}


sub search { &{ "search_$form->{db}" } };
  

sub search_employee {

  $form->all_roles(\%myconfig);

  if (@{ $form->{all_acsrole} }) {
    $selectrole = "\n";
    
    for (@{ $form->{all_acsrole} }) { $selectrole .= qq|$_->{description}--$_->{id}\n| }

    $role = qq|
      <tr>
        <th align=right nowrap>|.$locale->text('Role').qq|</th>
                  <td><select name=acsrole>|
                  .$form->select_option($selectrole, undef, 1)
                  .qq|</select>
                  </td>
      </tr>
|;
  }

  $form->{title} = $locale->text('Employees');

  $form->helpref("search_employee", $myconfig{countrycode});
  
  @f = ();

  push @f, qq|<input name="l_ndx" type=checkbox class=checkbox value=Y> |.$locale->text('Pos');
  push @f, qq|<input name="l_id" type=checkbox class=checkbox value=Y> |.$locale->text('ID');
  push @f, qq|<input name="l_name" type=checkbox class=checkbox value=Y checked> |.$locale->text('Employee Name');
  push @f, qq|<input name="l_employeenumber" type=checkbox class=checkbox value=Y checked> |.$locale->text('Employee Number');
  push @f, qq|<input name="l_address" type=checkbox class=checkbox value=Y> |.$locale->text('Address');
  push @f, qq|<input name="l_city" type=checkbox class=checkbox value=Y> |.$locale->text('City');
  push @f, qq|<input name="l_state" type=checkbox class=checkbox value=Y> |.$locale->text('State/Province');
  push @f, qq|<input name="l_zipcode" type=checkbox class=checkbox value=Y> |.$locale->text('Zip/Postal Code');
  push @f, qq|<input name="l_country" type=checkbox class=checkbox value=Y> |.$locale->text('Country');
  push @f, qq|<input name="l_workphone" type=checkbox class=checkbox value=Y checked> |.$locale->text('Work Phone');
  push @f, qq|<input name="l_workfax" type=checkbox class=checkbox value=Y checked> |.$locale->text('Work Fax');
  push @f, qq|<input name="l_workmobile" type=checkbox class=checkbox value=Y> |.$locale->text('Work Mobile');
  push @f, qq|<input name="l_homephone" type=checkbox class=checkbox value=Y checked> |.$locale->text('Home Phone');
  push @f, qq|<input name="l_homemobile" type=checkbox class=checkbox value=Y checked> |.$locale->text('Home Mobile');
  push @f, qq|<input name="l_startdate" type=checkbox class=checkbox value=Y checked> |.$locale->text('Startdate');
  push @f, qq|<input name="l_enddate" type=checkbox class=checkbox value=Y checked> |.$locale->text('Enddate');
  push @f, qq|<input name="l_acsrole" type=checkbox class=checkbox value=Y checked> |.$locale->text('Role');
  push @f, qq|<input name="l_sales" type=checkbox class=checkbox value=Y> |.$locale->text('Sales');
  push @f, qq|<input name="l_karyawan" type=checkbox class=checkbox value=Y> |.$locale->text('Karyawan');
  push @f, qq|<input name="l_payroll" type=checkbox class=checkbox value=Y> |.$locale->text('Payroll');
  push @f, qq|<input name="l_login" type=checkbox class=checkbox value=Y checked> |.$locale->text('Login');
  push @f, qq|<input name="l_email" type=checkbox class=checkbox value=Y> |.$locale->text('E-mail');
  push @f, qq|<input name="l_ssn" type=checkbox class=checkbox value=Y> |.$locale->text('SSN');
  push @f, qq|<input name="l_dob" type=checkbox class=checkbox value=Y> |.$locale->text('DOB');
  push @f, qq|<input name="l_iban" type=checkbox class=checkbox value=Y> |.$locale->text('IBAN');
  push @f, qq|<input name="l_bic" type=checkbox class=checkbox value=Y> |.$locale->text('BIC');
  push @f, qq|<input name="l_notes" type=checkbox class=checkbox value=Y> |.$locale->text('Notes');
 

  $form->header;
  
  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}" />

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr valign=top>
    <td>
      <table>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employee Name').qq|</th>
	  <td colspan=3><input name=name size=35></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employee Number').qq|</th>
	  <td colspan=3><input name=employeenumber size=35></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employee Login').qq|</th>
	  <td colspan=3><input name=employeelogin size=35></td>
	</tr>
        $role
	<tr>
	  <th align=right nowrap>|.$locale->text('Startdate').qq|</th>
	  <td>|.$locale->text('From').qq| <input name=startdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "startdatefrom").$locale->text('To').qq| <input name=startdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "startdateto").qq|</td>
	</tr>
	<tr valign=top>
	  <th align=right nowrap>|.$locale->text('Notes').qq|</th>
	  <td colspan=3><input name=notes size=40></td>
	</tr>
	<tr>
	  <td></td>
	  <td colspan=3><input name=status class=radio type=radio value=all checked>&nbsp;|.$locale->text('All').qq|
	  <input name=status class=radio type=radio value=active>&nbsp;|.$locale->text('Active').qq|
	  <input name=status class=radio type=radio value=inactive>&nbsp;|.$locale->text('Inactive').qq|
	  <input name=status class=radio type=radio value=orphaned>&nbsp;|.$locale->text('Orphaned').qq|
	  <input name=status class=radio type=radio value=sales>&nbsp;|.$locale->text('Sales').qq|
	  <input name=status class=radio type=radio value=payroll>&nbsp;|.$locale->text('Payroll').qq|
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Include in Report').qq|</th>
	  <td colspan=3>
	    <table>
|;

  while (@f) {
    print qq|<tr>\n|;
    for (1 .. 5) {
      print qq|<td nowrap>|. shift @f;
      print qq|</td>\n|;
    }
    print qq|</tr>\n|;
  }

  print qq|
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->{nextsub} = "list_employees";
  
  $form->hide_form(qw(nextsub db path login));

  print qq|
<br>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">
</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;
}


sub list_employees {

  HR->employees(\%myconfig, \%$form);
  
  $href = "$form->{script}?action=list_employees";
  for (qw(direction oldsort db path login status)) { $href .= "&$_=$form->{$_}" }
  
  $form->sort_order();

  $callback = "$form->{script}?action=list_employees";
  for (qw(direction oldsort db path login status)) { $callback .= "&$_=$form->{$_}" }
  
  @columns = $form->sort_columns(qw(id employeenumber name address city state zipcode country workphone workfax workmobile homephone homemobile email startdate enddate ssn dob iban bic sales karyawan payroll acsrole login notes));
  unshift @columns, "ndx";

  $form->{l_acsrole} = "" if $form->{acsrole};

  for (@columns) {
    if ($form->{"l_$_"} eq "Y") {
      push @column_index, $_;

      # add column to href and callback
      $callback .= "&l_$_=Y";
      $href .= "&l_$_=Y";
    }
  }

  @columns = ();
  for (@column_index) {
    if ($_ eq 'address') {
      push @columns, ('address1', 'address2');
    } else {
      push @columns, $_;
    }
  }
  @column_index = @columns;

  $option = $locale->text('All');

  if ($form->{status} eq 'sales') {
    $option = $locale->text('Sales');
    @column_index = grep !/sales/, @column_index;
  }
  if ($form->{status} eq 'orphaned') {
    $option = $locale->text('Orphaned');
  }
  if ($form->{status} eq 'active') {
    $option = $locale->text('Active');
  }
  if ($form->{status} eq 'inactive') {
    $option = $locale->text('Inactive');
  }
  if ($form->{status} eq 'payroll') {
    $option = $locale->text('Payroll');
    @column_index = grep !/payroll/, @column_index;
  }
  
  if ($form->{employeenumber}) {
    $callback .= "&employeenumber=".$form->escape($form->{employeenumber},1);
    $href .= "&employeenumber=".$form->escape($form->{employeenumber});
    $option .= "\n<br>".$locale->text('Employee Number')." : $form->{employeenumber}";
  }
  if ($form->{name}) {
    $callback .= "&name=".$form->escape($form->{name},1);
    $href .= "&name=".$form->escape($form->{name});
    $option .= "\n<br>".$locale->text('Employee Name')." : $form->{name}";
  }
  if ($form->{employeelogin}) {
    $callback .= "&employeelogin=".$form->escape($form->{employeelogin},1);
    $href .= "&employeelogin=".$form->escape($form->{employeelogin});
    $option .= "\n<br>".$locale->text('Employee Login')." : $form->{employeelogin}";
  }
  if ($form->{acsrole}) {
    $callback .= "&acsrole=".$form->escape($form->{acsrole},1);
    $href .= "&acsrole=".$form->escape($form->{acsrole});
    $acsrole = $form->{acsrole};
    $acsrole =~ s/--.*//g;
    $option .= "\n<br>".$locale->text('Role')." : $acsrole";
  }
  if ($form->{startdatefrom}) {
    $callback .= "&startdatefrom=$form->{startdatefrom}";
    $href .= "&startdatefrom=$form->{startdatefrom}";
    $fromdate = $locale->date(\%myconfig, $form->{startdatefrom}, 1);
  }
  if ($form->{startdateto}) {
    $callback .= "&startdateto=$form->{startdateto}";
    $href .= "&startdateto=$form->{startdateto}";
    $todate = $locale->date(\%myconfig, $form->{startdateto}, 1);
  }
  if ($fromdate || $todate) {
    $option .= "\n<br>".$locale->text('Startdate')." $fromdate - $todate";
  }
  
  if ($form->{notes}) {
    $callback .= "&notes=".$form->escape($form->{notes},1);
    $href .= "&notes=".$form->escape($form->{notes});
    $option .= "\n<br>" if $option;
    $option .= $locale->text('Notes')." : $form->{notes}";
  }

  $form->helpref("list_employees", $myconfig{countrycode});

  $href .= "&helpref=".$form->escape($form->{helpref});
  $callback .= "&helpref=".$form->escape($form->{helpref},1);
  
  $form->{callback} = "$callback&sort=$form->{sort}";
  $callback = $form->escape($form->{callback});

  $column_header{ndx} = qq|<th class=listheading width=1%>&nbsp;</th>|;
  $column_header{id} = qq|<th class=listheading>|.$locale->text('ID').qq|</th>|;
  $column_header{employeenumber} = qq|<th><a class=listheading href=$href&sort=employeenumber>|.$locale->text('Number').qq|</a></th>|;
  $column_header{name} = qq|<th><a class=listheading href=$href&sort=name>|.$locale->text('Name').qq|</a></th>|;
  $column_header{address1} = qq|<th class=listheading>|.$locale->text('Address').qq|</a></th>|;
  $column_header{address2} = qq|<th class=listheading>&nbsp;</th>|;
  $column_header{city} = qq|<th><a class=listheading href=$href&sort=city>|.$locale->text('City').qq|</a></th>|;
  $column_header{state} = qq|<th><a class=listheading href=$href&sort=state>|.$locale->text('State/Province').qq|</a></th>|;
  $column_header{zipcode} = qq|<th><a class=listheading href=$href&sort=zipcode>|.$locale->text('Zip/Postal Code').qq|</a></th>|;
  $column_header{country} = qq|<th><a class=listheading href=$href&sort=country>|.$locale->text('Country').qq|</a></th>|;
  $column_header{workphone} = qq|<th><a class=listheading href=$href&sort=workphone>|.$locale->text('Work Phone').qq|</a></th>|;
  $column_header{workfax} = qq|<th><a class=listheading href=$href&sort=workfax>|.$locale->text('Work Fax').qq|</a></th>|;
  $column_header{workmobile} = qq|<th><a class=listheading href=$href&sort=workmobile>|.$locale->text('Work Mobile').qq|</a></th>|;
  $column_header{homephone} = qq|<th><a class=listheading href=$href&sort=homephone>|.$locale->text('Home Phone').qq|</a></th>|;
  $column_header{homemobile} = qq|<th><a class=listheading href=$href&sort=homemobile>|.$locale->text('Home Mobile').qq|</a></th>|;
  
  $column_header{startdate} = qq|<th><a class=listheading href=$href&sort=startdate>|.$locale->text('Startdate').qq|</a></th>|;
  $column_header{enddate} = qq|<th><a class=listheading href=$href&sort=enddate>|.$locale->text('Enddate').qq|</a></th>|;
  $column_header{notes} = qq|<th><a class=listheading href=$href&sort=notes>|.$locale->text('Notes').qq|</a></th>|;
  $column_header{acsrole} = qq|<th><a class=listheading href=$href&sort=acsrole>|.$locale->text('Role').qq|</a></th>|;
  $column_header{login} = qq|<th><a class=listheading href=$href&sort=login>|.$locale->text('Login').qq|</a></th>|;
  
  $column_header{sales} = qq|<th class=listheading>|.$locale->text('S').qq|</th>|;
  $column_header{karyawan} = qq|<th class=listheading>|.$locale->text('K').qq|</th>|;
  $column_header{payroll} = qq|<th class=listheading>|.$locale->text('P').qq|</th>|;
  $column_header{email} = qq|<th><a class=listheading href=$href&sort=email>|.$locale->text('E-mail').qq|</a></th>|;
  $column_header{ssn} = qq|<th><a class=listheading href=$href&sort=ssn>|.$locale->text('SSN').qq|</a></th>|;
  $column_header{dob} = qq|<th><a class=listheading href=$href&sort=dob>|.$locale->text('DOB').qq|</a></th>|;
  $column_header{iban} = qq|<th><a class=listheading href=$href&sort=iban>|.$locale->text('IBAN').qq|</a></th>|;
  $column_header{bic} = qq|<th><a class=listheading href=$href&sort=bic>|.$locale->text('BIC').qq|</a></th>|;
  
  $form->{title} = $locale->text('Employees') . " / $form->{company}";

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

  $i = 0;
  foreach $ref (@{ $form->{all_employee} }) {

    $i++;
    
    $ref->{notes} =~ s/\r?\n/<br>/g;
    for (@column_index) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }

    $column_data{ndx} = "<td align=right>$i</td>";

    for (qw(sales karyawan payroll)) {
      $column_data{$_} = ($ref->{$_}) ? "<td>x</td>" : "<td>&nbsp;</td>";
    }
    $column_data{acsrole} = qq|<td>$ref->{acsrole}&nbsp;</td>|;

    $column_data{name} = "<td><a href=$form->{script}?action=edit&db=employee&id=$ref->{id}&path=$form->{path}&login=$form->{login}&status=$form->{status}&callback=$callback>$ref->{name}&nbsp;</td>";

    if ($ref->{email}) {
      $email = $ref->{email};
      $email =~ s/</\&lt;/;
      $email =~ s/>/\&gt;/;
      
      $column_data{email} = qq|<td><a href="mailto:$ref->{email}">$email</a></td>|;
    }

    $j++; $j %= 2;
    print "
        <tr class=listrow$j>
";

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;
    
  }

  $i = 1;
  $button{'HR--Employees--Add Employee'}{code} = qq|<input class=submit type=submit name=action value="|.$locale->text('Add Employee').qq|"> |;
  $button{'HR--Employees--Add Employee'}{order} = $i++;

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
<form method=post action=$form->{script}>
|;

  $form->hide_form(qw(callback db path login));
  
  foreach $item (sort { $a->{order} <=> $b->{order} } values %button) {
    print $item->{code};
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


sub edit {

# $locale->text('Edit Employee')
# $locale->text('Edit Deduction')
# $locale->text('Edit Payroll')

  $label = ucfirst $form->{db};
  $form->{title} = $locale->text("Edit $label");

  &{ "prepare_$form->{db}" };
  &display_form;
  
}


sub prepare_employee {

  HR->get_employee(\%myconfig, \%$form);

  my $precision = (defined $form->{precision} && $form->{precision} =~ /^\d+$/)
    ? $form->{precision} : 2;

  $form->{commission_amount} = $form->format_amount(\%myconfig, $form->{commission_amount}, $precision, '0');
  $form->{commission_deduction} = 0
    unless defined $form->{commission_deduction} && $form->{commission_deduction} ne '';
  $form->{commission_deduction} = $form->format_amount(\%myconfig, $form->{commission_deduction}, $precision, '0');

  for (keys %$form) { $form->{$_} = $form->quote($form->{$_}) }
  
  for $key (qw(wage deduction acsrole paymentmethod)) {
    if (@{ $form->{"all_$key"} }) {
      $form->{"select$key"} = "\n";

      for (@{ $form->{"all_$key"} }) { $form->{"select$key"} .= qq|$_->{description}--$_->{id}\n| }
      
      $form->{$key} = qq|$form->{$key}--$form->{"${key}_id"}|;
      
    }
  }

  for $key (qw(wage deduction)) { delete $form->{$key} }

  $form->{oldemployeelogin} = $form->{employeelogin};

  if ($form->{id}) {
    if ($form->{employeelogin}) {
      open FH, $memberfile;
      @member = <FH>;
      close FH;

      while (@member) {
	$_ = shift @member;
	next if ! /\[$form->{employeelogin}\@$myconfig{dbname}\]/;
	do {
          chomp;
          if (/^tan/) {
            (undef, $form->{tan}) = split /=/, $_, 2;
          }
	  if (/^password/) {
	    (undef, $form->{employeepassword}) = split /=/, $_, 2;
	  }
	  $_ = shift @member;
	} until /^\s/;
      }
    }
  }

  $i = 0;
  foreach $ref (@{ $form->{all_employeewage} }) {
    $i++;
    $form->{"wage_$i"} = "$ref->{description}--$ref->{id}" if $ref->{id};
  }
  $form->{wage_rows} = $i;
 
  $i = 0;
  foreach $ref (sort { $a->{edid} <=> $b->{edid} } @{ $form->{all_employeededuction} }) {
    $i++;
    $form->{"deduction_$i"} = "$ref->{description}--$ref->{id}" if $ref->{id};
    $form->{"exempt_$i"} = $ref->{exempt};
    $form->{"maximum_$i"} = $ref->{maximum};
    $form->{"withholding_$i"} = ($ref->{withholding}) ? 1 : 0;
  }
  $form->{deduction_rows} = $i;
  
  $i = 0;
  foreach $ref (@{ $form->{all_payrate} }) {
    $i++;
    for (qw(rate above)) { $form->{"${_}_$i"} = $ref->{$_} }
  }
  $form->{payrate_rows} = $i;

  $form->{payperiod} = "" unless $form->{payperiod} ;

  for $key (qw(ap expense payment)) {
    if (@{ $form->{"${key}_accounts"} }) {
      $form->{"select$key"} = "\n";
      for (@{ $form->{"${key}_accounts"} }) { $form->{"select$key"} .= qq|$_->{accno}--$_->{description}\n| }
    }
    $form->{$key} = qq|$form->{$key}--$form->{"${key}_description"}|;
  }

  &all_references;

  for (qw(paymentmethod payment ap wage deduction acsrole)) { $form->{"select$_"} = $form->escape($form->{"select$_"},1) }

  if (! $form->{readonly}) {
    $form->{readonly} = 1 if $myconfig{acs} =~ /Add Employee/;
  }

  $form->helpref("employee", $myconfig{countrycode});

}


sub employee_header {

  $reference_documents = &references;

  $form->{deduction_rows}++;
  $form->{payrate_rows}++;
  $form->{wage_rows}++;

  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}" />
|;

  $form->hide_form(qw(acs payrate_rows wage_rows deduction_rows reference_rows referenceurl status title helpref oldemployeelogin company));
  $form->hide_form(map { "select$_" } qw(paymentmethod payment ap wage deduction acsrole));

  $login = "";

  if ($form->{admin}) {
    $sales = ($form->{sales}) ? "checked" : "";
    $karyawan = ($form->{karyawan}) ? "checked" : "";
    $tan = ($form->{tan}) ? "checked" : "";
    
    if ($form->{selectacsrole}) {
      $login = qq|
	      <tr>
		<th align=right>|.$locale->text('Role').qq|</th>
		<td><select name=acsrole>|
		.$form->select_option($form->{selectacsrole}, $form->{acsrole}, 1)
		.qq|</select></td>
	      </tr>
|;
    }
    
    $login .= qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Login').qq|</th>
		<td><input name=employeelogin size=20 value="$form->{employeelogin}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Password').qq|</th>
		<td><input name=employeepassword size=20 value="$form->{employeepassword}"></td>
	      </tr>
              <tr>
                <th align=right>|.$locale->text('E-mail TAN').qq|</th>
                <td><input name=tan class=checkbox type=checkbox value=1 $tan></td>
              </tr>
	      <tr>
		<th align=right>|.$locale->text('Karyawan').qq|</th>
		<td><input name=karyawan class=checkbox type=checkbox value=1 $karyawan></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Sales').qq|</th>
		<td><input name=sales class=checkbox type=checkbox value=1 $sales></td>
	      </tr>
|;
  } else {
    ($acsrole) = split /--/, $form->{acsrole};
    if ($form->{selectacsrole}) {
      $login = qq|
	      <tr>
		<th align=right>|.$locale->text('Role').qq|</th>
		<td>$acsrole</td>
	      </tr>
|;
    }
    if ($form->{employeelogin}) {
      $login .= qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Login').qq|</th>
		<td>$form->{employeelogin}</td>
	      </tr>
|;
    }
    if ($form->{tan}) {
      $login .= qq|
              <tr>
                <th align=right nowrap>|.$locale->text('E-mail TAN').qq|</th>
                <td>x</td>
              </tr>
|;
    }
    if ($form->{sales}) {
      $sales ||= "x";
      $login .= qq|
	      <tr>
		<th align=right>|.$locale->text('Sales').qq|</th>
		<td>$sales</td>
	      </tr>
|;
    }
    if ($form->{karyawan}) {
      $karyawan ||= "x";
      $login .= qq|
	      <tr>
		<th align=right>|.$locale->text('Karyawan').qq|</th>
		<td>$karyawan</td>
	      </tr>
|;
    }

    $form->hide_form(qw(acsrole employeelogin sales karyawan tan employeepassword));
  }

  # Commission fields are needed by the sales commission setup, so expose
  # them to any user allowed to edit employees, not just admin.
  if ($form->{readonly}) {
    $commission = qq|
	  <tr>
	    <th align=right>|.$locale->text('Commission Amount').qq|</th>
	    <td>$form->{commission_amount}</td>
	  </tr>
	  <tr>
	    <th align=right>|.$locale->text('Commission Deduction').qq| (%)</th>
	    <td>$form->{commission_deduction}</td>
	  </tr>
|;
  } else {
    $commission = qq|
	  <tr>
	    <th align=right>|.$locale->text('Commission Amount').qq|</th>
	    <td><input name=commission_amount size=20 value="|.$form->quote($form->{commission_amount}).qq|"></td>
	  </tr>
	  <tr>
	    <th align=right>|.$locale->text('Commission Deduction').qq| (%)</th>
	    <td><input name=commission_deduction size=20 value="|.$form->quote($form->{commission_deduction}).qq|"></td>
	  </tr>
|;
  }

  if ($form->{id} && $form->{lock_employeenumber}) {
    $employeenumber = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Employee Number').qq|</th>
		<td>|.$form->quote($form->{employeenumber}).qq|</td>
	      </tr>|.$form->hide_form(qw(employeenumber lock_employeenumber));
  } else {
    $employeenumber = qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Employee Number').qq|</th>
		<td><input name=employeenumber size=35 maxlength=32 value="|.$form->quote($form->{employeenumber}).qq|"></td>
	      </tr>|;
  }

  print qq|

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr valign=top>
	  <td>
	    <table>
              $employeenumber
	      <tr>
		<th align=right nowrap>|.$locale->text('Name').qq| <font color=red>*</font></th>
		<td><input name=name size=35 maxlength=64 value="|.$form->quote($form->{name}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Address').qq|</th>
		<td><input name=address1 size=35 maxlength=32 value="|.$form->quote($form->{address1}).qq|"></td>
	      </tr>
	      <tr>
		<th></th>
		<td><input name=address2 size=35 maxlength=32 value="|.$form->quote($form->{address2}).qq|"></td>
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
		<td><input name=zipcode size=10 maxlength=10 value="|.$form->quote($form->{zipcode}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Country').qq|</th>
		<td><input name=country size=35 maxlength=32 value="|.$form->quote($form->{country}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('E-mail').qq|</th>
		<td><input name=email size=35 value="$form->{email}"></td>
	      </tr>
	      $login
	      $commission
	    </table>
	  </td>
	  <td>
	    <table>
	      <tr>
		<th align=right nowrap>|.$locale->text('Work Phone').qq|</th>
		<td><input name=workphone size=20 maxlength=20 value="$form->{workphone}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Work Fax').qq|</th>
		<td><input name=workfax size=20 maxlength=20 value="$form->{workfax}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Work Mobile').qq|</th>
		<td><input name=workmobile size=20 maxlength=20 value="$form->{workmobile}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Home Phone').qq|</th>
		<td><input name=homephone size=20 maxlength=20 value="$form->{homephone}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Home Mobile').qq|</th>
		<td><input name=homemobile size=20 maxlength=20 value="$form->{homemobile}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Startdate').qq|</th>
		<td><input name=startdate size=11 class=date title="$myconfig{dateformat}" value=$form->{startdate}>|.&js_calendar("main", "startdate").qq|</td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Enddate').qq|</th>
		<td><input name=enddate size=11 class=date title="$myconfig{dateformat}" value=$form->{enddate}>|.&js_calendar("main", "enddate").qq|</td>
	      </tr>

	      <tr>
		<th align=right nowrap>|.$locale->text('SSN').qq|</th>
		<td><input name=ssn size=20 maxlength=20 value="|.$form->quote($form->{ssn}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('DOB').qq|</th>
		<td><input name=dob size=11 class=date title="$myconfig{dateformat}" value=$form->{dob}>|.&js_calendar("main", "dob").qq|</td>
	      </tr>
	      <tr valign=top>
                <th align=right nowrap>|.$locale->text('Notes').qq|</th>
                <td><textarea name=notes rows=3 cols=32>$form->{notes}</textarea></td>
	      </tr>
	    </table>
	  </td>
	</tr>
	<tr valign=top>
	  <td>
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
	  <td>
	    <table>
	      <tr>
		<th align=right nowrap>|.$locale->text('IBAN').qq|</th>
		<td><input name=iban size=35 maxlength=34 value="|.$form->quote($form->{iban}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('BIC').qq|</th>
		<td><input name=bic size=11 maxlength=11 value="|.$form->quote($form->{bic}).qq|"></td>
	      </tr>
	      <tr>
	        <th align=right nowrap>|.$locale->text('Member No.').qq|</th>
		<td><input name=membernumber size=20 value="$form->{membernumber}"></td>
	      </tr>
	      <tr>
	        <th align=right nowrap>|.$locale->text('Clearing No.').qq|</th>
		<td><input name=clearingnumber size=20 value="$form->{clearingnumber}"></td>
	      </tr>
	    </table>
	  </td>
	</tr>
	$reference_documents
      </table>
    </td>
  </tr>
  <tr>
    <td>
      <table>
        <tr valign=top>
|;
    if ($form->{selectwage}) {

      print qq|
	  <td>
	    <table>
	      <tr class=listheading>
		<th class=listheading>|.$locale->text('Wages').qq|</th>
	      </tr>
|;

    for $i (1 .. $form->{wage_rows}) {

      print qq|
	      <tr>
		<td><select name="wage_$i">|
		.$form->select_option($form->{selectwage}, $form->{"wage_$i"}, 1)
		.qq|</select></td>
	      </tr>
|;
    }
  print qq|
	    </table>
	  </td>
|;
  }
  
    if ($form->{selectdeduction}) {

      print qq|
	  <td>
	    <table>
	      <tr class=listheading>
		<th class=listheading>|.$locale->text('Payroll Deduction').qq|</th>
		<th class=listheading>|.$locale->text('Exempt').qq|</th>
		<th class=listheading>|.$locale->text('Maximum').qq|</th>
	      </tr>
|;

    for $i (1 .. $form->{deduction_rows}) {

      print qq|
	      <tr>
		<td><select name="deduction_$i">|
		.$form->select_option($form->{selectdeduction}, $form->{"deduction_$i"}, 1)
		.qq|</select></td>
		<td><input name="exempt_$i" class="inputright" value=|.$form->format_amount(\%myconfig, $form->{"exempt_$i"}, $form->{precision}).qq|></td>
		<td><input name="maximum_$i" class="inputright" value=|.$form->format_amount(\%myconfig, $form->{"maximum_$i"}, $form->{precision}).qq|></td>
	      </tr>
|;
    }
  print qq|
	    </table>
	  </td>
	</tr>
|;
  }

  if ($form->{selectpaymentmethod}) {
    $paymentmethod = qq|
	      <tr>
	        <th align=right>|.$locale->text('Method').qq|</th>
		<td><select name="paymentmethod">|
		.$form->select_option($form->{selectpaymentmethod}, $form->{paymentmethod}, 1)
		.qq|</select></td>
	      </tr>
|;
  }

  print qq|
        </tr>
	<tr valign=top>
	  <td>
	    <table>
	      <tr>
	        <th align=right>|.$locale->text('AP').qq|</th>
		<td><select name="ap">|
		.$form->select_option($form->{selectap}, $form->{ap})
		.qq|</select></td>
	      </tr>
	      <tr>
	        <th align=right>|.$locale->text('Payment').qq|</th>
		<td><select name="payment">|
		.$form->select_option($form->{selectpayment}, $form->{payment})
		.qq|</select></td>
	      </tr>
	      $paymentmethod
	      <tr>
		<th align=right nowrap>|.$locale->text('Pay Periods').qq|</th>
		<td><input name=payperiod class="inputright" size=3 value=$form->{payperiod}></td>
	      </tr>
	    </table>
	  </td>

	  <td>
	    <table>
	      <tr>
		<th class=listheading>|.$locale->text('Pay Rates').qq|</th>
		<th class=listheading>|.$locale->text('Over').qq|</th>
	      </tr>
|;
   
  for $i (1 .. $form->{payrate_rows}) {
    print qq|
	      <tr>
		<td><input name="rate_$i" size=10 class="inputright" value=|.$form->format_amount(\%myconfig, $form->{"rate_$i"}, $form->{precision}).qq|></td>
		<td><input name="above_$i" size=10 class="inputright" value=|.$form->format_amount(\%myconfig, $form->{"above_$i"}).qq|></td>
	      </tr>
|;
  }

  print qq|
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub employee_footer {

  $form->hide_form(qw(precision id db addressid path login callback));

  if ($form->{readonly}) {

    &islocked;

  } else {

    %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
	       'Save' => { ndx => 2, key => 'S', value => $locale->text('Save') },
	       'Save as new' => { ndx => 5, key => 'N', value => $locale->text('Save as new') },
	       'Access Control' => { ndx => 6, key => 'A', value => $locale->text('Access Control') },
	       'New Number' => { ndx => 15, key => 'M', value => $locale->text('New Number') },
	       'Delete' => { ndx => 16, key => 'D', value => $locale->text('Delete') },
	      );
	     
    %f = ();
    for ("Update", "Save", "Save as new", "New Number") { $f{$_} = 1 }

    if ($form->{id}) {
      if ($form->{status} eq 'orphaned') {
	$f{'Delete'} = 1;
      }
    }
    if ($form->{admin}) {
      $f{'Access Control'} = 1;
    } else {
      if ($form->{employeelogin}) {
        delete $f{Delete};
      }
    }

    for (keys %button) { delete $button{$_} if ! $f{$_} }
    
    $form->print_button(\%button);
   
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


sub access_control {

  $menufile = "menu.ini";

  $form->helpref("access_control", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{name}</a></th>
  </tr>
  <tr height="5"></tr>
|;

  # access control
  open(FH, $menufile) or $form->error("$menufile : $!");
  # scan for first menu level
  @f = <FH>;
  close(FH);

  if (open(FH, "$form->{path}/custom/$menufile")) {
    push @f, <FH>;
  }
  close(FH);

  foreach $item (@f) {
    next unless $item =~ /\[\w+/;
    next if $item =~ /\#/;

    $item =~ s/(\[|\])//g;
    chomp $item;

    if ($item =~ /--/) {
      ($level, $menuitem) = split /--/, $item, 2;
    } else {
      $level = $item;
      $menuitem = $item;
      push @acsorder, $item;
    }

    push @{ $acs{$level} }, $menuitem;

  }

  foreach $item (split /;/, HR->acsrole(\%myconfig, \%$form)) {
    ($key, $value) = split /--/, $item, 2;
    $disabled{$key}{$value} = 1;
  }

  foreach $item (split /;/, $form->{acs}) {
    ($key, $value) = split /--/, $item, 2;
    $excl{$key}{$value} = 1;
  }

  foreach $key (@acsorder) {
    
    next if $disabled{$key}{$key};
    $checked = ($excl{$key}{$key}) ? "" : "checked";

    # can't have variable names with & and spaces
    $item = $form->escape("${key}--$key",1);
    
    $acsheading = $key;
    $acsheading =~ s/ /&nbsp;/g;
    
    $acsheading = qq|
    <th align=left nowrap><input name="$item" class=checkbox type=checkbox value=1 $checked>&nbsp;$acsheading</th>\n|;
    $menuitems .= "$item;";
    
    $acsdata = qq|
    <td>|;
    
    foreach $item (@{ $acs{$key} }) {
      next if ($key eq $item);
      if ($disabled{$key}{$item}) {
	$skipitem = "$item--";
	next;
      }
      next if $skipitem && $item =~ /$skipitem/;
      $skipitem = "";
      
      $checked = ($excl{$key}{$item}) ? "" : "checked";
      
      $acsitem = $form->escape("${key}--$item",1);
      
      $acsdata .= qq|
      <br><input name="$acsitem" class=checkbox type=checkbox value=1 $checked>&nbsp;$item|;
      $menuitems .= "$acsitem;";
    }
    $acsdata .= qq|
    </td>|;
    
    print qq|
    <tr valign=top>$acsheading $acsdata
    </tr>
|;
  }
  
  $form->{access} = "$menuitems";
  
  print qq|
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

  delete $form->{action};
  
  $form->{nextsub} = "save_acs";

  $form->hide_form;
  
  %button = ('Continue' => { ndx => 1, key => 'C', value => $locale->text('Continue') }
	      );
	     
  $form->print_button(\%button);
   
  print qq|
 
  </form>

</body>
</html>
|;

}


sub save_acs {

  $form->{acs} = "";
  for (split /;/, $form->{access}) {
    $item = $form->escape($_,1);
    if (!$form->{$item}) {
      if ($heading) {
	if ($item !~ /^$heading/) {
	  $form->{acs} .= $form->unescape($_).";";
	  $heading = "$item--";
	}
      } else {
	$form->{acs} .= $form->unescape($_).";";
	($item1, $item2) = split /--/, $item;
	if ($item1 eq $item2) {
	  $heading = "$item1--";
	} else {
	  $heading = "$item--";
	}
      }
    }
  }
  
  $form->{deduction_rows}--;
  $form->{payrate_rows}--;
  $form->{wage_rows}--;

  &display_form;

}


sub display_form {
  
  &{ "$form->{db}_header" };
  &{ "$form->{db}_footer" };

}


sub save { &{ "save_$form->{db}" } };


sub save_employee {

  $form->isblank("name", $locale->text("Name missing!"));
  $form->error("$memberfile : ".$locale->text('locked!')) if (-f ${memberfile}.LCK);
  $form->error($locale->text('Cannot use admin as login!')) if $form->{employeelogin} eq 'admin';

  $form->{userspath} = $userspath;

  if (HR->save_employee(\%myconfig, \%$form)) {
    &save_memberfile;
  }
  
  $form->redirect($locale->text('Employee saved!'));

}


# Periode absensi karyawan: tanggal 26 s/d 25 bulan berikutnya.
# Jika tanggal 25 jatuh hari Minggu, periode ditutup tanggal 24 dan
# periode berikutnya dihitung 25 s/d 25, lalu kembali 26 s/d 25.
sub attendance_period {
  my ($num) = @_;

  my ($yy, $mm, $dd) = (substr($num, 0, 4) + 0, substr($num, 4, 2) + 0, substr($num, 6, 2) + 0);

  # 25 jatuh hari Minggu? (0 = Minggu)
  my $sunday = sub {
    my ($y, $m, $d) = @_;
    my @t = (0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4);
    $y-- if $m < 3;
    return ((($y + int($y / 4) - int($y / 100) + int($y / 400) + $t[$m - 1] + $d) % 7) == 0);
  };

  # bulan tutup periode normal
  my ($cy, $cm) = ($yy, $mm);
  if ($dd > 25) {
    $cm++;
    if ($cm > 12) { $cm = 1; $cy++ }
  }

  # bulan awal periode = bulan sebelum bulan tutup
  my ($py, $pm) = ($cy, $cm - 1);
  if ($pm < 1) { $pm = 12; $py-- }

  # periode lanjutan 25 s/d 25 (karena 25 bulan sebelumnya hari Minggu)
  if ($sunday->($py, $pm, 25)) {
    return (sprintf("%04d%02d25", $py, $pm), sprintf("%04d%02d25", $cy, $cm));
  }

  if ($sunday->($cy, $cm, 25)) {
    if ($dd == 25) {
      # tanggal 25 masuk periode berikutnya 25 s/d 25
      my ($ny, $nm) = ($cy, $cm + 1);
      if ($nm > 12) { $nm = 1; $ny++ }
      return (sprintf("%04d%02d25", $cy, $cm), sprintf("%04d%02d25", $ny, $nm));
    }
    return (sprintf("%04d%02d26", $py, $pm), sprintf("%04d%02d24", $cy, $cm));
  }

  (sprintf("%04d%02d26", $py, $pm), sprintf("%04d%02d25", $cy, $cm));
}


# Batas akhir periode default (To) di Rekap Absensi: bila tanggal 25
# tepat hari Minggu atau hari libur, To mundur 1 hari ke tanggal 24.
# $pto dan holidaydate dari HR->holidays sama-sama format YYYYMMDD.
# Tanggal selain 25 (mis. sudah 24 dari attendance_period) tidak diubah.
sub attendance_period_to_adjust {
  my ($pto, $all_holiday) = @_;

  return $pto unless substr($pto, 6, 2) eq '25';

  my ($ty, $tm, $td) = (substr($pto, 0, 4) + 0, substr($pto, 4, 2) + 0, substr($pto, 6, 2) + 0);

  # 25 jatuh hari Minggu? (0 = Minggu, rumus Zeller seperti di atas)
  my @t = (0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4);
  my $zy = $tm < 3 ? $ty - 1 : $ty;
  my $is_sunday = ((($zy + int($zy / 4) - int($zy / 100) + int($zy / 400) + $t[$tm - 1] + $td) % 7) == 0);

  my $is_holiday = grep { ($_->{holidaydate} || '') eq $pto } @{ $all_holiday || [] };

  return sprintf("%04d%02d24", $ty, $tm) if $is_sunday || $is_holiday;

  $pto;
}


# JS tabel absensi: centang semua per kolom dan aturan antar checkbox
# (Hadir/Lembur boleh bersamaan; Piket bukan Hadir; Absen meniadakan semua;
# Lainnya flag tersendiri, tidak mengubah checkbox lain).
sub attendance_js {

  print qq~
<script language="javascript">
<!--

function CheckAllAtt(prefix) {

  var frm = document.forms[0];
  if (!frm) return;
  var el = frm.elements;
  var allbox = el['allbox_' + prefix];
  var checked = (allbox && allbox.checked) ? true : false;
  var re = new RegExp('^' + prefix + '_');

  for (var i = 0; i < el.length; i++) {
    if (el[i].type == 'checkbox' && el[i].name && re.test(el[i].name) && !el[i].disabled) {
      el[i].checked = checked;

      var id = el[i].name.replace(/^[a-z]+_/, '');
      var hadir = frm.elements['hadir_' + id];
      var absen = frm.elements['absen_' + id];
      var piket = frm.elements['piket_' + id];
      var lembur = frm.elements['lembur_' + id];
      var lainnya = frm.elements['lainnya_' + id];
      var ket = frm.elements['keterangan_' + id];

      if (!absen || !piket || !lembur) continue;

      if (prefix == 'absen') {
        if (absen.checked) { if (hadir) hadir.checked = false; piket.checked = false; lembur.checked = false; }
      } else if (prefix == 'piket') {
        if (piket.checked) { if (hadir) hadir.checked = false; absen.checked = false; lembur.checked = false; }
      } else if (prefix == 'hadir') {
        if (hadir && hadir.checked) { absen.checked = false; piket.checked = false; }
      } else if (prefix == 'lembur') {
        if (lembur.checked) { if (hadir) hadir.checked = true; absen.checked = false; piket.checked = false; }
      }

      if (ket) ket.disabled = !(absen.checked || piket.checked || lembur.checked || (lainnya && lainnya.checked));
    }
  }
}

function AttToggle(el) {

  var frm = document.forms[0];
  if (!frm) return;
  var m = el.name.match(/^(rekap_)?(hadir|absen|piket|lembur|lainnya)_(\\d+)\$/);
  if (!m) return;
  var pre = m[1] || '';
  var id = m[3];
  var hadir = frm.elements[pre + 'hadir_' + id]; // opsional (disembunyikan di Input)
  var absen = frm.elements[pre + 'absen_' + id];
  var piket = frm.elements[pre + 'piket_' + id];
  var lembur = frm.elements[pre + 'lembur_' + id];
  var lainnya = frm.elements[pre + 'lainnya_' + id];
  var ket = frm.elements[pre + 'keterangan_' + id];

  if (!absen || !piket || !lembur) return;

  if (el == absen) {
    if (absen.checked) { if (hadir) hadir.checked = false; piket.checked = false; lembur.checked = false; }
  } else if (el == piket) {
    if (piket.checked) { if (hadir) hadir.checked = false; absen.checked = false; lembur.checked = false; }
  } else if (el == hadir) {
    if (hadir.checked) {
      absen.checked = false; piket.checked = false;
    } else {
      lembur.checked = false;
    }
  } else if (el == lembur) {
    if (lembur.checked) { if (hadir) hadir.checked = true; absen.checked = false; piket.checked = false; }
  }

  if (ket) ket.disabled = !(absen.checked || piket.checked || lembur.checked || (lainnya && lainnya.checked));
}

// -->
</script>
~;

}


# Hari: 0 = Minggu ... 6 = Sabtu.
sub att_wday {
  my ($num) = @_;

  my ($yy, $mm, $dd) = (substr($num, 0, 4), substr($num, 4, 2), substr($num, 6, 2));
  my @t = (0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4);
  $yy-- if $mm < 3;

  ($yy + int($yy / 4) - int($yy / 100) + int($yy / 400) + $t[$mm - 1] + $dd) % 7;
}


# Hari kerja: Senin s/d Sabtu. Minggu libur, tapi Piket/Lembur tetap bisa
# diisi di hari Minggu (mis. karyawan yang piket pada hari Minggu).
sub att_workday {
  my ($num) = @_;

  return (&att_wday($num) == 0) ? 0 : 1;
}


sub att_dayname {
  my ($num) = @_;

  my @daynames = ('Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu');

  return ($num =~ /^\d{8}$/) ? $daynames[&att_wday($num)] : '';
}


sub absensi {

  $form->{title} = $locale->text('Absensi');
  $form->{attdate} ||= $form->current_date(\%myconfig);
  $form->{db} = 'absensi';

  HR->attendance(\%myconfig, \%$form);

  my $attnum = $form->datetonum(\%myconfig, $form->{attdate});
  my $todaynum = $form->datetonum(\%myconfig, $form->current_date(\%myconfig));

  # Tanggal sudah lewat: hanya baris yang datanya sudah tersimpan yang
  # dikunci; karyawan tanpa data tetap bisa diinput. Koreksi lewat Rekap.
  my $past = ($attnum =~ /^\d{8}$/ && $attnum < $todaynum) ? 1 : 0;
  my %row_has_data;
  for $ref (@{ $form->{all_employee} }) {
    $row_has_data{$ref->{id}} = defined $ref->{hadir} ? 1 : 0;
  }
  my $editable_rows = grep { !($past && $row_has_data{$_->{id}}) } @{ $form->{all_employee} };

  # Hadir otomatis mengikuti hari berjalan: untuk tanggal hari ini atau
  # sebelumnya, karyawan tanpa data dicentang Hadir. Hari Minggu bukan hari
  # kerja, jadi tidak otomatis Hadir (Piket/Lembur tetap bisa diisi).
  my $elapsed = ($attnum =~ /^\d{8}$/ && $attnum <= $todaynum && &att_workday($attnum)) ? 1 : 0;
  my $dayname = &att_dayname($attnum);
  my $daycolor = ($attnum =~ /^\d{8}$/ && &att_wday($attnum) == 0) ? ' style="color:red"' : '';

  for $ref (@{ $form->{all_employee} }) {
    if (!defined $ref->{hadir}) {
      $ref->{hadir} = $elapsed;
      $ref->{absen} = 0;
      $ref->{piket} = 0;
      $ref->{lembur} = 0;
      $ref->{lainnya} = 0;
      $ref->{keterangan} = '';
      $ref->{keterangan_lembur} = '';
    }
  }

  # Tombol Update: tampilkan isian yang baru diketik (belum disimpan).
  if ($form->{absensi_update}) {
    for $ref (@{ $form->{all_employee} }) {
      # Baris terkunci tidak ikut terkirim; jangan timpa tampilannya.
      next if ($past && $row_has_data{$ref->{id}});
      $ref->{absen} = ($form->{"absen_$ref->{id}"}) ? 1 : 0;
      $ref->{piket} = ($form->{"piket_$ref->{id}"}) ? 1 : 0;
      $ref->{lembur} = ($form->{"lembur_$ref->{id}"}) ? 1 : 0;
      $ref->{lainnya} = ($form->{"lainnya_$ref->{id}"}) ? 1 : 0;
      $ref->{keterangan} = $form->{"keterangan_$ref->{id}"}
        if defined $form->{"keterangan_$ref->{id}"};
      $ref->{keterangan_lembur} = '';
    }
  }

  # Ringkasan periode absensi (tanggal 26 s/d 25) dari tanggal yang dipilih.
  my $rekap_period = "";
  if ($attnum =~ /^\d{8}$/) {
    my ($pfrom, $pto) = &attendance_period($attnum);
    $form->{transdatefrom} = $locale->date(\%myconfig, $pfrom);
    $form->{transdateto} = $locale->date(\%myconfig, $pto);
    HR->attendance_summary(\%myconfig, \%$form);
    $rekap_period = "$form->{transdatefrom} &ndash; $form->{transdateto}";
    delete $form->{transdatefrom};
    delete $form->{transdateto};
  }

  $form->{callback} = "$form->{script}?action=absensi&db=absensi&path=$form->{path}&login=$form->{login}&attdate=".$form->escape($form->{attdate}, 1);

  $form->helpref("absensi", $myconfig{countrycode});

  $form->header;

  &calendar;

  &attendance_js;

  print qq|
<body>

<form method=post name=main action=$form->{script} autocomplete="off">

<input type=hidden name=action value=absensi>
|;

  $form->hide_form(qw(db path login callback));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
|;

  if ($rekap_period) {
    print qq|<tr height=5></tr><tr><td>|;
    &rekap_absensi_summary($locale->text('Rekap per Karyawan')." : $rekap_period");
    print qq|</td></tr>|;
  }

  print qq|
  <tr height=5></tr>
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('Hari').qq|</th>
          <td nowrap><b$daycolor>$dayname</b></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Tanggal').qq|</th>
          <td nowrap><input name=attdate size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($form->{attdate}).qq|" onChange="javascript:document.main.submit()">|.&js_calendar("main", "attdate").qq| |.$locale->text('Hadir otomatis untuk tanggal hari ini atau sebelumnya. Piket dan Lembur tidak dihitung Hadir.').qq|</td>
        </tr>
      </table>
    </td>
  </tr>
|;

  $employee_count = $form->{all_employee} ? scalar @{ $form->{all_employee} } : 0;
  $attdate_disp = $form->quote($form->{attdate});

  print qq|
  <tr height=5></tr>
  <tr>
    <td>
      <table width=100%>
        <tr>
          <td colspan=6 align=left><b>$employee_count</b></td>
        </tr>
        <tr>
          <th class=listheading colspan=6>Absensi : $attdate_disp</th>
        </tr>
        <tr height=24>
          <th align=center>|.$locale->text('Nama Karyawan').qq|</th>
          <th align=center>|.$locale->text('Lembur').qq|<br><input name="allbox_lembur" type=checkbox class=checkbox value="1" style="margin:5px 0 0 0; vertical-align:middle" title="|.$locale->text('Centang semua Lembur').qq|" onChange="CheckAllAtt('lembur');"></th>
          <th align=center>|.$locale->text('Piket').qq|<br><input name="allbox_piket" type=checkbox class=checkbox value="1" style="margin:5px 0 0 0; vertical-align:middle" title="|.$locale->text('Centang semua Piket').qq|" onChange="CheckAllAtt('piket');"></th>
          <th align=center>|.$locale->text('Absen').qq|<br><input name="allbox_absen" type=checkbox class=checkbox value="1" style="margin:5px 0 0 0; vertical-align:middle" title="|.$locale->text('Centang semua Absen').qq|" onChange="CheckAllAtt('absen');"></th>
          <th align=center>|.$locale->text('Lainnya').qq|<br><input name="allbox_lainnya" type=checkbox class=checkbox value="1" style="margin:5px 0 0 0; vertical-align:middle" title="|.$locale->text('Centang semua Lainnya').qq|" onChange="CheckAllAtt('lainnya');"></th>
          <th align=center>|.$locale->text('Keterangan').qq|</th>
        </tr>
        <tr height=4></tr>
|;

  $i = 0;
  for $ref (@{ $form->{all_employee} }) {
    $i++;
    $j = $i % 2;
    $checked_piket = ($ref->{piket} && !$ref->{absen}) ? "checked" : "";
    $checked_lembur = ($ref->{lembur} && !$ref->{absen} && !$ref->{piket}) ? "checked" : "";
    $checked_absen = ($ref->{absen}) ? "checked" : "";
    $checked_lainnya = ($ref->{lainnya}) ? "checked" : "";
    $name = $form->quote($ref->{name});
    # Satu kolom keterangan: tampilkan keterangan absen/piket, atau
    # keterangan lembur bila hanya itu yang terisi.
    $ket = $ref->{keterangan};
    $ket = $ref->{keterangan_lembur} if (!defined $ket || $ket eq '');
    $keterangan = $form->quote($ket);
    my $row_disabled = ($past && $row_has_data{$ref->{id}}) ? " disabled" : "";
    $ket_disabled = $row_disabled || (($ref->{absen} || $ref->{piket} || $ref->{lembur} || $ref->{lainnya}) ? "" : " disabled");
    print qq|
        <tr class=listrow$j>
          <td>$name&nbsp;</td>
          <td align=center><input name="lembur_$ref->{id}" class=checkbox type=checkbox value=1 $checked_lembur onClick="AttToggle(this)"$row_disabled></td>
          <td align=center><input name="piket_$ref->{id}" class=checkbox type=checkbox value=1 $checked_piket onClick="AttToggle(this)"$row_disabled></td>
          <td align=center><input name="absen_$ref->{id}" class=checkbox type=checkbox value=1 $checked_absen onClick="AttToggle(this)"$row_disabled></td>
          <td align=center><input name="lainnya_$ref->{id}" class=checkbox type=checkbox value=1 $checked_lainnya onClick="AttToggle(this)"$row_disabled></td>
          <td align=center><input name="keterangan_$ref->{id}" style="width:100%" value="$keterangan"$ket_disabled></td>
        </tr>
|;
  }

  if (!$i) {
    print qq|
        <tr class=listrow0>
          <td colspan=6>|.$locale->text('Tidak ada karyawan').qq|</td>
        </tr>
|;
  } else {
    print qq|
        <tr class=listtotal>
          <td colspan=6>&nbsp;</td>
        </tr>
|;
  }

  print qq|
      </table>
    </td>
  </tr>
</table>

<hr size=3 noshade>
|;

  # Rapat di bawah garis tabel, teks biasa (bukan miring).
  if ($past && grep { $row_has_data{$_->{id}} } @{ $form->{all_employee} }) {
    print qq|<div>|.$locale->text('Baris yang sudah tersimpan pada tanggal lampau tidak bisa diubah. Koreksi data melalui Rekap Absensi.').qq|</div>\n|;
  }

  if ($editable_rows) {
    %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
               'Save' => { ndx => 2, key => 'S', value => $locale->text('Save') },
              );

    $form->print_button(\%button);
  }

  print qq|
</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;

}


sub update_absensi {

  $form->{absensi_update} = 1;
  $form->{message} = $locale->text('Belum disimpan, tekan tombol Save untuk menyimpan');

}


sub save_absensi {

  HR->save_attendance(\%myconfig, \%$form);

  $form->{message} = $locale->text('Absensi sudah disimpan');
  $form->{db} = 'absensi';

  &absensi;

}


sub jadwal_piket {

  $form->{title} = $locale->text('Jadwal Piket');
  $form->{db} = 'absensi';

  HR->piket_schedules(\%myconfig, \%$form);
  HR->piket_employees(\%myconfig, \%$form);
  HR->piket_master_names(\%myconfig, \%$form);

  # default: periode selanjutnya (tanggal 26 s/d 25)
  if (!$form->{transdatefrom} && !$form->{transdateto}) {
    my $today = $form->datetonum(\%myconfig, $form->current_date(\%myconfig));
    my (undef, $pto) = &attendance_period($today);
    my $cy = substr($pto, 0, 4);
    my $cm = substr($pto, 4, 2) + 0;
    my ($ny, $nm) = ($cm == 12) ? ($cy + 1, 1) : ($cy, $cm + 1);
    $form->{transdatefrom} = $locale->date(\%myconfig, sprintf("%04d%02d26", $cy, $cm));
    $form->{transdateto}   = $locale->date(\%myconfig, sprintf("%04d%02d25", $ny, $nm));
  }

  $form->{slots} ||= 1;
  $form->{nextsub} = "jadwal_piket_generate";
  $form->helpref("jadwal_piket", $myconfig{countrycode});

  $form->header;
  &calendar;
  &jadwal_piket_del_js;

  print qq|
<body>

<form method=post name=main action=$form->{script} autocomplete="off">
|;

  $form->hide_form(qw(db path login nextsub company address tel));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  # checkbox urutan master: bawaan tercentang
  my $master_checked = (!exists $form->{master_order} || $form->{master_order}) ? "checked" : "";
  my $master_preview = join(' &rarr; ', map { $form->quote($_) } split /, /, ($form->{master_order_text} || ''));

  # karyawan yang dikecualikan dari giliran piket
  my $exclude_list = "";
  for my $ref (@{ $form->{piket_employee} }) {
    # Tia Nuraeni dikecualikan secara bawaan
    my $checked = ($form->{"exclude_$ref->{id}"} || $ref->{name} eq "Tia Nuraeni") ? "checked" : "";
    $exclude_list .= qq|<input name="exclude_$ref->{id}" class=checkbox type=checkbox value=1 $checked>&nbsp;$ref->{name}<br>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('From').qq|</th>
          <td><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($form->{transdatefrom}).qq|">|.&js_calendar("main", "transdatefrom").qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('To').qq|</th>
          <td><input name=transdateto size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($form->{transdateto}).qq|">|.&js_calendar("main", "transdateto").qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Piket per Hari').qq|</th>
          <td><input name=slots size=4 value="|.$form->quote($form->{slots}).qq|"></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Gunakan Urutan Master').qq|</th>
          <td colspan=3><input type=checkbox name=master_order value=1 $master_checked> $master_preview</td>
        </tr>
        <tr>
          <th align=right valign=top nowrap>|.$locale->text('Kecualikan').qq|</th>
          <td>$exclude_list</td>
        </tr>
      </table>
    </td>
  </tr>
</table>

<hr size=3 noshade>
<input type=hidden name=action value="jadwal_piket_generate">
<input class=submit type=submit name=jadwal_piket_master_edit value="|.$locale->text('Edit Urutan Master').qq|">
<input class=submit type=submit name=jadwal_piket_generate value="|.$locale->text('Acak Jadwal').qq|">
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|
</form>
|;

  print qq|
<br>

<form method=post name=piketdel action=$form->{script}>
|;

  $form->hide_form(qw(db path login));

  my $piket_count = scalar @{ $form->{all_piket_schedule} || [] };

  print qq|
<table width=100%>
  <tr><th colspan=5 align=center>|.$locale->text("Jadwal Tersimpan").qq|</th></tr>
  <tr><td colspan=5 align=left><b>$piket_count</b></td></tr>
|;

  my $k = 0;
  if (@{ $form->{all_piket_schedule} }) {
    print qq|
  <tr class=listheading>
    <th width=1% align=center><input name=allbox_piketdel type=checkbox class=checkbox value=1 title="|.$locale->text('Centang semua').qq|" onChange="CheckAllPiketDel(this)"></th>
    <th>|.$locale->text('Period').qq|</th>
    <th>|.$locale->text('Jumlah').qq|</th>
    <th>|.$locale->text('Dibuat').qq|</th>
    <th>&nbsp;</th>
  </tr>
|;

    $k = 0;
    for my $ref (@{ $form->{all_piket_schedule} }) {
      $k++;
      my $m = $k % 2;
      my $pfrom = $locale->date(\%myconfig, $ref->{period_from});
      my $pto = $locale->date(\%myconfig, $ref->{period_to});
      print qq|
  <tr class=listrow$m>
    <td width=1% align=center nowrap><input name="piket_delete_$k" class=checkbox type=checkbox value=1><input type=hidden name="piket_id_$k" value="$ref->{id}"></td>
    <td nowrap>$pfrom - $pto</td>
    <td align=right>$ref->{rows}</td>
    <td nowrap>$ref->{created_at}</td>
    <td nowrap><a href="$form->{script}?action=jadwal_piket_print&id=$ref->{id}&path=$form->{path}&login=$form->{login}&db=$form->{db}" target=_blank><input class=submit type=button value="|.$locale->text('Print').qq|"></a></td>
  </tr>
|;
    }
  } else {
    print qq|
  <tr class=listrow0><td colspan=5>|.$locale->text('Belum ada jadwal piket tersimpan').qq|</td></tr>
|;
  }
  print qq|
  <tr class=listtotal><th colspan=5>&nbsp;</th></tr>
</table>

<hr size=3 noshade>
<input type=hidden name=action value="jadwal_piket_delete_selected">
<input type=hidden name=piket_rows value="$k">
<input class=submit type=submit name=jadwal_piket_delete_selected value="|.$locale->text('Hapus Terpilih').qq|">
</form>
|;

  print qq|

</body>
</html>
|;

}


sub jadwal_piket_master {

  $form->{title} = $locale->text('Jadwal Piket');
  $form->{db} = 'absensi';

  HR->piket_employees(\%myconfig, \%$form);
  HR->piket_master_order(\%myconfig, \%$form);

  $form->helpref("jadwal_piket", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(db path login));

  my @master = @{ $form->{piket_master} || [] };
  my $rows = @master + 1;

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}|.$locale->text('Edit Urutan Master').qq|</a></th>
  </tr>
  <tr height=5></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
          <th>|.$locale->text('No').qq|</th>
          <th align=left>|.$locale->text('Karyawan').qq|</th>
        </tr>
|;

  for my $i (1 .. $rows) {
    my $j = $i % 2;
    my $sel_id = ($i <= @master) ? $master[$i-1]{id} : '';
    my $select = qq|<select name="master_employee_id_$i">|;
    $select .= qq|<option value="">-- |.$locale->text('kosong').qq| --</option>|;
    for my $e (@{ $form->{piket_employee} }) {
      my $sel = ($sel_id && $e->{id} == $sel_id) ? " selected" : "";
      $select .= qq|<option value="$e->{id}"$sel>| . $form->quote($e->{name}) . qq|</option>\n|;
    }
    $select .= qq|</select>|;
    print qq|
        <tr class=listrow$j>
          <td align=center>$i</td>
          <td>$select</td>
        </tr>
|;
  }

  print qq|
        <tr class=listtotal><th colspan=2>&nbsp;</th></tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<input type=hidden name=master_rows value="$rows">
<input type=hidden name=action value="jadwal_piket_master_save">
<input class=submit type=submit name=jadwal_piket_master_save value="|.$locale->text('Simpan Urutan Master').qq|">
<a href="$form->{script}?action=jadwal_piket&db=$form->{db}&path=$form->{path}&login=$form->{login}"><input class=submit type=button value="|.$locale->text('Kembali ke Jadwal Piket').qq|"></a>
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


sub jadwal_piket_master_save {

  HR->save_piket_master_order(\%myconfig, \%$form);

  $form->{message} = $locale->text('Urutan master disimpan');
  &jadwal_piket;

}


sub jadwal_piket_generate {

  if ($form->{jadwal_piket_master_edit}) {
    &jadwal_piket_master;
    return;
  }

  HR->piket_schedule(\%myconfig, \%$form);
  HR->piket_employees(\%myconfig, \%$form);

  $form->{title} = $locale->text('Jadwal Piket');
  $form->{db} = 'absensi';

  $form->helpref("jadwal_piket", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<script>
function PiketEmpToggle(el, i) {
  var d = document.getElementById('piket_status_' + i);
  if (d) d.style.display = el.value ? 'none' : 'block';
}
function PiketStatusToggle(el) {
  if (!el.checked) return;
  var otherName = (el.name.indexOf('piket_masuk_') === 0)
    ? el.name.replace('piket_masuk_', 'piket_libur_')
    : el.name.replace('piket_libur_', 'piket_masuk_');
  var other = document.getElementsByName(otherName)[0];
  if (other) other.checked = false;
}
</script>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(db path login transdatefrom transdateto slots piket_rows company address tel));
  for my $i (1 .. $form->{piket_rows}) {
    # piket_employee_id_$i tidak di-hide: isinya dipilih lewat
    # dropdown karyawan pada tiap baris hasil acak (bisa diedit).
    $form->hide_form("piket_date_$i", "piket_name_$i", "piket_description_$i");
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  <tr>
    <td>|.$locale->text('Period').qq| : |.$form->quote($form->{transdatefrom}).qq| &ndash; |.$form->quote($form->{transdateto}).qq|</td>
  </tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
          <th>|.$locale->text('Date').qq|</th>
          <th>|.$locale->text('Hari').qq|</th>
          <th>|.$locale->text('Libur').qq|</th>
          <th align=left>|.$locale->text('Karyawan').qq|</th>
        </tr>
|;

  # Susunan karyawan hasil acak bisa diedit sebelum disimpan:
  # tiap baris mendapat dropdown semua karyawan aktif (termasuk
  # yang dikecualikan dari acakan), dengan opsi kosong.
  my %employee_seen;
  my @employee_options;
  for my $e (@{ $form->{piket_employee} || [] }) {
    $employee_seen{$e->{id}} = 1;
    push @employee_options, $e;
  }
  for my $ref (@{ $form->{piket_schedule} || [] }) {
    next if !$ref->{employee_id} || $employee_seen{$ref->{employee_id}};
    $employee_seen{$ref->{employee_id}} = 1;
    push @employee_options, { id => $ref->{employee_id}, name => $ref->{name} };
  }

  my $i = 0;
  for my $ref (@{ $form->{piket_schedule} }) {
    $i++;
    my $j = $i % 2;
    my $displaydate = $locale->date(\%myconfig, $ref->{date});
    my $dayname = &att_dayname($ref->{date});
    my $employee_select = qq|<select name="piket_employee_id_$i" onchange="PiketEmpToggle(this,$i)">|;
    $employee_select .= qq|<option value="">-- |.$locale->text('kosong (masuk semua / libur semua)').qq| --</option>|;
    for my $e (@employee_options) {
      my $sel = ($ref->{employee_id} && $e->{id} == $ref->{employee_id}) ? " selected" : "";
      $employee_select .= qq|<option value="$e->{id}"$sel>| . $form->quote($e->{name}) . qq|</option>\n|;
    }
    $employee_select .= qq|</select>|;
    # Checkbox status hanya muncul bila dropdown dipilih kosong.
    my $status_display = $ref->{employee_id} ? "none" : "block";
    my $masuk_checked = (($ref->{note} || '') eq 'Masuk Semua') ? " checked" : "";
    my $libur_checked = (($ref->{note} || '') eq 'Libur Semua') ? " checked" : "";
    $employee_select .= qq|<div id="piket_status_$i" style="display:$status_display;margin-top:3px">|;
    $employee_select .= qq|<label><input type=checkbox name="piket_masuk_$i" value=1$masuk_checked onclick="PiketStatusToggle(this)"> |.$locale->text('Masuk Semua').qq|</label> |;
    $employee_select .= qq|<label><input type=checkbox name="piket_libur_$i" value=1$libur_checked onclick="PiketStatusToggle(this)"> |.$locale->text('Libur Semua').qq|</label>|;
    $employee_select .= qq|</div>|;
    print qq|
        <tr class=listrow$j>
          <td nowrap>$displaydate</td>
          <td>$dayname</td>
          <td>$ref->{description}&nbsp;</td>
          <td align=left>$employee_select</td>
        </tr>
|;
  }

  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><span style="font-size:smaller;color:#555">|.$locale->text('Pilihan kosong tidak menghilangkan baris: centang Masuk Semua (cetak baris kuning) atau Libur Semua (cetak baris merah) yang muncul di bawah dropdown kosong.').qq|</span></td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<input type=hidden name=action value="jadwal_piket_save">
<input class=submit type=submit name=jadwal_piket_save value="|.$locale->text('Simpan Jadwal').qq|">
<input class=submit type=submit name=jadwal_piket_print value="|.$locale->text('Print').qq|">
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


sub jadwal_piket_save {

  if ($form->{jadwal_piket_print}) {
    &jadwal_piket_print;
    return;
  }

  my ($id, $count) = HR->save_piket_schedule(\%myconfig, \%$form);

  $form->{message} = "$count ".$locale->text('baris jadwal piket disimpan');

  &jadwal_piket;

}


sub jadwal_piket_print {

  # dari jadwal tersimpan?
  if (($form->{id} || '') =~ /^\d+$/) {
    HR->piket_schedule_details(\%myconfig, \%$form);
  } else {
    # Nama mengikuti karyawan hasil edit dropdown (piket_employee_id_$i),
    # bukan nama acak awal yang masih tersimpan di piket_name_$i.
    HR->piket_employees(\%myconfig, \%$form);
    my %employee_name = map { $_->{id} => $_->{name} } @{ $form->{piket_employee} || [] };
    for my $i (1 .. $form->{piket_rows}) {
      my $d = $form->{"piket_date_$i"};
      next unless $d =~ /^\d{8}$/;
      my $eid = $form->{"piket_employee_id_$i"} || '';
      my $ename = ($eid =~ /^\d+$/) ? ($employee_name{$eid} || $form->{"piket_name_$i"} || '') : '';
      # Status baris kosong dari checkbox: tampil di kolom Karyawan
      # (bukan ditempel setelah keterangan libur) dan mewarnai baris
      # cetakan (masuk = kuning, libur = merah).
      my $status = '';
      my $note = '';
      if (!$ename) {
        if ($form->{"piket_masuk_$i"}) { $status = 'masuk'; $note = 'Masuk Semua' }
        elsif ($form->{"piket_libur_$i"}) { $status = 'libur'; $note = 'Libur Semua' }
      }
      my $desc = $form->{"piket_description_$i"} || '';
      my $display_name = $ename || $note || "Tidak ada yang piket (masuk semua / libur semua)";
      push @{ $form->{piket_schedule} }, { date => $d, name => $display_name, status => $status, description => $desc };
    }
  }

  my @period;
  for (qw(transdatefrom transdateto)) {
    my $num = $form->datetonum(\%myconfig, $form->{$_});
    push @period, ($num =~ /^\d{8}$/) ? $locale->date(\%myconfig, $num) : $form->{$_};
  }
  $form->{period} = "$period[0] - $period[1]";

  # isi tabel; karakter khusus LaTeX di-escape
  my $i = 0;
  for my $ref (@{ $form->{piket_schedule} }) {
    $i++;
    push @{ $form->{piket} }, 1;
    push @{ $form->{piket_no} }, $i;
    push @{ $form->{piket_date} }, $locale->date(\%myconfig, $ref->{date});
    push @{ $form->{piket_hari} }, &att_dayname($ref->{date});
    push @{ $form->{piket_keterangan} }, &piket_tex($ref->{description});
    push @{ $form->{piket_karyawan} }, &piket_tex($ref->{name});
    # Warna baris cetakan: Masuk Semua kuning, Libur Semua merah.
    push @{ $form->{piket_rowcolor} }, (($ref->{status} || '') eq 'masuk') ? 'yellow!40' : (($ref->{status} || '') eq 'libur') ? 'red!40' : '';
  }

  for (qw(company address tel)) { $form->{$_} = &piket_tex($form->{$_}) }
  if ($form->{schedule_created}) {
    # jadwal tersimpan: pakai waktu dibuat sebagai patokan
    $form->{printlabel} = "Dibuat";
    $form->{dateprinted} = $form->{schedule_created};
  } else {
    my @now = localtime;
    $form->{printlabel} = "Dicetak";
    $form->{dateprinted} = $form->current_date(\%myconfig)." ".sprintf("%02d:%02d", $now[2], $now[1]);
  }

  # Logo untuk PDF (LaTeX berjalan di folder users/, pakai path absolut).
  require Cwd;
  my $logo = "";
  # dvipdf (latex+dvips) hanya mendukung EPS; pdflatex/xelatex pakai PNG
  for my $ext ($dvipdf ? qw(eps png) : qw(png eps)) {
    my $f = "templates/$myconfig{templates}/logo.$ext";
    if (-f $f) { $logo = Cwd::getcwd()."/$f"; last }
  }
  $form->{logopath} = $logo;

  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{IN} = "jadwal_piket.tex";
  $form->{format} = "pdf";
  $form->{media} = "screen";
  $form->{title} = $locale->text('Jadwal Piket');

  $form->parse_template(\%myconfig, $userspath, $dvipdf, $xelatex);

}


# Escape karakter khusus LaTeX. Tanda baca Unicode umum (mis. apostrof
# melengkung pada Isra Mi'raj dari data hari libur) dinormalkan ke ASCII
# lebih dulu agar tidak tampil sebagai kotak hitam pada font cetakan.
sub piket_tex {
  my ($str) = @_;

  $str = "" unless defined $str;
  if (!utf8::is_utf8($str)) {
    require Encode;
    my $decoded = eval { Encode::decode('UTF-8', $str) };
    $str = $decoded if defined $decoded;
  }
  $str =~ s/\x{2018}|\x{2019}/'/g;
  $str =~ s/\x{201C}|\x{201D}/"/g;
  $str =~ s/\x{2013}|\x{2014}|\x{2011}/-/g;
  $str =~ s/\x{2026}/.../g;
  $str =~ s/\x{00A0}/ /g;
  $str =~ s/\\/\\\\/g;
  $str =~ s/([&%#\$_{}])/\\$1/g;

  $str;
}


sub jadwal_piket_delete_selected {

  # Hapus jadwal tersimpan terpilih (checkbox), konfirmasi dulu
  # seperti delete_rekap. Eksekusi hapus lewat sub yes.
  if (!$form->{confirm_piket_selected}) {

    my @ids;
    my $i = 0;
    while (defined $form->{"piket_id_" . ($i + 1)}) {
      $i++;
      push @ids, $form->{"piket_id_$i"} if $form->{"piket_delete_$i"};
    }

    $form->error($locale->text('Nothing selected!')) unless @ids;

    # info periode tiap jadwal terpilih untuk halaman konfirmasi
    my $list = "";
    for my $id (@ids) {
      $form->{id} = $id;
      HR->piket_schedule_details(\%myconfig, \%$form);
      my $pfrom = $locale->date(\%myconfig, $form->{transdatefrom});
      my $pto = $locale->date(\%myconfig, $form->{transdateto});
      $list .= qq|<li>|.$locale->text('Period').qq| : $pfrom - $pto<br>|.$locale->text('Dibuat').qq| : $form->{schedule_created}</li>\n|;
    }

    $form->{title} = $locale->text('Confirm!');

    $form->header;

    print qq|
<body>

<form method=post action=$form->{script}>
|;

    $form->{action} = "yes";
    $form->{confirm_piket_selected} = 1;
    $form->{piket_selected_rows} = scalar @ids;
    for my $j (1 .. @ids) {
      $form->{"piket_selected_id_$j"} = $ids[$j - 1];
    }
    $form->hide_form(qw(db path login confirm_piket_selected piket_selected_rows), map { "piket_selected_id_$_" } (1 .. @ids));

    print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete')." ".scalar(@ids)." ".$locale->text('selected schedules').qq|?</h4>

<ul>
$list</ul>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

    return;
  }

  my $deleted = 0;
  for my $j (1 .. ($form->{piket_selected_rows} || 0)) {
    my $id = $form->{"piket_selected_id_$j"} || '';
    next unless $id =~ /^\d+$/;
    $form->{id} = $id;
    HR->delete_piket_schedule(\%myconfig, \%$form);
    $deleted++;
  }

  $form->{message} = ($deleted)
    ? $locale->text('Jadwal piket terpilih sudah dihapus')
    : $locale->text('Tidak ada data yang dihapus');

  &jadwal_piket;
}


sub jadwal_piket_delete {

  $form->{title} = $locale->text('Confirm!');

  # info jadwal yang akan dihapus
  HR->piket_schedule_details(\%myconfig, \%$form);

  my $pfrom = $locale->date(\%myconfig, $form->{transdatefrom});
  my $pto = $locale->date(\%myconfig, $form->{transdateto});

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->{action} = "yes";
  $form->{confirm_piket} = 1;
  $form->hide_form;

  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete this schedule').qq|?</h4>

<p>|.$locale->text('Period').qq| : $pfrom - $pto<br>
|.$locale->text('Dibuat').qq| : $form->{schedule_created}</p>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

}


sub jadwal_piket_del_js {

  print qq|
<script>
<!--
function CheckAllPiketDel(el) {
  for (var i = 1; i <= document.piketdel.piket_rows.value; i++) {
    var cb = document.piketdel.elements["piket_delete_" + i];
    if (cb) cb.checked = el.checked;
  }
}
// -->
</script>
|;

}


sub hari_libur_js {

  print qq|
<script>
<!--
function CheckAllHoliday(el) {
  for (var i = 1; i <= document.main.holiday_rows.value; i++) {
    var cb = document.main.elements["holiday_delete_" + i];
    if (cb) cb.checked = el.checked;
  }
}
// -->
</script>
|;

}


sub hari_libur {

  $form->{title} = $locale->text('Hari Libur');
  $form->{db} = 'absensi';

  HR->holidays(\%myconfig, \%$form);

  # Tampilan per tahun (seperti tombol < > di CashFlow/kas.pl): data
  # semua tahun tetap tersimpan di tabel holiday, halaman ini hanya
  # menampilkan tahun yang dipilih (default tahun berjalan).
  my $todaynum = $form->datetonum(\%myconfig, $form->current_date(\%myconfig));
  my $thisyear = ($todaynum =~ /^(\d{4})/) ? $1 + 0 : 1900 + (localtime)[5];
  $form->{libur_year} = $thisyear unless ($form->{libur_year} || '') =~ /^\d{4}$/;
  $form->{libur_year} += 0;
  $form->{libur_year} = $thisyear if $form->{libur_year} < 2000 || $form->{libur_year} > 2100;
  @{ $form->{all_holiday} } = grep { substr($_->{holidaydate} || '', 0, 4) eq sprintf("%04d", $form->{libur_year}) } @{ $form->{all_holiday} || [] };

  # Jumlah baris di atas tabel, seperti Cash Receipts (cp.pl) / Absensi:
  # bold di sudut kiri atas tabel, sesuai tahun yang ditampilkan.
  my $libur_count = scalar @{ $form->{all_holiday} || [] };

  my $libur_prev_year = $form->{libur_year} - 1;
  my $libur_next_year = $form->{libur_year} + 1;
  my $libur_path = $form->escape($form->{path}, 1);
  my $libur_login = $form->escape($form->{login}, 1);
  my $btn_prev_year = qq|<input class=submit type=button value="&lt;" onClick="window.location='$form->{script}?action=hari_libur&path=$libur_path&login=$libur_login&db=absensi&libur_year=$libur_prev_year'">|;
  my $btn_next_year = qq|<input class=submit type=button value="&gt;" onClick="window.location='$form->{script}?action=hari_libur&path=$libur_path&login=$libur_login&db=absensi&libur_year=$libur_next_year'">|;

  $form->helpref("hari_libur", $myconfig{countrycode});

  $form->header;
  &calendar;
  &hari_libur_js;

  print qq|
<body>

<form method=post name=main action=$form->{script} autocomplete="off">
|;

  $form->hide_form(qw(db path login libur_year));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('Tambah Hari Libur').qq|</th>
          <td><input name=holidaydate size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "holidaydate").qq|</td>
        </tr>
        <tr>
          <th align=right valign=top nowrap><b>Description</b></th>
          <td><input name=holiday_description size=45><div style="margin-top:4px"><input class=submit type=submit name=hari_libur_add value="|.$locale->text('Tambah').qq|"></div></td>
        </tr>
        <tr>
          <th align=right valign=top nowrap>|.$locale->text('Update dari Internet').qq|</th>
          <td><input name=holiday_url size=45 value="|.$form->quote($form->{holiday_url}).qq|"><div style="margin-top:4px"><input name=holiday_year size=5 value="|.$form->quote($form->{holiday_year} || ((localtime)[5] + 1900)).qq|"> <input class=submit type=submit name=hari_libur_update value="|.$locale->text('Update').qq|"></div></td>
        </tr>
      </table>
    </td>
  </tr>
  <tr height=5></tr>
  <tr>
    <td align=right nowrap>$btn_prev_year <b>$form->{libur_year}</b> $btn_next_year</td>
  </tr>
  <tr height=5></tr>
  <tr>
    <td>
      <table width=100%>
        <tr>
          <td colspan=3 align=left><b>$libur_count</b></td>
        </tr>
        <tr class=listheading>
          <th width=1% align=center><input name=allbox_holiday type=checkbox class=checkbox value=1 title="|.$locale->text('Centang semua').qq|" onChange="CheckAllHoliday(this)"></th>
          <th>|.$locale->text('Date').qq|</th>
          <th align=left>|.$locale->text('Description').qq|</th>
        </tr>
|;

  my $i = 0;
  for my $ref (@{ $form->{all_holiday} }) {
    $i++;
    my $j = $i % 2;
    my $displaydate = $locale->date(\%myconfig, $ref->{holidaydate});
    print qq|
        <tr class=listrow$j>
          <td width=1% align=center nowrap><input name="holiday_delete_$i" class=checkbox type=checkbox value=1><input type=hidden name="holiday_id_$i" value="$ref->{id}"></td>
          <td nowrap>$displaydate</td>
          <td align=left>$ref->{description}&nbsp;</td>
        </tr>
|;
  }

  if (!$i) {
    print qq|
        <tr class=listrow0>
          <td colspan=3>|.$locale->text('Belum ada data hari libur tahun')." $form->{libur_year}".qq|</td>
        </tr>
|;
  }

  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<input type=hidden name=holiday_rows value="$i">
<input type=hidden name=action value="hari_libur_add">
<input class=submit type=submit name=hari_libur_save value="|.$locale->text('Hapus Terpilih').qq|">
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


sub hari_libur_add {

  if ($form->{hari_libur_update}) {
    my $count = HR->update_holidays(\%myconfig, \%$form);
    $form->{message} = "$count ".$locale->text('hari libur diperbarui dari internet');
    $form->{libur_year} = $form->{holiday_year} + 0 if ($form->{holiday_year} || '') =~ /^\d{4}$/;
    &hari_libur;
    return;
  }

  if ($form->{hari_libur_save}) {
    &hari_libur_save;
    return;
  }

  HR->add_holiday(\%myconfig, \%$form);

  my $addnum = $form->datetonum(\%myconfig, $form->{holidaydate});
  $form->{libur_year} = substr($addnum, 0, 4) + 0 if ($addnum || '') =~ /^\d{4}/;

  $form->{message} = $locale->text('Hari libur sudah disimpan');

  &hari_libur;

}


sub hari_libur_save {

  my $deleted = HR->delete_holidays(\%myconfig, \%$form);

  $form->{message} = ($deleted)
    ? $locale->text('Hari libur terpilih sudah dihapus')
    : $locale->text('Tidak ada data yang dihapus');

  &hari_libur;

}


# Kalender absensi: kalender satu bulan / satu tahun dari data hari
# libur (HR->holidays). Minggu libur, hari libur nasional dan hari ini
# ditandai pada grid. Cetakan PDF memakai pola jadwal_piket_print
# (template kalender.tex).
sub kalender_month_name {
  my ($m) = @_;

  my @names = ('Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
               'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember');

  return ($m >= 1 && $m <= 12) ? $names[$m - 1] : '';
}


sub kalender_days_in_month {
  my ($y, $m) = @_;

  my @dim = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
  return $dim[$m - 1] unless $m == 2;

  my $leap = ($y % 400 == 0) || ($y % 4 == 0 && $y % 100 != 0);

  return $leap ? 29 : 28;
}


sub kalender_params {
  my $todaynum = $form->datetonum(\%myconfig, $form->current_date(\%myconfig));
  my ($cy, $cm) = ($todaynum =~ /^(\d{4})(\d{2})\d{2}$/) ? ($1 + 0, $2 + 0) : (0, 0);

  $form->{kalender_year} = $cy unless ($form->{kalender_year} || '') =~ /^\d{4}$/;
  $form->{kalender_year} = $cy if $form->{kalender_year} < 2000 || $form->{kalender_year} > 2100;

  $form->{kalender_month} = $cm unless ($form->{kalender_month} || '') =~ /^\d{1,2}$/;
  $form->{kalender_month} += 0;
  $form->{kalender_month} = $cm if $form->{kalender_month} < 1 || $form->{kalender_month} > 12;

  $form->{kalender_mode} = 'tahun' if ($form->{kalender_mode} || '') eq 'tahun';
  $form->{kalender_mode} = 'bulan' if ($form->{kalender_mode} || '') ne 'tahun';

  return ($form->{kalender_year} + 0, $form->{kalender_month}, $form->{kalender_mode});
}


sub kalender_months {
  my ($year, $month, $mode) = @_;

  return map { [$year, $_] } (1 .. 12) if $mode eq 'tahun';

  return ([$year, $month]);
}


sub kalender_holiday_hash {
  my %hol;
  for my $ref (@{ $form->{all_holiday} || [] }) {
    $hol{$ref->{holidaydate}} = $ref->{description};
  }

  return \%hol;
}


sub kalender_todaynum {
  return $form->datetonum(\%myconfig, $form->current_date(\%myconfig));
}


sub kalender_html_month {
  my ($y, $m, $holref, $todaynum) = @_;

  my $title = &kalender_month_name($m)." $y";
  my $html = qq|<p><b>$title</b></p>\n<table width=100% cellspacing=0 cellpadding=4 style="border-collapse:collapse">\n<tr class=listheading>|;
  for my $dn (qw(Senin Selasa Rabu Kamis Jumat Sabtu Minggu)) {
    my $style = ($dn eq 'Minggu') ? ' style="color:red"' : '';
    $html .= qq|<th$style>$dn</th>|;
  }
  $html .= qq|</tr>\n|;

  my $first = (&att_wday(sprintf("%04d%02d01", $y, $m)) + 6) % 7;
  my $dim = &kalender_days_in_month($y, $m);
  my $cells = 0;
  $html .= "<tr>\n";
  # Sel sebelum tanggal 1: tanggal bulan sebelumnya, miring abu-abu.
  my $pdim = &kalender_days_in_month(($m == 1) ? $y - 1 : $y, ($m == 1) ? 12 : $m - 1);
  for my $d (($pdim - $first + 1) .. $pdim) {
    $html .= qq|<td style="border:1px solid #999;vertical-align:top;height:48px;color:#999;font-style:italic">$d</td>|;
    $cells++;
  }
  for my $d (1 .. $dim) {
    my $num = sprintf("%04d%02d%02d", $y, $m, $d);
    my $wd = &att_wday($num);
    my $ishol = exists $holref->{$num};
    my $istoday = ($num eq $todaynum);
    my $bg = '';
    $bg = '#fdeaea' if $wd == 0 || $ishol;
    $bg = '#fff3b0' if $istoday;
    my $bgstyle = $bg ? "background:$bg;" : '';
    my $numstyle = ($wd == 0 || $ishol) ? ' style="color:red"' : '';
    $html .= qq|<td style="border:1px solid #999;vertical-align:top;height:48px;$bgstyle"><b$numstyle>$d</b>|;
    $html .= "</td>\n";
    $cells++;
    if ($cells % 7 == 0 && $d < $dim) {
      $html .= "</tr>\n<tr>\n";
    }
  }
  if ($cells % 7) {
    # Sel sesudah tanggal terakhir: tanggal bulan berikutnya, miring abu-abu.
    for my $d (1 .. (7 - ($cells % 7))) {
      $html .= qq|<td style="border:1px solid #999;vertical-align:top;height:48px;color:#999;font-style:italic">$d</td>|;
    }
  }
  $html .= "</tr>\n</table>\n";

  return $html;
}


sub kalender_holidays_in {
  my ($from, $to) = @_;
  my @list;
  for my $ref (sort { $a->{holidaydate} cmp $b->{holidaydate} } @{ $form->{all_holiday} || [] }) {
    push @list, $ref if $ref->{holidaydate} ge $from && $ref->{holidaydate} le $to;
  }

  return \@list;
}


# Keterangan hari libur per baris di bawah kalender bulan ini, seperti
# kalender klasik. Mode tahunan: bulan tanpa libur tidak ditampilkan.
sub kalender_holiday_lines {
  my ($y, $m, $mode) = @_;

  my $list = &kalender_holidays_in(sprintf("%04d%02d01", $y, $m),
                                    sprintf("%04d%02d%02d", $y, $m, &kalender_days_in_month($y, $m)));
  return "" if $mode eq 'tahun' && !@$list;

  my $title = $locale->text('Hari Libur')." ".&kalender_month_name($m)." $y";
  my $html = qq|<p><b>$title</b></p>\n|;
  if (!@$list) {
    return $html.qq|<p>|.$locale->text('Tidak ada hari libur nasional pada bulan ini.').qq|</p>\n|;
  }

  $html .= "<table>\n";
  for my $ref (@$list) {
    my $d = ($ref->{holidaydate} || '') =~ /^\d{8}$/ ? substr($ref->{holidaydate}, 6, 2) + 0 : '';
    my $when = "$d ".&kalender_month_name($m);
    $html .= qq|<tr><td nowrap valign=top>$when</td><td>:&nbsp;|.$form->quote($ref->{description}).qq|</td></tr>\n|;
  }
  $html .= "</table>\n";

  return $html;
}


sub kalender {
  my ($year, $month, $mode) = &kalender_params;

  if ($form->{kalender_print}) {
    &kalender_print;
    return;
  }

  $form->{title} = $locale->text('Kalender');
  $form->{db} = 'absensi';

  HR->holidays(\%myconfig, \%$form);
  my $holref = &kalender_holiday_hash;
  my $todaynum = &kalender_todaynum;

  # Tombol < > seperti CashFlow (kas.pl): bulan sebelum/sesudahnya
  # pada mode bulan, tahun sebelum/sesudahnya pada mode tahun.
  my ($nav_prev_y, $nav_prev_m, $nav_next_y, $nav_next_m, $kalender_nav_label);
  if ($mode eq 'tahun') {
    ($nav_prev_y, $nav_prev_m) = ($year - 1, $month);
    ($nav_next_y, $nav_next_m) = ($year + 1, $month);
    $kalender_nav_label = $year;
  } else {
    ($nav_prev_y, $nav_prev_m) = ($month == 1) ? ($year - 1, 12) : ($year, $month - 1);
    ($nav_next_y, $nav_next_m) = ($month == 12) ? ($year + 1, 1) : ($year, $month + 1);
    $kalender_nav_label = &kalender_month_name($month)." $year";
  }
  my $kalender_path = $form->escape($form->{path}, 1);
  my $kalender_login = $form->escape($form->{login}, 1);
  my $btn_prev_kalender = qq|<input class=submit type=button value="&lt;" onClick="window.location='$form->{script}?action=kalender&path=$kalender_path&login=$kalender_login&db=absensi&kalender_mode=$mode&kalender_month=$nav_prev_m&kalender_year=$nav_prev_y'">|;
  my $btn_next_kalender = qq|<input class=submit type=button value="&gt;" onClick="window.location='$form->{script}?action=kalender&path=$kalender_path&login=$kalender_login&db=absensi&kalender_mode=$mode&kalender_month=$nav_next_m&kalender_year=$nav_next_y'">|;

  my $month_options = "";
  for my $m (1 .. 12) {
    my $sel = ($m == $month) ? " selected" : "";
    $month_options .= qq|<option value=$m$sel>| . &kalender_month_name($m) . qq|</option>\n|;
  }
  my $mode_bulan_sel = ($mode eq 'bulan') ? " selected" : "";
  my $mode_tahun_sel = ($mode eq 'tahun') ? " selected" : "";

  $form->helpref("kalender", $myconfig{countrycode});
  $form->header;

  print qq|
<body>

<form method=post name=main action=$form->{script} autocomplete="off">
|;

  $form->hide_form(qw(db path login));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('Mode').qq|</th>
          <td><select name=kalender_mode><option value=bulan$mode_bulan_sel>|.$locale->text('Satu Bulan').qq|</option><option value=tahun$mode_tahun_sel>|.$locale->text('Satu Tahun (12 Bulan)').qq|</option></select></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Bulan').qq|</th>
          <td><select name=kalender_month>$month_options</select></td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Tahun').qq|</th>
          <td><input name=kalender_year size=4 value="|.$form->quote($form->{kalender_year}).qq|"></td>
        </tr>
      </table>
    </td>
  </tr>
  <tr height=5></tr>
  <tr>
    <td align=right nowrap>$btn_prev_kalender <b>$kalender_nav_label</b> $btn_next_kalender</td>
  </tr>
  <tr height=5></tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<input type=hidden name=action value="kalender">
<input class=submit type=submit value="|.$locale->text('Tampilkan').qq|">
<input class=submit type=submit name=kalender_print value="|.$locale->text('Cetak PDF').qq|">
<br><br>
|;

  print qq|<div><span style="color:red">■</span> |.$locale->text('Minggu dan hari libur nasional').qq| &nbsp; <span style="background:#fff3b0">■</span> |.$locale->text('Hari ini').qq| &nbsp; <span style="color:#999;font-style:italic">■</span> |.$locale->text('Tanggal bulan sebelum/sesudahnya').qq|</div><br>\n|;

  for my $ym (&kalender_months($year, $month, $mode)) {
    print &kalender_html_month($ym->[0], $ym->[1], $holref, $todaynum);
    print &kalender_holiday_lines($ym->[0], $ym->[1], $mode);
    print "<br>\n";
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


sub kalender_tex_month {
  my ($y, $m, $holref, $todaynum, $mode) = @_;

  my $title = &kalender_month_name($m)." $y";
  my $tex = "\\begin{center}{\\large\\bfseries $title}\\end{center}\n\\vspace{2mm}\n";
  $tex .= "\\begin{tabular}{|" . ("p{\\dimexpr(\\textwidth-14\\tabcolsep-8\\arrayrulewidth)/7\\relax}|" x 7) . "}\n\\hline\n";
  $tex .= "\\rowcolor{gray!15} \\textbf{Senin} & \\textbf{Selasa} & \\textbf{Rabu} & \\textbf{Kamis} & \\textbf{Jumat} & \\textbf{Sabtu} & {\\color{red}\\textbf{Minggu}} \\\\\n\\hline\n";

  my $first = (&att_wday(sprintf("%04d%02d01", $y, $m)) + 6) % 7;
  my $dim = &kalender_days_in_month($y, $m);
  my @cells;
  # Sel sebelum tanggal 1: tanggal bulan sebelumnya, miring abu-abu.
  my $pdim = &kalender_days_in_month(($m == 1) ? $y - 1 : $y, ($m == 1) ? 12 : $m - 1);
  for my $d (($pdim - $first + 1) .. $pdim) {
    push @cells, "{\\color{gray}\\itshape $d}";
  }
  for my $d (1 .. $dim) {
    my $num = sprintf("%04d%02d%02d", $y, $m, $d);
    my $wd = &att_wday($num);
    my $ishol = exists $holref->{$num};
    my $istoday = ($num eq $todaynum);
    my $cell = "";
    $cell .= "\\cellcolor{yellow!30}" if $istoday;
    $cell .= "\\cellcolor{red!10}" if $ishol && !$istoday;
    $cell .= ($wd == 0 || $ishol) ? "{\\color{red}$d}" : $d;
    push @cells, $cell;
  }
  # Sel sesudah tanggal terakhir: tanggal bulan berikutnya, miring abu-abu.
  my $nd = 1;
  while (@cells % 7) {
    push @cells, "{\\color{gray}\\itshape $nd}";
    $nd++;
  }

  while (@cells) {
    my @week = splice(@cells, 0, 7);
    $tex .= join(" & ", @week) . " \\\\\n\\hline\n";
  }
  $tex .= "\\end{tabular}\n\\par\n";

  # Keterangan hari libur per baris di bawah kalender, seperti kalender
  # klasik. Mode tahunan: bulan tanpa libur tidak ditampilkan.
  my $list = &kalender_holidays_in(sprintf("%04d%02d01", $y, $m),
                                    sprintf("%04d%02d%02d", $y, $m, &kalender_days_in_month($y, $m)));
  if (@$list || ($mode || '') ne 'tahun') {
    $tex .= "\\vspace{2mm}\n";
    $tex .= "{\\small\\bfseries Hari Libur $title}\\\\[1mm]\n";
    if (!@$list) {
      $tex .= "{\\small Tidak ada hari libur nasional pada bulan ini.}\n";
    } else {
      for my $ref (@$list) {
        my $d = ($ref->{holidaydate} || '') =~ /^\d{8}$/ ? substr($ref->{holidaydate}, 6, 2) + 0 : '';
        $tex .= "{\\small $d ".&kalender_month_name($m)." : ".&piket_tex($ref->{description})."}\\\\\n";
      }
    }
  }

  return $tex;
}


# Kop surat untuk cetakan, diulang pada setiap halaman bulan (mode
# tahunan 12 halaman). company/address/tel sudah di-escape piket_tex
# dan logopath sudah disiapkan oleh kalender_print sebelum sub ini.
sub kalender_tex_kop {

  my $company = $form->{company} || '';
  my $address = ($form->{address} || '') ? "\\\\$form->{address}" : "";
  my $logo = ($form->{logopath} || '') ? "\\includegraphics[scale=0.3]{$form->{logopath}}" : "";
  my $tel = ($form->{tel} || '') ? "Tel: & $form->{tel} \\\\" : "";

  my $tex = "\\parbox{\\textwidth}{%\n";
  $tex .= "  \\parbox[b]{.42\\textwidth}{$company$address}\n";
  $tex .= "  \\parbox[b]{.2\\textwidth}{$logo}\\hfill\n";
  $tex .= q|  \begin{tabular}[b]{rl@{}}| . $tel . q|\end{tabular}| . "\n";
  $tex .= "}\n\n";
  $tex .= "\\vspace{1mm}\n\\noindent\\rule{\\textwidth}{0.5pt}\n\n";
  $tex .= "\\begin{center}\n{\\large\\bfseries KALENDER}\\\\[1mm]\n{\\small $form->{period}}\n\\end{center}\n\n";
  $tex .= "\\vspace{3mm}\n";

  return $tex;
}


sub kalender_print {

  my ($year, $month, $mode) = &kalender_params;

  HR->holidays(\%myconfig, \%$form);
  my $holref = &kalender_holiday_hash;
  my $todaynum = &kalender_todaynum;

  $form->{period} = ($mode eq 'tahun')
    ? "Tahun $year"
    : &kalender_month_name($month)." $year";

  # kop untuk cetakan (pola sama seperti rekap_absensi_print); diisi
  # sebelum tabel dibangun karena kop diulang pada setiap halaman bulan.
  my $dbh = $form->dbconnect(\%myconfig);
  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'tel']});
  $dbh->disconnect;
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
  for (qw(company address tel)) { $form->{$_} = &piket_tex($form->{$_}) }

  # Logo untuk PDF (LaTeX berjalan di folder users/, pakai path absolut).
  require Cwd;
  my $logo = "";
  for my $ext ($dvipdf ? qw(eps png) : qw(png eps)) {
    my $f = "templates/$myconfig{templates}/logo.$ext";
    if (-f $f) { $logo = Cwd::getcwd()."/$f"; last }
  }
  $form->{logopath} = $logo;

  my @months = &kalender_months($year, $month, $mode);
  my $tex = "";
  for my $i (0 .. $#months) {
    $tex .= "\\newpage\n" if $i > 0;
    $tex .= &kalender_tex_kop;
    $tex .= &kalender_tex_month($months[$i][0], $months[$i][1], $holref, $todaynum, $mode);
    $tex .= "\\vspace{3mm}\n";
  }
  $form->{kalender_table} = $tex;

  my @now = localtime;
  $form->{printlabel} = "Dicetak";
  $form->{dateprinted} = $form->current_date(\%myconfig)." ".sprintf("%02d:%02d", $now[2], $now[1]);

  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{IN} = "kalender.tex";
  $form->{format} = "pdf";
  $form->{media} = "screen";
  $form->{title} = $locale->text('Kalender');

  $form->parse_template(\%myconfig, $userspath, $dvipdf, $xelatex);

}


sub delete_rekap {

  # Konfirmasi dulu, sama seperti hapus transaksi payslip
  if (!$form->{confirm_rekap}) {

    my $count = 0;
    my $i = 0;
    while (defined $form->{"rekap_emp_" . ($i + 1)}) {
      $i++;
      $count++ if $form->{"rekap_delete_$i"};
    }

    if (!$count) {
      $form->{message} = $locale->text('Tidak ada data yang dihapus');
      &rekap_absensi_report;
      return;
    }

    $form->{title} = $locale->text('Confirm!');

    $form->header;

    print qq|
<body>

<form method=post action=$form->{script}>
|;

    $form->{action} = "yes";
    $form->{confirm_rekap} = 1;
    $form->hide_form(qw(db path login nextsub transdatefrom transdateto employee sort direction confirm_rekap));

    # pertahankan baris terpilih; index harus utuh agar pasangan
    # rekap_emp/rekap_date/rekap_delete tetap cocok
    for my $j (1 .. $i) {
      $form->hide_form("rekap_emp_$j", "rekap_date_$j", "rekap_delete_$j");
    }

    print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete').qq| $count |.$locale->text('selected Attendance rows').qq|?</h4>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

    return;
  }

  my $deleted = HR->delete_attendance_detail(\%myconfig, \%$form);

  $form->{message} = ($deleted)
    ? $locale->text('Data absensi terpilih sudah dihapus')
    : $locale->text('Tidak ada data yang dihapus');

  &rekap_absensi_report;
}


sub save_rekap {

  HR->update_attendance_detail(\%myconfig, \%$form);

  $form->{message} = $locale->text('Absensi sudah disimpan');

  &rekap_absensi_report;

}


sub rekap_absensi {

  $form->{title} = $locale->text('Rekap Absensi');
  $form->{db} = 'absensi';

  HR->attendance_report(\%myconfig, \%$form);

  # default periode: periode absensi berjalan (tanggal 26 s/d 25)
  # bila tgl 25 batas akhir tepat hari Minggu/hari libur, To mundur ke 24
  if (!$form->{transdatefrom} && !$form->{transdateto}) {
    my $today = $form->datetonum(\%myconfig, $form->current_date(\%myconfig));
    my ($pfrom, $pto) = &attendance_period($today);
    if (substr($pto, 6, 2) eq '25') {
      HR->holidays(\%myconfig, \%$form);
      $pto = &attendance_period_to_adjust($pto, $form->{all_holiday});
    }
    $form->{transdatefrom} = $locale->date(\%myconfig, $pfrom);
    $form->{transdateto} = $locale->date(\%myconfig, $pto);
  }

  $form->helpref("absensi", $myconfig{countrycode});

  $form->{nextsub} = "rekap_absensi_report";

  $form->header;
  &calendar;

  print qq|
<body>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(db path login nextsub));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>
|;

  &rekap_absensi_filter;

  print qq|
    </td>
  </tr>
</table>

<hr size=3 noshade>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">

</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;

}


sub rekap_absensi_filter {

  $employee = "";

  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = "\n";
    for (@{ $form->{all_employee} }) { $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n| }

    $employee = qq|
        <tr>
          <th align=right nowrap>|.$locale->text('Employee').qq|</th>
          <td><select name=employee>|.$form->select_option($form->{selectemployee}, $form->{employee}, 1).qq|</select></td>
        </tr>
|;
  }

  print qq|
      <table>
        <tr>
          <th align=right nowrap>|.$locale->text('Date').qq| |.$locale->text('From').qq|</th>
          <td nowrap><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($form->{transdatefrom}).qq|">|.&js_calendar("main", "transdatefrom").qq|</td>
        </tr>
        <tr>
          <th align=right nowrap>|.$locale->text('Date').qq| |.$locale->text('To').qq|</th>
          <td nowrap><input name=transdateto size=11 class=date title="$myconfig{dateformat}" value="|.$form->quote($form->{transdateto}).qq|">|.&js_calendar("main", "transdateto").qq|</td>
        </tr>
        $employee
      </table>
|;

}


sub rekap_absensi_report {

  $form->{title} = $locale->text('Rekap Absensi');
  # db=rekap agar tombol Save di halaman hasil dispatch ke save_rekap
  # (simpan editan detail), bukan ke save_absensi.
  $form->{db} = 'rekap';
  $form->{report} = 1;

  # default: urutkan tanggal terbaru di baris paling atas
  $form->{sort} ||= 'date';
  $form->{direction} ||= 'DESC';

  $form->sort_order();

  $href = "$form->{script}?action=rekap_absensi_report&db=rekap&path=$form->{path}&login=$form->{login}";
  $href .= "&transdatefrom=" . $form->escape($form->{transdatefrom}, 1);
  $href .= "&transdateto=" . $form->escape($form->{transdateto}, 1);
  $href .= "&employee=" . $form->escape($form->{employee}, 1);
  $href .= "&direction=$form->{direction}&oldsort=$form->{sort}";

  HR->attendance_report(\%myconfig, \%$form);

  $form->{total_absen} ||= 0;
  $form->{total_lainnya} ||= 0;
  $form->{total_piket} ||= 0;
  $form->{total_lembur} ||= 0;
  $form->{total_hadir} ||= 0;
  $form->{total_records} ||= 0;
  $total_hadir = $form->{total_hadir};

  $option = $locale->text('Period').qq| : |.$form->quote($form->{transdatefrom}).qq| &ndash; |.$form->quote($form->{transdateto});
  if ($form->{employee}) {
    ($empname) = split /--/, $form->{employee};
    $option .= qq|\n<br>|.$locale->text('Employee').qq| : |.$form->quote($empname);
  } else {
    $option .= qq|\n<br>|.$locale->text('Employee').qq| : |.$locale->text('All');
  }
  $option .= qq|\n<br>|.$locale->text('Total').qq| : $form->{total_records} |.$locale->text('baris data');
  $option .= qq|\n<br>|.$locale->text('Hadir').qq| : $total_hadir|;
  $option .= qq|\n<br>|.$locale->text('Piket').qq| : $form->{total_piket}|;
  $option .= qq|\n<br>|.$locale->text('Lembur').qq| : $form->{total_lembur}|;
  $option .= qq|\n<br>|.$locale->text('Absen').qq| : $form->{total_absen}|;
  $option .= qq|\n<br>|.$locale->text('Lainnya').qq| : $form->{total_lainnya}|;

  $form->helpref("list_absensi", $myconfig{countrycode});

  $form->{nextsub} = "rekap_absensi_report";

  $form->header;
  &calendar;
  &attendance_js;

  print qq|
<body>

<form method=post name=main action=$form->{script}>
|;

  $form->hide_form(qw(db path login nextsub transdatefrom transdateto employee sort direction));

  $message_row = "";
  if ($form->{message}) {
    $message_row = qq|  <tr><td><b>$form->{message}</b></td></tr>\n|;
  }

  print qq|
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  $message_row
  <tr>
    <td>$option</td>
  </tr>
  <tr>
    <td>
|;

  @detail_columns = qw(date hari name employeenumber lembur piket absen lainnya keterangan entered_by);
  @detail_columns = $form->sort_columns(@detail_columns)
    if (($form->{sort} || '') eq 'name' || ($form->{sort} || '') eq 'date' || ($form->{sort} || '') eq 'hari');
  # Kolom hapus selalu di paling awal, tidak ikut urutan sort.
  unshift @detail_columns, 'hapus';

  $column_header{hapus} = qq|<th width=1%>&nbsp;</th>|;
  $column_header{date} = qq|<th align=left><a class=listheading href=$href&sort=date>|.$locale->text('Date').qq|</a></th>|;
  $column_header{hari} = qq|<th align=left><a class=listheading href=$href&sort=hari>|.$locale->text('Hari').qq|</a></th>|;
  $column_header{name} = qq|<th align=left><a class=listheading href=$href&sort=name>|.$locale->text('Nama Karyawan').qq|</a></th>|;
  $column_header{employeenumber} = qq|<th align=left>|.$locale->text('Employee Number').qq|</th>|;
  $column_header{piket} = qq|<th>|.$locale->text('Piket').qq|</th>|;
  $column_header{lembur} = qq|<th>|.$locale->text('Lembur').qq|</th>|;
  $column_header{absen} = qq|<th>|.$locale->text('Absen').qq|</th>|;
  $column_header{lainnya} = qq|<th>|.$locale->text('Lainnya').qq|</th>|;
  $column_header{keterangan} = qq|<th align=left>|.$locale->text('Keterangan').qq|</th>|;
  $column_header{entered_by} = qq|<th align=left>|.$locale->text('Diisi oleh').qq|</th>|;

  print qq|
      <table width=100%>
        <tr class=listheading>
|;

  for (@detail_columns) { print "$column_header{$_}\n" }

  print qq|
        </tr>
|;

  $i = 0;
  $sameitem = "";
  my $sortfield = ($form->{sort} || '') eq 'date' ? 'attdate' : ($form->{sort} || '');
  for $ref (@{ $form->{attendance} }) {
    $i++;
    $j = $i % 2;
    my $attnum = $form->datetonum(\%myconfig, $ref->{attdate});
    my $iso_date = ($attnum =~ /^\d{8}$/)
      ? substr($attnum, 0, 4) . "-" . substr($attnum, 4, 2) . "-" . substr($attnum, 6, 2)
      : $ref->{attdate};
    $displaydate = ($attnum =~ /^\d{8}$/)
      ? $locale->date(\%myconfig, $attnum)
      : $ref->{attdate};
    $rekap_absen_checked = ($ref->{absen}) ? "checked" : "";
    $rekap_lainnya_checked = ($ref->{lainnya}) ? "checked" : "";
    $rekap_piket_checked = ($ref->{piket} && !$ref->{absen}) ? "checked" : "";
    $rekap_lembur_checked = ($ref->{lembur} && !$ref->{absen} && !$ref->{piket}) ? "checked" : "";
    $name = $form->quote($ref->{name});
    # Satu kolom keterangan: tampilkan keterangan absen/piket, atau
    # keterangan lembur bila hanya itu yang terisi.
    $keterangan = $form->quote($ref->{keterangan});
    $keterangan = $form->quote($ref->{keterangan_lembur})
      if ((!defined $ref->{keterangan} || $ref->{keterangan} eq '') && $ref->{keterangan_lembur});
    $entered_by = $form->quote($ref->{entered_by});
    $employeenumber = $form->quote($ref->{employeenumber});
    $column_data{hapus} = qq|<td width=1% align=center nowrap><input name="rekap_delete_$i" class=checkbox type=checkbox value=1></td>|;
    $column_data{date} = qq|<td nowrap>$displaydate</td>|;
    $dayname = &att_dayname($attnum);
    $ref->{hari} = $dayname;
    $daycolor = ($attnum =~ /^\d{8}$/ && &att_wday($attnum) == 0) ? ' style="color:red"' : '';
    $column_data{hari} = qq|<td nowrap><span$daycolor>$dayname</span></td>|;
    $column_data{name} = qq|<td>$name</td>|;
    $column_data{employeenumber} = qq|<td>$employeenumber&nbsp;</td>|;
    $column_data{piket} = qq|<td align=center><input name="rekap_piket_$i" class=checkbox type=checkbox value=1 $rekap_piket_checked onClick="AttToggle(this)"></td>|;
    $column_data{lembur} = qq|<td align=center><input name="rekap_lembur_$i" class=checkbox type=checkbox value=1 $rekap_lembur_checked onClick="AttToggle(this)"></td>|;
    $column_data{absen} = qq|<td align=center><input name="rekap_absen_$i" class=checkbox type=checkbox value=1 $rekap_absen_checked onClick="AttToggle(this)"></td>|;
    $column_data{lainnya} = qq|<td align=center><input name="rekap_lainnya_$i" class=checkbox type=checkbox value=1 $rekap_lainnya_checked onClick="AttToggle(this)"></td>|;
    $column_data{keterangan} = qq|<td align=center><input type=hidden name="rekap_emp_$i" value="$ref->{employee_id}"><input type=hidden name="rekap_date_$i" value="$iso_date"><input name="rekap_keterangan_$i" style="width:100%" value="$keterangan"></td>|;
    $column_data{entered_by} = qq|<td>$entered_by&nbsp;</td>|;

    # seperti daftar customer: nilai kolom yang di-sort tidak diulang
    # pada baris berikutnya yang masih satu grup.
    if ($sortfield && ($ref->{$sortfield} || '') eq $sameitem) {
      $column_data{$form->{sort}} = "<td>&nbsp;</td>";
      $column_data{hari} = "<td>&nbsp;</td>" if ($column_data{date} eq "<td>&nbsp;</td>");
    }

    print qq|
        <tr class=listrow$j>
|;

    for (@detail_columns) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;

    $sameitem = $ref->{$sortfield} || '' if $sortfield;
  }

  if (!$i) {
    print qq|
        <tr class=listrow0>
          <td colspan=11>|.$locale->text('Tidak ada data absensi pada periode ini').qq|</td>
        </tr>
|;
  } else {
    print qq|
        <tr class=listtotal>
          <th colspan=11>&nbsp;</th>
        </tr>
|;
  }

  print qq|
      </table>
    </td>
  </tr>
</table>

<hr size=3 noshade>

|;

  %button = ('Delete' => { ndx => 1, key => 'D', value => $locale->text('Delete') },
             'Save' => { ndx => 2, key => 'S', value => $locale->text('Save') },
            );

  # Tombol Print seperti di Payroll Transactions: hidden action sebelum
  # tombol Delete/Save (action tombol yang diklik menimpanya), tombol
  # Print sendiri bukan name=action agar dispatch ke rekap_absensi_print.
  print qq|<input type=hidden name=action value="rekap_absensi_print">|;

  $form->print_button(\%button);

  print qq|<input class=submit type=submit name=rekap_absensi_print value="|.$locale->text('Print').qq|">|;

  print qq|
</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;

}


sub rekap_absensi_print {

  # Cetak rekap absensi sesuai filter halaman Rekap Absensi, seperti
  # tombol Print di Payroll Transactions yang mencetak daftarnya.
  # report=1 tidak ikut ter-hide dari form hasil, jadi set di sini agar
  # attendance_report mengisi detail dan totalnya.
  $form->{report} = 1;
  $form->{sort} ||= 'date';
  $form->{direction} ||= 'DESC';

  for (qw(total_absen total_lainnya total_piket total_lembur total_hadir total_records)) {
    $form->{$_} = 0;
  }
  delete $form->{attendance};
  delete $form->{attendance_summary};

  HR->attendance_report(\%myconfig, \%$form);

  # kop untuk cetakan
  my $dbh = $form->dbconnect(\%myconfig);
  my %defaults = $form->get_defaults($dbh, \@{['company', 'address', 'tel']});
  $dbh->disconnect;
  for (keys %defaults) { $form->{$_} = $defaults{$_} }
  for (qw(company address tel)) { $form->{$_} = &piket_tex($form->{$_}) }

  # periode & karyawan sesuai filter
  my @period;
  for (qw(transdatefrom transdateto)) {
    my $num = $form->datetonum(\%myconfig, $form->{$_});
    push @period, ($num =~ /^\d{8}$/) ? $locale->date(\%myconfig, $num) : &piket_tex($form->{$_});
  }
  $form->{period} = "$period[0] - $period[1]";

  if ($form->{employee}) {
    my ($empname) = split /--/, $form->{employee};
    $form->{rekap_employee} = &piket_tex($empname);
  } else {
    $form->{rekap_employee} = $locale->text('All');
  }

  # isi tabel; cetakan diurutkan nama karyawan lalu tanggal agar absen
  # tiap karyawan terbaca berurutan: nama, hari, tanggal, keterangan.
  # Tanda centang sama seperti tampilan layar: piket hanya bila tidak
  # absen, lembur hanya bila tidak absen dan tidak piket.
  my $i = 0;
  my $same_employee;
  my @sorted_attendance = sort { ($a->{name} cmp $b->{name}) || ($a->{attdate} cmp $b->{attdate}) || ($a->{employee_id} <=> $b->{employee_id}) } @{ $form->{attendance} };
  for my $ref (@sorted_attendance) {
    $i++;
    my $attnum = $form->datetonum(\%myconfig, $ref->{attdate});
    my $keterangan = $ref->{keterangan};
    $keterangan = $ref->{keterangan_lembur}
      if ((!defined $keterangan || $keterangan eq '') && $ref->{keterangan_lembur});

    push @{ $form->{rekap} }, 1;
    push @{ $form->{rekap_no} }, $i;
    push @{ $form->{rekap_date} }, ($attnum =~ /^\d{8}$/) ? $locale->date(\%myconfig, $attnum) : &piket_tex($ref->{attdate});
    push @{ $form->{rekap_hari} }, &att_dayname($attnum);
    # Nama karyawan hanya sekali per grup, baris berikutnya kosong.
    my $display_name = (defined $same_employee && $ref->{employee_id} == $same_employee) ? '' : &piket_tex($ref->{name});
    $same_employee = $ref->{employee_id};
    push @{ $form->{rekap_name} }, $display_name;
    push @{ $form->{rekap_employeenumber} }, &piket_tex($ref->{employeenumber});
    push @{ $form->{rekap_piket} }, ($ref->{piket} && !$ref->{absen}) ? 'X' : '';
    push @{ $form->{rekap_lembur} }, ($ref->{lembur} && !$ref->{absen} && !$ref->{piket}) ? 'X' : '';
    push @{ $form->{rekap_absen} }, $ref->{absen} ? 'X' : '';
    push @{ $form->{rekap_lainnya} }, $ref->{lainnya} ? 'X' : '';
    push @{ $form->{rekap_keterangan} }, &piket_tex($keterangan);
    push @{ $form->{rekap_entered_by} }, &piket_tex($ref->{entered_by});
  }
  $form->{rekap_empty} = 1 if !$i;

  $form->{printlabel} = "Dicetak";
  my @now = localtime;
  $form->{dateprinted} = $form->current_date(\%myconfig)." ".sprintf("%02d:%02d", $now[2], $now[1]);

  # Logo untuk PDF (LaTeX berjalan di folder users/, pakai path absolut).
  require Cwd;
  my $logo = "";
  for my $ext ($dvipdf ? qw(eps png) : qw(png eps)) {
    my $f = "templates/$myconfig{templates}/logo.$ext";
    if (-f $f) { $logo = Cwd::getcwd()."/$f"; last }
  }
  $form->{logopath} = $logo;

  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{IN} = "rekap_absensi.tex";
  $form->{format} = "pdf";
  $form->{media} = "screen";
  $form->{title} = $locale->text('Rekap Absensi');

  $form->parse_template(\%myconfig, $userspath, $dvipdf, $xelatex);

}


sub rekap_absensi_summary {
  my ($title) = @_;

  my $escape = sub {
    my ($value) = @_;
    $value = '' unless defined $value;
    $value =~ s/&/&amp;/g;
    $value =~ s/</&lt;/g;
    $value =~ s/>/&gt;/g;
    $value =~ s/"/&quot;/g;
    return $value;
  };

  $i = 0;
  $rows = "";

  for $ref (@{ $form->{attendance_summary} }) {
    $i++;
    $name = $escape->($ref->{name});
    $rows .= '<tr>'
      . '<td align=right>'.$name.'</td>'
      . '<td align=right>'.$ref->{hadir}.'</td>'
      . '<td align=right>'.$ref->{piket}.'</td>'
      . '<td align=right>'.$ref->{lembur}.'</td>'
      . '<td align=right>'.$ref->{absen}.'</td>'
      . '<td align=right>'.$ref->{lainnya}.'</td>'
      . '</tr>';
  }

  if (!$i) {
    $rows = '<tr><td colspan=6 align=right>'.$locale->text('Tidak ada karyawan').'</td></tr>';
  }

  print qq|
<table width=100% border=0 cellspacing=0 cellpadding=4 style="margin-bottom:8px; border-collapse:collapse">
  <colgroup>
    <col style="width:20%">
    <col style="width:0.5%">
    <col style="width:0.5%">
    <col style="width:0.5%">
    <col style="width:0.5%">
    <col style="width:0.5%">
  </colgroup>
  <tr><th colspan=6 align=right style="padding:4px 2px;border-bottom:1px solid #999">$title</th></tr>
  <tr>
    <th align=right>|.$locale->text('Nama Karyawan').qq|</th>
    <th align=right>|.$locale->text('Hadir').qq|</th>
    <th align=right>|.$locale->text('Piket').qq|</th>
    <th align=right>|.$locale->text('Lembur').qq|</th>
    <th align=right>|.$locale->text('Absen').qq|</th>
    <th align=right>|.$locale->text('Lainnya').qq|</th>
  </tr>
  $rows
</table>
|;

}


sub save_memberfile {
  
  # change memberfile
  open(FH, ">${memberfile}.LCK") or $form->error("${memberfile}.LCK : $!");
  close(FH);

  if (! open(FH, "+<$memberfile")) {
    unlink "${memberfile}.LCK";
    $form->error("$memberfile : $!");
  }
  
  $login = "";
  while (<FH>) {
    if (/^\[/) {
      s/(\[|\])//g;
      chomp;
      $login = $_;
      next;
    }
    
    if ($login) {
      push @{ $member{$login} }, $_;
    } else {
      push @member, $_;
    }
  }

  ($form->{templates}) = grep /^templates=/, @{ $member{"admin\@$myconfig{dbname}"} };
  $form->{templates} =~ s/templates=//;
  chomp $form->{templates};
  $form->{templates} ||= $myconfig{dbname};

  if ($form->{employeelogin}) {
    $employeelogin = $form->{employeelogin};
    $employeelogin .= "\@$myconfig{dbname}";  # new format

    unlink "$userspath/${employeelogin}.tan";

    # assign values from old entries
    $oldlogin = $form->{oldemployeelogin};
    $oldlogin .= "\@$myconfig{dbname}";

    srand( time() ^ ($$ + ($$ << 15)) );
    
    if (@{ $member{$oldlogin} }) {
      @memberlogin = grep !/^(name|email|password|tan|templates)=/, @{ $member{$oldlogin} };
      ($oldemployeepassword) = grep /^password=/, @{ $member{$oldlogin} };
      pop @memberlogin;

      $oldemployeepassword =~ s/password=//;
      chomp $oldemployeepassword;

      $form->{employeepassword} = $oldemployeepassword if $form->{nochange};

      if ($form->{employeepassword} ne $oldemployeepassword) {
        if ($form->{employeepassword}) {
          $password = crypt $form->{employeepassword}, substr($form->{employeelogin}, 0, 2);
          push @memberlogin, "password=$password\n";
        }
      } else {
        if ($oldemployeepassword) {
          push @memberlogin, "password=$oldemployeepassword\n";
        }
      }
      
      for (qw(name email tan templates)) { push @memberlogin, "$_=$form->{$_}\n" if $form->{$_} }

      @{ $member{$employeelogin} } = ();
      
      for (sort @memberlogin) {
        push @{ $member{$employeelogin} }, $_;
      }
      
    } else {
      for (qw(company dateformat dbconnect dbdriver dbname dbhost dboptions dbpasswd dbuser numberformat charset outputformat vclimit)) { $m{$_} = $myconfig{$_} }
      for (qw(name email tan templates)) { $m{$_} = $form->{$_} }

      $m{dbpasswd} = pack 'u', $myconfig{dbpasswd};
      chop $m{dbpasswd};
      $m{stylesheet} = $myconfig{stylesheet} || 'sql-ledger-buttons-zebra.css';
      $m{timeout} = 86400;

      if ($form->{employeepassword}) {
        $m{password} = crypt $form->{employeepassword}, substr($form->{employeelogin}, 0, 2);
      }

      @{ $member{$employeelogin} } = ();
      
      for (sort keys %m) {
        push @{ $member{$employeelogin} }, "$_=$m{$_}\n" if $m{$_};
      }
    }
    push @{ $member{$employeelogin} }, "\n";
  }
  
  if ($form->{employeelogin} ne $form->{oldemployeelogin}) {
    delete $member{$form->{oldemployeelogin}};   # old format
    delete $member{"$form->{oldemployeelogin}\@$myconfig{dbname}"};
  }
 
  seek(FH, 0, 0);
  truncate(FH, 0);

  # create header
  for (@member) {
    print FH $_;
  }

  for (sort keys %member) {
    print FH "\[$_\]\n";
    for $line (@{ $member{$_} }) {
      print FH $line;
    }
  }
  close(FH);

  if ($form->{employeelogin} ne $form->{oldemployeelogin}) {
    if ($form->{oldemployeelogin}) {
      for ("$form->{oldemployeelogin}.conf", "$form->{oldemployeelogin}\@$myconfig{dbname}.conf") {
	$filename = "$userspath/$_";
        if (-f $filename) {
          unlink "$filename";
        }
      }
    }
  }

  unlink "${memberfile}.LCK";

}


sub delete { &{ "delete_$form->{db}" } };


sub delete_payroll {

  $form->{title} = $locale->text('Confirm!');

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->{action} = "yes";
  $form->hide_form;

  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete Transaction').qq| $form->{invnumber}</h4>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

}


sub yes {

  # Tombol Yes pada konfirmasi hapus Rekap Absensi
  if ($form->{confirm_rekap}) {
    &delete_rekap;
    return;
  }

  # Tombol Yes pada konfirmasi hapus transaksi payroll terpilih
  if ($form->{confirm_payroll}) {
    &delete_payroll_selected;
    return;
  }

  # Tombol Yes pada konfirmasi hapus jadwal piket terpilih (checkbox)
  if ($form->{confirm_piket_selected}) {
    &jadwal_piket_delete_selected;
    return;
  }

  # Tombol Yes pada konfirmasi hapus jadwal piket
  if ($form->{confirm_piket}) {
    HR->delete_piket_schedule(\%myconfig, \%$form);
    $form->{message} = $locale->text("Jadwal piket sudah dihapus");
    &jadwal_piket;
    return;
  }

  if (AA->delete_transaction(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Transaction deleted!'));
  }

  $form->error($locale->text('Cannot delete transaction!'));

}


sub delete_employee {

  $form->error("$memberfile : ".$locale->text('locked!')) if (-f ${memberfile}.LCK);

  if (HR->delete_employee(\%myconfig, \%$form)) {
    delete $form->{employeelogin};

    &save_memberfile;
  
    $form->redirect($locale->text('Employee deleted!'));
  }
  
  $form->error($locale->text('Cannot delete employee!'));
  
}


sub continue { &{ $form->{nextsub} } };

sub add_employee { &add };
sub add_deduction { &add };
sub add_wage { &add };
sub add_transaction { &add };


sub prepare_payroll {

  HR->payroll_links(\%myconfig, \%$form);

  if (@{ $form->{all_language} }) {
    $form->{selectlanguage} = "\n";
    for (@{ $form->{all_language} }) { $form->{selectlanguage} .= qq|$_->{code}--$_->{description}\n| }
  }
  
  for $key (qw(ap payment)) {
    if (@{ $form->{"all_$key"} }) {
      for (@{ $form->{"all_$key"} }) { $form->{"select$key"} .= qq|$_->{accno}--$_->{description}\n| }
    }
  }
 
  if (@{ $form->{all_paymentmethod} }) {
    $form->{selectpaymentmethod} = "\n";
    for (@{ $form->{all_paymentmethod} }) { $form->{selectpaymentmethod} .= qq|$_->{description}--$_->{id}\n| }
  }
  
  if (@{ $form->{all_department} }) {
    $form->{selectdepartment} = "\n";
    for (@{ $form->{all_department} }) {
      if ($_->{description} !~ /:/) {
        $form->{selectdepartment} .= qq|$_->{description}--$_->{id}\n|;
      }
    }
  }
  
  if (@{ $form->{all_project} }) {
    $form->{selectproject} = "\n";
    for (@{ $form->{all_project} }) { $form->{selectproject} .= qq|$_->{projectnumber}--$_->{id}\n| }
  }

  &all_references;
  
  $form->{selectprinter} = "";
  for (@{ $form->{all_printer} }) { $form->{selectprinter} .= "$_->{printer}\n" }
  chomp $form->{selectprinter};

  $form->{formname} = 'payslip';
  $form->{format} ||= $myconfig{outputformat};
  
  if ($myconfig{printer}) {
    $form->{format} ||= "postscript";
  } else {
    $form->{format} ||= "pdf";
  }
  $form->{media} ||= $myconfig{printer};
  
  $form->{selectformname} = qq|payslip--|.$locale->text('Pay Slip');

 
  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = "\n";
    for (@{ $form->{all_employee} }) { $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n| }
  }

  if (! $form->{readonly}) {
    $form->{readonly} = 1 if $myconfig{acs} =~ /Payroll--Add Transaction/;
  }

  for (qw(formname language employee ap payment paymentmethod printer department project)) { $form->{"select$_"} = $form->escape($form->{"select$_"},1) }

  $form->helpref("payrolltransaction", $myconfig{countrycode});
  
  if ($form->{id}) {

    $form->{oldemployee} = $form->{employee};

    for $i (1 .. $form->{wage_rows}) {
      $form->{"pay_$i"} = $form->format_amount(\%myconfig, $form->{"qty_$i"} * $form->{"amount_$i"}, $form->{precision});
      
      $form->{"amount_$i"} = $form->format_amount(\%myconfig, $form->{"amount_$i"}, $form->{precision});
      
      $form->{"qty_$i"} = $form->format_amount(\%myconfig, $form->{"qty_$i"});
    }

    for $i (1 .. $form->{payrate_rows}) {
      $form->{"rate_$i"} = $form->format_amount(\%myconfig, $form->{"rate_$i"}, $form->{precision});
      $form->{"above_$i"} = $form->format_amount(\%myconfig, $form->{"above_$i"});
    }
    
    $form->{paid} = $form->format_amount(\%myconfig, $form->{paid}, $form->{precision});

    &update_payroll;

  }

}


sub payroll_header {

  $paymentmethod = qq|
		    <tr>
		      <th align=right nowrap>|.$locale->text('Method').qq|</th>
		      <td><select name=paymentmethod>|
		      .$form->select_option($form->{selectpaymentmethod}, $form->{paymentmethod}, 1)
		      .qq|</select></td>
		    </tr>
| if $form->{selectpaymentmethod};

  $project = qq|
		    <tr>
		      <th align=right nowrap>|.$locale->text('Project').qq|</th>
		      <td><select name=project>|
		      .$form->select_option($form->{selectproject}, $form->{project}, 1)
		      .qq|</select></td>
		    </tr>
| if $form->{selectproject};

  $department = qq|
		    <tr>
		      <th align=right nowrap>|.$locale->text('Department').qq|</th>
		      <td><select name=department onChange="javascript:document.main.submit()">|
		      .$form->select_option($form->{selectdepartment}, $form->{department}, 1)
		      .qq|</select></td>
		    </tr>
| if $form->{selectdepartment};

  $reference_documents = &references;

  (undef, $employee_id) = split /--/, $form->{oldemployee};
  
  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}" />
|;

  $form->{ARAP} = "AP";

  $form->hide_form(qw(id invnumber helpref title precision ARAP reference_rows referenceurl));
  $form->hide_form(map { "select$_" } qw(formname language employee ap payment paymentmethod printer department project));

  print qq|

<input type=hidden name=action value="update">
 
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  
  <tr>
    <td>
      <table width=100%>
        <tr valign=top>
	  <td>
	    <table>
	      <tr>
		<th align=right nowrap>|.$locale->text('Employee').qq| <font color=red>*</font></th>
		<td><select name=employee onChange="javascript:document.main.submit()">|
		.$form->select_option($form->{selectemployee}, $form->{employee}, 1)
		.qq|</select>
		<a href=hr.pl?action=edit&id=$employee_id&db=employee&login=$form->{login}&path=$form->{path} target=_blank>?</a>
		</td>
	      </tr>
|;

  if ($form->{payrate_rows}) {
    print qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Pay Periods').qq|</th>
		<td>$form->{payperiod}</td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Pay Rates').qq|</th>
		<td>$form->{"rate_1"}</td>
	      </tr>
|;

    for $i (2 .. $form->{payrate_rows}) {
      print qq|
	      <tr>
		<td></td>
		<td>$form->{"rate_$i"} > $form->{"above_$i"}</td>
	      </tr>
|;
    }
  }

  if (defined $form->{att_hadir}) {
    print qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Absensi').qq|</th>
		<td>$form->{att_period}</td>
	      </tr>
|;

    for ([ 'Hadir', 'att_hadir' ], [ 'Piket', 'att_piket' ], [ 'Lembur', 'att_lembur' ], [ 'Absen', 'att_absen' ], [ 'Lainnya', 'att_lainnya' ]) {
      my $attval = $form->{$_->[1]};
      my $attket_raw = $form->{$_->[1] . '_keterangan'};
      if ($attket_raw) {
        my $attket = $attket_raw;
        $attket =~ s/&/&amp;/g;
        $attket =~ s/</&lt;/g;
        $attket =~ s/>/&gt;/g;
        $attket =~ s/"/&quot;/g;
        # Satu keterangan per baris setelah nilainya, tanpa kurung.
        $attket =~ s/\n/<br>/g;
        $attval .= "<br>$attket";
      }
      # Label rata atas bila keterangannya tampil multi-baris.
      my $attvalign = $attket_raw ? ' valign=top' : '';
      print qq|
	      <tr>
		<th align=right nowrap$attvalign>|.$locale->text($_->[0]).qq|</th>
		<td$attvalign>$attval</td>
	      </tr>
|;
    }
  }

  print qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Pay Period Ending').qq|
		<td><input name=transdate size=11 class=date title="$myconfig{dateformat}" value=$form->{transdate}>|.&js_calendar("main", "transdate").qq|</td>
	      </tr>
|;

  $exemptlabel = $locale->text('Exempt');
  $deferlabel = $locale->text('Deferred');
  
  if ($form->{wage_rows}) {
    for $i (1 .. $form->{wage_rows}) {
      $exempt = ($form->{"exempt_$i"}) ? $exemptlabel : "";
      if ($form->{"defer_$i"}) {
	$exempt .= " / " if $exempt;
	$exempt .= $deferlabel;
      }
      
      print qq|
	      <tr>
		<th align=right nowrap>$form->{"wage_$i"}</th>
		<td><input name="qty_$i" class="inputright" size=10 value=$form->{"qty_$i"}> x <input name="amount_$i" class="inputright" size=10 value=$form->{"amount_$i"}> <b>$exempt</b></td>
	      </tr>
|;
    }
  }

  print qq|
	      $department
	      $project
	      
	      <tr>
		<th align=right nowrap>|.$locale->text('Description').qq|</th>
		<td><input name=description size=50 value="$form->{description}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Source').qq|</th>
		<td><input name=source value="$form->{source}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Memo').qq|</th>
		<td><input name=memo value="$form->{memo}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Paid').qq|</th>
		<td><input name=paid class="inputright" value="$form->{paid}"></td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Date').qq|
		<td><input name=datepaid size=11 class=date title="$myconfig{dateformat}" value=$form->{datepaid}>|.&js_calendar("main", "datepaid").qq|</td>
	      </tr>
	      <tr>
		<th align=right nowrap>|.$locale->text('Payment').qq|</th>
		<td><select name=payment>|
		.$form->select_option($form->{selectpayment}, $form->{payment})
		.qq|</select></td>
	      </tr>
	      $paymentmethod
	      <tr>
		<th align=right nowrap>|.$locale->text('AP').qq|</th>
		<td><select name=ap>|
		.$form->select_option($form->{selectap}, $form->{ap})
		.qq|</select></td>
	      </tr>
	    </table>
	  </td>

	  <td align=right>
	    <table>
|;

  if ($form->{invnumber}) {
    print qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Pay Slip').qq|</th>
		<td>$form->{invnumber}</td>
	      </tr>
|;
  }

  print $gross;

  for $i (1 .. $form->{wage_rows}) {
    if ($form->{"pay_$i"}) {
      print qq|
	      <tr>
		<th align=right nowrap>$form->{"wage_$i"}</th>
		<td align=right>$form->{"pay_$i"}</td>
	      </tr>
|;
      $form->hide_form(map { "${_}_$i" } qw(wage wage_id pay));
    }
  }

  for $i (1 .. $form->{deduction_rows}) {
    if ($form->{"deduct_$i"}) {
      print qq|
	      <tr>
		<th align=right nowrap>$form->{"deduction_$i"}</th>
		<td align=right>$form->{"deduct_$i"}</td>
	      </tr>
|;

      $form->hide_form(map { "${_}_$i" } qw(deduction deduction_id deduct));
    }
  }
  
  if ($form->{net}) {
    print qq|
	      <tr>
		<th align=right nowrap>|.$locale->text('Net').qq|</th>
		<td align=right>$form->{net}</td>
	      </tr>
|;
  }

  $form->hide_form(qw(gross net withheld deduction_rows wage_rows absensi_accno));
  
  print qq|
	    </table>
	  </td>
	</tr>
	$reference_documents
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub payroll_footer {

  $form->hide_form(qw(closedto oldemployee olddepartment db path login callback));
  
  $transdate = $form->datetonum(\%myconfig, $form->{transdate});

  if ($form->{readonly}) {

    &islocked;

  } else {
  
    &print_options;

    print qq|<br>|;

    %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
	       'Preview' => { ndx => 2, key => 'V', value => $locale->text('Preview') },
	       'Print' => { ndx => 3, key => 'P', value => $locale->text('Print') },
	       'Post' => { ndx => 4, key => 'O', value => $locale->text('Post') },
	       'Print and Post' => { ndx => 5, key => 'R', value => $locale->text('Print and Post') },
	       'Post as new' => { ndx => 6, key => 'N', value => $locale->text('Post as new') },
	       'Print and Post as new' => { ndx => 7, key => 'W', value => $locale->text('Print and Post as new') },
	       'Delete' => { ndx => 8, key => 'D', value => $locale->text('Delete') }
	      );

    if (! $form->{id}) {
      for ('Delete', 'Post as new', 'Print and Post as new') { delete $button{$_} }
    }

    if ($form->{locked} || $transdate <= $form->{closedto}) {
      for ("Preview", "Print", "Post", "Print and Post", "Delete") { delete $button{$_} }
    }

    if (!$latex) {
      for ("Preview", "Print and Post", "Print and Post as new") { delete $button{$_} }
    }

    $form->print_button(\%button);
    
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


sub update_payroll {

  # Reset data akumulasi supaya aman dipanggil berulang (cetak massal).
  %temp = ();
  for (qw(attendance_summary att_hadir att_piket att_lembur att_absen att_lainnya att_piket_keterangan att_lembur_keterangan att_absen_keterangan att_lainnya_keterangan)) { delete $form->{$_} }
  for (qw(all_employeewage all_employeededuction all_deductionrate all_payrate deduct payrolldeduction)) { delete $form->{$_} }

  $upd = 1 if $form->{oldemployee} ne $form->{employee};
  $ap = $form->{ap};
  $pa = $form->{payment};
  $pm = $form->{paymentmethod};
  $form->{trans_id} = $id = $form->{id};

  ($employee, $form->{id}) = split /--/, $form->{employee};
  HR->get_employee(\%myconfig, \%$form, 1);

  $form->{oldemployee} = $form->{employee};
  $form->{id} = $id;

  $form->{paid} = $form->parse_amount(\%myconfig, $form->{paid});

  &rebuild_departments if $form->{department} ne $form->{olddepartment};

  # Ringkasan absensi karyawan terpilih untuk periode 26 s/d 25,
  # sama dengan periode halaman Absensi/Rekap Absensi.
  if ($form->{employee} && $form->{employee} =~ /--\d+$/ && $form->{transdate}) {
    my $attnum = $form->datetonum(\%myconfig, $form->{transdate});
    if ($attnum =~ /^\d{8}$/) {
      my ($pfrom, $pto) = &attendance_period($attnum);
      $form->{transdatefrom} = $locale->date(\%myconfig, $pfrom);
      $form->{transdateto} = $locale->date(\%myconfig, $pto);
      HR->attendance_summary(\%myconfig, \%$form);
      $form->{att_period} = "$form->{transdatefrom} &ndash; $form->{transdateto}";
      $form->{datefrom} = $form->{transdatefrom};
      $form->{dateto} = $form->{transdateto};
      delete $form->{transdatefrom};
      delete $form->{transdateto};
      if (@{ $form->{attendance_summary} }) {
        my $att = $form->{attendance_summary}[0];
        for (qw(hadir piket lembur absen lainnya)) { $form->{"att_$_"} = $att->{$_} }
        for (qw(piket lembur absen lainnya)) { $form->{"att_" . $_ . "_keterangan"} = $att->{$_ . "_keterangan"} }
      }
    }
  }

  if ($upd) {
    for (qw(ap payment)) { $form->{$_} = qq|$form->{$_}--$form->{"${_}_description"}| }
    $form->{paymentmethod} = qq|$form->{paymentmethod}--$form->{paymentmethod_id}|;
    $form->{paid} = 0;

    for (qw(description source memo)) { $form->{$_} = ""; }

    for $i (1 .. $form->{wage_rows}) {
      for (qw(wage pay wage_id qty amount)) { delete $form->{"${_}_$i"} }
    }

  } else {
    $form->{ap} = $ap;
    $form->{payment} = $pa;
    $form->{paymentmethod} = $pm;
  }

  $i = 1;
  for $ref (@{ $form->{all_employeewage} }) {

    $form->{"exempt_$i"} = ($ref->{exempt}) ? 1 : 0;
    $form->{"defer_$i"} = ($ref->{defer}) ? 1 : 0;
    $form->{"wage_$i"} = $ref->{description};
    $form->{"wage_id_$i"} = $ref->{id};
    $form->{"qty_$i"} = $form->parse_amount(\%myconfig, $form->{"qty_$i"});
    $form->{"amount_$i"} = $form->parse_amount(\%myconfig, $form->{"amount_$i"});
 
    if ($upd) {
      if ($ref->{amount}) {
	$form->{"amount_$i"} = $ref->{amount};
	$form->{"qty_$i"} = 1;
      }

      # Pengali default dari absensi:
      # Gajih Pokok = hadir, Lembur = lembur, Piket = piket, Lainnya = lainnya.
      if ($ref->{description} =~ /gaj(i|ih)\s*pokok/i) {
	$form->{"qty_$i"} = $form->{att_hadir} if defined $form->{att_hadir};
      } elsif ($ref->{description} =~ /lembur/i) {
	$form->{"qty_$i"} = $form->{att_lembur} if defined $form->{att_lembur};
      } elsif ($ref->{description} =~ /piket/i) {
	$form->{"qty_$i"} = $form->{att_piket} if defined $form->{att_piket};
      } elsif ($ref->{description} =~ /lainnya/i) {
	$form->{"qty_$i"} = $form->{att_lainnya} if defined $form->{att_lainnya};
      }
    }

    $amount = $form->round_amount($form->{"qty_$i"} * $form->{"amount_$i"}, $form->{precision});
    $temp{gross} += $amount unless $ref->{exempt};
    $temp{net} += $amount unless $ref->{defer};

    # Upah harian dari wage "Gajih Pokok" dipakai untuk potongan absensi
    if ($ref->{description} =~ /gaj(i|ih)\s*pokok/i) {
      $daily_rate = $form->{"amount_$i"};
      $daily_accno = $ref->{wage_accno};
    }

    $form->{"pay_$i"} = $form->format_amount(\%myconfig, $amount, $form->{precision});

    $form->{"amount_$i"} = $form->format_amount(\%myconfig, $form->{"amount_$i"}, $form->{precision});
    
    $form->{"qty_$i"} = $form->format_amount(\%myconfig, $form->{"qty_$i"});
    
    $i++;
  }
  $form->{wage_rows} = $i - 1;

  $form->{gross} = $form->format_amount(\%myconfig, $temp{gross}, $form->{precision});

  $form->{withheld} = 0;

  $i = 0;
  $amount = 0;

  $form->{payperiod} ||= 1;
  
  if ($temp{gross}) {
    for $ed (@{ $form->{all_employeededuction} }) {
      $i++;
      $ok = 1;
      $form->{"deduction_$i"} = $ed->{description};
      $form->{"deduction_id_$i"} = $ed->{id};
      $form->{"deduct_$i"} = 0;

      if ($form->{payrolldeduction}{$ed->{id}}{employeepays}) {
	for $ref (@{ $form->{all_deductionrate} }) {
	  if (($ref->{trans_id} == $ed->{id}) && $ok) {
            $fromwithholding = 0;
            $fromincome = 0;
            $form->{"deduct_$i"} += $ref->{amount};

            $j = 0;
            for (@{ $form->{deduct}{$ref->{trans_id}} }) {
              if ($form->{deduct}{$ed->{id}}[$j]{trans_id} == $ref->{trans_id}) {
                $form->{deduct}{$ed->{id}}[$j]{percent} ||= 1;
                $amount = $form->round_amount($temp{$form->{deduct}{$ed->{id}}[$j]{id}} * $form->{deduct}{$ed->{id}}[$j]{percent}, $form->{precision});
                if ($form->{deduct}{$ed->{id}}[$j]{withholding}) {
                  $fromwithholding += $amount;
                } else {
                  $fromincome += $amount;
                }
              }
              $j++;
            }

            if ($form->{payrolldeduction}{$ed->{id}}{basedon}) {
              $amount = $temp{$form->{payrolldeduction}{$ed->{id}}{basedon}} - $fromincome;
            } else {
              $amount = $temp{gross} - $fromincome;
            }

            $m = $form->round_amount($amount * $form->{payperiod}, $form->{precision});
	    if ($m > $ref->{above}) {
	      if ($m < $ref->{below}) {
		$form->{"deduct_$i"} += $form->round_amount((($amount * $form->{payperiod}) - $ref->{above}) * $ref->{rate} / $form->{payperiod}, $form->{precision});
		$ok = 0;
	      } else {
		if ($m > $ref->{below}) {
		  $form->{"deduct_$i"} += $form->round_amount(($ref->{below} - $ref->{above}) * $ref->{rate} / $form->{payperiod}, $form->{precision});
		} else {
		  $form->{"deduct_$i"} += $form->round_amount((($amount * $form->{payperiod}) - $ref->{above}) * $ref->{rate} / $form->{payperiod}, $form->{precision});
		}
	      }
	    }
	  }
	}

        $m = $form->round_amount($ed->{exempt} / $form->{payperiod}, $form->{precision});
        $amount = $form->round_amount(($form->{"deduct_$i"} - $fromwithholding - $m) * $form->{payrolldeduction}{$ed->{id}}{employeepays}, $form->{precision});
	$amount = 0 if $amount < 0;

        # check if amount is over maximum
	if ($ed->{maximum}) {
	  if (($amount + $form->{total}{$ed->{id}}) > $ed->{maximum}) {
	    $amount = $ed->{maximum} - $form->{total}{$ed->{id}};
	  }
	}

        # check for age restrictions
	if ($form->{payrolldeduction}{$ed->{id}}{fromage} || $form->{payrolldeduction}{$ed->{id}}{toage}) {
	  $dob = $form->datetonum(\%myconfig, $form->{dob});

	  if ($form->{payrolldeduction}{$ed->{id}}{agedob}) {
	    $transdate = $form->datetonum(\%myconfig, $form->{transdate});
	  } else {
	    $transdate = substr($form->datetonum(\%myconfig, $form->{transdate}),0,4)."1231";
	  }

	  if ($transdate && dob) {
	    if ($form->{payrolldeduction}{$ed->{id}}{fromage}) {
	      $d = $dob + ($form->{payrolldeduction}{$ed->{id}}{fromage} * 10000);
	      $amount = 0 if $transdate <= $d;
	    }
	    if ($form->{payrolldeduction}{$ed->{id}}{toage}) {
	      $d = $dob + ($form->{payrolldeduction}{$ed->{id}}{toage} * 10000);
	      $transdate = substr($form->datetonum(\%myconfig, $form->{transdate}),0,4)."0101" unless $form->{payrolldeduction}{$ed->{id}}{agedob};
	      $amount = 0 if $transdate > $d;
	    }
	  }
	}

	$temp{$ed->{id}} = $form->{"deduct_$i"} = $amount;;
	$temp{net} -= $form->{"deduct_$i"};
      }
    }
  }

  # Potongan absensi = jumlah absen x upah harian (wage "Harian")
  if ($daily_rate && $form->{att_absen} && $temp{gross}) {
    $i++;
    $absence = $form->round_amount($form->{att_absen} * $daily_rate, $form->{precision});
    $form->{"deduction_$i"} = $locale->text('Absen');
    $form->{"deduction_id_$i"} = 'absensi';
    $form->{"deduct_$i"} = $absence;
    $form->{absensi_accno} = $daily_accno;
    $form->{absensi_rate} = $daily_rate;
    $temp{net} -= $absence;
  }

  $form->{deduction_rows} = $i;

  $form->{net} = $form->format_amount(\%myconfig, $temp{net}, $form->{precision});

  for $i (1 .. $form->{deduction_rows}) {
    $form->{withheld} += $form->{"deduct_$i"};
    $form->{"deduct_$i"} = $form->format_amount(\%myconfig, $form->{"deduct_$i"} * -1, $form->{precision});
  }

  for (qw(paid withheld)) { $form->{$_} = $form->format_amount(\%myconfig, $form->{$_}, $form->{precision}) }
  
  $i = 0;
  for $ref (@{ $form->{all_payrate} }) {
    $i++;
    $form->{"rate_$i"} = $form->format_amount(\%myconfig, $ref->{rate}, $form->{precision});
    $form->{"above_$i"} = $form->format_amount(\%myconfig, $ref->{above});
  }
  $form->{payrate_rows} = $i;

}


sub post {

  (undef, $employee_id) = split /--/, $form->{employee};

  $form->error($locale->text('Employee missing!')) unless $employee_id;
  $form->isblank("transdate", $locale->text('Date missing!'));

  $transdate = $form->datetonum(\%myconfig, $form->{transdate});
  $form->error($locale->text('Cannot post transaction for a closed period!')) if ($transdate <= $form->{closedto});

  if (! $form->{repost}) {
    if ($form->{id}) {
      &repost;
      exit;
    } else {
      delete $form->{invnumber};
    }
  }

  if (HR->post_transaction(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Transaction posted!'));
  }

  $form->error($locale->text('Posting failed!'));

}


sub search_payroll {

  $form->{reportcode} = 'payroll';

  HR->search_payroll(\%myconfig, \%$form);
  
  $form->{title} = $locale->text('Payroll Transactions');

  $form->helpref("payroll_transactions", $myconfig{countrycode});
  
  $employeelabel = $locale->text('Employee');
  
  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = "\n";
    for (@{ $form->{all_employee} }) { $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n| }

    $employee = qq|
        <tr>
	  <th align=right nowrap>$employeelabel</th>
	  <td><select name=employee>|
	  .$form->select_option($form->{selectemployee}, undef, 1)
	  .qq|</select></td>
        </tr>
|;
  } else {
    $employee = qq|
        <tr>
	  <th align=right nowrap>$employeelabel</th>
	  <td><input name=employee size=35></td>
        </tr>
        <tr>
	  <th align=right nowrap>|.$locale->text('Employee Number').qq|</th>
	  <td><input name=employeenumber size=35></td>
        </tr>
|;
  }

  # departments
  if (@{ $form->{all_department} }) {
    $form->{selectdepartment} = "\n";

    for (@{ $form->{all_department} }) { $form->{selectdepartment} .= qq|$_->{description}--$_->{id}\n| }

    $department = qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Department').qq|</th>
	  <td><select name=department>|
	  .$form->select_option($form->{selectdepartment}, $form->{department}, 1)
	  .qq|
	  </select></td>
        </tr>
|;
  }

  # projects
  if (@{ $form->{all_project} }) {
    $form->{selectprojectnumber} = "\n";
    for (@{ $form->{all_project} }) { $form->{selectprojectnumber} .= qq|$_->{projectnumber}--$_->{id}\n| }

    $project = qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Project').qq|</th>
	  <td><select name=projectnumber>|
	  .$form->select_option($form->{selectprojectnumber}, $form->{projectnumber}, 1)
	  .qq|</select></td>
        </tr>
|;
  }
    

  if (@{ $form->{all_report} }) {
    $form->{selectreportform} = "\n";
    for (@{ $form->{all_report} }) { $form->{selectreportform} .= qq|$_->{reportdescription}--$_->{reportid}\n| }

    $reportform = qq|
      <tr>
        <th align=right>|.$locale->text('Report').qq|</th>
	<td>
	  <select name=report onChange="ChangeReport();">|.$form->select_option($form->{selectreportform}, undef, 1)
	  .qq|</select>
        </td>
      </tr>
|;
  }
  
  if (@{ $form->{all_paymentmethod} }) {
    $form->{selectpaymentmethod} = "\n";
    for (@{ $form->{all_paymentmethod} }) { $form->{selectpaymentmethod} .= qq|$_->{description}--$_->{id}\n| }
    
    $paymentmethod = qq|
        <tr>
	  <th align=right>|.$locale->text('Method').qq|</th>
	  <td><select name=paymentmethod>|
	  .$form->select_option($form->{selectpaymentmethod}, $form->{paymentmethod}, 1)
	  .qq|
	  </select></td>
        </tr>
|;
  }

  @checked = qw(l_subtotal);
  @input = qw(employee paymentmethod transdatefrom transdateto month year sort direction reportlogin);
  %radio = ( interval => { 0 => 0, 1 => 1, 3 => 2, 12 => 3 },
             summary => { 1 => 0, 0 => 1 }
	   );
  
  $form->{sort} = "employee";
  $form->{summary} = 1;

  $form->{interval} = "0" unless $form->{interval} =~ /(0|1|3|12)/;
  $checked{$form->{interval}} = "checked";

  if (@{ $form->{all_years} }) {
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
	<input name=interval class=radio type=radio value=0 $checked{0}>&nbsp;|.$locale->text('Current').qq|
	<input name=interval class=radio type=radio value=1 $checked{1}>&nbsp;|.$locale->text('Month').qq|
	<input name=interval class=radio type=radio value=3 $checked{2}>&nbsp;|.$locale->text('Quarter').qq|
	<input name=interval class=radio type=radio value=12 $checked{3}>&nbsp;|.$locale->text('Year').qq|
	</td>
      </tr>
|;
  }

  $form->header;
  
  &change_report(\%$form, \@input, \@checked, \%radio);
  
  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}" />

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr valign=top>
    <td>
      <table>
        $reportform
        $employee
	$department
	$project
	<tr>
	  <th align=right nowrap>|.$locale->text('Date').qq|</th>
	  <td>|.$locale->text('From').qq| <input name=transdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdatefrom").$locale->text('To').qq| <input name=transdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdateto").qq|</td>
	</tr>
	$selectfrom
	$paymentmethod
	<tr>
	  <td></td>
	  <td><input name=summary type=radio class=radio value=1> |.$locale->text('Summary').qq|
	  <input name=summary type=radio class=radio value=0 checked> |.$locale->text('Detail').qq|
	  </td>
	</tr>
	<tr>
	  <td></td>
	  <td nowrap><input name="l_subtotal" class=checkbox type=checkbox value=Y> |.$locale->text('Subtotal').qq|</td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->{nextsub} = "payroll_transactions";

  $form->hide_form(qw(sort direction reportlogin helpref nextsub db path login));

  print qq|
<br>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">
</form>
|;

  if ($form->{menubar}) {
    require "$form->{path}/menu.pl";
    &menubar;
  }

  print qq|

</body>
</html>
|;
}


sub payroll_transactions {

  ($form->{reportdescription}, $form->{reportid}) = split /--/, $form->{report};
  $form->{sort} ||= "employee";
  $form->{reportcode} = 'payroll';
  
  HR->payroll_transactions(\%myconfig, \%$form);

  $form->{title} = $locale->text('Payroll Transactions');
  
  $href = "$form->{script}?action=payroll_transactions";
  for (qw(path login summary db)) { $href .= qq|&$_=$form->{$_}| }
  $href .= "&helpref=".$form->escape($form->{helpref});
  
  $callback = "$form->{script}?action=payroll_transactions";
  for (qw(path login summary db)) { $callback .= qq|&$_=$form->{$_}| }
  $callback .= "&helpref=".$form->escape($form->{helpref},1);
  
  if ($form->{employee}) {
    $callback .= "&employee=".$form->escape($form->{employee},1);
    $href .= "&employee=".$form->escape($form->{employee});
    ($employee) = split /--/, $form->{employee};
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Employee');
    $option .= " : $employee";
  }
  if ($form->{department}) {
    $callback .= "&department=".$form->escape($form->{department},1);
    $href .= "&department=".$form->escape($form->{department});
    ($department) = split /--/, $form->{department};
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Department')." : $department";
  }
  if ($form->{projectnumber}) {
    $callback .= "&projectnumber=".$form->escape($form->{projectnumber},1);
    $href .= "&projectnumber=".$form->escape($form->{projectnumber});
    ($projectnumber) = split /--/, $form->{projectnumber};
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Project')." : $projectnumber";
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
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('To')."&nbsp;".$locale->date(\%myconfig, $form->{transdateto}, 1);
  }
  
  if ($form->{summary}) {
    @column_index = qw(employee paid);
  } else {
    @column_index = qw(checked employee transdate payslip invnumber reference paid);
  }
  
  $column_data{checked} = qq|<th width=1% align=center><input name=allbox_checked class=checkbox type=checkbox value=1 style="margin:0; vertical-align:middle" onClick="CheckAllPayroll(this)"></th>|;
  $column_data{employee} = "<th class=listheading>".$locale->text('Employee')."</th>";
  $column_data{transdate} = "<th class=listheading>".$locale->text('Date')."</th>";
  $column_data{invnumber} = "<th class=listheading>".$locale->text('AP')."</th>";
  $column_data{reference} = "<th class=listheading>".$locale->text('GL')."</th>";
  $column_data{payslip} = "<th>".$locale->text('Pay Slip')."</th>";
  $column_data{paid} = "<th class=listheading>" . $locale->text('Paid') . "</th>";
  
  $column_data{wages} = "<th class=listheading>".$locale->text('Wages')."</th>";
  for (@{ $form->{all_wage} }) {
    $column_data{$_->{id}} = "<th class=listheading>$_->{description}</th>";
    push @column_index, $_->{id};
  }
  push @column_index, "wages";

  $column_data{deductions} = "<th class=listheading>".$locale->text('Deductions')."</th>";
  for (@{ $form->{all_deduction} }) {
    $column_data{$_->{id}} = "<th class=listheading>$_->{description}</th>";
    push @column_index, $_->{id};
  }
  push @column_index, "deductions";

  $form->{title} = ($form->{title}) ? $form->{title} : $locale->text('Payroll Transactions');
  $form->{title} .= " / $form->{company}";

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<script language="javascript">
<!--
function CheckAllPayroll(cb) {
  var frm = document.forms[0];
  if (!frm) return;
  var el = frm.elements;
  for (var i = 0; i < el.length; i++) {
    if (el[i].type == 'checkbox' && el[i].name && /^checked_/.test(el[i].name)) {
      el[i].checked = cb.checked;
    }
  }
}
// -->
</script>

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

  for (@column_index) { print "\n$column_data{$_}" }

  print qq|
        </tr>
|;

  # add sort and escape callback, this one we use for the add sub
  $form->{callback} = $callback .= "&sort=$form->{sort}";

  # escape callback for href
  $callback = $form->escape($callback);

  $l = $#{$form->{transactions}};
  $i = 0;
  $n = 0;
  
  foreach $ref (@{ $form->{transactions} }) {
    $n++;

    $form->{subtotalpaid} = 0 if $sameitem ne $ref->{$form->{sort}};

    for (qw(paid)) {
      $column_data{$_} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_}, $form->{precision}, "&nbsp;")."</td>";
      $form->{"subtotal$_"} += $ref->{$_};
      $form->{"total$_"} += $ref->{$_};
    }
    
    $amount = 0;
    for (@{ $form->{all_wage} }) {
      $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_->{id}}, $form->{precision}, "&nbsp;")."</td>";
      $form->{"subtotal$_->{id}"} += $ref->{$_->{id}};
      $form->{"total$_->{id}"} += $ref->{$_->{id}};
      $amount += $ref->{$_->{id}};
    }
    $column_data{wages} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

    $amount = 0;
    for (@{ $form->{all_deduction} }) {
      $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_->{id}}, $form->{precision}, "&nbsp;")."</td>";
      $form->{"subtotal$_->{id}"} += $ref->{$_->{id}};
      $form->{"total$_->{id}"} += $ref->{$_->{id}};
      $amount += $ref->{$_->{id}};
    }
    $column_data{deductions} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

    $column_data{invnumber} = "<td><a href=ap.pl?action=edit&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{invnumber}&nbsp;</a></td>";
    $column_data{reference} = "<td><a href=gl.pl?action=edit&id=$ref->{glid}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{reference}&nbsp;</a></td>";
    $column_data{payslip} = "<td><a href=$form->{script}?action=edit&id=$ref->{id}&db=payroll&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{invnumber}&nbsp;</a></td>";
    $column_data{transdate} = "<td nowrap>$ref->{transdate}</td>";
    $column_data{employee} = "<td>$ref->{employee}</td>";
    $column_data{checked} = qq|<td width=1% align=center nowrap><input name="checked_$n" class=checkbox type=checkbox value=1 style="margin:0; vertical-align:middle"><input type=hidden name="id_$n" value="$ref->{id}"><input type=hidden name="invid_$n" value="|.$form->quote($ref->{invnumber} || "").qq|"></td>|;


    if ($form->{summary}) {
      if ($i < $l) {
	if ($ref->{$form->{sort}} ne $form->{transactions}->[$i+1]->{$form->{sort}}) {
          $column_data{paid} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotalpaid"}, $form->{precision}, "&nbsp;")."</td>";
          
          $amount = 0;
          for (@{ $form->{all_wage} }) {
            $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
            $amount += $form->{"subtotal$_->{id}"};
            $form->{"subtotal$_->{id}"} = 0 unless $form->{l_subtotal};
          }

          $column_data{wages} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

          $amount = 0;
          for (@{ $form->{all_deduction} }) {
            $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
            $amount += $form->{"subtotal$_->{id}"};
            $form->{"subtotal$_->{id}"} = 0 unless $form->{l_subtotal};
          }

          $column_data{deductions} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

          $j++; $j %= 2;
          print "
              <tr class=listrow$j>
";

          for (@column_index) { print "\n$column_data{$_}" }

          print qq|
        </tr>
|;

	}
      } else {
        $column_data{paid} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotalpaid"}, $form->{precision}, "&nbsp;")."</td>";
        
        $amount = 0;
        for (@{ $form->{all_wage} }) {
          $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
          $amount += $form->{"subtotal$_->{id}"};
          $form->{"subtotal$_->{id}"} = 0 unless $form->{l_subtotal};
        }

        $column_data{wages} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

        $amount = 0;
        for (@{ $form->{all_deduction} }) {
          $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
          $amount += $form->{"subtotal$_->{id}"};
          $form->{"subtotal$_->{id}"} = 0 unless $form->{l_subtotal};
        }

        $column_data{deductions} = "<td align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</td>";

        $j++; $j %= 2;
        print "
              <tr class=listrow$j>
";

        for (@column_index) { print "\n$column_data{$_}" }

        print qq|
        </tr>
|;

      }
    } else {
      if ($ref->{$form->{sort}} eq $sameitem) {
        $column_data{$form->{sort}} = "<td>&nbsp;</td>";
      }

      $j++; $j %= 2;
      print "
              <tr class=listrow$j>
";

      for (@column_index) { print "\n$column_data{$_}" }
      
      print qq|
        </tr>
|;

    }


    if ($form->{l_subtotal} eq 'Y') {
      if ($i < $l) {
	if ($ref->{$form->{sort}} ne $form->{transactions}->[$i+1]->{$form->{sort}}) {
	  &payroll_subtotal;
	}
      } else {
	&payroll_subtotal;
      }
    }

    $sameitem = $ref->{$form->{sort}};
    
    $i++;
  
  }
  
  $form->{rows} = $n;
  
  # total
  for (@column_index) { $column_data{$_} = "<th>&nbsp;</th>" }

  $column_data{paid} = "<th align=right nowrap>".$form->format_amount(\%myconfig, $form->{"totalpaid"}, $form->{precision}, "&nbsp;")."</th>";
  
  $amount = 0;
  for (@{ $form->{all_wage} }) {
    $column_data{$_->{id}} = "<th align=right nowrap>".$form->format_amount(\%myconfig, $form->{"total$_->{id}"}, $form->{precision}, "&nbsp;")."</th>";
    $amount += $form->{"total$_->{id}"};
  }
  $column_data{wages} = "<th align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</th>";

  $amount = 0;
  for (@{ $form->{all_deduction} }) {
    $column_data{$_->{id}} = "<th align=right nowrap>".$form->format_amount(\%myconfig, $form->{"total$_->{id}"}, $form->{precision}, "&nbsp;")."</th>";
    $amount += $form->{"total$_->{id}"};
  }
  $column_data{deductions} = "<th align=right>".$form->format_amount(\%myconfig, $amount, $form->{precision}, "&nbsp;")."</th>";
  
  print "
        <tr class=listtotal>
";

  for (@column_index) { print "\n$column_data{$_}" }

  print qq|
        </tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
|;

  if ($form->{year} && $form->{month}) {
    for (qw(transdatefrom transdateto)) { delete $form->{$_} }
  }
  $form->hide_form(qw(employee department paymentmethod transdatefrom transdateto month year interval summary l_subtotal rows));

  $form->hide_form(qw(callback path login report reportcode reportlogin db sort direction));

  %button = ('Add Transaction' => { ndx => 1, key => 'A', value => $locale->text('Add Transaction') },
             'Save Report' => { ndx => 8, key => 'S', value => $locale->text('Save Report') }
            );

  if ($myconfig{acs} =~ /HR--HR/) {
    delete $button{'AR--Add Transaction'};
  }
  
  if (!$form->{admin}) {
    delete $button{'Save Report'} unless $form->{savereport};
  }
  
  print qq|<input type=hidden name=action value="payroll_print_selected">|;

  $form->print_button(\%button);

  print qq|<input class=submit type=submit name=payroll_delete_selected value="|.$locale->text('Delete').qq|">
<input class=submit type=submit name=payroll_print_selected value="|.$locale->text('Print').qq|">|;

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


sub payroll_recap_print {

  HR->payroll_recap(\%myconfig, \%$form);

  for (qw(transdatefrom transdateto)) {
    $form->{"${_}_display"} = $locale->date(\%myconfig, $form->{$_}) if $form->{$_};
  }

  # Periode absensi tiap baris (26 s/d 25), supaya tiap potongan kertas
  # mencantumkan periodenya sendiri.
  for my $i (0 .. $#{ $form->{recap_transdate} }) {
    my $num = $form->datetonum(\%myconfig, $form->{recap_transdate}[$i]);
    if ($num =~ /^\d{8}$/) {
      my ($pfrom, $pto) = &attendance_period($num);
      $form->{recap_period}[$i] = "Periode ".$locale->date(\%myconfig, $pfrom)." s/d ".$locale->date(\%myconfig, $pto);
    } else {
      $form->{recap_period}[$i] = "";
    }
  }

  $form->{templates} = "$templates/$myconfig{templates}";
  $form->{title} = $locale->text('Payroll Transactions');
  $form->{format} = "txt";
  $form->{media} = "screen";
  $form->{IN} = "payslip_recap.txt";
  $form->{pre} = "<body bgcolor=#ffffff>\n<pre>";

  $form->parse_template(\%myconfig, $userspath, $dvipdf, $xelatex);

}


sub payroll_print_selected {

  if ($form->{payroll_delete_selected}) {
    &payroll_delete_selected;
    return;
  }

  # Cetak payslip bersama untuk baris yang dicentang di daftar Payroll
  # Transactions, memakai template payslip yang sama dengan Print di
  # Add Transaction. Format (TXT/PDF) dan media (Screen/Printer) dari dropdown.
  my @ids;
  for my $i (1 .. $form->{rows}) {
    push @ids, $form->{"id_$i"} if $form->{"checked_$i"} && ($form->{"id_$i"} || '') =~ /^\d+$/;
  }
  $form->error($locale->text('Pilih dulu transaksi yang akan dicetak')) unless @ids;

  # txtpdf: susun hasil TXT jadi PDF, 8 payslip per halaman A4
  # tanpa pilihan format, bawaan TXT (PDF)
  my $nup       = (($form->{payroll_format} || "txtpdf") eq "txtpdf") ? 1 : 0;
  my $format    = ($form->{payroll_format} eq 'pdf' && $latex) ? 'pdf' : 'txt';
  my $outformat = ($format eq 'pdf' || $nup) ? 'pdf' : 'txt';
  my $media     = ($form->{payroll_preview_selected}) ? 'screen' : ($form->{payroll_media} || 'screen');

  $form->{formname} = 'payslip';
  $form->{skiplock} = 1;

  my $fileid = time . $$;
  my @files;
  my $n = 0;

  for my $id (@ids) {
    # bersihkan data transaksi sebelumnya
    for (keys %$form) {
      delete $form->{$_} if /^(?:wage|pay|qty|amount|deduction|deduction_id|deduct|exempt|defer|rate|above)_\d+$/;
    }
    for (qw(wage pay qty amount deduction deduct wage_description wage_qty wage_rate wage_amount deduction_description deduction_qty deduction_rate deduction_amount)) { delete $form->{$_} }
    for (qw(description source memo)) { delete $form->{$_} }

    $form->{id} = $id;
    HR->payroll_links(\%myconfig, \%$form);
    $form->{datepaid} = $form->{transdate} unless $form->{datepaid};
    $form->{oldemployee} = $form->{employee};
    $form->{olddepartment} = $form->{department};
    &update_payroll;

    $n++;
    my $file = "$userspath/${fileid}_payslip_$n.$format";
    $form->{format} = $format;
    $form->{media} = 'screen';   # agar print_payslip tidak menimpa OUT
    $form->{OUT} = ">$file";
    &print_payslip;
    delete $form->{OUT};

    push @files, $file;
  }

  delete $form->{skiplock};

  # gabungkan semua payslip jadi satu keluaran
  my $dashes = "-" x 78;
  my $combined = "$userspath/${fileid}_payslip.$outformat";

  if ($nup) {
    # Payslip seukuran uang Rp100.000 posisi portrait: lebar 65mm,
    # tinggi mengikuti isi sampai maksimum 151mm.
    my $cols = 3;
    my $slipw = 65;    # mm, lebar slip (lebar uang portrait)
    my $sliph = 151;   # mm, tinggi maksimum (tinggi uang portrait)

    my @slips;
    for my $file (@files) {
      open(my $in, '<', $file) or next;
      my $slip = do { local $/; <$in> };
      close($in);
      unlink $file;
      for ($slip) { s/[ \t]+$//mg; s/&/&amp;/g; s/</&lt;/g; s/>/&gt;/g }
      push @slips, $slip;
    }

    # hitung ukuran huruf agar isi muat di dalam sel
    my ($maxlen, $maxlines) = (0, 1);
    for my $s (@slips) {
      my @lines = split /\n/, $s, -1;
      $maxlines = @lines if @lines > $maxlines;
      for (@lines) { $maxlen = length($_) if length($_) > $maxlen }
    }
    $maxlen = 1 unless $maxlen;

    my $orientation = 'Portrait';
    my ($pgw, $pgh) = (195, 287);   # mm, A4 portrait dengan margin kiri/kanan 7.5mm
    my $fs  = (($slipw - 4) * 2.845) / ($maxlen * 0.65);
    my $fsh = (($sliph - 4) * 2.845) / ($maxlines * 1.25);
    $fs = $fsh if $fsh < $fs;
    $fs = 8 if $fs > 8;
    $fs = 2 if $fs < 2;

    # tinggi baris seragam: isi slip terbesar + padding; CSS dikompensasi
    # karena wkhtmltopdf merender satuan CSS lebih kecil dari ukuran PDF
    my $rowh = $maxlines * $fs * 1.25 / 2.845 + 3;
    $rowh = $sliph if $rowh > $sliph;
    my $rowh_css = sprintf("%.1f", $rowh / 0.767);
    my $rows = int($pgh / $rowh) || 1;

    # wkhtmltopdf merender 1pt CSS = 0.75pt PDF, jadi skala dibalik
    $fs = sprintf("%.1f", $fs * 4 / 3);
    my $cellpct = sprintf("%.2f", 100 / $cols);

    my $html = "$userspath/${fileid}_payslip.html";
    open(my $out, '>', $html) or $form->error("$html : $!");
    print $out qq|<html><head><meta charset="utf-8"><style>
body { margin: 0; font-family: "DejaVu Sans Mono", monospace; }
table { width: 100%; border-collapse: collapse; table-layout: fixed; }
td { width: ${cellpct}%; height: ${rowh_css}mm; vertical-align: top; padding: 2mm; border-bottom: 1px dashed #000; text-align: center; }
td + td { border-left: 1px dashed #000; }
pre { display: inline-block; margin: 0; text-align: left; font-size: ${fs}pt; line-height: 1.25; }
</style></head><body>
|;

    my $idx = 0;
    while ($idx < @slips) {
      print $out "<table>\n";
      for my $row (1 .. $rows) {
        last if $idx >= @slips;
        print $out "<tr>\n";
        for my $col (1 .. $cols) {
          last if $idx >= @slips;
          my $slip = $slips[$idx++];
          print $out "<td><pre>$slip</pre></td>\n";
        }
        print $out "</tr>\n";
      }
      print $out "</table>\n";
      print $out qq|<div style="page-break-after: always"></div>\n| if $idx < @slips;
    }
    print $out "</body></html>\n";
    close($out);

    system("wkhtmltopdf", "--quiet", "--page-size", "A4", "--orientation", $orientation,
           "--margin-top", "5mm", "--margin-bottom", "5mm",
           "--margin-left", "7.5mm", "--margin-right", "7.5mm",
           $html, $combined);
    unlink $html;
    $form->error($locale->text('Gagal membuat PDF')) unless -s $combined;

  } elsif ($format eq 'txt') {
    open(my $out, '>', $combined) or $form->error("$combined : $!");
    my $idx = 0;
    for my $file (@files) {
      open(my $in, '<', $file) or next;
      my $slip = do { local $/; <$in> };
      close($in);
      print $out "$dashes\n" if !$idx;
      print $out $slip;
      print $out "\n$dashes\n";
      print $out "$dashes\n" if $idx < $#files;
      $idx++;
      unlink $file;
    }
    close($out);
  } else {
    @files = grep { -s $_ } @files;
    if (@files > 1 && $pdftk) {
      system("pdftk", @files, "cat", "output", $combined);
    } elsif (@files) {
      rename $files[0], $combined;
    }
    unlink grep { $_ ne $combined } @files;
  }

  if ($media eq 'screen') {
    if ($outformat eq 'txt') {
      $form->{pre} = "<body bgcolor=#ffffff>\n<pre>";
      $form->header;
      open(my $in, '<', $combined) or $form->error("$combined : $!");
      while (<$in>) { print }
      close($in);
      print qq|</pre>\n</body>\n</html>\n|;
    } else {
      print qq|Content-Type: application/pdf\nContent-Disposition: inline; filename=$combined\n\n|;
      open(my $in, '<', $combined) or $form->error("$combined : $!");
      binmode($in);
      binmode(STDOUT);
      while (<$in>) { print }
      close($in);
    }
  } else {
    my $printer = $form->{"${media}_printer"};
    $form->error($locale->text('Printer tidak dikenal').": $media") unless $printer;
    open(my $pr, "| $printer") or $form->error("$printer : $!");
    open(my $in, '<', $combined) or $form->error("$combined : $!");
    binmode($in);
    binmode($pr);
    while (<$in>) { print $pr }
    close($in);
    close($pr);
  }

  unlink $combined;

}


sub payroll_delete_selected {

  my @ids;
  for my $i (1 .. $form->{rows}) {
    push @ids, $i if $form->{"checked_$i"} && ($form->{"id_$i"} || '') =~ /^\d+$/;
  }
  $form->error($locale->text('Pilih dulu transaksi yang akan dihapus')) unless @ids;

  # konfirmasi dulu sebelum menghapus
  $form->{title} = $locale->text('Confirm!');
  $form->{confirm_payroll} = 1;
  $form->{delete_count} = scalar @ids;
  my $n = 0;
  for my $i (@ids) {
    $n++;
    $form->{"delete_id_$n"} = $form->{"id_$i"};
    $form->{"delete_invid_$n"} = $form->{"invid_$i"};
  }

  $form->{action} = "yes";

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->hide_form;

  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete').qq| $form->{delete_count} |.$locale->text('Transaction(s)').qq|?</h4>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

}


sub delete_payroll_selected {

  for my $i (1 .. $form->{delete_count}) {
    my $id = $form->{"delete_id_$i"};
    next unless $id =~ /^\d+$/;

    $form->{id} = $id;
    $form->{invnumber} = $form->{"delete_invid_$i"};
    $form->{vc} = 'vendor';

    AA->delete_transaction(\%myconfig, \%$form) || $form->error($locale->text('Cannot delete transaction!'));
  }

  $form->redirect($locale->text('Transaction deleted!'));

}


sub payroll_subtotal {

  for (@column_index) { $column_data{$_} = "<td>&nbsp;</td>" }
  
  $column_data{paid} = "<th align=right>".$form->format_amount(\%myconfig, $form->{"subtotalpaid"}, $form->{precision}, "&nbsp;")."</th>";
  $form->{"subtotalpaid"} = 0;
  
  for (@{ $form->{all_wage} }) {
    $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
    $form->{"subtotal$_->{id}"} = 0;
  }

  for (@{ $form->{all_deduction} }) {
    $column_data{$_->{id}} = "<td align=right>".$form->format_amount(\%myconfig, $form->{"subtotal$_->{id}"}, $form->{precision}, "&nbsp;")."</td>";
    $form->{"subtotal$_->{id}"} = 0;
  }
  
  print "
        <tr class=listsubtotal>
";

  for (@column_index) { print "\n$column_data{$_}" }

  print qq|
        </tr>
|;

}


sub search_deduction {

  HR->deductions(\%myconfig, \%$form);
  
  $callback = "$form->{script}?action=search_deduction";
  for (qw(db path login)) { $callback .= "&$_=$form->{$_}" } 
  
  @column_index = qw(description rate amount above below basedon employeepays employee_accno employerpays employer_accno);

  $form->helpref("deductions", $myconfig{countrycode});
 
  $form->{callback} = $callback;
  $callback = $form->escape($form->{callback});

  $column_header{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_header{rate} = qq|<th class=listheading nowrap>|.$locale->text('Rate %').qq|</th>|;
  $column_header{amount} = qq|<th class=listheading>|.$locale->text('Amount').qq|</th>|;
  $column_header{above} = qq|<th class=listheading>|.$locale->text('Above').qq|</th>|;
  $column_header{below} = qq|<th class=listheading>|.$locale->text('Below').qq|</th>|;
  $column_header{basedon} = qq|<th class=listheading>|.$locale->text('Based on').qq|</th>|;
  $column_header{employerpays} = qq|<th class=listheading>|.$locale->text('Employer').qq|</th>|;
  $column_header{employeepays} = qq|<th class=listheading>|.$locale->text('Employee').qq|</th>|;
  
  $column_header{employee_accno} = qq|<th class=listheading>|.$locale->text('Account').qq|</th>|;
  $column_header{employer_accno} = qq|<th class=listheading>|.$locale->text('Account').qq|</th>|;
  
  $form->{title} = $locale->text('Deductions') . " / $form->{company}";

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

  
  foreach $ref (@{ $form->{all_deduction} }) {

    $rate = $form->format_amount(\%myconfig, $ref->{rate} * 100, undef, "&nbsp;");
    
    $column_data{rate} = "<td align=right>$rate</td>";

    for (qw(amount above below)) { $column_data{$_} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_}, $form->{precision}, "&nbsp;")."</td>" }
      
    for (qw(basedon employee_accno employer_accno)) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }
    
    for (qw(employerpays employeepays)) { $column_data{$_} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{$_}, undef, "&nbsp;")."</td>" }
    
    if ($ref->{description} ne $sameitem) {
      $column_data{description} = "<td><a href=$form->{script}?action=edit&db=$form->{db}&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</a></td>";
    } else {
      $column_data{description} = "<td>&nbsp;</td>";
    }

    $i++; $i %= 2;
    print "
        <tr class=listrow$i>
";

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;

    $sameitem = $ref->{description};
    
  }

  $i = 1;
  
  %button = ('Add Deduction' => { ndx => 1, key => 'A', value => $locale->text('Add Deduction') }
            );
  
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
<form method=post action=$form->{script}>
|;

  $form->hide_form(qw(db callback path login));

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


sub prepare_deduction {
  
  HR->get_deduction(\%myconfig, \%$form);

  $i = 1;
  foreach $ref (@{ $form->{deductionrate} }) {
    for (keys %$ref) { $form->{"${_}_$i"} = $ref->{$_} }
    $i++;
  }
  $form->{rate_rows} = $i;
  
  $i = 1;
  foreach $ref (@{ $form->{deduct} }) {
    $form->{"deduct_$i"} = "$ref->{description}--$ref->{id}";
    $form->{"withholding_$i"} = ($ref->{withholding}) ? 1 : 0;
    $form->{"percent_$i"} = $ref->{percent} * 100;
    $i++;
  }
  $form->{deduct_rows} = $i;
  
  $form->{selectaccounts} = "\n";
  for (@{ $form->{accounts} }) { $form->{selectaccounts} .= "$_->{accno}--$_->{description}\n" }

  for (qw(employee employer)) { $form->{"${_}_accno"} = qq|$form->{"${_}_accno"}--$form->{"${_}_accno_description"}| }
  $form->{basedon} = qq|$form->{basedesc}--$form->{basedon}|;

  for (1 .. $form->{rate_rows}) { $form->{"rate_$_"} *= 100 }

  $form->{selectbasedon} = "\n";
  for (@{ $form->{all_deduction} }) {
    $form->{selectbasedon} .= qq|$_->{description}--$_->{id}\n|;
    $form->{showbasedon} = 1;
  }
  
  if (! $form->{readonly}) {
    $form->{readonly} = 1 if $myconfig{acs} =~ /Add Deduction/;
  }

  for (qw(accounts basedon)) { $form->{"select$_"} = $form->escape($form->{"select$_"},1) }
  
  $form->helpref("deduction", $myconfig{countrycode});
  
}


sub deduction_header {

  $agedob{$form->{agedob}} = "checked";

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->hide_form(qw(helpref title rate_rows deduct_rows precision showbasedon));
  $form->hide_form(map { "select$_" } qw(basedon accounts));

  print qq|
  
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right nowrap>|.$locale->text('Description').qq| <font color=red>*</font></th>
	  <td><input name=description size=35 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employee pays').qq| x</th>
	  <td><input name=employeepays class="inputright" size=4 value=|.$form->format_amount(\%myconfig, $form->{employeepays}).qq|>
	  <select name=employee_accno>|
	  .$form->select_option($form->{selectaccounts}, $form->{employee_accno}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employer pays').qq| x</th>
	  <td><input name=employerpays class="inputright" size=4 value=|.$form->format_amount(\%myconfig, $form->{employerpays}).qq|>
	  <select name=employer_accno>|
	  .$form->select_option($form->{selectaccounts}, $form->{employer_accno}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Exempt age <').qq|</th>
	  <td><input name=fromage class="inputright" size=4 value=|.$form->format_amount(\%myconfig, $form->{fromage}).qq|>
	  <b>&gt;</b>
	  <input name=toage class="inputright" size=4 value=|.$form->format_amount(\%myconfig, $form->{toage}).qq|>
	  <input name=agedob type=checkbox style=checkbox value=1 $agedob{1}>&nbsp;|.$locale->text('DOB').qq|</td>
        </tr>
	<tr height="5"></tr>
	<tr>
	  <td colspan=2>
	    <table>
	      <tr class=listheading>
	        <th class=listheading>|.$locale->text('Rate %').qq|</th>
		<th class=listheading>|.$locale->text('Amount').qq|</th>
		<th class=listheading>|.$locale->text('Above').qq|</th>
		<th class=listheading>|.$locale->text('Below').qq|</th>
	      </tr>
|;

  for $i (1 .. $form->{rate_rows}) {
    print qq|
	      <tr>
		<td><input name="rate_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"rate_$i"}).qq|></td>
		<td><input name="amount_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"amount_$i"}, $form->{precision}).qq|></td>
		<td><input name="above_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"above_$i"}, $form->{precision}).qq|></td>
		<td><input name="below_$i" class="inputright" size=11 value=|.$form->format_amount(\%myconfig, $form->{"below_$i"}, $form->{precision}).qq|></td>
	      </tr>
|;
  }

  print qq|
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
|;

  if ($form->{showbasedon}) {
    print qq|

  <tr>
    <td>
      <table>
        <tr valign=top>
	  <td>

	    <table>
	      <tr>
		<th>|.$locale->text('Based on').qq|</th>
	      <tr>
	      </tr>
		<td><select name="basedon">|
		.$form->select_option($form->{selectbasedon}, $form->{basedon}, 1).qq|</select></td>
	      </tr>
	    </table>
	  </td>
	  <td>
	    <table>
	      <tr>
		<th>|.$locale->text('Deduct').qq|</th>
		<th>|.$locale->text('Withholding').qq|</th>
		<th>|.$locale->text('%').qq|</th>
	      </tr>

|;

  for $i (1 .. $form->{deduct_rows}) {
    $checked = ($form->{"withholding_$i"}) ? "checked" : "";

    print qq|
	      <tr>
		<td><select name="deduct_$i">|
		.$form->select_option($form->{selectbasedon}, $form->{"deduct_$i"}, 1).qq|</select></td>
		<td align=center><input name="withholding_$i" type=checkbox class=checkbox value=1 $checked>
		<td><input name="percent_$i" class="inputright" size=10 value=|.$form->format_amount(\%myconfig, $form->{"percent_$i"}).qq|></td>
	      </tr>
      |;
  }
  
  print qq|
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
|;
  }

  print qq|
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

}



sub deduction_footer {

  $form->hide_form(qw(status id db path login callback));
  
  if ($form->{readonly}) {

    &islocked;

  } else {
    
    %button = ('Update' => { ndx => 1, key => 'U', value => $locale->text('Update') },
	       'Save' => { ndx => 3, key => 'S', value => $locale->text('Save') },
	       'Save as new' => { ndx => 7, key => 'N', value => $locale->text('Save as new') },
	       'Delete' => { ndx => 16, key => 'D', value => $locale->text('Delete') },
	      );

    %f = ();
    for ('Update', 'Save') { $f{$_} = 1 }
    
    if ($form->{id}) {
      if ($form->{status} eq 'orphaned') {
	$f{'Delete'} = 1;
      }
      $f{'Save as new'} = 1;
    }

    for (keys %button) { delete $button{$_} if ! $f{$_} }

    $form->print_button(\%button);
    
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


sub search_wage {

  HR->wages(\%myconfig, \%$form);
  
  $callback = "$form->{script}?action=search_wage";
  for (qw(db path login)) { $callback .= "&$_=$form->{$_}" } 
  
  @column_index = qw(description amount accno defer exempt);

  $form->helpref("wages", $myconfig{countrycode});
 
  $form->{callback} = $callback;
  $callback = $form->escape($form->{callback});

  $column_data{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_data{amount} = qq|<th class=listheading>|.$locale->text('Amount').qq|</th>|;
  $column_data{accno} = qq|<th class=listheading>|.$locale->text('Account').qq|</th>|;
  $column_data{defer} = qq|<th class=listheading>|.$locale->text('Defer').qq|</th>|;
  $column_data{exempt} = qq|<th class=listheading>|.$locale->text('Exempt').qq|</th>|;
  
  $form->{title} = $locale->text('Wages') . " / $form->{company}";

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

  for (@column_index) { print "$column_data{$_}\n" }
  
  print qq|
        </tr>
|;

  
  foreach $ref (@{ $form->{all_wage} }) {

    $column_data{amount} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{amount}, $form->{precision}, "&nbsp;")."</td>";
    $column_data{accno} = "<td>$ref->{accno}&nbsp;</td>";
    $column_data{defer} = "<td>$ref->{defer}&nbsp;</td>";

    $column_data{exempt} = ($ref->{exempt}) ? "<td>x</td>" : "<td></td>";
    
    $column_data{description} = "<td><a href=$form->{script}?action=edit&db=$form->{db}&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</a></td>";

    $i++; $i %= 2;
    print "
        <tr class=listrow$i>
";

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
        </tr>
|;

  }

  $i = 1;
  
  %button = ('Add Wage' => { ndx => 1, key => 'A', value => $locale->text('Add Wage') }
            );
  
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
<form method=post action=$form->{script}>
|;

  $form->hide_form(qw(db callback path login));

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


sub prepare_wage {
  
  HR->get_wage(\%myconfig, \%$form);

  $form->{selectaccounts} = "";
  for (@{ $form->{accounts} }) { $form->{selectaccounts} .= "$_->{accno}--$_->{description}\n" }

  $form->{accno} = qq|$form->{accno}--$form->{accno_description}|;
  $form->{defer} = qq|$form->{defer}--$form->{defer_description}|;

  if (! $form->{readonly}) {
    $form->{readonly} = 1 if $myconfig{acs} =~ /Add Wage/;
  }

  $form->helpref("wage", $myconfig{countrycode});
  
}


sub wage_header {

  $form->header;

  $checked{exempt} = ($form->{exempt}) ? "checked" : "";

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->hide_form(qw(helpref title precision));
  $form->hide_form(map { "select$_" } qw(accounts));

  print qq|
  
<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right nowrap>|.$locale->text('Description').qq| <font color=red>*</font></th>
	  <td><input name=description size=35 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Account').qq| <font color=red>*</font></th>
	  <td>
	  <select name=accno>|
	  .$form->select_option($form->{selectaccounts}, $form->{accno}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Defer Payout').qq|</th>
	  <td>
	  <select name=defer>|
	  .$form->select_option("\n".$form->{selectaccounts}, $form->{defer}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Amount').qq|</th>
	  <td><input name=amount class=inputright size=10 value=|.$form->format_amount(\%myconfig, $form->{amount}, $form->{precision}).qq|></td>
	</tr>
        <tr>
	  <th></th>
 	  <td><input name="exempt" type=checkbox class=checkbox value=1 $checked{exempt}> <b>|.$locale->text('Exempt').qq|</b></td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

}



sub wage_footer {

  $form->hide_form(qw(status id db path login callback));
  
  if ($form->{readonly}) {

    &islocked;

  } else {

    %button = (
	       'Save' => { ndx => 3, key => 'S', value => $locale->text('Save') },
	       'Save as new' => { ndx => 7, key => 'N', value => $locale->text('Save as new') },
	       'Delete' => { ndx => 16, key => 'D', value => $locale->text('Delete') },
	      );

    %f = ();
    for ('Update', 'Save') { $f{$_} = 1 }
    
    if ($form->{id}) {
      if ($form->{status} eq 'orphaned') {
	$f{'Delete'} = 1;
      }
      $f{'Save as new'} = 1;
    }

    for (keys %button) { delete $button{$_} if ! $f{$_} }

    $form->print_button(\%button);
    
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


sub update {

  if ($form->{db} eq 'absensi') {
    &update_absensi;
    &absensi;
    return;
  }

  &{ "update_$form->{db}" };
  &display_form;

}


sub save { &{ "save_$form->{db}" } };


sub update_deduction {

  # if rate or amount is blank remove row
  @flds = qw(rate amount above below);
  $count = 0;
  @f = ();
  for $i (1 .. $form->{rate_rows}) {
    for (qw(rate amount above below)) { $form->{"${_}_$i"} = $form->parse_amount(\%myconfig, $form->{"${_}_$i"}) }
    if ($form->{"rate_$i"} + $form->{"amount_$i"} + $form->{"above_$i"} + $form->{"below_$i"}) {
      push @f, {};
      $j = $#f;

      for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
      $count++;
    }
  }
  $form->redo_rows(\@flds, \@f, $count, $form->{rate_rows});
  $form->{rate_rows} = $count + 1;
  
  @flds = qw(deduct withholding percent);
  $count = 0;
  @f = ();
  for $i (1 .. $form->{deduct_rows}) {
    if ($form->{"deduct_$i"}) {
      $form->{"percent_$i"} = $form->parse_amount(\%myconfig, $form->{"percent_$i"});
      push @f, {};
      $j = $#f;

      for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
      $count++;
    }
  }
  $form->redo_rows(\@flds, \@f, $count, $form->{deduct_rows});
  $form->{deduct_rows} = $count + 1;

}


sub update_employee {

  # if rate or amount is blank remove row
  @flds = qw(deduction exempt maximum);
  $count = 0;
  @f = ();
  for $i (1 .. $form->{deduction_rows}) {
    for (qw(exempt maximum)) { $form->{"${_}_$i"} = $form->parse_amount(\%myconfig, $form->{"${_}_$i"}) }
    if ($form->{"deduction_$i"}) {
      push @f, {};
      $j = $#f;

      for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
      $count++;
    }
  }
  $form->redo_rows(\@flds, \@f, $count, $form->{deduction_rows});
  $form->{deduction_rows} = $count;


  @flds = qw(rate above);
  $count = 0;
  @f = ();
  for $i (1 .. $form->{payrate_rows}) {
    for (@flds) { $form->{"${_}_$i"} = $form->parse_amount(\%myconfig, $form->{"${_}_$i"}) }
    if ($form->{"rate_$i"}) {
      push @f, {};
      $j = $#f;

      for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
      $count++;
    }
  }
  $form->redo_rows(\@flds, \@f, $count, $form->{payrate_rows});
  $form->{payrate_rows} = $count;
  
  @flds = qw(wage);
  $count = 0;
  @f = ();
  for $i (1 .. $form->{wage_rows}) {
    if ($form->{"wage_$i"}) {
      push @f, {};
      $j = $#f;

      for (@flds) { $f[$j]->{$_} = $form->{"${_}_$i"} }
      $count++;
    }
  }
  $form->redo_rows(\@flds, \@f, $count, $form->{wage_rows});
  $form->{wage_rows} = $count;

  my $precision = (defined $form->{precision} && $form->{precision} =~ /^\d+$/)
    ? $form->{precision} : 2;

  $form->{commission_amount} = $form->format_amount(
    \%myconfig,
    $form->parse_amount(\%myconfig, $form->{commission_amount}),
    $precision,
    '0'
  );
  $form->{commission_deduction} = $form->format_amount(
    \%myconfig,
    $form->parse_amount(\%myconfig, $form->{commission_deduction}),
    $precision,
    '0'
  );

  HR->isadmin(\%myconfig, \%$form);

}
 

sub save_as_new {

  for (qw(id addressid)) { delete $form->{$_} }
  if ($form->{lock_employeenumber}) {
    delete $form->{employeenumber};
  }

  &save;

}


sub save_deduction {

  $form->isblank("description", $locale->text("Description missing!"));

  unless ($form->{"rate_1"} || $form->{"amount_1"}) {
    $form->isblank("rate_1", $locale->text("Rate missing!")) unless $form->{"amount_1"};
    $form->isblank("amount_1", $locale->text("Amount missing!"));
  }
  
  HR->save_deduction(\%myconfig, \%$form);
  $form->redirect($locale->text('Deduction saved!'));
  
}


sub delete_deduction {

  HR->delete_deduction(\%myconfig, \%$form);
  $form->redirect($locale->text('Deduction deleted!'));
  
}


sub save_wage {

  $form->isblank("description", $locale->text("Description missing!"));

  HR->save_wage(\%myconfig, \%$form);
  $form->redirect($locale->text('Wage saved!'));
  
}


sub delete_wage {

  HR->delete_wage(\%myconfig, \%$form);
  $form->redirect($locale->text('Wage deleted!'));
  
}


sub preview {

  $form->{format} = "pdf";
  $form->{media} = "screen";

  &print;

}

