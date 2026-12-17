use strict;
use warnings;

use Test::More;
use lib '.';

use SL::Inifile;

my $ini = Inifile->new('menu.ini');

my %order = map { $_ => 1 } @{ $ini->{ORDER} };

ok($order{'AR'}, 'AR section present');
ok($order{'AP'}, 'AP section present');
ok($order{'System'}, 'System section present');

is($ini->{'AR--Add Transaction'}{module}, 'ar.pl', 'module value');
is($ini->{'AR--Add Transaction'}{action}, 'add', 'action value');
is($ini->{'AR--Add Transaction'}{type}, 'transaction', 'type value');

done_testing;
