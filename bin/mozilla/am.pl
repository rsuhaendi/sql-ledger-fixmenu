#=====================================================================
# SQL-Ledger
# Copyright (c) DWS Systems Inc.
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#======================================================================
#
# administration
#
#======================================================================


use SL::AM;
use SL::CA;
use SL::Form;
use SL::User;
use SL::RP;
use SL::GL;

require "$form->{path}/js.pl";


1;
# end of main

# this is for our long dates
# $locale->text('January')
# $locale->text('February')
# $locale->text('March')
# $locale->text('April')
# $locale->text('May ')
# $locale->text('June')
# $locale->text('July')
# $locale->text('August')
# $locale->text('September')
# $locale->text('October')
# $locale->text('November')
# $locale->text('December')

# this is for our short month
# $locale->text('Jan')
# $locale->text('Feb')
# $locale->text('Mar')
# $locale->text('Apr')
# $locale->text('May')
# $locale->text('Jun')
# $locale->text('Jul')
# $locale->text('Aug')
# $locale->text('Sep')
# $locale->text('Oct')
# $locale->text('Nov')
# $locale->text('Dec')


sub add { &{ "add_$form->{type}" } };
sub edit { &{ "edit_$form->{type}" } };
sub save { &{ "save_$form->{type}" } };
sub delete { &{ "delete_$form->{type}" } };


sub save_as_new {

  $form->{copydir} = $form->{id};

  for (qw(id oldIC_taxpart oldIC_taxservice)) { delete $form->{$_} }

  &save;

}


sub add_account {
  
  $form->{title} = $locale->text('Add Account');
  $form->{charttype} = "A";
  
  $form->{callback} = "$form->{script}?action=list_account&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &account_header;
  &form_footer;
  
}


sub edit_account {
  
  $form->{title} = $locale->text('Edit Account');
  
  $form->{accno} =~ s/\\'/'/g;
  $form->{accno} =~ s/\\\\/\\/g;
 
  AM->get_account(\%myconfig, \%$form);
  
  for (split(/:/, $form->{link})) { $form->{$_} = "checked" }

  &account_header;
  &form_footer;

}


sub account_header {

  my %checked;
  $checked{$form->{charttype}} = "checked";
  $checked{contra} = "checked" if $form->{contra};
  $checked{"$form->{category}_"} = "checked";
  $checked{closed} = "checked" if $form->{closed};

  $form->{oldIC_taxpart} = $form->{IC_taxpart};
  $form->{oldIC_taxservice} = $form->{IC_taxservice};
  
  for (qw(accno description)) { $form->{$_} = $form->quote($form->{$_}) }

  $form->{type} = "account";

  $form->helpref("account", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=account>
|;

  $form->hide_form(qw(id type oldIC_taxpart oldIC_taxservice));
  $form->hide_form(map { "${_}_accno_id" } qw(inventory income expense fxgainloss));

  print qq|
<table border=0 width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr valign=top>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Account Number').qq| <font color=red>*</font></th>
	  <td><input name=accno size=20 value="|.$form->quote($form->{accno}).qq|"></td>
          <td><input name=closed class=checkbox type=checkbox value=1 $checked{closed}>&nbsp;|.$locale->text('Closed').qq|</td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Description').qq|</th>
	  <td><input name=description size=40 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Account Type').qq| <font color=red>*</font></th>
	  <td>
	    <table>
	      <tr valign=top>
		<td><input name=category type=radio class=radio value=A $checked{A_}>&nbsp;|.$locale->text('Asset').qq|<br>
		<input name=category type=radio class=radio value=L $checked{L_}>&nbsp;|.$locale->text('Liability').qq|<br>
		<input name=category type=radio class=radio value=Q $checked{Q_}>&nbsp;|.$locale->text('Equity').qq|<br>
		<input name=category type=radio class=radio value=I $checked{I_}>&nbsp;|.$locale->text('Income').qq|<br>
		<input name=category type=radio class=radio value=E $checked{E_}>&nbsp;|.$locale->text('Expense')
		.qq|</td>
		<td>
		<input name=contra class=checkbox type=checkbox value=1 $checked{contra}>&nbsp;|.$locale->text('Contra').qq|
		</td>
		<td>
		<input name=charttype type=radio class=radio value="H" $checked{H}>&nbsp;|.$locale->text('Heading').qq|<br>
		<input name=charttype type=radio class=radio value="A" $checked{A}>&nbsp;|.$locale->text('Account')
		.qq|</td>
	      </tr>
	    </table>
	  </td>
	</tr>
|;


if ($form->{charttype} eq "A") {
  print qq|
	<tr>
	  <td colspan=2>
	    <table>
	      <tr>
		<th align=left>|.$locale->text('Is this a summary account to record').qq|</th>
		<td>
		<input name=AR class=checkbox type=checkbox value=AR $form->{AR}>&nbsp;|.$locale->text('AR')
		.qq|&nbsp;<input name=AP class=checkbox type=checkbox value=AP $form->{AP}>&nbsp;|.$locale->text('AP')
		.qq|&nbsp;<input name=IC class=checkbox type=checkbox value=IC $form->{IC}>&nbsp;|.$locale->text('Inventory')
		.qq|</td>
	      </tr>
	    </table>
	  </td>
	</tr>
	<tr>
	  <th colspan=2>|.$locale->text('Include in drop-down menus').qq|</th>
	</tr>
	<tr valign=top>
	  <td colspan=2>
	    <table width=100%>
	      <tr>
		<th align=left>|.$locale->text('AR').qq|</th>
		<th align=left>|.$locale->text('AP').qq|</th>
		<th align=left>|.$locale->text('Tracking Items').qq|</th>
		<th align=left>|.$locale->text('Non-tracking Items').qq|</th>
	      </tr>
	      <tr valign=top>
		<td>
		<input name=AR_amount class=checkbox type=checkbox value=AR_amount $form->{AR_amount}>&nbsp;|.$locale->text('Lineitem').qq|<br>
		<input name=AR_paid class=checkbox type=checkbox value=AR_paid $form->{AR_paid}>&nbsp;|.$locale->text('Payment').qq|<br>
		<input name=AR_discount class=checkbox type=checkbox value=AR_discount $form->{AR_discount}>&nbsp;|.$locale->text('Discount').qq|<br>
		<input name=AR_tax class=checkbox type=checkbox value=AR_tax $form->{AR_tax}>&nbsp;|.$locale->text('Tax') .qq|
		</td>
		<td>
		<input name=AP_amount class=checkbox type=checkbox value=AP_amount $form->{AP_amount}>&nbsp;|.$locale->text('Lineitem').qq|<br>
		<input name=AP_paid class=checkbox type=checkbox value=AP_paid $form->{AP_paid}>&nbsp;|.$locale->text('Payment').qq|<br>
		<input name=AP_discount class=checkbox type=checkbox value=AP_discount $form->{AP_discount}>&nbsp;|.$locale->text('Discount').qq|<br>
		<input name=AP_tax class=checkbox type=checkbox value=AP_tax $form->{AP_tax}>&nbsp;|.$locale->text('Tax') .qq|
		</td>
		<td>
		<input name=IC_sale class=checkbox type=checkbox value=IC_sale $form->{IC_sale}>&nbsp;|.$locale->text('Income').qq|<br>
		<input name=IC_cogs class=checkbox type=checkbox value=IC_cogs $form->{IC_cogs}>&nbsp;|.$locale->text('COGS').qq|<br>
		<input name=IC_taxpart class=checkbox type=checkbox value=IC_taxpart $form->{IC_taxpart}>&nbsp;|.$locale->text('Tax') .qq|
		</td>
		<td>
		<input name=IC_income class=checkbox type=checkbox value=IC_income $form->{IC_income}>&nbsp;|.$locale->text('Income').qq|<br>
		<input name=IC_expense class=checkbox type=checkbox value=IC_expense $form->{IC_expense}>&nbsp;|.$locale->text('Expense').qq|<br>
		<input name=IC_taxservice class=checkbox type=checkbox value=IC_taxservice $form->{IC_taxservice}>&nbsp;|.$locale->text('Tax') .qq|
		</td>
	      </tr>
	    </table>
	  </td>  
	</tr>  
|;
}

print qq|
        <tr>
	  <th align=right>|.$locale->text('GIFI').qq|</th>
	  <td><input name=gifi_accno size=9 value="|.$form->quote($form->{gifi_accno}).qq|"></td>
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


sub form_footer {

  $form->hide_form(qw(callback path login));

  my %button;
  
  if ($form->{id}) {
    $button{'Save'} = { ndx => 3, key => 'S', value => $locale->text('Save') };
    $button{'Save as new'} = { ndx => 7, key => 'N', value => $locale->text('Save as new') } if $form->{type} ne 'currency';
    
    if ($form->{orphaned}) {
      $button{'Delete'} = { ndx => 16, key => 'D', value => $locale->text('Delete') };
    }
  } else {
    $button{'Save'} = { ndx => 3, key => 'S', value => $locale->text('Save') };
  }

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

  
sub save_account {

  $form->isblank("accno", $locale->text('Account Number missing!'));
  $form->isblank("category", $locale->text('Account Type missing!'));
  
  # check for conflicting accounts
  if ($form->{AR} || $form->{AP} || $form->{IC}) {
    my $a = "";
    for (qw(AR AP IC)) { $a .= $form->{$_} }
    $form->error($locale->text('Cannot set account for more than one of AR, AP or IC')) if length $a > 2;

    for (qw(AR_amount AR_tax AR_paid AP_amount AP_tax AP_paid IC_taxpart IC_taxservice IC_sale IC_cogs IC_income IC_expense)) { $form->error("$form->{AR}$form->{AP}$form->{IC} ". $locale->text('account cannot be set to any other type of account')) if $form->{$_} }
  }

  foreach my $item (qw(AR AP)) {
    my $i = 0;
    for ("${item}_amount", "${item}_paid", "${item}_discount", "${item}_tax") { $i++ if $form->{$_} }
    $form->error($locale->text('Cannot set multiple options for')." $item") if $i > 1;
  }
  
  if (AM->save_account(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Account saved!'));
  } else {
    $form->error($locale->text('Cannot save account!'));
  }

}


sub list_account {

  CA->all_accounts(\%myconfig, \%$form);

  $form->{title} = $locale->text('Chart of Accounts') . " / $form->{company}";
  
  # construct callback
  my $callback = "$form->{script}?action=list_account&path=$form->{path}&login=$form->{login}";

  my %dropdown = ( AR => $locale->text('AR'),
                   AP => $locale->text('AP'),
                   AR_paid => $locale->text('AR Payment'),
                   AR_amount => $locale->text('AR Amount'),
                   AR_tax => $locale->text('Tax collected'),
                   AR_discount => $locale->text('Early Payment Discount given'),
                   AP_paid => $locale->text('AP Payment'),
                   AP_amount => $locale->text('AP Amount'),
                   AP_tax => $locale->text('Tax paid'),
                   AP_discount => $locale->text('Early Payment Discount received'),
                   IC => $locale->text('Inventory'),
                   IC_sale => $locale->text('Tracking Item Income'),
                   IC_income => $locale->text('Non-tracking Item Income'),
                   IC_cogs => $locale->text('COGS'),
                   IC_expense => $locale->text('Non-tracking Item Expense'),
                   IC_taxpart => $locale->text('Tracking Item Tax'),
                   IC_taxservice => $locale->text('Non-tracking Item Tax')
		 );

  my %category = ( A => $locale->text('Asset'),
                   L => $locale->text('Liability'),
                   Q => $locale->text('Equity'),
                   I => $locale->text('Income'),
                   E => $locale->text('Expense')
		 );
  my @column_index = qw(accno gifi_accno description category contra dropdown closed);

  my %column_data;
  
  $column_data{accno} = qq|<th class=listtop>|.$locale->text('Account').qq|</a></th>|;
  $column_data{gifi_accno} = qq|<th class=listtop>|.$locale->text('GIFI').qq|</a></th>|;
  $column_data{description} = qq|<th class=listtop>|.$locale->text('Description').qq|</a></th>|;
  $column_data{dropdown} = qq|<th class=listtop>|.$locale->text('Drop-down').qq|</a></th>|;
  $column_data{category} = qq|<th class=listtop>|.$locale->text('Type').qq|</a></th>|;
  $column_data{contra} = qq|<th width=1% class=listtop>|.$locale->text('Contra').qq|</a></th>|;
  $column_data{closed} = qq|<th width=1% class=listtop>|.$locale->text('Closed').qq|</a></th>|;

  $form->helpref("list_account", $myconfig{countrycode});
  
  $form->header;
  
  my $colspan = $#column_index + 1;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop colspan=$colspan>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height=5></tr>
  <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }
  
  print qq|
</tr>
|;

  # escape callback
  $callback = $form->escape($callback);
  
  foreach my $ref (@{ $form->{CA} }) {
    
    $ref->{dropdown} = join '<br>', map { $dropdown{$_} } split /:/, $ref->{link};

    my $gifi_accno = $form->escape($ref->{gifi_accno});
    
    if ($ref->{charttype} eq "H") {
      print qq|<tr class=listheading>|;

      $column_data{accno} = qq|<th><a class=listheading href=$form->{script}?action=edit_account&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{accno}</a></th>|;
      $column_data{gifi_accno} = qq|<th><a class=listheading href=$form->{script}?action=edit_gifi&accno=$gifi_accno&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{gifi_accno}</a>&nbsp;</th>|;
      $column_data{description} = qq|<th class=listheading>$ref->{description}&nbsp;</th>|;
      $column_data{dropdown} = qq|<th>&nbsp;</th>|;
      $column_data{category} = qq|<th class=listheading>$category{$ref->{category}}&nbsp;</th>|;
      $column_data{contra} = qq|<td>&nbsp;</td>|;
      $column_data{closed} = qq|<td>&nbsp;</td>|;

    } else {
      $i++; $i %= 2;
      print qq|
<tr valign=top class=listrow$i>|;
      $column_data{accno} = qq|<td><a href=$form->{script}?action=edit_account&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{accno}</a></td>|;
      $column_data{gifi_accno} = qq|<td><a href=$form->{script}?action=edit_gifi&accno=$ref->{gifi_accno}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{gifi_accno}</a>&nbsp;</td>|;
      $column_data{description} = qq|<td>$ref->{description}&nbsp;</td>|;
      $column_data{dropdown} = qq|<td>$ref->{dropdown}&nbsp;</td>|;
      $column_data{category} = qq|<td>$category{$ref->{category}}&nbsp;</td>|;
      
      $ref->{contra} = ($ref->{contra}) ? '*' : '&nbsp;';
      $column_data{contra} = qq|<td align=center>$ref->{contra}</td>|;
      $ref->{closed} = ($ref->{closed}) ? '*' : '&nbsp;';
      $column_data{closed} = qq|<td align=center>$ref->{closed}</td>|;
    }

    for (@column_index) { print "$column_data{$_}\n" }
    
    print "</tr>\n";
  }
  
  print qq|
  <tr><td colspan=$colspan><hr size=3 noshade></td></tr>
</table>

</body>
</html>
|;

}


sub delete_account {

  $form->{title} = $locale->text('Delete Account');

  for (qw(inventory_accno_id income_accno_id expense_accno_id fxgainloss_accno_id)) {
    if ($form->{id} == $form->{$_}) {
      $form->error($locale->text('Cannot delete default account!'));
    }
  }

  if (AM->delete_account(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Account deleted!'));
  } else {
    $form->error($locale->text('Cannot delete account!'));
  }

}


sub list_gifi {

  @{ $form->{fields} } = qw(accno description);
  $form->{table} = "gifi";
  
  AM->gifi_accounts(\%myconfig, \%$form);

  $form->{title} = $locale->text('GIFI') . " / $form->{company}";
  
  # construct callback
  my $callback = "$form->{script}?action=list_gifi&path=$form->{path}&login=$form->{login}";

  my @column_index = qw(accno description);

  my %column_data;
  
  $column_data{accno} = qq|<th class=listheading>|.$locale->text('GIFI').qq|</a></th>|;
  $column_data{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</a></th>|;

  $form->helpref("list_gifi", $myconfig{countrycode});
  
  $form->header;

  my $colspan = $#column_index + 1;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop colspan=$colspan>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }
  
  print qq|
</tr>
|;

  # escape callback
  $callback = $form->escape($callback);
  
  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
<tr valign=top class=listrow$i>|;
    
    my $accno = $form->escape($ref->{accno});
    $column_data{accno} = qq|<td><a href=$form->{script}?action=edit_gifi&coa=1&accno=$accno&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{accno}</td>|;
    $column_data{description} = qq|<td>$ref->{description}&nbsp;</td>|;
    
    for (@column_index) { print "$column_data{$_}\n" }
    
    print "</tr>\n";
  }
  
  print qq|
  <tr>
    <td colspan=$colspan><hr size=3 noshade></td>
  </tr>
</table>

</body>
</html>
|;
  
}


sub add_gifi {
  
  $form->{title} = $locale->text('Add GIFI');
  
  # construct callback
  $form->{callback} = "$form->{script}?action=list_gifi&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  $form->{coa} = 1;
  
  &gifi_header;
  &gifi_footer;
  
}


sub edit_gifi {
  
  $form->{title} = $locale->text('Edit GIFI');

  $accno = $form->{accno};

  AM->get_gifi(\%myconfig, \%$form);

  if ($form->{accno}) {
    &gifi_header;
    &gifi_footer;
  } else {
    $form->{accno} = $accno;
    add_gifi;
  }
  
}


sub gifi_header {

  for (qw(accno description)) { $form->{$_} = $form->quote($form->{$_}) }

  $form->helpref("gifi", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=id value="$form->{accno}">
<input type=hidden name=type value=gifi>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('GIFI').qq|</th>
	  <td><input name=accno size=20 value="|.$form->quote($form->{accno}).qq|"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Description').qq|</th>
	  <td><input name=description size=60 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub gifi_footer {

  $form->hide_form(qw(callback path login));
  
  my %button;
  
  $button{'Save'} = { ndx => 3, key => 'S', value => $locale->text('Save') };
  
  if ($form->{accno}) {
    if ($form->{orphaned}) {
      $button{'Delete'} = { ndx => 16, key => 'D', value => $locale->text('Delete') };
    }
  }
    
  if ($form->{coa}) {
    $button{'Copy to COA'} = { ndx => 7, key => 'C', value => $locale->text('Copy to COA') };
  }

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


sub save_gifi {

  $form->isblank("accno", $locale->text('GIFI missing!'));
  AM->save_gifi(\%myconfig, \%$form);
  $form->redirect($locale->text('GIFI saved!'));

}


sub copy_to_coa {

  $form->isblank("accno", $locale->text('GIFI missing!'));

  AM->save_gifi(\%myconfig, \%$form);

  delete $form->{id};
  $form->{gifi_accno} = $form->{accno};
  
  $form->{title} = "Add";
  $form->{charttype} = "A";
  
  &account_header;
  &form_footer;
  
}


sub delete_gifi {

  AM->delete_gifi(\%myconfig, \%$form);
  $form->redirect($locale->text('GIFI deleted!'));

}


sub add_department {

  $form->{title} = $locale->text('Add Department');
  $form->{role} = "P";
  
  $form->{callback} = "$form->{script}?action=add_department&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &department_header;
  &form_footer;

}


sub edit_department {

  $form->{title} = $locale->text('Edit Department');

  AM->get_department(\%myconfig, \%$form);

  &department_header;
  &form_footer;

}


sub list_department {

  AM->departments(\%myconfig, \%$form);

  $form->{callback} = "$form->{script}?action=list_department";
  
  for (qw(path login)) { $form->{callback} .= "&$_=$form->{$_}" }

  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Departments') . " / $form->{company}";

  my @column_index = qw(description cost profit up down);

  my %column_data;
  
  $column_data{description} = qq|<th width=90% class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_data{cost} = qq|<th class=listheading nowrap>|.$locale->text('Cost Center').qq|</th>|;
  $column_data{profit} = qq|<th class=listheading nowrap>|.$locale->text('Profit Center').qq|</th>|;
  $column_data{up} = qq|<th class=listheading>&nbsp;</th>|;
  $column_data{down} = qq|<th class=listheading>&nbsp;</th>|;

  $form->helpref("list_department", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  my $costcenter;
  my $profitcenter;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $costcenter = ($ref->{role} eq "C") ? "*" : "&nbsp;";
   $profitcenter = ($ref->{role} eq "P") ? "*" : "&nbsp;";
   
   $column_data{description} = qq|<td><a href=$form->{script}?action=edit_department&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</td>|;
   $column_data{cost} = qq|<td align=center>$costcenter</td>|;
   $column_data{profit} = qq|<td align=center>$profitcenter</td>|;
   $column_data{up} = qq|<td><a href=$form->{script}?action=move&db=department&fld=id&id=$ref->{id}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   $column_data{down} = qq|<td><a href=$form->{script}?action=move&db=department&fld=id&id=$ref->{id}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;

   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "department";
  
  $form->hide_form(qw(type callback path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Department').qq|">|;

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


sub department_header {

  $form->{description} = $form->quote($form->{description});

  my $rows;
  my $description;
  
  if (($rows = $form->numtextrows($form->{description}, 60)) > 1) {
    $description = qq|<textarea name="description" rows=$rows cols=60 wrap=soft>$form->{description}</textarea>|;
  } else {
    $description = qq|<input name=description size=60 value="|.$form->quote($form->{description}).qq|">|;
  }

  my %checked;
  
  $checked{C} = "checked" if $form->{role} eq "C";
  $checked{P} = "checked" if $form->{role} eq "P";
  
  $form->helpref("department", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=id value=$form->{id}>
<input type=hidden name=type value=department>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <th align=right>|.$locale->text('Description').qq|</th>
    <td>$description</td>
  </tr>
  <tr>
    <td></td>
    <td><input type=radio class=radio name=role value="C" $checked{C}> |.$locale->text('Cost Center').qq|
        <input type=radio class=radio name=role value="P" $checked{P}> |.$locale->text('Profit Center').qq|
    </td>
  </tr>
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub save_department {

  $form->isblank("description", $locale->text('Description missing!'));
  AM->save_department(\%myconfig, \%$form);
  $form->redirect($locale->text('Department saved!'));

}


sub delete_department {

  AM->delete_department(\%myconfig, \%$form);
  $form->redirect($locale->text('Department deleted!'));

}


sub add_business {

  $form->{title} = $locale->text('Add Business');
  
  $form->{callback} = "$form->{script}?action=add_business&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &business_header;
  &form_footer;

}


sub edit_business {

  $form->{title} = $locale->text('Edit Business');

  AM->get_business(\%myconfig, \%$form);

  &business_header;

  $form->{orphaned} = 1;
  &form_footer;

}


sub list_business {

  AM->business(\%myconfig, \%$form);

  $form->{callback} = "$form->{script}?action=list_business";
  
  for (qw(path login)) { $form->{callback} .= "&$_=$form->{$_}" }

  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Type of Business') . " / $form->{company}";

  my @column_index = qw(description discount up down);

  my %column_data;
  
  $column_data{description} = qq|<th width=90% class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_data{discount} = qq|<th class=listheading>|.$locale->text('Discount').qq| %</th>|;
  $column_data{up} = qq|<th class=listheading>&nbsp;</th>|;
  $column_data{down} = qq|<th class=listheading>&nbsp;</th>|;
   
  $form->helpref("list_business", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  my $discount;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $discount = $form->format_amount(\%myconfig, $ref->{discount} * 100, $form->{precision}, "&nbsp");
   
   $column_data{description} = qq|<td><a href=$form->{script}?action=edit_business&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</td>|;
   $column_data{discount} = qq|<td align=right>$discount</td>|;
   $column_data{up} = qq|<td><a href=$form->{script}?action=move&db=business&fld=id&id=$ref->{id}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   $column_data{down} = qq|<td><a href=$form->{script}?action=move&db=business&fld=id&id=$ref->{id}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;

   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "business";
  
  $form->hide_form(qw(type callback path login));

  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Business').qq|">|;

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


sub business_header {

  $form->{description} = $form->quote($form->{description});
  $form->{discount} = $form->format_amount(\%myconfig, $form->{discount} * 100);

  $form->helpref("business", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=id value=$form->{id}>
<input type=hidden name=type value=business>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Type of Business').qq|</th>
	  <td><input name=description size=30 value="|.$form->quote($form->{description}).qq|"></td>
	<tr>
	<tr>
	  <th align=right>|.$locale->text('Discount').qq| %</th>
	  <td><input name=discount class="inputright" size=5 value=$form->{discount}></td>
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


sub save_business {

  $form->isblank("description", $locale->text('Description missing!'));
  AM->save_business(\%myconfig, \%$form);
  $form->redirect($locale->text('Business saved!'));

}


sub delete_business {

  AM->delete_business(\%myconfig, \%$form);
  $form->redirect($locale->text('Business deleted!'));

}



sub add_payment_method {

  $form->{title} = $locale->text('Add Payment Method');
  
  $form->{callback} = "$form->{script}?action=add_payment_method&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  $form->{roundchange} = 0;
  &paymentmethod_header;
  &form_footer;

}


sub edit_paymentmethod {

  $form->{title} = $locale->text('Edit Payment Method');

  AM->get_paymentmethod(\%myconfig, \%$form);

  &paymentmethod_header;

  $form->{orphaned} = 1;
  &form_footer;

}


sub list_paymentmethod {

  AM->paymentmethod(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_paymentmethod&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";

  $form->sort_order();
  
  $form->{callback} = "$form->{script}?action=list_paymentmethod&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Method of Payment');

  my @column_index = qw(rn description fee roundchange up down);

  my %column_data;
  
  $column_data{rn} = qq|<th><a class=listheading href=$href&sort=rn>|.$locale->text('No.').qq|</a></th>|;
  $column_data{description} = qq|<th width=99%><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;
  $column_data{fee} = qq|<th class=listheading>|.$locale->text('Fee').qq|</th>|;
  $column_data{roundchange} = qq|<th class=listheading>|.$locale->text('Round').qq|</th>|;
  $column_data{up} = qq|<th class=listheading>&nbsp;</th>|;
  $column_data{down} = qq|<th class=listheading>&nbsp;</th>|;
  
  $form->helpref("list_paymentmethod", $myconfig{countrycode});
  
  $form->{title} .= " / $form->{company}";

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  my $fee;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $fee = $form->format_amount(\%myconfig, $ref->{fee}, $form->{precision}, "&nbsp");
   $roundchange = $form->format_amount(\%myconfig, $ref->{roundchange}, $form->{precision}, "&nbsp");
   
   $column_data{rn} = qq|<td align=right>$ref->{rn}</td>|;
   $column_data{description} = qq|<td><a href=$form->{script}?action=edit_paymentmethod&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</td>|;
   $column_data{fee} = qq|<td align=right>$fee</td>|;
   $column_data{roundchange} = qq|<td align=right>$roundchange</td>|;
   $column_data{up} = qq|<td><a href=$form->{script}?action=move&db=paymentmethod&fld=id&id=$ref->{id}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   $column_data{down} = qq|<td><a href=$form->{script}?action=move&db=paymentmethod&fld=id&id=$ref->{id}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;
  
   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "paymentmethod";
  
  $form->hide_form(qw(type callback path login));

  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Payment Method').qq|">|;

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


sub paymentmethod_header {

  $form->{description} = $form->quote($form->{description});
  $form->{fee} = $form->format_amount(\%myconfig, $form->{fee}, $form->{precision});
  
  $roundchange{$form->{roundchange}} = "checked";

  $form->helpref("paymentmethod", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=id value=$form->{id}>
<input type=hidden name=type value=paymentmethod>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Payment Method').qq|</th>
	  <td><input name=description size=30 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Round').qq|</th>
	  <td>
	    <input name=roundchange type=radio class=radio value="0" $roundchange{0}>0
	    <input name=roundchange type=radio class=radio value="0.05" $roundchange{0.05}>|.$form->format_amount(\%myconfig, 0.05, $form->{precision}).qq|
	    <input name=roundchange type=radio class=radio value="0.1" $roundchange{0.1}>|.$form->format_amount(\%myconfig, 0.10, $form->{precision}).qq|
	    <input name=roundchange type=radio class=radio value="0.2" $roundchange{0.2}>|.$form->format_amount(\%myconfig, 0.20, $form->{precision}).qq|
	    <input name=roundchange type=radio class=radio value="0.25" $roundchange{0.25}>|.$form->format_amount(\%myconfig, 0.25, $form->{precision}).qq|
	    <input name=roundchange type=radio class=radio value="0.5" $roundchange{0.5}>|.$form->format_amount(\%myconfig, 0.50, $form->{precision}).qq|
	    <input name=roundchange type=radio class=radio value="1" $roundchange{1}>|.$form->format_amount(\%myconfig, 1.00, $form->{precision}).qq|
	  </td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Fee').qq|</th>
	  <td><input name=fee class="inputright" size=12 value=$form->{fee}></td>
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


sub save_paymentmethod {

  $form->isblank("description", $locale->text('Description missing!'));
  AM->save_paymentmethod(\%myconfig, \%$form);
  $form->redirect($locale->text('Payment Method saved!'));

}


sub delete_paymentmethod {

  AM->delete_paymentmethod(\%myconfig, \%$form);
  $form->redirect($locale->text('Payment Method deleted!'));

}


sub add_sic {

  $form->{title} = $locale->text('Add SIC');
  
  $form->{callback} = "$form->{script}?action=add_sic&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &sic_header;
  &form_footer;

}


sub edit_sic {

  $form->{title} = $locale->text('Edit SIC');

  $form->{code} =~ s/\\'/'/g;
  $form->{code} =~ s/\\\\/\\/g;
  
  AM->get_sic(\%myconfig, \%$form);
  $form->{id} = $form->{code};

  &sic_header;

  $form->{orphaned} = 1;
  &form_footer;

}


sub list_sic {

  AM->sic(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_sic&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  $form->sort_order();

  $form->{callback} = "$form->{script}?action=list_sic&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Standard Industrial Codes');

  my @column_index = $form->sort_columns(qw(code description));

  my %column_data;
  
  $column_data{code} = qq|<th><a class=listheading href=$href&sort=code>|.$locale->text('Code').qq|</a></th>|;
  $column_data{description} = qq|<th><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;

  $form->helpref("list_sic", $myconfig{countrycode});
  
  $form->{title} .= " / $form->{company}";

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    if ($ref->{sictype} eq 'H') {
      print qq|
        <tr valign=top class=listheading>
|;
      $column_data{code} = qq|<th><a href=$form->{script}?action=edit_sic&code=$ref->{code}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{code}</th>|;
      $column_data{description} = qq|<th>$ref->{description}</th>|;
     
    } else {
      print qq|
        <tr valign=top class=listrow$i>
|;

      $column_data{code} = qq|<td><a href=$form->{script}?action=edit_sic&code=$ref->{code}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{code}</td>|;
      $column_data{description} = qq|<td>$ref->{description}</td>|;

   }
    
   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "sic";
  
  $form->hide_form(qw(type callback path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add SIC').qq|">|;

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


sub sic_header {

  for (qw(code description)) { $form->{$_} = $form->quote($form->{$_}) }

  my %checked;
  $checked{H} = ($form->{sictype} eq 'H') ? "checked" : "";

  $form->helpref("sic", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=sic>
<input type=hidden name=id value="$form->{code}">

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <th align=right>|.$locale->text('Code').qq|</th>
    <td><input name=code size=10 value="|.$form->quote($form->{code}).qq|"></td>
  </tr>
  <tr>
    <td></td>
    <th align=left><input name=sictype class=checkbox type=checkbox value="H" $checked{H}> |.$locale->text('Heading').qq|</th>
  </tr>
  <tr>
    <th align=right>|.$locale->text('Description').qq|</th>
    <td><input name=description size=60 value="|.$form->quote($form->{description}).qq|"></td>
  </tr>
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub save_sic {

  $form->isblank("code", $locale->text('Code missing!'));
  $form->isblank("description", $locale->text('Description missing!'));
  AM->save_sic(\%myconfig, \%$form);
  $form->redirect($locale->text('SIC saved!'));

}


sub delete_sic {

  AM->delete_sic(\%myconfig, \%$form);
  $form->redirect($locale->text('SIC deleted!'));

}


sub add_language {

  $form->{title} = $locale->text('Add Language');
  
  $form->{callback} = "$form->{script}?action=add_language&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &language_header;
  &form_footer;

}


sub edit_language {

  $form->{title} = $locale->text('Edit Language');

  $form->{code} =~ s/\\'/'/g;
  $form->{code} =~ s/\\\\/\\/g;
  
  AM->get_language(\%myconfig, \%$form);
  $form->{id} = $form->{code};

  &language_header;

  $form->{orphaned} = 1;
  &form_footer;

}


sub list_language {

  AM->language(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_language&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  $form->sort_order();

  $form->{callback} = "$form->{script}?action=list_language&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Languages') . " / $form->{company}";

  my @column_index = $form->sort_columns(qw(code description));

  my %column_data;
  
  $column_data{code} = qq|<th><a class=listheading href=$href&sort=code>|.$locale->text('Code').qq|</a></th>|;
  $column_data{description} = qq|<th><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;

  $form->helpref("list_language", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;

    print qq|
        <tr valign=top class=listrow$i>
|;

    $column_data{code} = qq|<td><a href=$form->{script}?action=edit_language&code=$ref->{code}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{code}</td>|;
    $column_data{description} = qq|<td>$ref->{description}</td>|;
    
   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "language";

  $form->hide_form(qw(type callback path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Language').qq|">|;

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


sub language_header {

  for (qw(code description)) { $form->{$_} = $form->quote($form->{$_}) }

  $form->helpref("language", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=language>
<input type=hidden name=id value="$form->{code}">

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <th align=right>|.$locale->text('Code').qq|</th>
    <td><input name=code size=10 value="$form->{code}"></td>
  </tr>
  <tr>
    <th align=right>|.$locale->text('Description').qq|</th>
    <td><input name=description size=60 value="|.$form->quote($form->{description}).qq|"></td>
  </tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub save_language {

  $form->isblank("code", $locale->text('Code missing!'));
  $form->isblank("description", $locale->text('Description missing!'));

  $form->{code} =~ s/(\.\.|\*)//g;

  AM->save_language(\%myconfig, \%$form);

  $targetdir = "$templates/$myconfig{templates}/$form->{code}";
  $basedir = "$myconfig{templates}";
  $basedir = "$myconfig{templates}/$form->{copydir}" if $form->{copydir};
  $basedir = "$templates/$basedir";

  umask(002);

  if (mkdir "$targetdir", oct("771")) {
    unless (-d "$basedir") {
      $basedir = "$templates/$myconfig{templates}";
    }

    opendir TEMPLATEDIR, "$basedir" or $form->error("$basedir : $!");

    @templates = grep !/^\.\.?$/, readdir TEMPLATEDIR;
    closedir TEMPLATEDIR;

    umask(007);

    for (@templates) {
      if (-f "$basedir/$_") {
        open(TEMP, "$basedir/$_") or $form->error("$basedir/$_ : $!");

        unless (-f "$targetdir/$_") {
          open(NEW, ">$targetdir/$_") or $form->error("$targetdir/$_ : $!");

          while ($line = <TEMP>) {
            print NEW $line;
          }
          close(NEW);
        }

        close(TEMP);
      }
    }
  } else {
    $form->error($locale->text('Unable to create directory: ')."$targetdir");
  }

  unless ($form->{copydir}) {
    if ($form->{id} && ($form->{id} ne $form->{code})) {
      # remove old directory
      $dir = "$templates/$myconfig{templates}/$form->{id}";
      unlink <$dir/*>;
      rmdir "$dir";
    }
  }

  $form->redirect($locale->text('Language saved!'));

}


sub delete_language {

  $form->{title} = $locale->text('Confirm!');

  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>
|;

  for (qw(action nextsub)) { delete $form->{$_} }
  
  $form->hide_form;

  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Are you sure you want to delete language: ').qq| $form->{code}</h4>

<input type=hidden name=action value=continue>
<input type=hidden name=nextsub value=yes_delete_language>
<input name=action class=submit type=submit value="|.$locale->text('Continue').qq|">
</form>

</body>
</html>
|;

}


sub yes_delete_language {
 
  # check if template dir is used by another dataset
  open(FH, "$memberfile") or $form->error("$memberfile : $!\n");
  @member = <FH>;
  close(FH);

  %templates = ();

  while (@member) {
    $_ = shift @member;
    if (/^\[admin\@(.*)\]/) {
      do {
        if (/^templates=(.*)/) {
          $templates{$1}++;
        }
        $_ = shift @member;
      } until /^\s/;
    }
  }

  AM->delete_language(\%myconfig, \%$form);

  unless ($templates{$myconfig{templates}} > 1) {
    # delete templates
    $dir = "$templates/$myconfig{templates}/$form->{code}";
    if (-d $dir) {
      unlink <$dir/*>;
      rmdir "$dir";
    }
  }
  $form->redirect($locale->text('Language deleted!'));

}


sub list_mimetypes {

  AM->mimetypes(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_mimetypes&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  $form->sort_order();

  $form->{callback} = "$form->{script}?action=list_mimetypes&direction=$form->{direction}&oldsort=$form->{oldsort}&path=$form->{path}&login=$form->{login}";
  
  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Mimetypes') . " / $form->{company}";

  my @column_index = $form->sort_columns(qw(extension contenttype));

  my %column_data;
  
  $column_data{extension} = qq|<th><a class=listheading href=$href&sort=extension>|.$locale->text('Extension').qq|</a></th>|;
  $column_data{contenttype} = qq|<th><a class=listheading href=$href&sort=contenttype>|.$locale->text('Content-Type').qq|</a></th>|;

  $form->helpref("list_mimetypes", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;

    print qq|
        <tr valign=top class=listrow$i>
|;

    $column_data{extension} = qq|<td><a href=$form->{script}?action=edit_mimetype&extension=$ref->{extension}&contenttype=$ref->{contenttype}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{extension}</td>|;
    $column_data{contenttype} = qq|<td>$ref->{contenttype}</td>|;
    
   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "mimetype";

  $form->hide_form(qw(type callback path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Mimetype').qq|">|;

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


sub edit_mimetype {

  $form->{title} = $locale->text('Edit Mimetype');

  &mimetype_header;

}


sub add_mimetype {

  $form->{title} = $locale->text('Add Mimetype');
  
  $form->{callback} = "$form->{script}?action=add_mimetype&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &mimetype_header;

}


sub mimetype_header {

  $form->helpref("mimetype", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=mimetype>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <th align=right>|.$locale->text('Extension').qq|</th>
    <td><input name=extension size=10 value="$form->{extension}"></td>
  </tr>
  <tr>
    <th align=right>|.$locale->text('Content-Type').qq|</th>
    <td><input name=contenttype size=60 value="|.$form->quote($form->{contenttype}).qq|"></td>
  </tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>

|;

  $form->hide_form(qw(callback path login));

  my %button;
 
  $button{'Save'} = { ndx => 3, key => 'S', value => $locale->text('Save') };
  
  if ($form->{extension}) {
    $button{'Delete'} = { ndx => 16, key => 'D', value => $locale->text('Delete') };
  }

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


sub save_mimetype {

  $form->isblank("extension", $locale->text('Extension missing!'));
  $form->isblank("contenttype", $locale->text('Content-Type missing!'));

  AM->save_mimetype(\%myconfig, \%$form);

  $form->redirect($locale->text('Mimetype saved!'));

}


sub delete_mimetype {
  
  AM->delete_mimetype(\%myconfig, \%$form);

  $form->redirect($locale->text('Mimetype deleted!'));

}


sub display_stylesheet {
  
  $form->{file} = "css/$myconfig{stylesheet}";
  &display_form;
  
}


sub list_templates {

  AM->language(\%myconfig, \%$form);

  if (! @{ $form->{ALL} }) {
    $form->{file} = "$templates/$form->{file}";
    &display_form;
    exit;
  }

  unshift @{ $form->{ALL} }, { code => '.', description => $locale->text('Default Template') };
  
  my $href = "$form->{script}?action=list_templates&direction=$form->{direction}&oldsort=$form->{oldsort}&file=$form->{file}&path=$form->{path}&login=$form->{login}";
  
  $form->sort_order();

  $form->{file} =~ s/$myconfig{templates}\///;
  $form->{title} = "$form->{file} / $form->{company}";

  my @column_index = $form->sort_columns(qw(code description));

  my %column_data;
  
  $column_data{code} = qq|<th><a class=listheading href=$href&sort=code>|.$locale->text('Code').qq|</a></th>|;
  $column_data{description} = qq|<th><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;

  $form->helpref("list_templates", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;

    print qq|
        <tr valign=top class=listrow$i>
|;

    $column_data{code} = qq|<td><a href=$form->{script}?action=display_form&file=$templates/$myconfig{templates}/$ref->{code}/$form->{file}&path=$form->{path}&login=$form->{login}>$ref->{code}</td>|;
    $column_data{description} = qq|<td>$ref->{description}</td>|;
    
   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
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


sub display_form {

  $form->{callback} = qq|$form->{script}?action=display_form&file=$form->{file}&path=$form->{path}&login=$form->{login}| unless $form->{callback};
  my $callback = $form->escape($form->{callback});
  
  $form->{file} =~ s/^(.:)*?\/|\.\.\/|\.\///g; 
  $form->{file} =~ s/^\/*//g;
  $form->{file} =~ s/$userspath//;
  $form->{file} =~ s/$memberfile//;

  @f = split /\//, $form->{file};
  $file = pop @f;
  $basedir = join '/', @f;

  AM->load_template(\%$form);

  $form->{title} = $form->{file};

  $form->{body} =~ s/<%include\s+?(\S+)?\s+?(\S+)?%>/$1 <%include $2%>/g;
  $form->{body} =~ s/<%include\s+?(\S+)?%>/<a href=$form->{script}\?action=display_form&file=$basedir\/$1&path=$form->{path}&login=$form->{login}&callback=$callback>$1<\/a>/g;

  $form->{body} =~ s/<%templates%>/$templates\/$myconfig{templates}/g;
  $form->{body} =~ s/<%language_code%>/$form->{language_code}/g;
  $form->{body} =~ s/<%if .*?%>|<%foreach .*?%>|<%end .*?%>//g;

  if ($form->{file} =~ /\.txt$/) {
    $str = $form->{body};
    while ($str) {
      $lpos = index $str, '<%';
      $rpos = index $str, '%>';
      $pos = $rpos + 2;

      $tmpstr = substr $str, $lpos, $rpos - $lpos + 2;
      
      if ($tmpstr =~ /(align|width|offset)=/) {
	$var = substr $tmpstr, 2;
	$var =~ s/\s.*//;
	$form->{temp} = $var;
	$tmpstr =~ s/$var/temp/;
	$tmpstr = $form->format_line($tmpstr);
	
	$form->{body} =~ s/<%((.*?) (align|width|offset)=.*?)%>/$tmpstr/;
      }
      $str = substr $str, $pos;
    }
  }
  
  $form->{body} =~ s/<%(.*?)%>/$1/g;

  if ($form->{file} !~ /\.(html|xml)$/) {
    $form->{body} = "<pre>\n$form->{body}\n</pre>";
  }
  
  $form->{edit} = 1;
  
  if ($form->{file} =~ /\/help\//) {
    $form->{edit} = $form->{admin};
  }
    
  $form->helpref("display_form", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
</table>

$form->{body}
|;

  $extension = $form->{file};
  $extension =~ s/.*?\.//;

  print qq|
<form method=post action=$form->{script}>
|;

  $form->{type} = "template";

  $form->hide_form(qw(file type path login callback));
  
  print qq|
<p>
<input name=action type=submit class=submit value="|.$locale->text('Edit').qq|">| if $form->{edit};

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


sub edit_template {

  AM->load_template(\%$form);

  $form->{title} = $form->{file};
  # convert &nbsp to &amp;nbsp;
  $form->{body} =~ s/&nbsp;/&amp;nbsp;/gi;
  
  $form->{callback} = "$form->{script}?action=display_form&file=$form->{file}&path=$form->{path}&login=$form->{login}" unless $form->{callback};
  
  $form->helpref("edit_form", $myconfig{countrycode});
  
  $form->header;
  
  $form->{type} = "template";
  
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

<textarea name=body rows=45 cols=80>
$form->{body}</textarea>

    </td>
  </tr>
</table>

<br>
<input type=submit class=submit name=action value="|.$locale->text('Save').qq|">
|;

  $form->hide_form(qw(file type path login callback));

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


sub save_template {

  AM->save_template(\%$form);
  $form->redirect($locale->text('Template saved!'));
  
}


sub taxes {
  
  # get tax account numbers
  AM->taxes(\%myconfig, \%$form);

  my $i = 0;
  foreach my $ref (@{ $form->{taxrates} }) {
    $i++;
    $form->{"taxrate_$i"} = $ref->{rate};
    $form->{"taxdescription_$i"} = $ref->{description};
    
    for (qw(accno taxnumber validto closed)) { $form->{"${_}_$i"} = $ref->{$_} }
    $form->{taxaccounts} .= "$ref->{id}_$i ";
  }
  chop $form->{taxaccounts};
  
  &display_taxes;

}


sub display_taxes {
  
  $form->{title} = $locale->text('Taxes') . " / $form->{company}";
  
  $form->{type} = "taxes";

  $form->helpref("display_taxes", $myconfig{countrycode});
  
  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th>|.$locale->text('Account').qq|</th>
	  <th>|.$locale->text('Description').qq|</th>
	  <th>|.$locale->text('Closed').qq|</th>
	  <th>|.$locale->text('Rate').qq| (%)</th>
	  <th>|.$locale->text('Number').qq|</th>
	  <th>|.$locale->text('Valid To').qq|</th>
	</tr>
|;

  my $sametax;
  
  for (split(/ /, $form->{taxaccounts})) {
    
    my ($id, $i) = split /_/, $_;

    $form->{"taxrate_$i"} = $form->format_amount(\%myconfig, $form->{"taxrate_$i"}, undef, 0);
    
    $form->hide_form(map { "${_}_$i" } qw(taxdescription accno));
    
    print qq|
	<tr>|;

    if ($form->{"accno_$i"} eq $sametax) {
      print qq|
	  <th></th>
	  <th></th>
	  <th></th>|;
    } else {
      print qq|<th align=left>$form->{"accno_$i"}</th>|;
      print qq|<th align=left>$form->{"taxdescription_$i"}</th>|;

      $closed = ($form->{"closed_$i"}) ? "checked" : "";
      print qq|<td><input name="closed_$id" type=checkbox value=1 $closed></td>|;
    }
    
    print qq|
	  <td><input name="taxrate_$i" class="inputright" size=6 value=$form->{"taxrate_$i"}></td>
	  <td><input name="taxnumber_$i" value="$form->{"taxnumber_$i"}"></td>
	  <td><input name="validto_$i" size=11 class=date value="$form->{"validto_$i"}" title="$myconfig{dateformat}">|.&js_calendar("main", "validto_$i").qq|</td>
	</tr>
|;
    $sametax = $form->{"accno_$i"};
    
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

  $form->hide_form(qw(company type taxaccounts path login));

  print qq|
<input type=submit class=submit name=action value="|.$locale->text('Update').qq|">
<input type=submit class=submit name=action value="|.$locale->text('Save').qq|">|;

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

  &{ "update_$form->{type}" }

}


sub update_taxes {

  @tax = ();
  @flds = qw(id closed taxrate taxdescription taxnumber accno validto);
  foreach $item (split / /, $form->{taxaccounts}) {
    ($id, $i) = split /_/, $item;
    $form->{"id_$i"} = $id;
    $form->{"closed_$i"} = $form->{"closed_$id"};
    push @{ $tax{$id} }, { map { $_ => $form->{"${_}_$i"} } @flds };
  }
  
  foreach $item (keys %tax) {
    for $ref (@{$tax{$item}}) {
      push @tax, $ref;
      $validto = $ref->{validto};
      $id = $ref->{id};
      $accno = $ref->{accno};
      $taxdescription = $ref->{taxdescription};
      last unless $validto;
    }
    if ($validto) {
      push @tax, { id => $id, accno => $accno, taxdescription => $taxdescription };
    }
  }

  $form->{taxaccounts} = "";
  $i = 1;
  for $ref (sort { $a->{accno} cmp $b->{accno} } @tax) {
    $form->{taxaccounts} .= "$ref->{id}_$i ";
    for (@flds) { $form->{"${_}_$i"} = $ref->{$_} }
    $i++;
  }
  chop $form->{taxaccounts};

  &display_taxes;
  
}


sub defaults {
  
  # get defaults for account numbers and last numbers
  AM->defaultaccounts(\%myconfig, \%$form);

  foreach my $key (keys %{ $form->{accno} }) {
    foreach my $accno (sort keys %{ $form->{accno}{$key} }) {
      $form->{"select$key"} .= "$accno--$form->{accno}{$key}{$accno}{description}\n";
      if ($form->{accno}{$key}{$accno}{id} == $form->{defaults}{$key}) {
	$form->{$key} = qq|$accno--$form->{accno}{$key}{$accno}{description}|;
      }
    }
  }

 
  for (qw(accno defaults)) { delete $form->{$_} }

  my %checked;
  $checked{cash} = "checked" if $form->{method} eq 'cash';
  $checked{namesbynumber} = "checked" if $form->{namesbynumber};
  $checked{company} = "checked" unless $form->{typeofcontact};
  $checked{person} = "checked" if $form->{typeofcontact} eq 'person';
  $roundchange{$form->{roundchange}} = "checked";

  for (qw(cdt checkinventory hideaccounts forcewarehouse)) {
    $checked{$_} = "checked" if $form->{$_};
  }

  for (qw(glnumber sinumber sonumber ponumber sqnumber rfqnumber employeenumber customernumber vendornumber)) {
    $checked{"lock_$_"} = "checked" if $form->{"lock_$_"};
  }

  $form->{title} = $locale->text('System Defaults');
  
  $form->helpref("system_defaults", $myconfig{countrycode});
  
  $form->header;
  
  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=defaults>

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr valign=top>
	  <td>
	    <table>
	      <tr>
		<th align=right>|.$locale->text('Company Name').qq|</th>
		<td><input name=company size=35 value="|.$form->quote($form->{company}).qq|"></td>
	      </tr>
	      <tr valign=top>
		<th align=right>|.$locale->text('Address').qq|</th>
		<td><textarea name=address rows=3 cols=35>$form->{address}</textarea></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Phone').qq|</th>
		<td><input name=tel size=14 value="$form->{tel}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Fax').qq|</th>
		<td><input name=fax size=14 value="$form->{fax}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('E-mail').qq|</th>
		<td><input name=companyemail size=35 value="$form->{companyemail}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Website').qq|</th>
		<td><input name=companywebsite size=35 value="$form->{companywebsite}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Business Number').qq|</th>
		<td><input name=businessnumber size=35 value="|.$form->quote($form->{businessnumber}).qq|"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Reporting Method').qq|</th>
		<td><input name=method class=checkbox type=checkbox value=cash $checked{cash}>&nbsp;|.$locale->text('Cash').qq|</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Cash Discount').qq|</th>
		<td><input name=cdt class=checkbox type=checkbox value="1" $checked{cdt}>&nbsp;|.$locale->text('Taxable').qq|</td>
	      </tr>
              <tr>
                <th align=right>|.$locale->text('Reference Documents').qq|</th>
                <td><input name=referenceurl size=60 value="$form->{referenceurl}"></td>
              </tr>
	      <tr>
		<th align=right>|.$locale->text('Precision').qq|</th>
		<td><input name=precision class="inputright" size=5 value="$form->{precision}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Annual Interest').qq|</th>
		<td><input name=annualinterest class="inputright" size=5 value="$form->{annualinterest}">&nbsp;%</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Late Payment Fee').qq|</th>
		<td><input name=latepaymentfee class="inputright" size=5 value="$form->{latepaymentfee}">&nbsp;%</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Restocking Charge').qq|</th>
		<td><input name=restockingcharge class="inputright" size=5 value="$form->{restockingcharge}">&nbsp;%</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Round').qq|</th>
		<td>
		  <input name=roundchange type=radio class=radio value="0.01" $roundchange{0.01}>0.01
		  <input name=roundchange type=radio class=radio value="0.05" $roundchange{0.05}>0.05
		  <input name=roundchange type=radio class=radio value="0.1" $roundchange{0.1}>0.10
		  <input name=roundchange type=radio class=radio value="0.2" $roundchange{0.2}>0.20
		  <input name=roundchange type=radio class=radio value="0.5" $roundchange{0.5}>0.50
		  <input name=roundchange type=radio class=radio value="1" $roundchange{1}>1.00
		</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Weight Unit').qq|</th>
		<td><input name=weightunit size=5 value="$form->{weightunit}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Sort Names by').qq|</th>
		<td><input name=namesbynumber class=checkbox type=checkbox value="1" $checked{namesbynumber}>&nbsp;|.$locale->text('Number').qq|
		</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Type of Contact').qq|</th>
		<td><input name=typeofcontact class=radio type=radio value="" $checked{company}>&nbsp;|.$locale->text('Company').qq|
		<input name=typeofcontact class=radio type=radio value="person" $checked{person}>&nbsp;|.$locale->text('Person').qq|
		</td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Check Inventory').qq|</th>
		<td><input name=checkinventory class=checkbox type=checkbox value=1 $checked{checkinventory}></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Force Warehouse').qq|</th>
		<td><input name=forcewarehouse class=checkbox type=checkbox value=1 $checked{forcewarehouse}></td>
	      </tr>

	      <tr>
		<th align=right>|.$locale->text('Hide Closed Accounts').qq|</th>
		<td><input name=hideaccounts class=checkbox type=checkbox value=1 $checked{hideaccounts}></td>
	      </tr>
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <th class=listheading>|.$locale->text('Default Accounts').qq|</th>
  </tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right nowrap>|.$locale->text('Inventory').qq|</th>
	  <td><select name=IC>|.$form->select_option($form->{"selectIC"}, $form->{IC}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Income').qq|</th>
	  <td><select name=IC_income>|.$form->select_option($form->{"selectIC_income"}, $form->{IC_income}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Expense').qq|</th>
	  <td><select name=IC_expense>|.$form->select_option($form->{"selectIC_expense"}, $form->{IC_expense}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Foreign Exchange Gain/Loss').qq|</th>
	  <td><select name=fxgainloss>|.$form->select_option($form->{"selectfxgainloss"}, $form->{fxgainloss}).qq|</select></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Cash Over/Short').qq|</th>
	  <td><select name=cashovershort>|.$form->select_option($form->{"selectfxgainloss"}, $form->{cashovershort}).qq|</select></td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <th class=listheading>|.$locale->text('Last Numbers').qq|</th>
  </tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th></th>
	  <td></td>
          <th>|.$locale->text('Lock').qq|</th>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('GL Reference Number').qq|</th>
	  <td><input name=glnumber size=40 value="$form->{glnumber}"></td>
	  <td><input name=lock_glnumber class=checkbox type=checkbox value=1 $checked{lock_glnumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Sales Invoice/AR Transaction Number').qq|</th>
	  <td><input name=sinumber size=40 value="$form->{sinumber}"></td>
	  <td><input name=lock_sinumber class=checkbox type=checkbox value=1 $checked{lock_sinumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Sales Order Number').qq|</th>
	  <td><input name=sonumber size=40 value="$form->{sonumber}"></td>
	  <td><input name=lock_sonumber class=checkbox type=checkbox value=1 $checked{lock_sonumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Vendor Invoice/AP Transaction Number').qq|</th>
	  <td><input name=vinumber size=40 value="$form->{vinumber}"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Batch Number').qq|</th>
	  <td><input name=batchnumber size=40 value="$form->{batchnumber}"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Voucher Number').qq|</th>
	  <td><input name=vouchernumber size=40 value="$form->{vouchernumber}"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Purchase Order Number').qq|</th>
	  <td><input name=ponumber size=40 value="$form->{ponumber}"></td>
	  <td><input name=lock_ponumber class=checkbox type=checkbox value=1 $checked{lock_ponumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Sales Quotation Number').qq|</th>
	  <td><input name=sqnumber size=40 value="$form->{sqnumber}"></td>
	  <td><input name=lock_sqnumber class=checkbox type=checkbox value=1 $checked{lock_sqnumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('RFQ Number').qq|</th>
	  <td><input name=rfqnumber size=40 value="$form->{rfqnumber}"></td>
	  <td><input name=lock_rfqnumber class=checkbox type=checkbox value=1 $checked{lock_rfqnumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Part Number').qq|</th>
	  <td><input name=partnumber size=40 value="$form->{partnumber}"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Job/Project Number').qq|</th>
	  <td><input name=projectnumber size=40 value="$form->{projectnumber}"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Employee Number').qq|</th>
	  <td><input name=employeenumber size=40 value="$form->{employeenumber}"></td>
	  <td><input name=lock_employeenumber class=checkbox type=checkbox value=1 $checked{lock_employeenumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Customer Number').qq|</th>
	  <td><input name=customernumber size=40 value="$form->{customernumber}"></td>
	  <td><input name=lock_customernumber class=checkbox type=checkbox value=1 $checked{lock_customernumber}></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Vendor Number').qq|</th>
	  <td><input name=vendornumber size=40 value="$form->{vendornumber}"></td>
	  <td><input name=lock_vendornumber class=checkbox type=checkbox value=1 $checked{lock_vendornumber}></td>
	</tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->{optional} = "company address tel fax companyemail companywebsite yearend weightunit businessnumber closedto revtrans audittrail method cdt namesbynumber typeofcontact roundchange referenceurl annualinterest latepaymentfee restockingcharge checkinventory hideaccounts forcewarehouse";

  for (qw(gl si so vi batch voucher po sq rfq part project employee customer vendor)) { $form->{optional} .= " ${_}number" }

  for (qw(gl si so po sq rfq employee customer vendor)) { $form->{optional} .= " lock_${_}number" }

  @f = qw(closedto revtrans audittrail);
  
  for (qw(printer opendrawer poledisplay poledisplayon)) {
    if ($form->{$_}) {
      push @f, $_;
      $form->{optional} .= " $_";
    }
  }
  for (keys %$form) {
    if ($_ =~ /_\d+/) {
      push @f, $_;
      $form->{optional} .= " $_";
    }
  }

  $form->hide_form(@f) if @f;
  
  $form->hide_form(qw(optional path login));
  
  print qq|
<input type=submit class=submit name=action value="|.$locale->text('Save').qq|">|;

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


sub workstations {
  
  # get printers etc.
  if (! $form->{have}) {
    AM->workstations(\%myconfig, \%$form);
  }

  $form->{title} = $locale->text('Workstations') . " / $form->{company}";

  $form->{numworkstations} ||= 1;
  $form->{numprinters} ||= 1;
  $form->{numprinters_1} ||= 1;

  $form->helpref("workstations", $myconfig{countrycode});
  
  $form->header;
  
  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=type value=workstations>

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  <tr>
    <th class=listheading>|.$locale->text('Default').qq|</th>
  </tr>
  <tr>
    <td>
      <table>
        <tr>
	  <td>&nbsp;</td>
	  <th nowrap>|.$locale->text('Description').qq|</th>
	  <th nowrap>|.$locale->text('Command').qq|</th>
	</tr>

        <tr>
	  <th align=right nowrap>|.$locale->text('Printer').qq|</th>
	  <td><input name="printer_1" value="|.$form->quote($form->{printer_1}).qq|"></td>
	  <td><input name="command_1" value="|.$form->quote($form->{command_1}).qq|" size=60></td>
	</tr>
|;

  for (2 .. $form->{numprinters}) {
    print qq|
        <tr>
	  <td>&nbsp;</td>
	  <td><input name="printer_$_" value="|.$form->quote($form->{"printer_$_"}).qq|"></td>
	  <td><input name="command_$_" value="|.$form->quote($form->{"command_$_"}).qq|" size=60></td>
	</tr>
|;
  }

  $checked = "checked" if $form->{"poledisplayon"};

  print qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Cash Drawer').qq|</th>
	  <td>&nbsp;</td>
	  <td><input name="cashdrawer" value="|.$form->quote($form->{"cashdrawer"}).qq|" size=60></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Poledisplay').qq|</th>
	  <td>&nbsp;</td>
	  <td><input name="poledisplay" value="|.$form->quote($form->{"poledisplay"}).qq|" size=60></td>
	  <td><input name="poledisplayon" type=checkbox style=checkbox $checked><b>|.$locale->text('On').qq|</b></td>
	</tr>
|;

  print qq|
      </table>
    </td>
  </tr>
  
  <tr>
    <th class=listheading>|.$locale->text('Workstations').qq|</th>
  </tr>

  <tr>
    <td>
      <table>
|;

  for $i (1 .. $form->{numworkstations}) {

    print qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Workstation').qq|</th>
	  <td><input name="workstation_$i" value="|.$form->quote($form->{"workstation_$i"}).qq|"></td>
	</tr>

        <tr>
	  <th align=right nowrap>|.$locale->text('Printer').qq|</th>
	  <td><input name="printer_${i}_1" value="|.$form->quote($form->{"printer_${i}_1"}).qq|"></td>
	  <td><input name="command_${i}_1" value="|.$form->quote($form->{"command_${i}_1"}).qq|" size=60></td>
	</tr>
|;

    for (2 .. $form->{"numprinters_$i"}) {
      print qq|
        <tr>
	  <td>&nbsp;</td>
	  <td><input name="printer_${i}_$_" value="|.$form->quote($form->{"printer_${i}_$_"}).qq|"></td>
	  <td><input name="command_${i}_$_" value="|.$form->quote($form->{"command_${i}_$_"}).qq|" size=60></td>
	</tr>
|;
    }

    $checked = ($form->{"poledisplayon_$i"}) ? "checked" : "";

    print qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Cash Drawer').qq|</th>
	  <td>&nbsp;</td>
	  <td><input name="cashdrawer_$i" value="|.$form->quote($form->{"cashdrawer_$i"}).qq|" size=60></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Poledisplay').qq|</th>
	  <td>&nbsp;</td>
	  <td><input name="poledisplay_$i" value="|.$form->quote($form->{"poledisplay_$i"}).qq|" size=60></td>
	  <td><input name="poledisplayon_$i" type=checkbox style=checkbox $checked><b>|.$locale->text('On').qq|</b></td>
	</tr>
|;

    if ($i != $form->{numworkstations}) {
      print qq|
	<tr>
	  <td colspan=4><hr size=3 noshade></td>
	</tr>
|;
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
|;

  $form->hide_form(qw(company numprinters numworkstations path login));
  $form->hide_form(map { "numprinters_$_" } (1 .. $form->{numworkstations}));
  
  print qq|
<input type=submit class=submit name=action value="|.$locale->text('Update').qq|">
<input type=submit class=submit name=action value="|.$locale->text('Save').qq|">|;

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


sub update_workstations {

  @p = ();
  for (1 .. $form->{numprinters}) {
    if ($form->{"printer_$_"} && $form->{"command_$_"}) {
      push @p, { printer => $form->{"printer_$_"},
                 command => $form->{"command_$_"} };
    }
  }

  $i = 1;
  for (@p) {
    $form->{"printer_$i"} = $_->{printer};
    $form->{"command_$i"} = $_->{command};
    $i++;
  }
  $form->{numprinters} = $i;


  %ws = ();
  $j = 1;
  for $i (1 .. $form->{numworkstations}) {

    if ($form->{"workstation_$i"}) {

      $ws{$j}{workstation} = $form->{"workstation_$i"};

      $ws{$j}{poledisplayon} = $form->{"poledisplayon_$i"};
      $ws{$j}{cashdrawer} = $form->{"cashdrawer_$i"};
      $ws{$j}{poledisplay} = $form->{"poledisplay_$i"};
      
      @{$ws{$j}{p}} = ();
      $form->{"numprinters_$i"}++;
      
      for (1 .. $form->{"numprinters_$i"}) {
	if ($form->{"printer_${i}_$_"} && $form->{"command_${i}_$_"}) {
	  push @{$ws{$j}{p}}, { printer => $form->{"printer_${i}_$_"},
		                command => $form->{"command_${i}_$_"} };
	}
      }
      $j++;
    }

    for (qw(workstation poledisplayon cashdrawer poledisplay)) { delete $form->{"${_}_$i"} }
    for (1 .. $form->{"numprinters_$i"}) {
      delete $form->{"printer_${i}_$_"};
      delete $form->{"command_${i}_$_"};
    }
    delete $form->{"numprinters_$i"};

  }

  $i = 1;
  for $j (sort { $a <=> $b } keys %ws) {
    $form->{"workstation_$i"} = $ws{$j}{workstation};
    
    $form->{"poledisplayon_$i"} = $ws{$j}{poledisplayon};
    $form->{"cashdrawer_$i"} = $ws{$j}{cashdrawer};
    $form->{"poledisplay_$i"} = $ws{$j}{poledisplay};

    $k = 1;
    for (@{$ws{$j}{p}}) {
      $form->{"printer_${i}_$k"} = $_->{printer};
      $form->{"command_${i}_$k"} = $_->{command};
      $k++;
    }
    $form->{"numprinters_$i"} = $k;
    $i++;
  }
  $form->{numworkstations} = $i;
      
  $form->{have} = 1;

  &workstations;

}


sub save_workstations {

  if (AM->save_workstations(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Workstations saved!'));
  } else {
    $form->error($locale->text('Failed to save workstations!'));
  }
  
}


sub config {

  AM->get_defaults(\%myconfig, \%$form);
  
  for (qw(mm-dd-yy mm/dd/yy dd-mm-yy dd/mm/yy dd.mm.yy yyyy-mm-dd)) { $form->{selectdateformat} .= "$_\n" }

  for (qw(1,000.00 1000.00 1.000,00 1000,00 1'000.00)) { $form->{selectnumberformat} .= "$_\n" }

  $form->{signature} = $form->quote($myconfig{signature});
  $form->{signature} =~ s/\\n/\n/g;
  $form->{oldpassword} = $myconfig{password};

  my %countrycodes = User->country_codes;
  
  for (sort { $countrycodes{$a} cmp $countrycodes{$b} } keys %countrycodes) {
    $form->{selectcountrycode} .= qq|${_}--$countrycodes{$_}|;
  }
  $form->{selectcountrycode} = qq|--English\n$form->{selectcountrycode}|;

  opendir CSS, "css/.";
  my @all = grep /.*\.css$/, readdir CSS;
  closedir CSS;

  for (@all) { $form->{selectstylesheet} .= "$_\n" }
  $form->{selectstylesheet} .= "\n";

  if (@{ $form->{all_printer} }) {
    $form->{selectprinter} = "\n";
    for (@{ $form->{all_printer} }) { $form->{selectprinter} .= "$_->{printer}\n" }
    chomp $form->{selectprinter};
      
    $printer = qq|
              <tr>
	        <th align=right>|.$locale->text('Printer').qq|</th>
		<td><select name=printer>|
		.$form->select_option($form->{selectprinter}, $myconfig{printer}, undef)
		.qq|</select></td>
              </tr>
|;
      
    $myconfig{outputformat} ||= "Postscript";
  }
    
  my $selectoutputformat = qq|html--|.$locale->text('html').qq|
xml--|.$locale->text('XML').qq|
txt--|.$locale->text('Text');

  if ($latex) {
    $selectoutputformat .= qq|
ps--Postscript
pdf--PDF|;
  }
  
  my $outputformat = qq|
 	      <tr>
		<th align=right>|.$locale->text('Output Format').qq|</th>
		<td><select name=outputformat>|
                .$form->select_option($selectoutputformat, $myconfig{outputformat}, undef, 1)
		.qq|</select></td>
	      </tr>
|;


  my $adminname;
  if ($form->{login} eq "admin\@$myconfig{dbname}") {
    $adminname = qq|
	      <tr>
		<th align=right>|.$locale->text('Name').qq|</th>
		<td><input name=name value="$myconfig{name}" size=35></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('E-mail').qq|</th>
		<td><input name=email value="$myconfig{email}" size=35></td>
	      </tr>
|;
  }


  $form->{title} = $locale->text('Edit Preferences');

  $form->helpref("user_preferences", $myconfig{countrycode});

  $form->{type} = "preferences";

  $selectencoding = User->encoding($myconfig{dbdriver});

  my $cf_anim = $myconfig{cf_clock_anim} || 'wave';
  $cf_anim = 'wave' unless $cf_anim =~ /^(wave|dots|shuttle|bar|ring|apt|pulse|orbit|bars|salju|hujan|bintang|firefly|comet|gauge|off)$/;
  my $cf_show = (($myconfig{cf_clock_show} // 'Y') eq 'N') ? 'N' : 'Y';
  my $cf_show_y_ck = ($cf_show eq 'Y') ? ' checked' : '';
  my $cf_show_n_ck = ($cf_show eq 'N') ? ' checked' : '';

  my $cf_prev_dots = "";
  for my $i (0 .. 23) {
    my $f = $i / 23;
    $cf_prev_dots .= sprintf('<span class=cfprev-mdot style="background:#%02x%02x%02x; animation-delay:%.3fs"></span>',
      255, int(204 + (143 - 204) * $f), int(128 + (31 - 128) * $f), $i * 0.08 - 2.4);
  }

  my $cf_prev_wave = q~<svg class=cfprev-wave viewBox="0 0 600 26" preserveAspectRatio="none"><defs><linearGradient id=cfprev_wgrad x1=0 y1=0 x2=1 y2=0><stop offset=0 stop-color="#ffc078"></stop><stop offset=1 stop-color="#ff8f1f"></stop></linearGradient></defs><path fill=none stroke="#ffcc80" stroke-opacity=".55" stroke-width="1.8" stroke-linecap=round d="M-80 13 Q-60 19 -40 13 T0 13 T40 13 T80 13 T120 13 T160 13 T200 13 T240 13 T280 13 T320 13 T360 13 T400 13 T440 13 T480 13 T520 13 T560 13 T600 13 T640 13 T680 13"><animateTransform attributeName="transform" type="translate" from="-80 0" to="0 0" dur="5s" repeatCount="indefinite"></animateTransform></path><path fill=none stroke="url(#cfprev_wgrad)" stroke-width="2.2" stroke-linecap=round d="M-80 13 Q-60 3 -40 13 T0 13 T40 13 T80 13 T120 13 T160 13 T200 13 T240 13 T280 13 T320 13 T360 13 T400 13 T440 13 T480 13 T520 13 T560 13 T600 13 T640 13 T680 13"><animateTransform attributeName="transform" type="translate" from="0 0" to="-80 0" dur="3.2s" repeatCount="indefinite"></animateTransform></path></svg>~;

  my $cf_prev_ring = q~<svg class=cfprev-ring viewBox="0 0 36 36"><circle cx=18 cy=18 r=15 fill=none stroke="#eed27a" stroke-width="3"></circle><circle cx=18 cy=18 r=15 fill=none stroke="#ff9f2e" stroke-width="3" stroke-linecap=round stroke-dasharray=94.25><animate attributeName="stroke-dashoffset" from="94.25" to="0" dur="6s" repeatCount="indefinite"></animate></circle></svg>~;
  my $cf_prev_pulse = q~<svg class=cfprev-pulse viewBox="0 0 600 26" preserveAspectRatio="xMidYMid meet"><circle cx=300 cy=13 r=3 fill="#ffcc80"><animate attributeName="r" values="2;3.2;2" dur="2s" repeatCount="indefinite"></animate></circle><circle cx=300 cy=13 r=4 fill=none stroke="#ff9f2e" stroke-width="1.6"><animate attributeName="r" values="3;11" dur="2s" repeatCount="indefinite"></animate><animate attributeName="stroke-opacity" values=".9;0" dur="2s" repeatCount="indefinite"></animate></circle><circle cx=300 cy=13 r=4 fill=none stroke="#ffcc80" stroke-width="1.6"><animate attributeName="r" values="3;11" dur="2s" begin="-1s" repeatCount="indefinite"></animate><animate attributeName="stroke-opacity" values=".9;0" dur="2s" begin="-1s" repeatCount="indefinite"></animate></circle></svg>~;

  my $cf_prev_orbit = q~<svg class=cfprev-orbit viewBox="0 0 600 26" preserveAspectRatio="xMidYMid meet"><defs><path id=cfprev_orbit_path d="M254 13 a46 9 0 1 0 92 0 a46 9 0 1 0 -92 0" fill=none></path></defs><circle cx=300 cy=13 r=3 fill="#ff9f2e"></circle><circle r=3 fill="#ffcc80"><animateMotion dur="6s" repeatCount="indefinite"><mpath href="#cfprev_orbit_path"></mpath></animateMotion></circle></svg>~;

  my $cf_prev_bars = "";
  for my $i (0 .. 11) {
    my $f = $i / 11;
    $cf_prev_bars .= sprintf('<span class=cfprev-eq style="background:#%02x%02x%02x; animation-delay:%.3fs"></span>',
      255, int(204 + (143 - 204) * $f), int(128 + (31 - 128) * $f), $i * 0.13);
  }

  my $cf_prev_snow = "";
  for my $i (0 .. 11) {
    my $left  = sprintf('%.1f', ($i * 83) % 100);
    my $size  = 2 + ($i % 3);
    my $dur   = 3.0 + ($i % 5) * 0.8;
    my $delay = sprintf('-%.1f', $i * 1.37);
    my $col   = ($i % 3 == 0) ? '#ffffff' : (($i % 3 == 1) ? '#ffcc80' : '#ffd9a0');
    $cf_prev_snow .= sprintf('<span class=cfprev-snowflake style="left:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
      $left, $size, $size, $col, $dur, $delay);
  }

  my $cf_prev_rain = "";
  for my $i (0 .. 13) {
    my $left  = sprintf('%.1f', ($i * 71) % 100);
    my $h     = 7 + ($i % 4);
    my $dur   = 0.9 + ($i % 4) * 0.22;
    my $delay = sprintf('-%.2f', $i * 0.31);
    $cf_prev_rain .= sprintf('<span class=cfprev-raindrop style="left:%s%%; height:%dpx; animation-duration:%.2fs; animation-delay:%ss"></span>',
      $left, $h, $dur, $delay);
  }

  my $cf_prev_stars = "";
  for my $i (0 .. 9) {
    my $left  = sprintf('%.1f', ($i * 89 + 7) % 100);
    my $top   = sprintf('%.1f', ($i * 53) % 70);
    my $size  = 5 + ($i % 3) * 3;
    my $dur   = 1.8 + ($i % 4) * 0.5;
    my $delay = sprintf('-%.1f', $i * 0.61);
    my $col   = ($i % 2 == 0) ? '#ffcc80' : '#ff9f2e';
    $cf_prev_stars .= sprintf('<span class=cfprev-star style="left:%s%%; top:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
      $left, $top, $size, $size, $col, $dur, $delay);
  }

  my $cf_prev_firefly = "";
  for my $i (0 .. 13) {
    my $left  = sprintf('%.1f', ($i * 67 + 11) % 100);
    my $top   = sprintf('%.1f', ($i * 37 + 13) % 76);
    my $size  = 3 + ($i % 3);
    my $dur   = 4.5 + ($i % 5) * 0.9;
    my $delay = sprintf('-%.2f', $i * 1.13);
    my $col   = ($i % 2 == 0) ? '#ffd34d' : '#ffcc80';
    $cf_prev_firefly .= sprintf('<span class=cfprev-fly style="left:%s%%; top:%s%%; width:%dpx; height:%dpx; background:%s; animation-duration:%.1fs; animation-delay:%ss"></span>',
      $left, $top, $size, $size, $col, $dur, $delay);
  }

  my $cf_prev_comet = '<span class=cfprev-comet></span>';

  my $cf_prev_gauge = q~<svg class=cfprev-gauge viewBox="0 0 60 34"><path class=cfprev-gauge-bg fill=none d="M6 30 A24 24 0 0 1 54 30"></path><path class=cfprev-gauge-fg fill=none d="M6 30 A24 24 0 0 1 54 30" stroke-dasharray=75.4 stroke-dashoffset=75.4><animate attributeName="stroke-dashoffset" values="75.4;0" dur="12s" repeatCount="indefinite"></animate></path><line class=cfprev-gauge-needle x1=30 y1=30 x2=30 y2=9 transform="rotate(-90 30 30)"><animateTransform attributeName="transform" type="rotate" values="-90 30 30;90 30 30" dur="12s" repeatCount="indefinite"></animateTransform></line><circle class=cfprev-gauge-hub cx=30 cy=30 r=2.4></circle></svg>~;

  my $cf_prev_apt = q~<svg class=cfprev-apt-nsvg viewBox="0 0 600 40" preserveAspectRatio="xMidYMax meet"><rect class=cfprev-apt-sil x=0 y=39 width=600 height=1 opacity=.6></rect><path class=cfprev-apt-wire d="M22 11 Q102 23 182 9"></path><path class=cfprev-apt-wire d="M22 17 Q102 28 182 15"></path><path class=cfprev-apt-wire d="M182 9 Q269 21 356 10"></path><path class=cfprev-apt-wire d="M182 15 Q269 26 356 16"></path><path class=cfprev-apt-wire d="M356 10 Q434 22 512 11"></path><path class=cfprev-apt-wire d="M356 16 Q434 27 512 17"></path><rect class=cfprev-apt-sil x=30 y=25 width=34 height=15></rect><polygon class=cfprev-apt-sil points="26,25 47,15 68,25"></polygon><rect class=cfprev-apt-sil x=77 y=27 width=3 height=13></rect><circle class=cfprev-apt-sil cx=79 cy=20 r=8></circle><circle class=cfprev-apt-sil cx=71 cy=24 r=6></circle><circle class=cfprev-apt-sil cx=87 cy=24 r=6></circle><rect class=cfprev-apt-sil x=94 y=9 width=44 height=31></rect><rect class=cfprev-apt-sil x=110 y=5 width=12 height=4></rect><rect class=cfprev-apt-sil x=144 y=17 width=28 height=23></rect><rect class=cfprev-apt-sil x=152 y=13 width=14 height=4></rect><rect class=cfprev-apt-sil x=216 y=23 width=38 height=17></rect><polygon class=cfprev-apt-sil points="212,23 235,13 258,23"></polygon><rect class=cfprev-apt-sil x=266 y=27 width=3 height=13></rect><circle class=cfprev-apt-sil cx=268 cy=20 r=8></circle><circle class=cfprev-apt-sil cx=260 cy=24 r=6></circle><circle class=cfprev-apt-sil cx=276 cy=24 r=6></circle><path class=cfprev-apt-sil d="M282 39 L282 32 Q282 28 288 28 L296 28 L304 20 L320 20 L328 28 L336 29 Q342 30 342 34 L342 39 Z"></path><circle class=cfprev-apt-sil cx=296 cy=35.5 r=4.5></circle><circle class=cfprev-apt-sil cx=328 cy=35.5 r=4.5></circle><rect class=cfprev-apt-sil x=366 y=8 width=46 height=32></rect><rect class=cfprev-apt-sil x=382 y=4 width=12 height=4></rect><circle class=cfprev-apt-sil cx=430 cy=37 r=3></circle><circle class=cfprev-apt-sil cx=446 cy=37 r=3></circle><rect class=cfprev-apt-sil x=524 y=18 width=34 height=22></rect><rect class=cfprev-apt-sil x=566 y=26 width=28 height=14></rect><polygon class=cfprev-apt-sil points="562,26 580,17 598,26"></polygon><rect class=cfprev-apt-sil x=478 y=28 width=3 height=12></rect><circle class=cfprev-apt-sil cx=479 cy=21 r=8></circle><circle class=cfprev-apt-sil cx=471 cy=25 r=6></circle><circle class=cfprev-apt-sil cx=487 cy=25 r=6></circle><rect class=cfprev-apt-sil x=17.5 y=7 width=3 height=33></rect><rect class=cfprev-apt-sil x=6 y=10 width=26 height=2.5></rect><rect class=cfprev-apt-sil x=10 y=16 width=18 height=2></rect><rect class=cfprev-apt-sil x=180.5 y=5 width=3 height=35></rect><rect class=cfprev-apt-sil x=169 y=8 width=26 height=2.5></rect><rect class=cfprev-apt-sil x=173 y=14 width=18 height=2></rect><rect class=cfprev-apt-sil x=354.5 y=6 width=3 height=34></rect><rect class=cfprev-apt-sil x=343 y=9 width=26 height=2.5></rect><rect class=cfprev-apt-sil x=347 y=15 width=18 height=2></rect><rect class=cfprev-apt-sil x=510.5 y=7 width=3 height=33></rect><rect class=cfprev-apt-sil x=499 y=10 width=26 height=2.5></rect><rect class=cfprev-apt-sil x=503 y=16 width=18 height=2></rect><circle class=cfprev-apt-sil cx=205 cy=25 r=3></circle><rect class=cfprev-apt-sil x=203 y=28 width=4 height=7></rect><path fill=none stroke="#1d1a13" stroke-width=2 stroke-linecap=round d="M204 35 L201 40 M205 35 L208 40 M205 30 L209 34"></path><circle class=cfprev-apt-sil cx=466 cy=27 r=2.6></circle><rect class=cfprev-apt-sil x=464.5 y=30 width=3 height=6></rect><path fill=none stroke="#1d1a13" stroke-width=1.8 stroke-linecap=round d="M466 36 L464 40 M466 36 L468 40"></path><path fill=none stroke="#1d1a13" stroke-width=1.6 stroke-linecap=round stroke-linejoin=round d="M430 37 L437 31 L444 31 L446 37 M437 31 L434 37 M445 31 L447 26 L450 26"></path><circle class=cfprev-apt-sil cx=438 cy=24 r=2.2></circle><path fill=none stroke="#1d1a13" stroke-width=2.2 stroke-linecap=round d="M438 26 L436 31"></path><path fill=none stroke="#1d1a13" stroke-width=1.6 stroke-linecap=round d="M437 28 L443 29 M436 31 L441 33"></path><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.6s;animation-delay:-.7s" x=36 y=29 width=5 height=4></rect><rect class=cfprev-apt-win x=48 y=29 width=5 height=4></rect><rect class=cfprev-apt-lit x=55 y=34 width=4 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.4s;animation-delay:-.3s" x=99 y=13 width=6 height=4></rect><rect class=cfprev-apt-win x=109 y=13 width=6 height=4></rect><rect class=cfprev-apt-lit x=119 y=13 width=6 height=4></rect><rect class=cfprev-apt-win x=129 y=13 width=6 height=4></rect><rect class=cfprev-apt-win x=99 y=20 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3.1s;animation-delay:-1.4s" x=109 y=20 width=6 height=4></rect><rect class=cfprev-apt-win x=119 y=20 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.2s;animation-delay:-2s" x=129 y=20 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3.4s;animation-delay:-.9s" x=99 y=27 width=6 height=4></rect><rect class=cfprev-apt-win x=109 y=27 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.7s;animation-delay:-2.3s" x=119 y=27 width=6 height=4></rect><rect class=cfprev-apt-win x=129 y=27 width=6 height=4></rect><rect class=cfprev-apt-win x=99 y=34 width=6 height=4></rect><rect class=cfprev-apt-lit x=109 y=34 width=6 height=4></rect><rect class=cfprev-apt-win x=119 y=34 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.9s;animation-delay:-1.7s" x=129 y=34 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.5s;animation-delay:-1s" x=149 y=21 width=6 height=4></rect><rect class=cfprev-apt-win x=158 y=21 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3.2s;animation-delay:-2.1s" x=167 y=21 width=5 height=4></rect><rect class=cfprev-apt-win x=149 y=28 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.3s;animation-delay:-.6s" x=158 y=28 width=6 height=4></rect><rect class=cfprev-apt-win x=167 y=28 width=5 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3s;animation-delay:-1.8s" x=149 y=34 width=6 height=4></rect><rect class=cfprev-apt-lit x=158 y=34 width=6 height=4></rect><rect class=cfprev-apt-win x=167 y=34 width=5 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.8s;animation-delay:-1.2s" x=223 y=27 width=5 height=4></rect><rect class=cfprev-apt-win x=235 y=27 width=5 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.4s;animation-delay:-2s" x=247 y=27 width=5 height=4></rect><rect class=cfprev-apt-win x=229 y=34 width=4 height=4></rect><rect class=cfprev-apt-lit x=241 y=34 width=4 height=4></rect><rect fill="#fff3c4" x=306 y=23 width=7 height=4 rx=1></rect><rect fill="#fff3c4" x=315 y=23 width=7 height=4 rx=1></rect><circle fill="#fff3c4" cx=296 cy=35.5 r=1.6></circle><circle fill="#fff3c4" cx=328 cy=35.5 r=1.6></circle><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.6s;animation-delay:-1.3s" x=371 y=12 width=6 height=4></rect><rect class=cfprev-apt-win x=382 y=12 width=6 height=4></rect><rect class=cfprev-apt-lit x=393 y=12 width=6 height=4></rect><rect class=cfprev-apt-win x=404 y=12 width=6 height=4></rect><rect class=cfprev-apt-win x=371 y=19 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3.3s;animation-delay:-2.2s" x=382 y=19 width=6 height=4></rect><rect class=cfprev-apt-win x=393 y=19 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.4s;animation-delay:-.8s" x=404 y=19 width=6 height=4></rect><rect class=cfprev-apt-lit x=371 y=26 width=6 height=4></rect><rect class=cfprev-apt-win x=382 y=26 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.8s;animation-delay:-1.6s" x=393 y=26 width=6 height=4></rect><rect class=cfprev-apt-win x=404 y=26 width=6 height=4></rect><rect class=cfprev-apt-win x=371 y=33 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3s;animation-delay:-2.6s" x=382 y=33 width=6 height=4></rect><rect class=cfprev-apt-win x=393 y=33 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.5s;animation-delay:-1.1s" x=404 y=33 width=6 height=4></rect><circle fill="#fff3c4" cx=430 cy=37 r=1.1></circle><circle fill="#fff3c4" cx=446 cy=37 r=1.1></circle><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.9s;animation-delay:-1s" x=530 y=22 width=6 height=4></rect><rect class=cfprev-apt-win x=541 y=22 width=6 height=4></rect><rect class=cfprev-apt-win x=550 y=22 width=5 height=4></rect><rect class=cfprev-apt-win x=530 y=29 width=6 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.3s;animation-delay:-2s" x=541 y=29 width=6 height=4></rect><rect class=cfprev-apt-lit x=550 y=29 width=5 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:3.2s;animation-delay:-1.6s" x=530 y=35 width=6 height=4></rect><rect class=cfprev-apt-win x=541 y=35 width=6 height=4></rect><rect class=cfprev-apt-win x=550 y=35 width=5 height=4></rect><rect class="cfprev-apt-lit cfprev-apt-tw" style="animation-duration:2.7s;animation-delay:-.9s" x=572 y=30 width=5 height=4></rect><rect class=cfprev-apt-win x=584 y=30 width=5 height=4></rect><rect class=cfprev-apt-lit x=579 y=35 width=4 height=4></rect></svg>~;
  my $cf_prev_style = q~<style>
@keyframes cfPrevDot { 0%,100% {opacity:.25; transform:scale(.75)} 35% {opacity:1; transform:scale(1.3)} 60% {opacity:.45; transform:scale(.9)} }
@keyframes cfPrevShuttle { from {transform:translateX(0)} to {transform:translateX(355%)} }
@keyframes cfPrevBar { from {width:0} to {width:100%} }
@keyframes cfPrevApt { 0%,100% {opacity:1} 50% {opacity:.45} }
@keyframes cfPrevEq { 0%,100% {transform:scaleY(.35)} 50% {transform:scaleY(1)} }
@keyframes cfPrevSnow { 0% {transform:translate(0,-24px); opacity:0} 10% {opacity:.95} 85% {opacity:.8} 100% {transform:translate(7px,26px); opacity:0} }
@keyframes cfPrevRain { 0% {transform:translate(0,-28px) rotate(13deg); opacity:0} 12% {opacity:.9} 100% {transform:translate(-16px,32px) rotate(13deg); opacity:0} }
@keyframes cfPrevStar { 0%,100% {opacity:.2; transform:scale(.55)} 50% {opacity:1; transform:scale(1.1)} }
@keyframes cfPrevFly { 0%,100% {transform:translate(0,0); opacity:.15} 25% {opacity:.95} 50% {transform:translate(9px,-7px); opacity:.5} 75% {opacity:1} }
@keyframes cfPrevComet { from {left:-12%} to {left:104%} }
@keyframes cfPrevShow { from {opacity:0; transform:translateY(8px) scale(.98)} to {opacity:1; transform:none} }
.cfprev-show { animation:cfPrevShow .45s ease both; }
.cfprev-card {background:radial-gradient(ellipse 75% 170% at center, rgba(255,255,255,.96) 0%, rgba(255,255,255,.85) 30%, rgba(251,255,231,.97) 68%, rgba(251,255,231,1) 100%); border:1px solid #d9ceb2; border-radius:6px; padding:7px 10px; width:360px; max-width:100%}
.cfprev-track {position:relative; height:4px; border-radius:999px; background:rgba(255,204,128,.38); overflow:hidden; margin:5px 0}
.cfprev-shuttle {position:absolute; left:0; top:0; width:22%; height:100%; border-radius:999px; background:linear-gradient(90deg,transparent 0%,#ffcc80 15%,#ffcc80 85%,transparent 100%); animation:cfPrevShuttle 2.4s ease-in-out infinite alternate; filter:drop-shadow(0 0 3px rgba(255,170,60,.8))}
.cfprev-bar {height:100%; border-radius:999px; background:#ff9f2e; animation:cfPrevBar 3s ease-in-out infinite alternate}
.cfprev-dots {position:relative; display:flex; justify-content:space-between; align-items:center; margin:5px 0}
.cfprev-dots:before {content:""; position:absolute; left:2px; right:2px; top:50%; height:2px; margin-top:-1px; border-radius:999px; background:#ffcc80}
.cfprev-mdot {position:relative; flex:none; width:7px; height:7px; border-radius:50%; opacity:.35; animation:cfPrevDot 2.4s ease-in-out infinite; animation-fill-mode:both}
.cfprev-wave {display:block; width:100%; height:22px}
.cfprev-ringwrap {display:flex; justify-content:center; padding:2px 0}
.cfprev-ring {width:32px; height:32px; transform:rotate(-90deg)}
.cfprev-apt {display:block; height:34px}
.cfprev-apt-nsvg {display:block; width:100%; height:34px}
.cfprev-apt-sil {fill:#1d1a13}
.cfprev-apt-wire {fill:none; stroke:#1d1a13; stroke-width:1.2; opacity:.75}
.cfprev-apt-win {fill:#6e5f3d}
.cfprev-apt-lit {fill:#ffd34d; filter:drop-shadow(0 0 3px rgba(255,200,70,.85))}
.cfprev-apt-tw {animation:cfPrevApt 2.8s ease-in-out infinite}
.cfprev-pulse {display:block; width:100%; height:22px}
.cfprev-orbit {display:block; width:100%; height:22px}
.cfprev-eqbars {display:flex; justify-content:space-between; align-items:flex-end; height:22px; margin:5px 0}
.cfprev-eq {flex:none; width:7px; height:22px; border-radius:3px; transform-origin:bottom; animation:cfPrevEq 1.6s ease-in-out infinite}
.cfprev-snow {position:relative; height:24px; overflow:hidden}
.cfprev-snowflake {position:absolute; top:0; border-radius:50%; box-shadow:0 0 4px rgba(255,255,255,.75); animation:cfPrevSnow 4s linear infinite}
.cfprev-rain {position:relative; height:24px; overflow:hidden}
.cfprev-raindrop {position:absolute; top:0; width:1.5px; border-radius:2px; background:linear-gradient(180deg, rgba(255,159,46,.05), #ffcc80); animation:cfPrevRain 1.1s linear infinite}
.cfprev-stars {position:relative; height:24px}
.cfprev-star {position:absolute; clip-path:polygon(50% 0%, 61% 39%, 100% 50%, 61% 61%, 50% 100%, 39% 61%, 0% 50%, 39% 39%); animation:cfPrevStar 2.6s ease-in-out infinite}
.cfprev-flywrap {position:relative; height:24px}
.cfprev-fly {position:absolute; border-radius:50%; box-shadow:0 0 5px rgba(255,211,77,.85); animation:cfPrevFly 5s ease-in-out infinite}
.cfprev-cometwrap {position:relative; height:24px; overflow:hidden}
.cfprev-comet {position:absolute; left:40%; top:50%; width:56px; height:3px; margin-top:-1.5px; border-radius:3px; background:linear-gradient(90deg, rgba(255,159,46,0) 0%, #ffcc80 70%, #fff3c4 100%); animation:cfPrevComet 7s linear infinite}
.cfprev-comet:after {content:""; position:absolute; right:-2px; top:50%; width:7px; height:7px; margin-top:-3.5px; border-radius:50%; background:#fff3c4; box-shadow:0 0 6px 2px rgba(255,204,128,.9)}
.cfprev-gaugewrap {display:flex; justify-content:center; padding:2px 0}
.cfprev-gauge {display:block; width:60px; height:34px}
.cfprev-gauge-bg {fill:none; stroke:#eed27a; stroke-width:3; stroke-linecap:round}
.cfprev-gauge-fg {fill:none; stroke:#ff9f2e; stroke-width:3; stroke-linecap:round}
.cfprev-gauge-needle {stroke:#5a4a2f; stroke-width:2; stroke-linecap:round}
.cfprev-gauge-hub {fill:#5a4a2f}
.cfprev-off {border:1px dashed #d9ceb2; border-radius:6px; padding:7px 10px; width:360px; max-width:100%; color:#7a6a4a; font-size:11px; text-align:center}
@media (prefers-reduced-motion: reduce) { .cfprev-shuttle, .cfprev-bar, .cfprev-mdot, .cfprev-apt-tw, .cfprev-show, .cfprev-eq, .cfprev-snowflake, .cfprev-raindrop, .cfprev-star, .cfprev-fly, .cfprev-comet {animation:none} }
</style>~;

  my %cf_anim_label = (wave => 'Gelombang', dots => 'Titik mengalir', shuttle => 'Bolak-balik', bar => 'Garis progres', ring => 'Cincin progres', apt => 'Lampu apartemen', pulse => 'Detak halus', orbit => 'Orbit titik', bars => 'Batang equalizer', salju => 'Salju turun', hujan => 'Hujan rintik', bintang => 'Bintang berkelip', firefly => 'Kunang-kunang berkelip', comet => 'Komet melintas', gauge => 'Meter waktu', off => 'Tanpa animasi');
  my %cf_anim_desc = (wave => 'Dua garis gelombang halus mengalir santai.', dots => 'Gelombang titik hijau menuju jam.', shuttle => 'Segmen loading bergerak maju mundur.', bar => 'Mengisi pelan sesuai detik dalam satu menit.', ring => 'Lengkung cincin menutup mengikuti menit.', apt => 'Jendela gedung berkelip seperti lampu apartemen.', pulse => 'Lingkaran detak meluas pelan dari titik tengah.', orbit => 'Titik kecil mengorbit mengelilingi titik tengah.', bars => 'Batang-batang menari naik turun mengikuti irama.', salju => 'Bintik salju lembut berjatuhan pelan.', hujan => 'Garis-garis hujan tipis jatuh miring pelan.', bintang => 'Bintang kecil berkilau bergantian.', firefly => 'Bintik kunang-kunang keemasan berkelap-kelip pelan.', comet => 'Jejak komet bercahaya melintas perlahan.', gauge => 'Busur dan jarum meter bergerak mengikuti waktu.', off => 'Paling tenang, hanya jam dan tanggal.');
  my %cf_prev_html = (
    wave    => qq|<div class=cfprev-card>$cf_prev_wave</div>|,
    dots    => qq|<div class=cfprev-card><div class=cfprev-dots>$cf_prev_dots</div></div>|,
    shuttle => qq|<div class=cfprev-card><div class=cfprev-track><div class=cfprev-shuttle></div></div></div>|,
    bar     => qq|<div class=cfprev-card><div class=cfprev-track><div class=cfprev-bar></div></div></div>|,
    ring    => qq|<div class=cfprev-card><div class=cfprev-ringwrap>$cf_prev_ring</div></div>|,
    apt     => qq|<div class=cfprev-card><div class=cfprev-apt>$cf_prev_apt</div></div>|,
    pulse   => qq|<div class=cfprev-card>$cf_prev_pulse</div>|,
    orbit   => qq|<div class=cfprev-card>$cf_prev_orbit</div>|,
    bars    => qq|<div class=cfprev-card><div class=cfprev-eqbars>$cf_prev_bars</div></div>|,
    salju   => qq|<div class=cfprev-card><div class=cfprev-snow>$cf_prev_snow</div></div>|,
    hujan   => qq|<div class=cfprev-card><div class=cfprev-rain>$cf_prev_rain</div></div>|,
    bintang => qq|<div class=cfprev-card><div class=cfprev-stars>$cf_prev_stars</div></div>|,
    firefly => qq|<div class=cfprev-card><div class=cfprev-flywrap>$cf_prev_firefly</div></div>|,
    comet   => qq|<div class=cfprev-card><div class=cfprev-cometwrap>$cf_prev_comet</div></div>|,
    gauge   => qq|<div class=cfprev-card><div class=cfprev-gaugewrap>$cf_prev_gauge</div></div>|,
    off     => qq|<div class=cfprev-off>(ruang tengah kosong)</div>|,
  );
  my $cf_anim_options = '';
  my $cf_anim_previews = '';
  for my $v (qw(wave dots shuttle bar ring apt pulse orbit bars salju hujan bintang firefly comet gauge off)) {
    my $sel = ($cf_anim eq $v) ? ' selected' : '';
    $cf_anim_options .= qq|<option value=$v$sel>$cf_anim_label{$v}</option>|;
    my $disp = ($cf_anim eq $v) ? 'block' : 'none';
    $cf_anim_previews .= qq|<div id=cfPrev-$v style="display:$disp">$cf_prev_html{$v}</div>|;
  }
  my $cf_anim_desc_cur = $cf_anim_desc{$cf_anim} || $cf_anim_desc{wave};

  my $cf_anim_section = qq~
<table width=100% style="margin-top:10px; margin-bottom:10px">
  <tr>
    <td nowrap valign=center><label><b>Card Jam Live</b></label></td>
    <td colspan=2><label><input type=radio name=cf_clock_show value=Y$cf_show_y_ck> Tampilkan</label> <label><input type=radio name=cf_clock_show value=N$cf_show_n_ck> Sembunyikan</label> <span style="color:#666">di halaman CashFlow</span></td>
  </tr>
  <tr><th align=left colspan=3 style="padding:4px 2px; border-bottom:1px solid #999">Animasi Tengah Kartu Jam (halaman Kas)</th></tr>
  <tr><td colspan=3 style="color:#666; padding:4px 2px">Pilih animasi dari dropdown, pratinjau langsungnya muncul di bawah, lalu Simpan. Berlaku untuk akun Anda.</td></tr>
  <tr>
    <td nowrap valign=center><label><b>Animasi</b></label></td>
    <td colspan=2><select name=cf_clock_anim id=cfAnimSelect onChange="cfAnimPreview(this.value)">$cf_anim_options</select></td>
  </tr>
  <tr><td colspan=3 style="color:#666" id=cfAnimDesc>$cf_anim_desc_cur</td></tr>
  <tr><td colspan=3>$cf_anim_previews</td></tr>
</table>
<script>
function cfAnimPreview(v) {
  var ids = ['wave', 'dots', 'shuttle', 'bar', 'ring', 'apt', 'pulse', 'orbit', 'bars', 'salju', 'hujan', 'bintang', 'firefly', 'comet', 'gauge', 'off'];
  var descs = {wave: 'Dua garis gelombang halus mengalir santai.', dots: 'Gelombang titik hijau menuju jam.', shuttle: 'Segmen loading bergerak maju mundur.', bar: 'Mengisi pelan sesuai detik dalam satu menit.', ring: 'Lengkung cincin menutup mengikuti menit.', apt: 'Jendela gedung berkelip seperti lampu apartemen.', pulse: 'Lingkaran detak meluas pelan dari titik tengah.', orbit: 'Titik kecil mengorbit mengelilingi titik tengah.', bars: 'Batang-batang menari naik turun mengikuti irama.', salju: 'Bintik salju lembut berjatuhan pelan.', hujan: 'Garis-garis hujan tipis jatuh miring pelan.', bintang: 'Bintang kecil berkilau bergantian.', firefly: 'Bintik kunang-kunang keemasan berkelap-kelip pelan.', comet: 'Jejak komet bercahaya melintas perlahan.', gauge: 'Busur dan jarum meter bergerak mengikuti waktu.', off: 'Paling tenang, hanya jam dan tanggal.'};
  for (var i = 0; i < ids.length; i++) {
    var el = document.getElementById('cfPrev-' + ids[i]);
    if (el) el.style.display = (ids[i] === v) ? 'block' : 'none';
  }
  var d = document.getElementById('cfAnimDesc');
  if (d && descs[v]) d.textContent = descs[v];
  var p = document.getElementById('cfPrev-' + v);
  if (p) { p.classList.remove('cfprev-show'); void p.offsetWidth; p.classList.add('cfprev-show'); }
}
</script>
~;

  $form->header;

  print qq|
<body>
<style>
\@keyframes prefFadeUp { from {opacity:0; transform:translateY(16px)} to {opacity:1; transform:none} }
.pref-anim-in { animation:prefFadeUp .55s ease both; }
\\@media (prefers-reduced-motion: reduce) { .pref-anim-in { animation:none; } }
</style>


<form method=post action=$form->{script}>

<table width=100% class=pref-anim-in>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr>
    <td>
      <table width=100%>
        <tr valign=top>
	  <td width=50%>
	    <table>
	      <tr>
	        <td></td>
	        <td width=99%></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Password').qq|</th>
		<td><input type=password name=new_password value="$myconfig{password}" size=10></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Confirm').qq|</th>
		<td><input type=password name=confirm_password value="$myconfig{password}" size=10></td>
	      </tr>
              $adminname
	      <tr valign=top>
	        <th align=right>|.$locale->text('Signature').qq|</th>
		<td><textarea name="signature" rows="3" cols="35">$form->{signature}</textarea></td>
	      </tr>
	    </table>
	  </td>
	  <td>
	    <table>
	      <tr>
		<th align=right>|.$locale->text('Date Format').qq|</th>
		<td><select name=dateformat>|
		.$form->select_option($form->{selectdateformat}, $myconfig{dateformat})
		.qq|</select></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Number Format').qq|</th>
		<td><select name=numberformat>|
		.$form->select_option($form->{selectnumberformat}, $myconfig{numberformat})
		.qq|</select></td>
	      </tr>
              <tr>
                <th align=right nowrap>|.$locale->text('Multibyte Encoding').qq|</th>
                <td><select name=encoding>|.$form->select_option($selectencoding, $myconfig{charset},1,1).qq|</select></td>
              </tr>
	      <tr>
		<th align=right>|.$locale->text('Dropdown Limit').qq|</th>
		<td><input name=vclimit class="inputright" size=10 value="$myconfig{vclimit}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Menu Width').qq|</th>
		<td><input name=menuwidth class="inputright" size=10 value="$myconfig{menuwidth}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Language').qq|</th>
		<td><select name=countrycode>|
		.$form->select_option($form->{selectcountrycode}, $myconfig{countrycode}, undef, 1)
		.qq|</select></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Session Timeout').qq|</th>
		<td><input name=timeout class="inputright" size=10 value="$myconfig{timeout}"></td>
	      </tr>
	      <tr>
		<th align=right>|.$locale->text('Stylesheet').qq|</th>
		<td><select name=usestylesheet>|
		.$form->select_option($form->{selectstylesheet}, $myconfig{stylesheet})
		.qq|</select></td>
	      </tr>
	      $outputformat
	      $printer
	    </table>
	  </td>
	</tr>
      </table>
    </td>
  <tr>
    <td>
      $cf_anim_section
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->hide_form(qw(type oldpassword path login));
  
  if ($form->{login} ne "admin\@$myconfig{dbname}") {
    $form->hide_form(qw(name email));
  }

  print qq|
$cf_prev_style
<input type=submit class=submit name=action value="|.$locale->text('Save').qq|">|;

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


sub save_defaults {

  if (AM->save_defaults(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Defaults saved!'));
  } else {
    $form->error($locale->text('Cannot save defaults!'));
  }

}


sub save_taxes {

  for (split / /, $form->{taxaccounts}) {
    ($accno, $i) = split /_/, $_;
    if ($accno eq $sameaccno && $i > 1) {
      $j = $i - 1;
      if (! $form->{"validto_$j"}) {
	$form->error($locale->text('Valid To date missing for').qq| $form->{"taxdescription_$j"}|);
      }
    }
    $sameaccno = $accno;
  }

  if (AM->save_taxes(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Taxes saved!'));
  } else {
    $form->error($locale->text('Cannot save taxes!'));
  }

}


sub save_preferences {

  $form->{stylesheet} = $form->{usestylesheet};
  $form->{cf_clock_anim} = 'wave' unless $form->{cf_clock_anim} =~ /^(wave|dots|shuttle|bar|ring|apt|pulse|orbit|bars|salju|hujan|bintang|firefly|comet|gauge|off)$/;
  $form->{cf_clock_show} = ($form->{cf_clock_show} eq 'N') ? 'N' : 'Y';

  if ($form->{new_password} eq $form->{oldpassword}) {
    $form->{encrypted} = 1;
  } else {
    if ($form->{new_password}) {
      $form->error('Password may not contain ? or &') if $form->{new_password} =~ /\?|\&/;
      if ($form->{new_password} ne $form->{confirm_password}) {
	$form->error($locale->text('Password does not match!'));
      }
    }
  }
  $form->{password} = $form->{new_password}; 
  $form->{tan} = $myconfig{tan};
  $form->{charset} = $form->{encoding};

  if (AM->save_preferences(\%$form, $memberfile, $userspath)) {
    # Bila password ikut diganti, create_config menerbitkan cookie baru;
    # kirimkan ke browser sekarang karena redirect tidak mengirim cookie.
    # Password tidak berubah: sessioncookie kosong, cookie lama tetap dipakai.
    $form->set_cookie if $form->{sessioncookie};
    $form->redirect($locale->text('Preferences saved!'));
  } else {
    $form->error($locale->text('Cannot save preferences!'));
  }

}


sub backup {

  if ($form->{media} eq 'email') {
    $form->error($locale->text('No email address for')." $myconfig{name}") unless ($myconfig{email});
    
    $form->{OUT} = "$sendmail";

  }

  $SIG{INT} = 'IGNORE';
  AM->backup(\%myconfig, \%$form, $userspath, $gzip);

  if ($form->{media} eq 'email') {
    $form->redirect($locale->text('Backup sent to').qq| $myconfig{email}|);
  }

}


sub restore {

  $form->{title} = $locale->text('Restore');

  $form->helpref("restore", $myconfig{countrycode});

  $form->header;

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};;

  $form->{nextsub} = "get_dataset";
  $form->{action} = "continue";

print qq|
<body>

<form enctype="multipart/form-data" method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr>
	  <th align="right">|.$locale->text('Backup File').qq|</th>
	  <td>
	    <input name=data size=60 type=file>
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

  $form->hide_form(qw(nextsub login path));

  print qq|
<input name=action class=submit type=submit value="|.$locale->text('Continue').qq|">
</form>

</body>
</html>
|;

}


sub get_dataset {

  if ($form->{tmpfile} =~ /\.gz$/) {
    if ($gzip) {
      ($gzip) = split / /, $gzip;
    } else {
      unlink "$userspath/$form->{tmpfile}";
      $form->error($locale->text('Cannot process gzipped file!'));
    }

    @args = ("$gzip", '-d', "$userspath/$form->{tmpfile}");
    system(@args) == 0 or $form->error($locale->text('gzip failed!'));

    $form->{tmpfile} =~ s/\..*//;
    @e = split /\./, $form->{filename};
    pop @e;
    if (@e) {
      $form->{filename} = join '.', @e;
    }
  }

  open(FH, "$userspath/$form->{tmpfile}") or $form->error("$userspath/$form->{tmpfile} : $!");
  open(SP, ">$spool/$myconfig{dbname}/$form->{filename}") or $form->error("$spool/$myconfig{dbname}/$form->{filename} : $!");
  
  for (<FH>) {
    print SP $_;
    if (/-- Version:/) {
      @d = split / /, $_;
      $form->{restoredbversion} = $d[2];
      chop $form->{restoredbversion};
    }
    if (/-- Dataset:/) {
      @d = split / /, $_;
      $form->{restoredbname} = $d[2];
      chop $form->{restoredbname};
    }
  }
  close(FH);
  close(SP);

  unlink "$userspath/$form->{tmpfile}";
  
  unless ($form->{restoredbversion} && $form->{restoredbname}) {
    unlink "$spool/$myconfig{dbname}/$form->{filename}";
    $form->error($locale->text('Not a SQL-Ledger backup!'));
  }
  
  if ($myconfig{dbname} ne $form->{restoredbname}) {
    $dbname = qq|
  <tr>
    <td><b>|.$locale->text('Dataset different!').qq|</b>
<br><b>$myconfig{dbname}</b> |.
$locale->text('will be restored with data from').qq| <b>$form->{restoredbname}</b></td>
  </tr>
|;
  } else {
    $dbname = qq|
  <tr>
    <th align=left>|.$locale->text('Restoring Dataset:').qq| $myconfig{dbname}</th>
  </tr>
|;
  }

  if ($form->{dbversion} ne $form->{restoredbversion}) {
    if ($form->{restoredbversion} gt $form->{dbversion}) {
      unlink "$spool/$myconfig{dbname}/$form->{filename}";
      $form->error($locale->text('Dataset version newer, SQL-Ledger must first be upgraded!'));
    }

    $dbversion = qq|
  <tr>
    <td><b>|.$locale->text('Dataset Version different!').qq|</b>
<br>|.$locale->text('Dataset will be upgraded to').qq| <b>$form->{dbversion}</b></td>
  </tr>
|;

  } else {
    $dbversion = qq|
  <tr>
    <th align=left>|.$locale->text('Dataset Version:').qq| $form->{dbversion}</th>
  </tr>
|;
  }

  $form->{title} = $locale->text('Restore');

  $form->helpref("restore", $myconfig{countrycode});
  
  $form->header;

print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  $dbname
  $dbversion
</table>

<hr size=3 noshade>

<br>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">
|;

  $form->{nextsub} = "do_restore";
  $form->{action} = "do_restore";

  $form->hide_form(qw(restoredbversion filename nextsub action login path));

  print qq|
</form>

</body>
</html>
|;

}


sub do_restore {

  $form->header;

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};

  open FH, ">$userspath/$myconfig{dbname}.LCK" or $form->error($!);
  close(FH);
  
  $form->info($locale->text('Restoring dataset version')." $form->{restoredbversion}\n");

  if ($ok = AM->restore(\%myconfig, \%$form, "$spool/$myconfig{dbname}/$form->{filename}")) {
    $form->info($locale->text('done')."\n");
  } else {
    $form->info($locale->text('failed!')."\n");
  }

  unlink "$spool/$myconfig{dbname}/$form->{filename}";

  if ($ok) {
    if ($form->{dbversion} ne $form->{restoredbversion}) {
      &upgrade_dataset;
    }
  }
  
  unlink "$userspath/$myconfig{dbname}.LCK";
  
}


sub upgrade_dataset {

  $user = new User $memberfile, $form->{login};

  open FH, ">$userspath/$myconfig{dbname}.LCK" or $form->error($!);
  
  for (qw(dbname dbhost dbport dbdriver dbuser)) { $form->{$_} = $myconfig{$_} }
  $form->{dbpasswd} = unpack 'u', $myconfig{dbpasswd};
  
  $form->info($locale->text('Upgrading to Version')." $form->{dbversion} ... \n");
  
  # required for Oracle
  $form->{dbdefault} = $sid;

  $user->dbupdate(\%$form);

  unlink "$userspath/$myconfig{dbname}.LCK";

  $form->info($locale->text('done'));

}


sub audit_control {

  $form->{title} = $locale->text('Audit Control');

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};
  
  AM->closedto(\%myconfig, \%$form);
  
  my %checked;
  for (qw(revtrans audittrail)) { $checked{$_} = "checked" if $form->{$_} }
 
  $form->helpref("audit_control", $myconfig{countrycode});
  
  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Enforce transaction reversal for all dates').qq|</th>
	  <td><input name=revtrans class=checkbox type=checkbox value="1" $checked{revtrans}></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Close Books up to').qq|</th>
	  <td><input name=closedto size=11 class=date title="$myconfig{dateformat}" value=$form->{closedto}>|.&js_calendar("main", "closedto").qq|</td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Activate Audit trail').qq|</th>
	  <td><input name=audittrail class=checkbox type=checkbox value="1" $checked{audittrail}></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Remove Audit trail up to').qq|</th>
	  <td><input name=removeaudittrail size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "removeaudittrail").qq|</td>
	</tr>
      </table>
    </td>
  </tr>
</table>

<hr size=3 noshade>

<br>
<input type=submit class=submit name=action value="|.$locale->text('Continue').qq|">
|;

  $form->{nextsub} = "doclose";
  $form->{action} = "doclose";

  $form->hide_form(qw(nextsub action login path));

  print qq|
</form>

</body>
</html>
|;

}


sub doclose {

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};

  AM->closebooks(\%myconfig, \%$form);

  my $msg;
  if ($form->{revtrans}) {
    $msg = $locale->text('Transaction reversal enforced for all dates');
  } else {
    
    if ($form->{closedto}) {
      $msg = $locale->text('Books closed up to')
      ." ".$locale->date(\%myconfig, $form->{closedto}, 1);
    } else {
      $msg = $locale->text('Books are open');
    }
  }

  $msg .= "<p>";
  if ($form->{audittrail}) {
    $msg .= $locale->text('Audit trail enabled');
  } else {
    $msg .= $locale->text('Audit trail disabled');
  }

  $msg .= "<p>";
  if ($form->{removeaudittrail}) {
    $msg .= $locale->text('Audit trail removed up to')
    ." ".$locale->date(\%myconfig, $form->{removeaudittrail}, 1);
  }

  $form->redirect($msg);
  
}


sub audit_log {

  AM->audit_log_links(\%myconfig, \%$form);
  
  if (@{ $form->{all_employee} }) {
    $form->{selectemployee} = "\n";
    for (@{ $form->{all_employee} }) { $form->{selectemployee} .= qq|$_->{name}--$_->{id}\n| }

  $employee = qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Employee').qq|</th>
	  <td><select name=employee>|
	  .$form->select_option($form->{selectemployee}, undef, 1)
	  .qq|</select>
	  </td>
|;
  
  }

  if (@{ $form->{all_action} }) {
    $form->{selectaction} = "\n";
    for (@{ $form->{all_action} }) { $form->{selectaction} .= qq|$_->{action}\n| }

  $action = qq|
        <tr>
	  <th align=right nowrap>|.$locale->text('Action').qq|</th>
	  <td><select name=logaction>|
	  .$form->select_option($form->{selectaction})
	  .qq|</select>
	  </td>
|;
  }

	  

  $form->{title} = $locale->text('Audit Log') . " / $form->{company}";

  $form->helpref("audit_log", $myconfig{countrycode});

  $form->header;

  &calendar;

  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        $employee
	$action
	<tr>
	  <th align=right nowrap>|.$locale->text('Reference').qq|</th>
	  <td><input name=reference></td>
        </tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('From').qq|</th>
	  <td><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdatefrom").qq|
	  <b>|.$locale->text('To').qq|</b>
	  <input name=transdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdateto").qq|</td>
        </tr>
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
<input class=submit type=submit name=action value="|.$locale->text('Continue').qq|">
|;

  $form->{nextsub} = "list_audit_log";
  $form->hide_form(qw(nextsub path login));

  print qq|

</form>

</body>
</html>
|;

}


sub list_audit_log {

  # Default: terbaru di atas, agar entri hari ini langsung terlihat
  # di bawah baris sesi tanpa harus menggulir seluruh tabel;
  # pilihan urut eksplisit dari header kolom tetap dipakai.
  $form->{direction} = 'DESC' unless $form->{direction};

  AM->audit_log(\%myconfig, \%$form);

  $form->helpref("audit_trail", $myconfig{countrycode});
  
  # construct href
  $href = qq|$form->{script}?action=list_audit_log|;
  for (qw(oldsort direction path login)) { $href .= qq|&$_=$form->{$_}| }

  # construct callback

  $form->sort_order();
  
  $callback = qq|$form->{script}?action=list_audit_log|;
  for (qw(oldsort direction path login)) { $callback .= qq|&$_=$form->{$_}| }

  if ($form->{employee}) {
    ($employee) = split /--/, $form->{employee};
    $callback .= "&employee=".$form->escape($form->{employee},1);
    $href .= "&employee=".$form->escape($form->{employee});
    $option = $locale->text('Employee')." : $employee";
  }
  if ($form->{logaction}) {
    $callback .= "&logaction=$form->{logaction}";
    $href .= "&logaction=$form->{logaction}";
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Action')." : $form->{logaction}";
  }
  if ($form->{reference}) {
    $callback .= "&reference=".$form->escape($form->{reference},1);
    $href .= "&reference=".$form->escape($form->{reference});
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Reference')." : $form->{reference}";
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

  @column_index = $form->sort_columns(qw(transdate transtime tablename reference trans_id formname action name employeenumber login));
  
  $column_header{transdate} = qq|<th><a class=listheading href=$href&sort=transdate>|.$locale->text('Date').qq|</a></th>|;
  $column_header{transtime} = qq|<th class=listheading>|.$locale->text('Time').qq|</th>|;
  $column_header{name} = qq|<th><a class=listheading href=$href&sort=name>|.$locale->text('Employee').qq|</a></th>|;
  $column_header{employeenumber} = qq|<th><a class=listheading href=$href&sort=employeenumber>|.$locale->text('Number').qq|</a></th>|;
  $column_header{tablename} = qq|<th><a class=listheading href=$href&sort=tablename>|.$locale->text('Table').qq|</a></th>|;
  $column_header{reference} = qq|<th><a class=listheading href=$href&sort=reference>|.$locale->text('Reference').qq|</a></th>|;
  $column_header{trans_id} = qq|<th><a class=listheading href=$href&sort=trans_id>|.$locale->text('ID').qq|</a></th>|;
  $column_header{formname} = qq|<th><a class=listheading href=$href&sort=formname>|.$locale->text('Form').qq|</a></th>|;
  $column_header{action} = qq|<th><a class=listheading href=$href&sort=action>|.$locale->text('Action').qq|</a></th>|;
  $column_header{login} = qq|<th><a class=listheading href=$href&sort=login>|.$locale->text('Login').qq|</a></th>|;
  
  # Pengguna yang sedang login, dari penanda sesi users/<login>.active
  # yang diperbarui selama sesi dipakai (User::touch_session). Batas
  # kedaluwarsa mengikuti User::session_timeout (maksimum 30 menit),
  # sama seperti aturan penolakan login baru di perangkat lain. Baris
  # ini hanya tampilan di tabel hasil: tidak ditulis ke audittrail.
  my @session_rows = ();
  my $main_dbh;
  for my $actfile (glob("$userspath/*.active")) {
    my ($slogin) = $actfile =~ m{([^/]+)\.active$};
    next unless $slogin;
    my $mtime = (stat $actfile)[9];
    next unless $mtime;

    my ($sname, $stimeout);
    if (open(my $cfh, '<', "$userspath/$slogin.conf")) {
      my $conf = do { local $/; <$cfh> };
      close($cfh);
      ($sname) = ($conf || '') =~ /\bname\s*=>\s*'([^']*)'/;
      ($stimeout) = ($conf || '') =~ /\btimeout\s*=>\s*'(\d+)'/;
    }
    next unless (time - $mtime) < User::session_timeout($stimeout);

    my @lt = localtime($mtime);
    my $sdate = $myconfig{dateformat} || 'yyyy-mm-dd';
    $sdate =~ s/yy$/yyyy/;
    $sdate =~ s/yyyyyy/yyyy/;
    $sdate =~ s/yyyy/$lt[5] + 1900/e;
    $sdate =~ s/yy/sprintf('%02d', ($lt[5] + 1900) % 100)/e;
    $sdate =~ s/mm/sprintf('%02d', $lt[4] + 1)/e;
    $sdate =~ s/dd/sprintf('%02d', $lt[3])/e;
    my $stime = sprintf('%02d:%02d:%02d', $lt[2], $lt[1], $lt[0]);

    # IP sesi dari entri login terakhir pengguna ini di audit trail
    # dataset yang sedang dibuka (Reference pada entri login berisi IP).
    # Sesi dari dataset lain tidak dicari IP-nya di database ini.
    my $sip = '';
    my $sempid = '';
    my $sempno = '';
    my ($sbase, $sdataset) = split /@/, $slogin;
    if ($sdataset && $sdataset eq $myconfig{dbname} || !$sdataset) {
      eval {
        $main_dbh ||= $form->dbconnect(\%myconfig);
        my $qbase = $main_dbh->quote($sbase);
        if ($sbase eq 'admin') {
          my ($sref) = $main_dbh->selectrow_array(qq|SELECT reference FROM audittrail WHERE employee_id = 0 AND action = 'login' ORDER BY transdate DESC LIMIT 1|);
          $sip = $sref || '';
          $sempid = 0;
        } else {
          my ($eid, $eno, $sref) = $main_dbh->selectrow_array(qq|SELECT e.id, e.employeenumber, a.reference FROM audittrail a JOIN employee e ON (e.id = a.employee_id) WHERE e.login = $qbase AND a.action = 'login' ORDER BY a.transdate DESC LIMIT 1|);
          $sempid = $eid || '';
          $sempno = $eno || '';
          $sip = $sref || '';
        }
      };
    }
    push @session_rows, {
      transdate => $sdate,
      transtime => $stime,
      tablename => '',
      reference => $sip,
      trans_id => $sempid,
      formname => '',
      action => $locale->text('currently logged in'),
      name => $form->quote($sname || $slogin),
      employeenumber => $sempno,
      login => $form->quote($slogin),
      employee_id => $sempid,
    };
  }
  $main_dbh->disconnect if $main_dbh;


  $form->{title} = $locale->text('Audit Log') . " / $form->{company}";

  $form->header;

  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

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
        <tr class=listheading>|;

  for (@column_index) { print "\n$column_header{$_}" }
  
  print qq|
        </tr>
|;

  # add sort and escape callback
  $callback .= "&sort=$form->{sort}";
  $form->{callback} = $callback;
  $callback = $form->escape($callback);

  %formname = ( part => { ic => { module => 'ic', param => [ 'item=part' ] } },
              service => { ic => { module => 'ic', param => [ 'item=service' ] } },
              kit => { ic => { module => 'ic', param => [ 'item=kit' ] } },
	      assembly => { ic => { module => 'ic', param => [ 'item=assembly' ] } },
	      transaction => { ar => { module => 'ar', param => [ 'type=transaction' ] },
	                       ap => { module => 'ap', param => [ 'type=transaction' ] },
	                       gl => { module => 'gl' } },
	      credit_note => { ar => { module => 'ar', param => [ 'type=credit_note' ] } },
	      debit_note => { ap => { module => 'ap', param => [ 'type=debit_note' ] } },
	      invoice => { ar => { module => 'is', param => [ 'type=invoice' ] },
	                   ap => { module => 'ir', param => [ 'type=invoice' ] } },
	      deposit => { ar => { module => 'ar', param => [ 'type=transaction' ] } },		   
	      'pre-payment' => { ap => { module => 'ap', param => [ 'type=transaction' ] } },		   
              pos_invoice => { ar => { module => 'ps' } },
	      credit_invoice => { ar => { module => 'is', param => [ 'type=credit_invoice' ] } },
	      debit_invoice => { ap => { module => 'ir', param => [ 'type=debit_invoice' ] } },
	      sales_order => { oe => { module => 'oe', param => [ 'type=sales_order', 'vc=customer' ] } },
	      purchase_order => { oe => { module => 'oe', param => [ 'type=purchase_order', 'vc=vendor' ] } },
	      sales_quotation => { oe => { module => 'oe', param => [ 'type=sales_quotation', 'vc=customer' ] } },
	      request_quotation => { oe => { module => 'oe', param => [ 'type=request_quotation' ] } },
	      timecard => { jcitems => { module => 'jc', param => [ 'type=timecard', 'project=project' ] } },
	      storescard => { jcitems => { module => 'jc', param => [ 'type=storescard', 'project=job' ] } },
	      yearend => { gl => { module => 'gl' } },
	    );

  # Baris pengguna yang sedang login menyatu di tabel hasil yang sama,
  # di atas baris audit trail, dengan Action 'currently logged in'
  # agar berbeda dari entri login yang tersimpan di audit trail.
  foreach my $sref (@session_rows) {

    for (@column_index) { $column_data{$_} = "<td>$sref->{$_}&nbsp;</td>" }

    # Nama employee bisa diklik ke data employee, sama seperti baris
    # bawaan (admin dan user tanpa data employee tampil biasa).
    if ($sref->{employee_id}) {
      $href = "hr.pl?action=edit&db=employee&id=$sref->{employee_id}";
      for (qw(path login)) {
        $href .= "&$_=$form->{$_}";
      }
      $href .= "&callback=$callback";
      $column_data{name} = qq|<td><a href=$href>$sref->{name}</td>|;
    }

    $j++; $j %= 2;

    print "
        <tr class=listrow$j>";

    for (@column_index) { print "\n$column_data{$_}" }

    print qq|
        </tr>
|;

  }
  foreach $ref (@{ $form->{ALL} }) {

    for (@column_index) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }

    if ($ref->{trans_id} && $ref->{action} ne 'deleted') {
      if ($formname{$ref->{formname}}) {
	$href = "$formname{$ref->{formname}}{$ref->{tablename}}{module}.pl?action=edit&id=$ref->{trans_id}";
	for (qw(path login)) {
	  $href .= "&$_=$form->{$_}";
	}
	for (@{ $formname{$ref->{formname}}{$ref->{tablename}}{param} }) {
	  $href .= "&$_";
	}
	$href .= "&callback=$callback";
	$column_data{trans_id} = qq|<td><a href=$href>$ref->{trans_id}</td>|;
      }
    }
    
    if ($ref->{login} ne 'admin') {
      $href = "hr.pl?action=edit&db=employee&id=$ref->{employee_id}";
      for (qw(path login)) {
	$href .= "&$_=$form->{$_}";
      }
      $href .= "&callback=$callback";
      $column_data{name} = qq|<td><a href=$href>$ref->{name}</td>|;
    }
    
    # Login bawaan ditampilkan lengkap dengan datasetnya (mis. tia@db1),
    # sama seperti baris pengguna yang sedang login di atas.
    if ($column_data{login} && $ref->{login} && $ref->{login} !~ /@/) {
      $column_data{login} = "<td>$ref->{login}\@$myconfig{dbname}&nbsp;</td>";
    }
    $j++; $j %= 2;

    print "
        <tr class=listrow$j>";

    for (@column_index) { print "\n$column_data{$_}" }

    print qq|
        </tr>
|;

  }

  print qq|
    </table>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
|;

  $form->hide_form(qw(callback path login sort));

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


sub add_warehouse {

  $form->{title} = $locale->text('Add Warehouse');
  
  $form->{callback} = "$form->{script}?action=add_warehouse&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &warehouse_header;
  &form_footer;

}


sub edit_warehouse {

  $form->{title} = $locale->text('Edit Warehouse');

  AM->get_warehouse(\%myconfig, \%$form);

  &warehouse_header;
  &form_footer;

}


sub list_warehouse {

  AM->warehouses(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_warehouse";

  $form->{callback} = "$form->{script}?action=list_warehouse";

  for (qw(path login)) { $form->{callback} .= "&$_=$form->{$_}" }
  
  my $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Warehouses') . " / $form->{company}";

  my @column_index = $form->sort_columns(qw(description address up down));

  my %column_data;
  
  $column_data{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_data{address} = qq|<th class=listheading>|.$locale->text('Address').qq|</th>|;
  $column_data{up} = qq|<th width=1% class=listheading>&nbsp;</th>|;
  $column_data{down} = qq|<th width=1% class=listheading>&nbsp;</th>|;

  $form->helpref("list_warehouse", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $column_data{description} = qq|<td><a href=$form->{script}?action=edit_warehouse&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</td>|;
   $column_data{address} = qq|<td>$ref->{address1} $ref->{address2} $ref->{city} $ref->{state} $ref->{zipcode} $ref->{country}</td>|;
   $column_data{up} = qq|<td><a href=$form->{script}?action=move&db=warehouse&fld=id&id=$ref->{id}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   $column_data{down} = qq|<td><a href=$form->{script}?action=move&db=warehouse&fld=id&id=$ref->{id}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;

   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>
|;

  $form->{type} = "warehouse";

  $form->hide_form(qw(type callback path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Add Warehouse').qq|">|;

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



sub warehouse_header {

  $form->{description} = $form->quote($form->{description});

  my $description;
  my $rows;
  
  if (($rows = $form->numtextrows($form->{description}, 60)) > 1) {
    $description = qq|<textarea name="description" rows=$rows cols=60 wrap=soft>$form->{description}</textarea>|;
  } else {
    $description = qq|<input name=description size=60 value="|.$form->quote($form->{description}).qq|">|;
  }

  $form->helpref("warehouse", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<input type=hidden name=id value=$form->{id}>
<input type=hidden name=type value=warehouse>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <th align=right>|.$locale->text('Description').qq|</th>
    <td>$description</td>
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
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

}


sub save_warehouse {

  $form->isblank("description", $locale->text('Description missing!'));
  if (AM->save_warehouse(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Warehouse saved!'));
  }
  
  $form->error($locale->text('Failed to save Warehouse!'));

}


sub delete_warehouse {

  if (AM->delete_warehouse(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Warehouse deleted!'));
  }
  
  $form->error($locale->text('Failed to delete Warehouse!'));

}


sub yearend {

  AM->earningsaccounts(\%myconfig, \%$form);
  
  for (@{ $form->{chart} }) { $form->{selectchart} .= "$_->{accno}--$_->{description}\n" }
  
  $checked{accrual} = "checked" if $form->{method} eq 'accrual';
  $checked{cash} = "checked" if $form->{method} eq 'cash';
  
  $form->{title} = $locale->text('Yearend') . " / $form->{company}";
  
  $form->helpref("yearend", $myconfig{countrycode});
  
  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Date').qq| <font color=red>*</font></th>
	  <td><input name=todate size=11 class=date title="$myconfig{dateformat}" value=$todate>|.&js_calendar("main", "todate").qq|</td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Reference').qq|</th>
	  <td><input name=reference size=20></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Description').qq|</th>
	  <td><textarea name=description rows=3 cols=50 wrap=soft></textarea></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Retained Earnings').qq|</th>
	  <td><select name=accno>|
	  .$form->select_option($form->{selectchart})
	  .qq|</select></td>
	</tr>
	<tr>
          <th align=right>|.$locale->text('Method').qq|</th>
          <td><input name=method class=radio type=radio value=accrual $checked{accrual}>&nbsp;|.$locale->text('Accrual').qq|&nbsp;<input name=method class=radio type=radio value=cash $checked{cash}>&nbsp;|.$locale->text('Cash').qq|</td>
        </tr>
      </table>
    </td>
  </tr>
</table>

<hr size=3 noshade>

|;

  $form->{l_accno} = "Y";
  $form->{nextsub} = "generate_yearend";

  $form->hide_form(qw(l_accno nextsub precision path login));
  
  print qq|
<input class=submit type=submit name=action value="|.$locale->text('Continue').qq|">|;

}


sub generate_yearend {

  $form->isblank("todate", $locale->text('Yearend date missing!'));

  RP->yearend_statement(\%myconfig, \%$form);
  
  $form->{transdate} = $form->{todate};

  my $earnings = 0;
  my $ok;

  $form->{rowcount} = 1;
  for (keys %{ $form->{I} }) {
    if ($form->{I}{$_}{charttype} eq "A") {
      $form->{"debit_$form->{rowcount}"} = $form->{I}{$_}{amount};
      $earnings += $form->{I}{$_}{amount};
      $form->{"accno_$form->{rowcount}"} = $_;
      $form->{rowcount}++;
      $ok = 1;
    }
  }

  for (keys %{ $form->{E} }) {
    if ($form->{E}{$_}{charttype} eq "A") {
      $form->{"credit_$form->{rowcount}"} = $form->{E}{$_}{amount} * -1;
      $earnings += $form->{E}{$_}{amount};
      $form->{"accno_$form->{rowcount}"} = $_;
      $form->{rowcount}++;
      $ok = 1;
    }
  }
  if ($earnings > 0) {
    $form->{"credit_$form->{rowcount}"} = $earnings;
    $form->{"accno_$form->{rowcount}"} = $form->{accno}
  } else {
    $form->{"debit_$form->{rowcount}"} = $earnings * -1;
    $form->{"accno_$form->{rowcount}"} = $form->{accno}
  }

  if ($ok && $earnings) {
    if (AM->post_yearend(\%myconfig, \%$form)) {
      $form->redirect($locale->text('Yearend posted!'));
    } else {
      $form->error($locale->text('Yearend posting failed!'));
    }
  } else {
    $form->error('Nothing to do!');
  }
  
}



sub company_logo {

  AM->company_defaults(\%myconfig, \%$form);
  $form->{address} =~ s/\n/<br>/g;
  
  $form->{stylesheet} = $myconfig{stylesheet};

  $form->{title} = $locale->text('About');

  if ($form->{username}) {
    $user = qq|
  <tr>
    <th align=right>|.$locale->text('User').qq|</th>
    <td>$form->{username}</td>
  </tr>
|;
  }

  if ($myconfig{dbhost}) {
    $dbhost = qq|
  <tr>
    <th align=right>|.$locale->text('Database Host').qq|</th>
    <td>$myconfig{dbhost}</td>
  </tr>
|;
  }


  # create the logo screen
  $form->header;

  print qq|
<body>

<pre>





</pre>
<center>
<a href="http://www.sql-ledger.com" target=_blank><img src=$images/sql-ledger.png border=0></a>
<h1 class=login>|.$locale->text('Version').qq| $form->{version}</h1>

<p>
|.$locale->text('Licensed to').qq|
<p>
<b>
$form->{company}
<br>$form->{address}
</b>

<p>
<table border=0>
  $user
  <tr>
    <th align=right>|.$locale->text('Dataset').qq|</th>
    <td>$myconfig{dbname}</td>
  </tr>
  $dbhost
</table>

</center>

</body>
</html>
|;

}


sub recurring_transactions {

# $locale->text('Day')
# $locale->text('Days')
# $locale->text('Month')
# $locale->text('Months')
# $locale->text('Week')
# $locale->text('Weeks')
# $locale->text('Year')
# $locale->text('Years')

  $form->{stylesheet} = $myconfig{stylesheet};

  $column_data{id} = "";

  AM->recurring_transactions(\%myconfig, \%$form);

  $form->{title} = $locale->text('Recurring Transactions') . " / $form->{company}";

  my $href = "$form->{script}?action=recurring_transactions";
  for (qw(path login)) { $href .= qq|&$_=$form->{$_}| }
  my $callback = $href;
  for (qw(direction oldsort)) { $href .= qq|&$_=$form->{$_}| }
  
  $form->sort_order();
  
  my @column_index = qw(ndx masterinvoice reference description vcnumber name address site sales);
  
  push @column_index, qw(nextdate enddate id amount curr repeat howmany recurringemail recurringprint);

  my $colspan = $#column_index + 1;
  my $master_count = 0;
  for (keys %{ $form->{transactions} }) { $master_count += @{ $form->{transactions}{$_} } }
  my $count_text = $master_count." ".$locale->text('Invoice');
  my $total_amount = 0;

  my %column_data;

  $form->{allbox} = ($form->{allbox}) ? "checked" : "";
  $action = ($form->{deselect}) ? "deselect_all" : "select_all";
  $column_data{ndx} = qq|<th class=listheading width=1%><input name="allbox" type=checkbox class=checkbox value="1" $form->{allbox} onChange="CheckAll(); javascript:document.main.submit()"><input type=hidden name=action value="$action"></th>|;
  $column_data{masterinvoice} = "<th class=listheading nowrap>Master Inv</th>";
  
  $column_data{reference} = "<th><a class=listheading href=$href&sort=reference>".$locale->text('Reference').qq"</a></th>";
  $column_data{id} = "<th class=listheading>".$locale->text('ID')."</th>";
  $column_data{description} = "<th><a class=listheading href=$href&sort=description>".$locale->text('Description')."</th>";
  $column_data{name} = "<th nowrap><a class=listheading href=$href&sort=name>".$locale->text('Company Name')."</th>";
  $column_data{vcnumber} = "<th nowrap><a class=listheading href=$href&sort=vcnumber>Company Num</a></th>";
  $column_data{address} = "<th class=listheading nowrap>".$locale->text('Address')."</th>";
  $column_data{site} = "<th class=listheading nowrap>".$locale->text('Site')."</th>";
  $column_data{sales} = "<th class=listheading nowrap>Sales Person</th>";
  $column_data{nextdate} = "<th><a class=listheading href=$href&sort=nextdate>".$locale->text('Next')."</a></th>";
  $column_data{enddate} = "<th><a class=listheading href=$href&sort=enddate>".$locale->text('Ends')."</a></th>";
  $column_data{amount} = "<th class=listheading>".$locale->text('Amount')."</th>";
  $column_data{curr} = "<th class=listheading>&nbsp;</th>";
  $column_data{repeat} = "<th class=listheading>".$locale->text('Every')."</th>";
  $column_data{howmany} = "<th class=listheading>".$locale->text('Times')."</th>";
  $column_data{recurringemail} = "<th class=listheading nowrap>".$locale->text('E-mail')."</th>";
  $column_data{recurringprint} = "<th class=listheading>".$locale->text('Print')."</th>";

  if ($form->{direction} eq 'ASC') {
    $callback .= "&direction=DESC";
  } else {
    $callback .= "&direction=ASC";
  }
  $callback = $form->escape("$callback&sort=$form->{sort}");

  $form->helpref("recurring_transactions", $myconfig{countrycode});
  
  # create the logo screen
  $form->header;

  &calendar;

  &check_all(qw(allbox ndx_));

print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td colspan=$colspan>$count_text</td>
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

  my $i = 1;
  my $j;
  my $k;
  my %tr = ( ar => $locale->text('AR'),
             ap => $locale->text('AP'),
	     gl => $locale->text('GL'),
	     so => $locale->text('Sales Orders'),
	     po => $locale->text('Purchase Orders'),
	   );
  my %f = &formnames;
  my @f;
  my $ref;
  my $unit;
  my $repeat;
  my $reference;
  my $module;
  my $type;
  
  foreach my $transaction (sort keys %{ $form->{transactions} }) {
    print qq|
        <tr>
	  <th class=listheading colspan=$colspan>$tr{$transaction}</th>
	</tr>
|;
    
    foreach $ref (@{ $form->{transactions}{$transaction} }) {

      for (@column_index) { $column_data{$_} = "<td>$ref->{$_}</td>" }

      my @address_parts = grep { $_ } @{$ref}{qw(address1 address2 city zipcode country)};
      $column_data{address} = "<td nowrap>".join(', ', @address_parts)."</td>";
      $column_data{site} = "<td nowrap>$ref->{site}&nbsp;</td>";
      $column_data{sales} = "<td nowrap>$ref->{sales}&nbsp;</td>";

      for (qw(nextdate enddate)) { $column_data{$_} = "<td nowrap>$ref->{$_}</td>" }
      
      if ($ref->{repeat} > 1) {
	$unit = $locale->text(ucfirst $ref->{unit});
	$repeat = "$ref->{repeat} $unit";
      } else {
	chop $ref->{unit};
	$unit = $locale->text(ucfirst $ref->{unit});
	$repeat = $unit;
      }

      $column_data{ndx} = qq|<td></td>|;
      
      if (!$ref->{expired}) {
	$k++;
	$checked = "";
	if ($ref->{overdue} <= 0) {
	  $checked = "checked";
	}
	if (exists $form->{deselect}) {
	  $checked = ($form->{deselect}) ? "checked" : "";
	}
	$column_data{ndx} = qq|<td><input name="ndx_$k" class=checkbox type=checkbox value=$ref->{id} $checked></td>|;
	$column_data{nextdate} = qq|<td nowrap><input name="nextdate_$k" size=11 value="$ref->{nextdate}" title="$myconfig{dateformat}">|.&js_calendar("main", "nextdate_$k").qq|</td>|;
      }
      
      $reference = ($ref->{reference}) ? $ref->{reference} : $locale->text('Next Number');
      $column_data{reference} = qq|<td nowrap><a href=$form->{script}?action=edit_recurring&id=$ref->{id}&vc=$ref->{vc}&path=$form->{path}&login=$form->{login}&module=$ref->{module}&invoice=$ref->{invoice}&transaction=$ref->{transaction}&recurringnextdate=$ref->{nextdate}&callback=$callback>$reference</a></td>|;

      $module = "$ref->{module}.pl";
      $type = "";
      
      if ($ref->{module} eq 'ar') {
	$module = "is.pl" if $ref->{invoice};
	$ref->{amount} /= $ref->{exchangerate};
	$column_data{name} = qq|<td><a href=ct.pl?path=$form->{path}&login=$form->{login}&action=edit&id=$ref->{name_id}&db=$ref->{vc}&callback=$callback>$ref->{name}</a></td>|;
      }
      if ($ref->{module} eq 'ap') {
	$module = "ir.pl" if $ref->{invoice};
	$ref->{amount} /= $ref->{exchangerate};
	$column_data{name} = qq|<td><a href=ct.pl?path=$form->{path}&login=$form->{login}&action=edit&id=$ref->{name_id}&db=$ref->{vc}&callback=$callback>$ref->{name}</a></td>|;
      }
      if ($ref->{module} eq 'oe') {
	$type = ($ref->{vc} eq 'customer') ? "sales_order" : "purchase_order";
	$column_data{name} = qq|<td><a href=ct.pl?path=$form->{path}&login=$form->{login}&action=edit&id=$ref->{name_id}&db=$ref->{vc}&callback=$callback>$ref->{name}</a></td>|;
      }

      $column_data{vcnumber} = qq|<td>$ref->{vcnumber}&nbsp;</td>|;
      $column_data{id} = qq|<td><a href=$module?action=edit&id=$ref->{id}&vc=$ref->{vc}&path=$form->{path}&login=$form->{login}&type=$type&callback=$callback>$ref->{id}</a></td>|;
      my $master_label = $ref->{masterinvoice} || $ref->{id};
      $column_data{masterinvoice} = qq|<td nowrap><a href=$module?action=edit&id=$ref->{id}&vc=$ref->{vc}&path=$form->{path}&login=$form->{login}&type=$type&callback=$callback>$master_label</a></td>|;
      
      $column_data{repeat} = "<td align=right nowrap>$repeat</td>";
      $column_data{howmany} = "<td align=right nowrap>".$form->format_amount(\%myconfig, $ref->{howmany})."</td>";
      $column_data{amount} = "<td align=right nowrap>".$form->format_amount(\%myconfig, $ref->{amount}, $form->{precision})."</td>";
      $total_amount += $ref->{amount};
      
      $column_data{recurringemail} = "<td nowrap>";
      @f = split /:/, $ref->{recurringemail};
      for (0 .. $#f) { $column_data{recurringemail} .= $locale->text($f{$f[$_]})."<br>" }
      $column_data{recurringemail} .= "</td>";
      
      $column_data{recurringprint} = "<td nowrap>";
      @f = split /:/, $ref->{recurringprint};
      for (0 .. $#f) { $column_data{recurringprint} .= $locale->text($f{$f[$_]})."<br>" }
      $column_data{recurringprint} .= "</td>";

      $j++; $j %= 2;
      print qq|
      <tr class=listrow$j>
|;

      for (@column_index) { print "\n$column_data{$_}" }

      print qq|
      </tr>
|;
    }
  }

  my $amount_idx = 0;
  $amount_idx++ while $column_index[$amount_idx] ne 'amount';
  my $label_idx = 0;
  $label_idx++ while $column_index[$label_idx] ne 'description';

  print qq|
        </tr>
      <tr class=listtotal>
|;

  my @total_data = map { "<td>&nbsp;</td>" } @column_index;
  $total_data[$label_idx] = "<th class=listtotal>".$locale->text('Total')."</th>";
  $total_data[$amount_idx] = "<th class=listtotal align=right>".$form->format_amount(\%myconfig, $total_amount, $form->{precision}, "&nbsp;")."</th>";

  for (@total_data) { print "\n$_" }

  print qq|
      </tr>
|;

  print qq|
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->{lastndx} = $k;
  
  $form->hide_form(qw(lastndx path login allbox));

  %button = ('Select all' => { ndx => 2, key => 'A', value => $locale->text('Select all') },
               'Deselect all' => { ndx => 3, key => 'A', value => $locale->text('Deselect all') },
	       'Process Transactions' => { ndx => 4, key => 'P', value => $locale->text('Process Transactions') }
            );

  if ($form->{deselect}) {
    delete $button{'Select all'};
  } else {
    delete $button{'Deselect all'};
  }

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


sub select_all {

  for (1 .. $form->{rowcount}) { $form->{"ndx_$_"} = 1 }
  $form->{allbox} = 1;
  $form->{deselect} = 1;
  &recurring_transactions;

}


sub deselect_all {

  for (1 .. $form->{rowcount}) { $form->{"ndx_$_"} = "" }
  $form->{allbox} = "";
  $form->{deselect} = 0;
  &recurring_transactions;

}


sub edit_recurring {

  %links = ( ar => 'create_links',
             ap => 'create_links',
	     gl => 'create_links',
	     is => 'invoice_links',
	     ir => 'invoice_links',
	     oe => 'order_links',
	   );
  %prepare = ( is => 'prepare_invoice',
               ir => 'prepare_invoice',
	       oe => 'prepare_order',
             );

  $form->{type} = "transaction";
  
  if ($form->{module} eq 'ar') {
    if ($form->{invoice}) {
      $form->{type} = "invoice";
      $form->{module} = "is";
    }
  }
  if ($form->{module} eq 'ap') {
    if ($form->{invoice}) {
      $form->{type} = "invoice";
      $form->{module} = "ir";
    }
  }
  
  if ($form->{module} eq 'oe') {
    %tr = ( so => sales_order,
            po => purchase_order,
	  );
	    
    $form->{type} = $tr{$form->{transaction}};
  }

  $form->{script} = "$form->{module}.pl";
  do "$form->{path}/$form->{script}";

  &{ $links{$form->{module}} };
  
  # return if transaction doesn't exist
  $form->redirect unless $form->{recurring};
 
  if ($prepare{$form->{module}}) {
    &{ $prepare{$form->{module}} };
  }
  
  $form->{selectformat} = qq|html--|.$locale->text('html').qq|
xml--|.$locale->text('XML').qq|
txt--|.$locale->text('Text');

  if ($latex) {
    $form->{selectformat} .= qq|
ps--|.$locale->text('Postscript').qq|
pdf--|.$locale->text('PDF');
  }

  &schedule;
    
}


sub process_transactions {

  # save variables
  my $pt = new Form;
  for (keys %$form) { $pt->{$_} = $form->{$_} }

  my $defaultprinter;

  $myconfig{vclimit} = 0;
  my %f = &formnames;
  my $invfld;
  my $ok;
  my $ordfld;
  my $flabel;
  my $ordnumber;
  my $header;

  for (my $i = 1; $i <= $pt->{lastndx}; $i++) {
    if ($pt->{"ndx_$i"}) {
      my $id = $pt->{"ndx_$i"};
      
      # process transaction
      AM->recurring_details(\%myconfig, \%$pt, $id);

      $pt->{nextdate} = $pt->{"nextdate_$i"} if $pt->{"nextdate_$i"};

      $header = $form->{header};
      
      # reset $form
      for (keys %$form) { delete $form->{$_}; }
      for (qw(login path stylesheet timeout precision)) { $form->{$_} = $pt->{$_}; }
      $form->{id} = $id;
      $form->{header} = $header;

      # post, print, email
      if ($pt->{arid} || $pt->{apid} || $pt->{oeid}) {
	if ($pt->{arid} || $pt->{apid}) {
	  if ($pt->{arid}) {
	    $form->{script} = ($pt->{invoice}) ? "is.pl" : "ar.pl";
	    $form->{ARAP} = "AR";
	    $form->{module} = "ar";
	    $invfld = "sinumber";
	  } else {
	    $form->{script} = ($pt->{invoice}) ? "ir.pl" : "ap.pl";
	    $form->{ARAP} = "AP";
	    $form->{module} = "ap";
	    $invfld = "vinumber";
	  }
	  do "$form->{path}/$form->{script}";

          if ($pt->{invoice}) {
	    &invoice_links;
	    &prepare_invoice;
	    
	    for (keys %$form) { $form->{$_} = $form->unquote($form->{$_}) }

	  } else {
	    &create_links;

            $form->{type} = "transaction";
            for (1 .. $form->{rowcount} - 1) { $form->{"amount_$_"} = $form->format_amount(\%myconfig, $form->{"amount_$_"}, $form->{precision}) }
	    for (split / /, $form->{taxaccounts}) { $form->{"tax_$_"} = $form->format_amount(\%myconfig, $form->{"tax_$_"}, $form->{precision}) }
	  }

	  for (1 .. $form->{paidaccounts}) { $form->{"paid_$_"} = $form->format_amount(\%myconfig, $form->{"paid_$_"}, $form->{precision}) }
	  $form->{discount_paid} = $form->format_amount(\%myconfig, $form->{discount_paid}, $form->{precision});

	  $defaultprinter = $form->{all_printer}[0]->{printer};

	  delete $form->{"$form->{ARAP}_links"};
	  for (qw(acc_trans invoice_details)) { delete $form->{$_} }
	  for (qw(department employee language month partsgroup project years printer)) { delete $form->{"all_$_"} }
	  
	  $form->{invnumber} = $pt->{reference};
	  $form->{description} = $pt->{description};
	  $form->{transdate} = $pt->{nextdate};

          # exchangerate
	  if ($form->{currency} ne $form->{defaultcurrency}) {
	    $exchangerate = $form->get_exchangerate(\%myconfig, undef, $form->{currency}, $form->{transdate});
	    $form->{exchangerate} = $form->format_amount(\%myconfig, $exchangerate) if $exchangerate;
	  }

          # tax accounts
	  $form->all_taxaccounts(\%myconfig, undef, $form->{transdate});
	  
	  # calculate duedate
	  $form->{duedate} = $form->add_date(\%myconfig, $form->{transdate}, $pt->{overdue}, "days");

	  if ($pt->{payment}) {
	    # calculate date paid
	    for ($j = 1; $j <= $form->{paidaccounts}; $j++) {
	      $form->{"datepaid_$j"} = $form->add_date(\%myconfig, $form->{transdate}, $pt->{paid}, "days");
	      ($form->{"$form->{ARAP}_paid_$j"}) = split /--/, $form->{"$form->{ARAP}_paid_$j"};
	      delete $form->{"cleared_$j"};
	      
	      if ($form->{currency} ne $form->{defaultcurrency}) {
		$form->{"exchangerate_$j"} = $form->{exchangerate};
		$exchangerate = $form->get_exchangerate(\%myconfig, undef, $form->{currency}, $form->{"datepaid_$j"});
		$form->{"exchangerate_$j"} = $form->format_amount(\%myconfig, $exchangerate) if $exchangerate;
	      }
	    }
	  } else {
	    delete $form->{"paid_1"};
	    $form->{"$form->{ARAP}_paid_1"} = $form->{payment_accno};
	    $form->{"paymentmethod_1"} = $form->{payment_method};
	    $form->{paidaccounts} = 1;
	  }

	  for (qw(id recurring printed emailed queued)) { delete $form->{$_} }

	  ($form->{$form->{ARAP}}) = split /--/, $form->{$form->{ARAP}};

	  $form->{invnumber} = $form->update_defaults(\%myconfig, "$invfld") unless $form->{invnumber};
	  $form->{reference} = $form->{invnumber};
	  for (qw(invnumber reference description)) { $form->{$_} = $form->unquote($form->{$_}) }

          if ($pt->{invoice}) {
	    if ($pt->{arid}) {
	      $form->info("\n".$locale->text('Posting')." ".$locale->text('Sales Invoice')." $form->{invnumber} ... ");
	      $ok = IS->post_invoice(\%myconfig, \%$form);
	    } else {
	      $form->info("\n".$locale->text('Posting')." ".$locale->text('Vendor Invoice')." $form->{invnumber} ... ");
	      $ok = IR->post_invoice(\%myconfig, \%$form);
	    }
	  } else {
	    $form->info("\n".$locale->text('Posting')." ".$locale->text('Transaction')." $form->{invnumber} ... ");
	    $ok = AA->post_transaction(\%myconfig, \%$form);
	  }
	  if ($ok) {
	    $form->info($locale->text('ok'));
	  } else {
	    $form->info($locale->text('failed'));
	  }
	  
	  # print form
	  if ($latex && $ok) {
	    $ok = &print_recurring(\%$pt, $defaultprinter);
	  }
	  
	  &email_recurring(\%$pt) if $ok;
	  
	} else {

	  # order
	  $form->{script} = "oe.pl";
	  $form->{module} = "oe";

	  $ordnumber = "ordnumber";
	  if ($pt->{customer_id}) {
	    $form->{vc} = "customer";
	    $form->{type} = "sales_order";
	    $ordfld = "sonumber";
	    $flabel = $locale->text('Sales Order');
	  } else {
	    $form->{vc} = "vendor";
	    $form->{type} = "purchase_order";
	    $ordfld = "ponumber";
	    $flabel = $locale->text('Purchase Order');
	  }
	  require "$form->{path}/$form->{script}";

	  &order_links;
	  &prepare_order;
	  
	  $defaultprinter = $form->{all_printer}[0]->{printer};

	  for (keys %$form) { $form->{$_} = $form->unquote($form->{$_}) }
	  
	  $form->{$ordnumber} = $pt->{reference};
	  $form->{description} = $pt->{description};
	  $form->{transdate} = $pt->{nextdate};
	  
	  # exchangerate
	  if ($form->{currency} ne $form->{defaultcurrency}) {
	    $exchangerate = $form->get_exchangerate(\%myconfig, undef, $form->{currency}, $form->{transdate});
	    $form->{exchangerate} = $form->format_amount(\%myconfig, $exchangerate) if $exchangerate;
	  }

	  # calculate reqdate
	  $form->{reqdate} = $form->add_date(\%myconfig, $form->{transdate}, $pt->{req}, "days") if $form->{reqdate};

	  for (qw(id recurring printed emailed queued)) { delete $form->{$_} }
	  for (1 .. $form->{rowcount}) { delete $form->{"orderitems_id_$_"} }

	  $form->{$ordnumber} = $form->update_defaults(\%myconfig, "$ordfld") unless $form->{$ordnumber};
	  $form->{reference} = $form->{$ordnumber};
	  for ("$ordnumber", "reference", "description") { $form->{$_} = $form->unquote($form->{$_}) }
	  $form->{closed} = 0;

	  $form->info("\n".$locale->text('Saving')." ".$flabel." $form->{$ordnumber} ... ");
	  if ($ok = OE->save(\%myconfig, \%$form)) {
	    $form->info($locale->text('ok'));
	  } else {
	    $form->info($locale->text('failed'));
	  }

	  # print form
	  if ($latex && $ok) {
	    &print_recurring(\%$pt, $defaultprinter);
	  }

	  &email_recurring(\%$pt);

	}

      } else {
	# GL transaction
	GL->transaction(\%myconfig, \%$form);
	
	$form->{reference} = $pt->{reference};
	$form->{description} = $pt->{description};
	$form->{transdate} = $pt->{nextdate};

	$form->{defaultcurrency} = substr($form->{currencies},0,3);
	
	# exchangerate
	if ($form->{currency} ne $form->{defaultcurrency}) {
	  $exchangerate = $form->get_exchangerate(\%myconfig, undef, $form->{currency}, $form->{transdate});
	  $form->{exchangerate} = $form->format_amount(\%myconfig, $exchangerate) if $exchangerate;
	}

	$j = 1;
	foreach $ref (@{ $form->{GL} }) {
	  $form->{"accno_$j"} = "$ref->{accno}--$ref->{description}";

	  $form->{"projectnumber_$j"} = "$ref->{projectnumber}--$ref->{project_id}" if $ref->{project_id};
	  $form->{"fx_transaction_$j"} = $ref->{fx_transaction};

	  if ($ref->{amount} < 0) {
	    $form->{"debit_$j"} = $ref->{amount} * -1;
	  } else {
	    $form->{"credit_$j"} = $ref->{amount};
	  }

	  $j++;
	}
	
	$form->{rowcount} = $j;

	for (qw(id recurring)) { delete $form->{$_} }
	$form->info("\n".$locale->text('Posting')." ".$locale->text('GL Transaction')." $form->{reference} ... ");
	if ($ok = GL->post_transaction(\%myconfig, \%$form)) {
	  $form->info($locale->text('ok'));
	} else {
	  $form->info($locale->text('failed'));
	}
      }

      AM->update_recurring(\%myconfig, \%$pt, $id) if $ok;

    }
  }
  
  $form->{callback} = "am.pl?action=recurring_transactions&path=$form->{path}&login=$form->{login}&header=$form->{header}";
  $form->redirect;

}


sub print_recurring {
  my ($pt, $defaultprinter) = @_;

  my %f = &formnames;
  my @f;
  my $ok = 1;
  my $media;
  my @a;
  
  if ($pt->{recurringprint}) {
    @f = split /:/, $pt->{recurringprint};
    for ($j = 0; $j <= $#f; $j += 3) {
      $media = $f[$j+2];
      $media ||= $myconfig->{printer};
      $media ||= $defaultprinter;
      
      $form->info("\n".$locale->text('Printing')." ".$locale->text($f{$f[$j]})." $form->{reference} ... ");

      @a = ("perl", "$form->{script}", "action=reprint&module=$form->{module}&type=$form->{type}&login=$form->{login}&path=$form->{path}&id=$form->{id}&formname=$f[$j]&format=$f[$j+1]&media=$media&vc=$form->{vc}&ARAP=$form->{ARAP}");

      $ok = !(system(@a));
      
      if ($ok) {
	$form->info($locale->text('ok'));
      } else {
	$form->info($locale->text('failed'));
	last;
      }
    }
  }

  $ok;
  
}


sub email_recurring {
  my ($pt) = @_;

  my %f = &formnames;
  my $ok = 1;
  
  if ($pt->{recurringemail}) {

    my @f = split /:/, $pt->{recurringemail};
    for (my $j = 0; $j <= $#f; $j += 2) {
      
      $form->info("\n".$locale->text('Sending')." ".$locale->text($f{$f[$j]})." $form->{reference} ... ");

      # no email, bail out
      if (!$form->{email}) {
	$form->info($locale->text('E-mail address missing!'));
	last;
      }
      
      $message = $form->escape($pt->{message},1);
      
      @a = ("perl", "$form->{script}", "action=reprint&module=$form->{module}&type=$form->{type}&login=$form->{login}&path=$form->{path}&id=$form->{id}&formname=$f[$j]&format=$f[$j+1]&media=email&vc=$form->{vc}&ARAP=$form->{ARAP}&message=$message");

      $ok = !(system(@a));
      
      if ($ok) {
	$form->info($locale->text('ok'));
      } else {
	$form->info($locale->text('failed'));
	last;
      }
    }
  }

  $ok;
  
}



sub formnames {
  
# $locale->text('Transaction')
# $locale->text('Invoice')
# $locale->text('Credit Invoice')
# $locale->text('Credit Note')
# $locale->text('Debit Invoice')
# $locale->text('Debit Note')
# $locale->text('Packing List')
# $locale->text('Pick List')
# $locale->text('Sales Order')
# $locale->text('Work Order')
# $locale->text('Purchase Order')
# $locale->text('Bin List')
# $locale->text('Barcode')
# $locale->text('Remittance Voucher')
 
  return ( transaction => 'Transaction',
       	       invoice => 'Invoice',
        credit_invoice => 'Credit Invoice',
 	   credit_note => 'Credit Note',
         debit_invoice => 'Debit Invoice',
	    debit_note => 'Debit Note',
          packing_list => 'Packing List',
             pick_list => 'Pick List',
           sales_order => 'Sales Order',
            work_order => 'Work Order',
        purchase_order => 'Purchase Order',
 	      bin_list => 'Bin List',
	       barcode => 'Barcode',
    remittance_voucher => 'Remittance Voucher',
    );

}


sub continue { &{ $form->{nextsub} } }
sub yes { &{ $form->{nextsub} } }


sub clear_semaphores {

  $form->{title} = $locale->text('Confirm!');
  
  $form->header;
  
  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->{nextsub} = "remove_locks";
  $form->hide_form;
  
  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Remove semaphores?').qq|</h4>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

}


sub remove_locks {

  AM->remove_locks(\%myconfig, \%$form, $userspath);

  $form->info($locale->text('Locks removed!'));
  
}


sub lock_dataset {

  $form->{title} = $locale->text('Lock Dataset');
  $form->helpref("lock_dataset", $myconfig{countrycode});
  
  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};

  if (-f "$userspath/$myconfig{dbname}.LCK") {
    open FH, "$userspath/$myconfig{dbname}.LCK";
    $form->{msg} = <FH>;
    close(FH);
  }

  $form->header;
  
  $form->{nextsub} = "do_lock_dataset";
  $form->{action} = "continue";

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
      <table>
        <tr>
	  <th align="right">|.$locale->text('Lock Message').qq|</th>
	  <td>
	    <input name=msg value="$form->{msg}" size=60>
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

  $form->hide_form(qw(nextsub login path));

  print qq|
<input name=action class=submit type=submit value="|.$locale->text('Continue').qq|">
</form>

</body>
</html>
|;

}


sub do_lock_dataset {

  open(FH, ">$userspath/$myconfig{dbname}.LCK") or $form->error("$userspath/$myconfig{dbname}.LCK : $!");

  if ($form->{msg}) {
    print FH $form->{msg};
  }
  close(FH);
  
  $form->redirect($locale->text('Dataset locked!'));
  
}


sub unlock_dataset {

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};

  $form->{title} = $locale->text('Confirm!');

  $form->header;
  
  print qq|
<body>

<form method=post action=$form->{script}>
|;

  $form->{nextsub} = "do_unlock_dataset";
  $form->hide_form;
  
  print qq|
<h2 class=confirm>$form->{title}</h2>

<h4>|.$locale->text('Unlock dataset?').qq|</h4>

<input name=action class=submit type=submit value="|.$locale->text('Yes').qq|">
</form>

</body>
</html>
|;

}


sub do_unlock_dataset {
  
  if (-f "$userspath/$myconfig{dbname}.LCK") {
    unlink "$userspath/$myconfig{dbname}.LCK";
  }

  $form->info($locale->text('Dataset lock removed!')."\n");

}


sub bank_accounts {

  AM->bank_accounts(\%myconfig, \%$form);

  $form->{title} = $locale->text('Bank Accounts') . " / $form->{company}";
  
  $callback = "$form->{script}?action=bank_accounts";
  for (qw(path login)) { $callback .= "&$_=$form->{$_}" }
  
  @column_index = qw(accno description name iban bic membernumber clearingnumber rvc dcn closed);
  
  $callback = $form->escape($callback);

  $column_header{accno} = qq|<th class=listheading>|.$locale->text('Account').qq|</th>|;
  $column_header{description} = qq|<th class=listheading>|.$locale->text('Description').qq|</th>|;
  $column_header{name} = qq|<th class=listheading>|.$locale->text('Bank').qq|</th>|;
  $column_header{iban} = qq|<th class=listheading>|.$locale->text('IBAN').qq|</th>|;
  $column_header{bic} = qq|<th class=listheading>|.$locale->text('BIC').qq|</th>|;
  $column_header{membernumber} = qq|<th class=listheading>|.$locale->text('Member No.').qq|</th>|;
  $column_header{clearingnumber} = qq|<th class=listheading>|.$locale->text('Clearing No.').qq|</th>|;
  $column_header{rvc} = qq|<th class=listheading>|.$locale->text('RVC').qq|</th>|;
  $column_header{dcn} = qq|<th class=listheading>|.$locale->text('DCN').qq|</th>|;
  $column_header{closed} = qq|<th class=listheading>|.$locale->text('Closed').qq|</th>|;

  $form->helpref("bank_accounts", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_header{$_}\n" }

  print qq|
        </tr>
|;

  foreach $ref (@{ $form->{ALL} }) {
    
    for (qw(name description)) { $column_data{$_} = "<td nowrap>$ref->{$_}&nbsp;</td>" }
    for (qw(membernumber clearingnumber rvc dcn)) { $column_data{$_} = "<td>$ref->{$_}&nbsp;</td>" }
    for (qw(iban bic)) { $column_data{$_} = "<td nowrap>$ref->{$_}&nbsp;</td>" }
    $column_data{accno} = "<td><a href=$form->{script}?action=edit_bank&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{accno}</td>";
    $closed = ($ref->{closed}) ? "*" : "&nbsp;";
    $column_data{closed} = "<td>$closed</td>";

    $j++; $j %= 2;
    print "
        <tr class=listrow$j>
";

    for (@column_index) { print "$column_data{$_}\n" }

    print qq|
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

</body>
</html>
|;

}


sub edit_bank {
  
  AM->get_bank(\%myconfig, \%$form);

  &bank_header;
  &bank_footer;

}


sub bank_header {
  
  $form->{title} = $locale->text('Bank Account Details') . " / $form->{company}";
  
  $form->helpref("bank", $myconfig{countrycode});

  $checked{closed} = ($form->{closed}) ? "checked" : "";
  
  $form->header;

  print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>

  <tr>
    <td>
      <table>
	<tr>
	  <th align=right>|.$locale->text('Bank Account').qq|</th>
	  <td>$form->{account}</td>
          <td><input name=closed class=checkbox type=checkbox value=1 $checked{closed}>&nbsp;|.$locale->text('Closed').qq|</td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Bank').qq|</th>
	  <td><input name=name size=35 maxlength=64 value="|.$form->quote($form->{name}).qq|"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('BIC').qq|</th>
	  <td><input name=bic size=11 maxlength=11 value="$form->{bic}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('IBAN').qq|</th>
	  <td><input name=iban size=35 maxlength=34 value="$form->{iban}"></td>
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
	  <td><input name=zipcode size=11 maxlength=10 value="|.$form->quote($form->{zipcode}).qq|"></td>
	</tr>
	<tr>
	  <th align=right nowrap>|.$locale->text('Country').qq|</th>
	  <td><input name=country size=35 maxlength=32 value="|.$form->quote($form->{country}).qq|"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Member No.').qq|</th>
	  <td><input name=membernumber value="$form->{membernumber}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Clearing No.').qq|</th>
	  <td><input name=clearingnumber value="$form->{clearingnumber}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('RVC').qq|</th>
	  <td><input name=rvc size=80 value="$form->{rvc}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('DCN').qq|</th>
	  <td><input name=dcn size=60 value="$form->{dcn}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Check No.').qq|</th>
	  <td><input name="check_$form->{accno}" value="$form->{"check_$form->{accno}"}"></td>
	</tr>
	<tr>
	  <th align=right>|.$locale->text('Receipt No.').qq|</th>
	  <td><input name="receipt_$form->{accno}" value="$form->{"receipt_$form->{accno}"}"></td>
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


sub bank_footer {

  %button = (
             'Save' => { ndx => 2, key => 'S', value => $locale->text('Save') }
	    );
  
  $form->{type} = "bank";
  
  $form->hide_form(qw(id type login path account callback));
  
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


sub save_bank {

  if (!AM->save_bank(\%myconfig, \%$form)) {
    $form->error($locale->text('Failed to save Bank!'));
  }

  $form->redirect($locale->text('Bank saved!'));

}


sub search_exchangerates {

  AM->exchangerates(\%myconfig, $form);

  $form->{title} = $locale->text('Exchange Rates') . " / $form->{company}";
  
  $form->{nextsub} = "list_exchangerates";

  # currencies
  @curr = split /:/, $form->{currencies};
  $form->{defaultcurrency} = $curr[0];
  shift @curr;
  $selectcurrency = "\n";
  for (@curr) { $selectcurrency .= "$_\n" }
  
  if (@curr) {
    $selectcurrency = qq|<tr>
    <th align=right nowrap>|.$locale->text('Currency').qq|</th>
    <td><select name=currency>|
    .$form->select_option($selectcurrency, $form->{currency})
    .qq|</select></td></tr>|;
  } else {
    $form->error($locale->text('No foreign currencies!'));
  }
    
  if (@{ $form->{all_years} }) {
    $selectaccountingyear = "\n";
    for (@{ $form->{all_years} }) { $selectaccountingyear .= qq|$_\n| }
    $selectaccountingmonth = "\n";
    for (sort keys %{ $form->{all_month} }) { $selectaccountingmonth .= qq|$_--| .$locale->text($form->{all_month}{$_}).qq|\n| }

    $selectfrom = qq|
      <tr>
        <th align=right>|.$locale->text('Period').qq|</th>
	<td>
	<select name=month>|.$form->select_option($selectaccountingmonth, $form->{month}, 1, 1).qq|</select>
	<select name=year>|.$form->select_option($selectaccountingyear, $form->{year}).qq|</select>
	<input name=interval class=radio type=radio value=0 checked>&nbsp;|.$locale->text('Current').qq|
	<input name=interval class=radio type=radio value=1>&nbsp;|.$locale->text('Month').qq|
	<input name=interval class=radio type=radio value=3>&nbsp;|.$locale->text('Quarter').qq|
	<input name=interval class=radio type=radio value=12>&nbsp;|.$locale->text('Year').qq|
        </td>
      </tr>
|;
  }
  
  $form->helpref("search_exchangerates", $myconfig{countrycode});
  
  $form->header;

  &calendar;
  
  print qq|
<body>

<form method="post" name="main" action="$form->{script}">


<table width=100%>
  <tr><th class=listtop>$form->{helpref}$form->{title}</a></th></tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        $selectcurrency
	<tr>
	  <th align=right nowrap>|.$locale->text('From').qq|</th>
	  <td colspan=3><input name=transdatefrom size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdatefrom").qq|<b>|.$locale->text('To').qq|</b> <input name=transdateto size=11 class=date title="$myconfig{dateformat}">|.&js_calendar("main", "transdateto").qq|</td>
        </tr>
	$selectfrom
      </table>
    </td>
  </tr>
  <tr>
    <td><hr size=3 noshade></td>
  </tr>
</table>

<br>
<input type=hidden name=action value=continue>
<input class=submit type=submit name=action value="|.$locale->text('Continue').qq|">|;

  $form->{sort} = "transdate";

  $form->hide_form(qw(sort nextsub path login));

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


sub list_exchangerates {

  AM->get_exchangerates(\%myconfig, \%$form);

  $href = "$form->{script}?action=list_exchangerates";
  for (qw(direction oldsort path login)) { $href .= qq|&$_=$form->{$_}| }

  $form->sort_order();

  $callback = "$form->{script}?action=list_exchangerates";
  for (qw(direction oldsort path login)) { $callback .= qq|&$_=$form->{$_}| }
  
  if ($form->{currency}) {
    $callback .= "&currency=".$form->escape($form->{currency},1);
    $href .= "&currency=".$form->escape($form->{currency});
    $option .= "\n<br>" if ($option);
    $option .= $locale->text('Currency')." : $form->{currency}";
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

  @column_index = qw(transdate);
  
  if ($form->{currency}) {
    @curr = ($form->{currency});
    $form->{currencies} = $form->{currency};
    push @column_index, $form->{currency};
    $column_header{$form->{currency}} = "<th class=listheading>$form->{currency}</th>";
  } else {
    @curr = split /:/, $form->{currencies};
    shift @curr;
    $form->{currencies} = join ':', @curr;
    for $curr (@curr) {
      push @column_index, $curr;
      $column_header{$curr} = "<th class=listheading>$curr</th>";
    }
  }
 
  $form->{title} = $locale->text('Exchange Rates') . " / $form->{company}";

  $column_header{transdate} = "<th><a class=listheading href=$href&sort=$form->{sort}>".$locale->text('Date')."</a></th>";


  $form->helpref("list_exchangerates", $myconfig{countrycode});
  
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

  for (@column_index) { print "\n$column_header{$_}" }

  print qq|
        </tr>
|;

  @column_index = qw(transdate);
  
  if ($form->{currency}) {
    push @column_index, "$form->{currency}exchangerate";
  } else {
    for $curr (@curr) {
      push @column_index, "${curr}exchangerate";
    }
  }
 
  # escape callback for href
  $form->{callback} = $callback .= "&sort=$form->{sort}";
  
  $callback = $form->escape($callback);

  if (@{ $form->{transactions} }) {
    $samedate = $form->{transactions}[0]{transdate};
    foreach $curr (@curr) {
      $column_data{"${curr}exchangerate"} = "<td>&nbsp;</td>";
    }
  }

  foreach $ref (@{ $form->{transactions} }) {

    if ($ref->{transdate} eq $samedate) {
      $href = "$form->{script}?action=edit_exchangerate&transdate=$ref->{transdate}&currencies=$form->{currencies}&path=$form->{path}&login=$form->{login}&callback=$callback";
      $column_data{transdate} = "<td><a href=$href>$ref->{transdate}</td>";
      $column_data{"$ref->{curr}exchangerate"} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{exchangerate}, undef, "&nbsp;").qq|</td>|;
    } else {

      $j++; $j %= 2;

      print qq|
        <tr class=listrow$j>
|;
    
      for (@column_index) { print "\n$column_data{$_}" }

      print qq|
        </tr>
|;

      foreach $curr (@curr) {
	$column_data{"${curr}exchangerate"} = "<td>&nbsp;</td>";
      }
      
      $href = "$form->{script}?action=edit_exchangerate&transdate=$ref->{transdate}&currencies=$form->{currencies}&path=$form->{path}&login=$form->{login}&callback=$callback";
      $column_data{transdate} = "<td><a href=$href>$ref->{transdate}</td>";
      $column_data{"$ref->{curr}exchangerate"} = "<td align=right>".$form->format_amount(\%myconfig, $ref->{exchangerate}, undef, "&nbsp;").qq|</td>|;
     
      $samedate = $ref->{transdate};

    }

  }
  
  $j++; $j %= 2;

  print qq|
        <tr class=listrow$j>
|;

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
<form method=post action=$form->{script}>

<input class=submit type=submit name=action value="|.$locale->text('Add Exchange Rate').qq|">|;

  $form->hide_form(qw(currencies sort callback path login));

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


sub edit_exchangerate {
  
  $form->{title} = $locale->text('Edit Exchange Rate');
  
  $form->{callback} = "$form->{script}?action=edit_exchangerate&transdate=$form->{transdate}&currencies=$form->{currencies}&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  for (qw(transdatefrom transdateto)) { $form->{$_} = $form->{transdate} };
  
  $currencies = $form->{currencies};
  for (split /:/, $form->{currencies}) { $curr{$_} = 1 };
  AM->get_exchangerates(\%myconfig, \%$form);
  
  for $ref (@{ $form->{transactions} }) {
    $form->{"$ref->{curr}exchangerate"} = $ref->{exchangerate};
    $curr{$ref->{curr}} = 1;
  }

  if ($currencies) {
    $form->{currencies} = $currencies;
  } else {
    $form->{currencies} = join ':', sort keys %curr;
  }
    
  &exchangerate_header;
  &form_footer;

}


sub add_exchange_rate {
  
  $form->{title} = $locale->text('Add Exchange Rate');
  
  $form->{callback} = "$form->{script}?action=add_exchange_rate&currencies=$form->{currencies}&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &exchangerate_header;
  &form_footer;

}


sub exchangerate_header {

  $form->helpref("exchangerates", $myconfig{countrycode});
  
  $form->header;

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
      <table>
	<tr>
	  <td></td>
	  <td><input name=transdate value="$form->{transdate}" size=11 class=date title="$myconfig{dateformat}"></td>
	  <th>|.$locale->text('Exchangerate').qq|</th>
	</tr>
|;

  for (split /:/, $form->{currencies}) {
    print qq|
	<tr>
	  <td><input type=hidden name="$_" value=1></td>
	  <th align=left>$_</th>
	  <td><input name="${_}exchangerate" class="inputright" value="|.$form->format_amount(\%myconfig, $form->{"${_}exchangerate"}).qq|"></td>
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
|;

  $form->{type} = "exchangerate";
  $form->{oldtransdate} = $form->{transdate};

  $form->hide_form(qw(type id currencies oldtransdate));

}


sub save_exchangerate {

  $form->isblank("transdate", $locale->text('Date missing!'));
  AM->save_exchangerate(\%myconfig, \%$form);
  $form->redirect($locale->text('Exchange Rate saved!'));

}


sub list_currencies {

  AM->currencies(\%myconfig, \%$form);

  my $href = "$form->{script}?action=list_currencies";
  for (qw(direction oldsort path login)) { $href .= qq|&$_=$form->{$_}| }

  $form->sort_order();
  
  my $callback = "$form->{script}?action=list_currencies";
  for (qw(direction oldsort path login)) { $callback .= qq|&$_=$form->{$_}| }

  $form->{callback} = $callback .= "&sort=$form->{sort}";
  $callback = $form->escape($callback);
  
  $form->{title} = $locale->text('Currencies') . " / $form->{company}";

  my @column_index = $form->sort_columns(qw(rn curr prec up down));

  my %column_data;
  
  $column_data{rn} = qq|<th><a class=listheading href=$href&sort=rn>|.$locale->text('No.').qq|</a></th>|;
  $column_data{curr} = qq|<th width=99%><a class=listheading href=$href&sort=curr>|.$locale->text('Currency').qq|</a></th>|;
  $column_data{prec} = qq|<th class=listheading>|.$locale->text('Precision').qq|</th>|;
  $column_data{up} = qq|<th class=listheading>&nbsp;</th>|;
  $column_data{down} = qq|<th class=listheading>&nbsp;</th>|;

  $form->helpref("list_currencies", $myconfig{countrycode});
  
  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  my $i;
  
  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $ref->{curr} =~ s/ //g;
   $column_data{rn} = qq|<td align=right>$ref->{rn}</td>|;
   $column_data{curr} = qq|<td><a href=$form->{script}?action=edit_currency&curr=$ref->{curr}&rn=$ref->{rn}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{curr}</td>|;
   $column_data{prec} = qq|<td align=right>$ref->{prec}</td>|;
   $column_data{up} = qq|<td align=center><a href=$form->{script}?action=move&db=curr&fld=curr&id=$ref->{curr}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   $column_data{down} = qq|<td align=center><a href=$form->{script}?action=move&db=curr&fld=curr&id=$ref->{curr}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;
   

   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
<form method=post action=$form->{script}>

<input class=submit type=submit name=action value="|.$locale->text('Add Currency').qq|">|;

  $form->{type} = "currency";

  $form->hide_form(qw(type callback path login));
  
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


sub add_currency {

  $form->{title} = $locale->text('Add Currency');
  
  $form->{callback} = "$form->{script}?action=add_currency&path=$form->{path}&login=$form->{login}" unless $form->{callback};

  &currency_header;
  &form_footer;

}


sub edit_currency {

  $form->{title} = $locale->text('Edit Currency');

  AM->get_currency(\%myconfig, \%$form);

  $form->{id} = 1;
  &currency_header;
  &form_footer;

}


sub delete_currency {

  if (AM->delete_currency(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Currency deleted!'));
  }
  
  $form->error($locale->text('Failed to delete Currency!'));

}


sub move {

  AM->move(\%myconfig, \%$form);
  $form->redirect;
  
}


sub currency_header {

  $form->helpref("currency", $myconfig{countrycode});
  
  $form->header;

  $form->{type} = "currency";
  
  print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
  <tr>
    <th align=right>|.$locale->text('Currency').qq|</th>
    <td><input name=curr size=3 maxlength=3 value="$form->{curr}"></td>
    <th align=right>|.$locale->text('Precision').qq|</th>
    <td><input name=prec class="inputright" size=3 value="$form->{prec}"></td>
  </tr>
  </table>
  </td>
  </tr>
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->hide_form(qw(type rn));

}


sub save_currency {

  $form->isblank("curr", $locale->text('Currency missing!'));
  if (AM->save_currency(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Currency saved!'));
  }
  
  $form->error($locale->text('Failed to save Currency!'));

}


sub list_roles {

  AM->roles(\%myconfig, \%$form);

  $locale = new Locale "$myconfig{countrycode}", "menu";

  my $href = "$form->{script}?action=list_roles";
  for (qw(direction oldsort path login)) { $href .= "&$_=$form->{$_}" }
  
  $form->sort_order();
  
  my $callback = "$form->{script}?action=list_roles";
  for (qw(direction oldsort path login)) { $callback .= "&$_=$form->{$_}" }

  $form->{callback} = $callback;
  $callback = $form->escape($form->{callback});
  
  $form->{title} = $locale->text('Roles') . " / $form->{company}";

  my @column_index = $form->sort_columns(qw(description acs up down));

  my %column_data;
  
  $column_data{rn} = qq|<th><a class=listheading href=$href&sort=rn>|.$locale->text('No.').qq|</a></th>|;
  $column_data{description} = qq|<th width=99%><a class=listheading href=$href&sort=description>|.$locale->text('Description').qq|</a></th>|;
  $column_data{acs} = qq|<th class=listheading nowrap>|.$locale->text('Disable').qq|</th>|;

  for (qw(up down)) { $column_data{$_} = qq|<th class=listheading>&nbsp;</th>| }

  $form->helpref("list_roles", $myconfig{countrycode});

  $form->header;

  print qq|
<body>

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table width=100%>
        <tr class=listheading>
|;

  for (@column_index) { print "$column_data{$_}\n" }

  print qq|
        </tr>
|;

  $login = $form->{login};
  $login =~ s/\@.*//;

  my $i;
  $lastitem = @{ $form->{ALL} };

  foreach my $ref (@{ $form->{ALL} }) {
    
    $i++; $i %= 2;
    
    print qq|
        <tr valign=top class=listrow$i>
|;

   $column_data{rn} = qq|<td align=right>$ref->{rn}</td>|;

   $edit = 0;
   $edit = 1 if $form->{admin};

   if ($edit) {
     $column_data{description} = qq|<td><a href=$form->{script}?action=edit_role&id=$ref->{id}&path=$form->{path}&login=$form->{login}&callback=$callback>$ref->{description}</td>|;
    } else {
     $column_data{description} = qq|<td>$ref->{description}</td>|;
    }
  
   chop $ref->{acs};
   $acs = "";
   for (split /;/, $ref->{acs}) {
     ($item) = split /--/, $_;
     s/--$item//;
     s/ /&nbsp;/g;

     @acs = split /--/, $_;
    
     $acs .= join '--', map { $locale->text($_) } @acs;
     $acs .= "<br>";
   }
   $column_data{acs} = qq|<td nowrap>$acs</td>|;

   for (qw(up down)) { $column_data{$_} = qq|<td>&nbsp;</td>| }

   $edit = 0;
   $edit = 1 if $ref->{rn} > 1 && ($form->{role} && $form->{rn}{$form->{role}} < $ref->{rn} - 1);
   $edit = 1 if $form->{admin};
     
   if ($edit) {
     $column_data{up} = qq|<td align=center><a href=$form->{script}?action=move&db=acsrole&fld=id&id=$ref->{id}&move=up&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/up.png alt="+" border=0></td>|;
   }
   
   $edit = 0;
   $edit = 1 if $ref->{rn} < $lastitem && ($form->{role} && $form->{rn}{$form->{role}} < $ref->{rn});
   $edit = 1 if $form->{admin};

   if ($edit) {
     $column_data{down} = qq|<td align=center><a href=$form->{script}?action=move&db=acsrole&fld=id&id=$ref->{id}&move=down&path=$form->{path}&login=$form->{login}&callback=$callback><img src=$images/down.png alt="-" border=0></td>|;
   }

   for (@column_index) { print "$column_data{$_}\n" }

   print qq|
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

<br>
|;

  if ($form->{admin}) {
    print qq|
<form method=post action=$form->{script}>

<input class=submit type=submit name=action value="|.$locale->text('Add Role').qq|">|;

    $form->{type} = "role";

    $form->hide_form(qw(type callback path login));

  print qq|
  </form>
|;
  }

    if ($form->{menubar}) {
      require "$form->{path}/menu.pl";
      &menubar;
    }

    print qq|

</body>
</html>
|;

}


sub add_role {

  $form->{title} = $locale->text('Add Role');

  &role_header;
  &form_footer;

}


sub edit_role {

  $form->{title} = $locale->text('Edit Role');

  AM->get_role(\%myconfig, \%$form);

  &role_header;
  &form_footer;

}


sub role_header {

  $menufile = "menu.ini";

  $form->{type} = "role";
  
  $form->helpref("roles", $myconfig{countrycode});

  $locale = new Locale "$myconfig{countrycode}", "menu";

  $form->header;

  &check_all(qw(allbox_select ndx_));

  print qq|
<body>

<form method=post action=$form->{script}>

<table width=100%>
  <tr>
    <th class=listtop colspan=2>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <td>
      <table>
        <tr>
	  <th align=right nowrap>|.$locale->text('Description').qq|</th>
	  <td><input name=description size=35 value="|.$form->quote($form->{description}).qq|"></td>
	</tr>
      </table>
    </td>
  </tr>
  <tr class=listheading>
    <th colspan=2>|.$locale->text('Access Control').qq|</th>
  </tr>
  <tr>
    <th colspan=2><input name="allbox_select" type=checkbox class=checkbox value="1" onChange="CheckAll();" checked></th>
  </tr>
|;

  # access control
  open(FH, $menufile) or $form->error("$menufile : $!");
  # scan for first menu level
  @a = <FH>;
  close(FH);

  if (open(FH, "$form->{path}/custom/$menufile")) {
    push @a, <FH>;
  }
  close(FH);

  foreach $item (@a) {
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

  foreach $item (split /;/, $form->{acs}) {
    ($key, $value) = split /--/, $item, 2;
    $excl{$key}{$value} = 1;
  }

  foreach $key (@acsorder) {
    
    $checked = ($excl{$key}{$key}) ? "" : "checked";

    # can't have variable names with & and spaces
    $item = $form->escape("${key}--$key",1);
    
    $acsheading = $key;
    $acsheading =~ s/ /&nbsp;/g;
    
    $acsheading = qq|
    <th align=left nowrap><input name="ndx_$item" class=checkbox type=checkbox value=1 $checked>&nbsp;|.$locale->text($acsheading).qq|</th>\n|;
    $menuitems .= "$item;";
    
    $acsdata = qq|
    <td>|;
    
    foreach $item (@{ $acs{$key} }) {
      next if ($key eq $item);
      
      $checked = ($excl{$key}{$item}) ? "" : "checked";
     
      @acs = split /--/, $item;
      $acs = join '--', map { $locale->text($_) } @acs;

      $acsitem = $form->escape("${key}--$item",1);
      
      $acsdata .= qq|
      <br><input name="$acsitem" class=checkbox type=checkbox value=1 $checked>&nbsp;$acs|;
      $menuitems .= "$acsitem;";
    }
    $acsdata .= qq|
    </td>|;
    
    print qq|
    <tr valign=top>$acsheading $acsdata
    </tr>
|;
  }
  
  $form->{acs} = "$menuitems";
  
  print qq|
  <tr>
    <td colspan=2><hr size=3 noshade></td>
  </tr>
</table>
|;

  $form->hide_form(qw(id type acs));

}


sub save_role {

  $form->isblank("description", $locale->text('Description missing!'));

  for (split /;/, $form->{acs}) {
    ($id1, $id2) = split /--/, $_;
    if ($id1 eq $id2) {
      $item = $form->escape($_,1);
      $form->{$item} = $form->{"ndx_$item"};
      delete $form->{"ndx_$item"};
    }
  }

  if (AM->save_role(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Role saved!'));
  }
  
  $form->error($locale->text('Failed to save Role!'));
  
}


sub delete_role {
  
  if (AM->delete_role(\%myconfig, \%$form)) {
    $form->redirect($locale->text('Role deleted!'));
  }

  $form->error($locale->text('Failed to delete Role!'));
  
}


sub monitor {

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};

  $form->{title} = $locale->text('Database Monitor');

  $form->{reportcode} = 'monitor';
  $form->reports(\%myconfig);
  
  if (@{ $form->{all_report} }) {
    $form->{selectreportform} = "\n";
    for (@{ $form->{all_report} }) { $form->{selectreportform} .= qq|$_->{reportdescription}--$_->{reportid}\n| }
    $reportform = $locale->text('SQL command').qq|
          <select name=report onChange="ChangeReport();">|.$form->select_option($form->{selectreportform}, $form->{report}, 1)
          .qq|</select>
          <p>
|;
  }

  @input = qw(sql);

  $form->header;

  &change_report(\%$form, \@input);

  print qq|
<body>

<h2 class=confirm>$form->{title}</h2>

<form method=post action=$form->{script}>

$reportform
|;

  print $locale->text('Enter a SQL command to send to the server');

  print qq|
<br><textarea rows=10 cols=70 wrap name=sql>$form->{sqlcommand}</textarea>
|;

  $button{'Run SQL command'} = { ndx => 1, key => 'R', value => $locale->text('Run SQL command') };

  $button{'Save SQL command'} = { ndx => 2, key => 'S', value => $locale->text('Save SQL command') } if $form->{sqlcommand};
  
  $button{'Delete SQL command'} = { ndx => 3, key => 'D', value => $locale->text('Delete SQL command') } if $form->{report};

  $form->print_button(\%button);

  $form->hide_form(qw(sqlcommand path login));

print qq|
</form>

</body>
</html>
|;

}


sub run_sql_command {

  $form->isblank("sql", $locale->text('SQL statement missing'));

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};
  
  $form->{callback} = "$form->{script}?action=monitor&path=$form->{path}&login=$form->{login}&report=$form->{report}&header=1&sqlcommand=".$form->escape($form->{sql},1);
  
  # connect to database
  $dbh = $form->dbconnect(\%myconfig);
  
  $form->{title} = $locale->text('SQL Run');
  
  $form->header;

  if ($form->{sql} =~ /^select/i) {
    $sth = $dbh->prepare($form->{sql});
    
    if ($sth->execute) {

      $form->info($form->{sql});

      print qq|
      <table border=1>
	<tr class=listtop>|;

      for (0 .. $sth->{NUM_OF_FIELDS} - 1) {
	print qq|
	<th class=listheading>$sth->{NAME}->[$_]</th>
  |;
      }
      print qq|</tr>\n|;

      while (@arr = $sth->fetchrow_array) {
	$j++; $j %= 2;
	print "<tr class=listrow$j>";
	foreach $item (@arr) {
	  print "<td>$item&nbsp;";
	}
	print "</tr>";
      }
      print "</table>";
    }

    $sth->finish;
    
  } else {
    if ($dbh->do($form->{sql})) {
      $form->info($form->{sql});
    }
  }

  $dbh->disconnect;

  $form->redirect;
  
}


sub save_sql_command {

  $form->isblank("sql", $locale->text('SQL statement missing'));

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};
  
  ($form->{reportdescription}, $form->{reportid}) = split /--/, $form->{report};
 
  $form->{title} = $locale->text('Save SQL command');
  
  $form->header;

  print qq|
<body>

<form method="post" name="main" action="$form->{script}">

<table width=100%>
  <tr>
    <th class=listtop>$form->{helpref}$form->{title}</a></th>
  </tr>
  <tr height="5"></tr>
  <tr>
    <table>
      <tr>
        <th>|.$locale->text('Description').qq|</th>
        <th>|.$locale->text('SQL command').qq|</th>
      </tr>
      <tr valign=top>
        <td><input name=reportdescription size=40 value="$form->{reportdescription}"></td>
        <td>$form->{sql}</td>
      </tr>
    </table>
  </tr>
<table>
<hr>
|;

  %button = ('Save' => { ndx => 1, key => 'S', value => $locale->text('Save') } );

  $form->print_button(\%button);

  $form->{type} = "sql";
  $form->{sql} =~ s/"/\\"/g;

  $form->hide_form(qw(reportid sql type path login));

  print qq|
</form>

</body>
</html>
|;

}


sub delete_sql_command {

  $form->isblank("sql", $locale->text('SQL statement missing'));

  $form->error($locale->text('Must be logged in as admin!')) unless $form->{admin};
  
  $form->{reportcode} = 'monitor';
  (undef, $form->{reportid}) = split /--/, $form->{report};

  $form->save_report(\%myconfig);

  $form->{callback} = "$form->{script}?action=monitor&path=$form->{path}&login=$form->{login}";

  $form->redirect;

}


sub save_sql {

  $form->{reportcode} = 'monitor';
  for (qw(type sqlcommand)) { delete $form->{$_} }

  $form->save_report(\%myconfig);

  $form->{callback} = "$form->{script}?action=monitor&path=$form->{path}&login=$form->{login}";

  $form->redirect;

}


