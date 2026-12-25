#!/usr/bin/perl
#
######################################################################
# SQL-Ledger
# Copyright (c) DWS Systems Inc.
#
#  Author: DWS Systems Inc.
#     Web: http://www.sql-ledger.com
#
#######################################################################
#
# this script is the frontend called from bin/$terminal/$script
# all the accounting modules are linked to this script which in
# turn execute the same script in bin/$terminal/
#
#######################################################################

# setup defaults, DO NOT CHANGE
$userspath = "users";
$spool = "spool";
$templates = "templates";
$images = "images";
$memberfile = "users/members";
$sendmail = "| /usr/sbin/sendmail -t";
$latex = 0;
########## end ###########################################

BEGIN {
  push @INC, '.';
}

$| = 1;

use SL::Form;

eval { require "sql-ledger.conf"; };

$form = new Form $userspath;

# name of this script
$0 =~ tr/\\/\//;
$pos = rindex $0, '/';
$script = substr($0, $pos + 1);

# we use $script for the language module
$form->{script} = $script;
# strip .pl for translation files
$script =~ s/\.pl//;

# pull in DBI
use DBI qw(:sql_types);

$form->{login} =~ s/(\.\.|\/|\\|\x00)//g;

# check for user config file, could be missing or ???
eval { require("$userspath/$form->{login}.conf"); };

if ($@) {
  $locale = new Locale "$language", "$script";
  
  $form->{callback} = "";
  $msg1 = $locale->text('You are logged out!');
  $msg2 = $locale->text('Login');
  $form->redirect("$msg1 <p><a href=login.pl target=_top>$msg2</a>");
  exit;
}

# locale messages
$locale = new Locale "$myconfig{countrycode}", "$script";

$form->{charset} = $myconfig{charset};

# send warnings to browser
$SIG{__WARN__} = sub { eval { $form->info($_[0]); } };

# send errors to browser
$SIG{__DIE__} = sub { eval { $form->error($_[0]); } };

$myconfig{dbpasswd} = unpack 'u', $myconfig{dbpasswd};
map { $form->{$_} = $myconfig{$_} } qw(stylesheet timeout) unless ($form->{type} eq 'preferences');

$form->{path} =~ s/\.\.//g;
if ($form->{path} !~ /^bin\//) {
  $form->error($locale->text('Invalid path!')."\n");
}

# global lock out
if (-f "$userspath/nologin.LCK") {
  if (-s "$userspath/nologin.LCK") {
    open(FH, "$userspath/nologin.LCK");
    $message = <FH>;
    close(FH);
    $form->error($message);
  }
  $form->error($locale->text('System currently down for maintenance!'));
}

# dataset lock out
if (-f "$userspath/$myconfig{dbname}.LCK" && $form->{login} ne "admin\@$myconfig{dbname}") {
  if (-s "$userspath/$myconfig{dbname}.LCK") {
    open(FH, "$userspath/$myconfig{dbname}.LCK");
    $message = <FH>;
    close(FH);
    $form->error($message);
  }
  $form->error($locale->text('Dataset currently down for maintenance!'));
} 

# pull in the main code
require "$form->{path}/$form->{script}";

# customized scripts
if (-f "$form->{path}/custom/$form->{script}") {
  eval { require "$form->{path}/custom/$form->{script}"; };
}

# customized scripts for login
if (-f "$form->{path}/custom/$form->{login}/$form->{script}") {
  eval { require "$form->{path}/custom/$form->{login}/$form->{script}"; };
}


if ($form->{action}) {
  # window title bar, user info
  $form->{titlebar} = "SQL-Ledger - $myconfig{name} - $myconfig{dbname}";

  &check_password;

  if (substr($form->{action}, 0, 1) =~ /( |\.)/) {
    &{ $form->{nextsub} };
  } else {
    &{ $locale->findsub($form->{action}) };
  }
} else {
  $form->error($locale->text('action= not defined!'));
}

1;
# end


sub check_password {

  # Request hasil redirect internal setelah login sudah terautentikasi.
  return if $ENV{SL_INTERNAL_REDIRECT};

  if ($myconfig{password}) {

    require "$form->{path}/pw.pl";

    if ($form->{password}) {
      if ((crypt $form->{password}, substr($form->{login}, 0, 2)) ne $myconfig{password}) {
	if ($ENV{HTTP_USER_AGENT}) {
	  &getpassword;
	} else {
	  $form->error($locale->text('Access Denied!'));
	}
	exit;
      } else {
        # password checked out, create session
	if ($ENV{HTTP_USER_AGENT}) {
	  use SL::User;
	  my $ck = User::request_cookie($form->{login});
	  my $same_session = ($ck && $myconfig{sessionkey})
	    ? User::session_cookie_identity($form->{login}, $ck, $myconfig{sessionkey}, $myconfig{password})
	    : 0;
	  # Satu sesi per user: tolak login baru jika sesi user ini masih aktif
	  # di perangkat lain, kecuali request ini memang dari sesi tersebut.
	  if (!$same_session && User::session_active($userspath, $form->{login}, $myconfig{timeout})) {
	    $form->error("User $form->{login} sedang login di perangkat lain. Logout dulu di perangkat tersebut atau tunggu sesinya berakhir.");
	  }
	  # create new session
	  $user = new User $memberfile, $form->{login};
	  $user->{password} = $form->{password};
	  $user->{new_session} = 1 unless $same_session;
	  $user->create_config("$userspath/$form->{login}.conf");
	  $form->{sessioncookie} = $user->{sessioncookie};
	  User::touch_session($userspath, $form->{login});
	}
      }
    } else {

      if ($ENV{HTTP_USER_AGENT}) {
	$ENV{HTTP_COOKIE} =~ s/;\s*/;/g;
	@cookies = split /;/, $ENV{HTTP_COOKIE};
	%cookie = ();
	foreach (@cookies) {
	  ($name,$value) = split /=/, $_, 2;
	  $cookie{$name} = $value;
	}

        $login = $form->{login};
        $login =~ s/(\@| )/_/g;

	if ($cookie{"SL-$login"}) {

	  $form->{sessioncookie} = $cookie{"SL-$login"};

	  use SL::User;
	  # validate cookie: identitas cocok dengan sessionkey terakhir dan
	  # belum kedaluwarsa. Cookie yang sudah digantikan login dari
	  # perangkat lain (sessionkey baru) tidak lolos di sini.
	  if (!User::session_cookie_identity($form->{login}, $cookie{"SL-$login"}, $myconfig{sessionkey}, $myconfig{password})) {
	    &getpassword(1);
	    exit;
	  }
	  if (!User::session_cookie_valid($form->{login}, $cookie{"SL-$login"}, $myconfig{sessionkey}, $myconfig{password})) {
	    # Cookie perangkat ini kedaluwarsa: terbitkan ulang dari password
	    # di cookie (sessionkey dipertahankan) agar sesi tidak terputus.
	    my $user = new User $memberfile, $form->{login};
	    $user->{password} = User::session_cookie_plaintext($form->{login}, $cookie{"SL-$login"}, $myconfig{sessionkey}, $myconfig{password});
	    $user->create_config("$userspath/$form->{login}.conf");
	    $form->{sessioncookie} = $user->{sessioncookie} if $user->{sessioncookie};
	  }
	  User::touch_session($userspath, $form->{login});

	} else {

	  # Tanpa cookie selalu minta password, termasuk action=display:
	  # pengecualian lama membuat request tanpa autentikasi mencapai
	  # header yang mengirim cookie dari parameter URL (sessioncookie).
	  &getpassword(1);
	  exit;

	}
      } else {
	exit;
      }
    }
  }
}


