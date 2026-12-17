use strict;
use warnings;

use Test::More;
use lib '.';

# The default number-to-text file has no package declaration: it is meant to be
# loaded into the caller's package (see SL/CP.pm). Load it the same way.
{ package SL::Num2text; require 'SL/Num2text.pm'; }

my $n = bless {}, 'SL::Num2text';
$n->init;

is($n->num2text(0), 'Nol', 'zero');
is($n->num2text(1), 'Satu', 'one');
is($n->num2text(11), 'Sebelas', 'eleven');
is($n->num2text(12), 'Dua Belas', 'twelve');
is($n->num2text(20), 'Dua Puluh', 'twenty');
is($n->num2text(21), 'Dua Puluh Satu', 'twenty one');
is($n->num2text(100), 'Seratus', 'one hundred');
is($n->num2text(111), 'Seratus Sebelas', 'one hundred eleven');
is($n->num2text(1000), 'Seribu', 'one thousand');
is($n->num2text(1100), 'Seribu Seratus', 'one thousand one hundred');
is($n->num2text(2000), 'Dua Ribu', 'two thousand');
is($n->num2text(1234567), 'Satu Juta Dua Ratus Tiga Puluh Empat Ribu Lima Ratus Enam Puluh Tujuh', 'millions');
is($n->num2text(-5), 'Lima', 'negative uses absolute value');
is($n->num2text(12.9), 'Dua Belas', 'fraction is truncated');
is($n->num2text(undef), 'Nol', 'undef is zero');

done_testing;
